using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Care;
using Jellyfin.Plugin.Everyfin.Frame;
using Microsoft.AspNetCore.Http;
using User = Jellyfin.Database.Implementations.Entities.User;

namespace Jellyfin.Plugin.Everyfin.Simple;

[Feature("simple", 1)]
internal sealed class SimpleFeature(HomeCare care, Pages pages, Titles titles, Screens screens, TimeProvider clock) : Feature
{
    public override JsonObject Describe(Person person) => new() { ["on"] = true, ["enabled"] = pages.Read(person.Id)?.On == true };

    public override void Map(Addresses addresses)
    {
        addresses.Get("1/{id}", Read);
        addresses.Get("1/start/{title}", Resolve);
        addresses.Put("1/{id}", Change);
        addresses.Get("1/{id}/picture/{number}/{stamp}", Picture);
        addresses.Post("1/{id}/opened", Opened);
        addresses.Post("1/{id}/play", Play);
        addresses.Post("1/ready/{request}", Ready);
    }

    private static IResult Say(object answer, int status = 200) => Results.Json(answer, JsonSerializerOptions.Web, statusCode: status);

    private static IResult State(string state) => Say(new { state });

    private sealed record Pair(User Owner, User Caller);

    private Pair? Find(Person person, string id)
    {
        if (!Guid.TryParse(id, out var whom) || (whom != person.Id && !care.MayLookAfter(person.Id, whom))
            || care.Active(whom) is not { } owner || care.Active(person.Id) is not { } caller)
        {
            return null;
        }

        return new(owner, caller);
    }

    private IResult Read(Person person, string id) => Find(person, id) is { } pair
        ? Show(pair, pages.Read(pair.Owner.Id)) : Results.NotFound();

    private static IResult TryAgain() => Say(new { state = "try_again" }, StatusCodes.Status423Locked);

    private IResult Show(Pair pair, Page? page, bool conflict = false)
    {
        if (page is null)
        {
            return TryAgain();
        }

        var (owner, caller) = pair;
        var own = owner.Id == caller.Id;
        var carry = new Lazy<Beginning?>(() => titles.CarryOn(owner));
        object? ShowPlace(Place? place)
        {
            if (place is null)
            {
                return null;
            }

            var item = place.Title is { } id ? titles.Find(id, owner, caller) : null;
            if (place.Title is not null && item is null)
            {
                return null;
            }

            var title = item?.Id.ToString("N") ?? "carry";
            if (!own)
            {
                return new { title, place.Words, place.At, place.Stamp };
            }

            var start = item is null ? carry.Value : titles.Start(owner, item);
            var from = place.By == owner.Id ? null : care.Active(place.By)?.Username ?? place.Name;
            var programme = titles.OnNow(owner, item)?.ToString("N");
            return new { title, place.Words, place.At, place.Stamp, from, place.Opened, start = start?.Start, version = start?.Version, programme };
        }

        return Say(new { page.On, page.Subtitles, page.Rev, places = page.Places.Select(ShowPlace).ToArray() }, conflict ? 409 : 200);
    }

    // A picture for this message alone. No account ID of a helper goes to the owner.
    private IResult Picture(Person person, string id, int number, long stamp)
    {
        if (number is < 1 or > 6 || !Guid.TryParse(id, out var owner) || person.Id != owner || care.Active(owner) is null
            || pages.Read(owner)?.Places[number - 1] is not { Opened: false } place || place.Stamp != stamp
            || care.Active(place.By)?.ProfileImage?.Path is not { } path || !File.Exists(path))
        {
            return Results.NotFound();
        }

        return Results.File(path, "application/octet-stream");
    }

    private IResult Change(Person person, string id, Edit edit)
    {
        if (Find(person, id) is not { } pair)
        {
            return Results.NotFound();
        }

        if (edit.Rev is not { } rev || rev < 0)
        {
            return Results.BadRequest();
        }

        var before = pages.Read(pair.Owner.Id);
        if (before?.Rev != rev)
        {
            return Show(pair, before, true);
        }

        Func<Page, Page> apply;
        switch (edit)
        {
            case { On: { } on, Subtitles: null, Number: null, Title: null, Words: null }:
                apply = current => on && rev == 0
                    ? current.With(1, new(null, pair.Owner.Id, pair.Owner.Username, clock.GetUtcNow().UtcDateTime, null, 1, true)) with { On = true }
                    : current with { On = on };
                break;
            case { On: null, Subtitles: "off" or "on" or "large", Number: null, Title: null, Words: null }:
                apply = current => current with { Subtitles = edit.Subtitles };
                break;
            case { On: null, Subtitles: null, Number: >= 1 and <= 6, Title: "empty", Words: null }:
                apply = current => current.With(edit.Number.Value, null);
                break;
            case { On: null, Subtitles: null, Number: >= 1 and <= 6, Title: { } title } when Plain(edit.Words):
                Guid? item = null;
                if (title != "carry")
                {
                    if (!Guid.TryParse(title, out var key))
                    {
                        return Results.BadRequest();
                    }

                    if (titles.Find(key, pair.Owner, pair.Caller) is null)
                    {
                        return State("not_visible");
                    }

                    item = key;
                }

                var words = string.IsNullOrWhiteSpace(edit.Words) ? null : edit.Words.Trim();
                var place = new Place(item, person.Id, pair.Caller.Username, clock.GetUtcNow().UtcDateTime, words, rev + 1, person.Id == pair.Owner.Id);
                apply = current => current.With(edit.Number.Value, place);
                break;
            default:
                return Results.BadRequest();
        }

        var (page, changed) = pages.Change(pair.Owner.Id, current => current.Rev == rev ? apply(current) with { Rev = rev + 1 } : null);
        if (changed && page is not null)
        {
            screens.Changed(pair.Owner.Id, before.On != page.On);
        }

        return Show(pair, page, !changed);
    }

    private static bool Plain(string? words) => words is null || (words.Length <= 400 && words.EnumerateRunes().Count() <= 200
        && !words.Any(letter => char.IsControl(letter) && letter is not ('\r' or '\n')));

    private IResult Opened(Person person, string id, Opening opening)
    {
        if (!Guid.TryParse(id, out var owner) || owner != person.Id || care.Active(owner) is not { } user)
        {
            return Results.NotFound();
        }

        if (opening.Number is < 1 or > 6 || opening.Stamp <= 0)
        {
            return Results.BadRequest();
        }

        var first = false;
        var (page, matches) = pages.Change(owner, current =>
        {
            var place = current.Places[opening.Number - 1];
            if (place?.Stamp != opening.Stamp)
            {
                return null;
            }

            first = !place.Opened;
            return first ? current.With(opening.Number, place with { Opened = true }) : current;
        });
        if (first)
        {
            screens.Changed(owner, false, person.Device);
        }

        return Show(new(user, user), page, !matches);
    }

    private IResult Resolve(Person person, Guid title)
    {
        if (care.Active(person.Id) is not { } owner)
        {
            return Results.NotFound();
        }

        return titles.Find(title, owner, owner) is { } item && Titles.MayOpen(owner, item) && titles.Start(owner, item) is { } start
            ? Say(new { title = item.Id.ToString("N"), start.Start, start.Version }) : State("not_visible");
    }

    private IResult Ready(Person person, Guid request) =>
        screens.Ready(person, request) is { } title ? Say(new { state = "ready", title = title.ToString("N") }) : Results.NotFound();

    private async Task<IResult> Play(Person person, string id, Start start, CancellationToken stop)
    {
        if (Find(person, id) is not { } pair || person.Id == pair.Owner.Id)
        {
            return Results.NotFound();
        }

        if (!Guid.TryParse(start.Title, out var key))
        {
            return Results.BadRequest();
        }

        bool Allowed(Pair people) => titles.Find(key, people.Owner, people.Caller) is { } item && titles.CanStart(people.Owner, item);

        if (!Allowed(pair))
        {
            return State("not_visible");
        }

        string? Check() => Find(person, id) is not { } now ? null : Allowed(now) ? "sent" : "not_visible";
        var state = await screens.Ask(pair.Owner.Id, key, Check, stop);
        return state is null ? Results.NotFound() : State(state);
    }
}

public sealed record Edit(long? Rev, bool? On, string? Subtitles, int? Number, string? Title, string? Words);

public sealed record Opening(int Number, long Stamp);

public sealed record Start(string? Title);
