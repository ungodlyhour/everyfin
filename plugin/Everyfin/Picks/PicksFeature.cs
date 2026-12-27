using System.Security.Claims;
using System.Text.Json;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Session;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.Picks;

/// <summary>
/// Finds a film or a series for people who sit in front of one device: one that all of them may see and none of them has begun. Each has to
/// come in with their own sign-in. Once it was seen to its end, it counts as watched for all of them. README.md has the addresses.
/// </summary>
[Feature("picks", 1)]
internal sealed class PicksFeature(
    Titles titles, Rounds rounds, Together together, TimeLeft time, IUserManager users, ISessionManager sessions, TimeProvider clock, ILogger<PicksFeature> logger)
    : Feature
{
    // How it stands, as apps read it.
    private const string Ready = "ready";
    private const string Gone = "gone";
    private const string NotForYou = "not_for_you";

    /// <summary>So many titles go out together.</summary>
    private const int AtOnce = 10;

    /// <summary>So many parts of the library are looked through for one answer, so that it does not take for ever when hardly anything suits.</summary>
    private const int MostParts = 3;

    /// <summary>One question to Jellyfin at a time, whoever asks. They are large, and people also watch.</summary>
    private static readonly SemaphoreSlim Turn = new(1, 1);

    public override void Map(Addresses addresses)
    {
        addresses.Post("1", (Person person) => Say(rounds.Open(person.Id)));
        addresses.Post("1/{round}/people", (string round, Person person) => Change(round, found => found.Add(person.Id)));
        addresses.Delete("1/{round}/people", Leave);
        addresses.Get("1/{round}/titles", GetTitles);
        addresses.Post("1/{round}/play", Play);
    }

    /// <summary>Hears how films end, and forgets the rounds that are over.</summary>
    public override async Task Run(CancellationToken stop)
    {
        sessions.PlaybackStopped += Note;
        try
        {
            using PeriodicTimer now = new(Rounds.Patience, clock);
            while (await now.WaitForNextTickAsync(stop))
            {
                rounds.Tidy();
            }
        }
        finally
        {
            sessions.PlaybackStopped -= Note;
        }
    }

    private static IResult Say(object content) => Results.Json(content, JsonSerializerOptions.Web);

    private static IResult Say(Round round) => Say(new { state = Ready, id = round.Id, people = round.People.Length });

    private static IResult SayGone() => Say(new { state = Gone });

    private static Kind? ReadKind(string kind) => kind switch
    {
        "film" => Kind.Film,
        "series" => Kind.Series,
        _ => null,
    };

    private IResult Change(string id, Action<Round> change)
    {
        if (rounds.Find(id) is not { } round)
        {
            return SayGone();
        }

        change(round);
        return Say(round);
    }

    private IResult Leave(string round, Person person)
    {
        var said = Change(round, found => found.Remove(person.Id));

        // A film goes on for longer than the round that it was chosen in.
        together.Leave(round, person.Id);
        return said;
    }

    private async Task<IResult> GetTitles(string round, string kind, int? minutes, int? from, Person person, CancellationToken stop)
    {
        if (ReadKind(kind) is not { } what || minutes < 1 || from < 0)
        {
            return Results.BadRequest();
        }

        if (rounds.Find(round) is not { } found)
        {
            return SayGone();
        }

        await Turn.WaitAsync(stop);
        try
        {
            // Not before it is their turn, because without this person the others may be shown more than they may see.
            return FindPeople(found, person) is { } people && FindGroup(people, what, minutes) is { } group ? Say(Choose(found, group, minutes, from ?? 0, stop)) : SayGone();
        }
        finally
        {
            Turn.Release();
        }
    }

    /// <summary>What comes from a place on, and where to go on after it. Null when nothing is left there.</summary>
    private object Choose(Round round, Group group, int? minutes, int from, CancellationToken stop)
    {
        var deck = round.Deck = GetDeck(round, group, minutes, stop);
        List<(Pick Pick, Offer Offer)> found = [];
        var (at, parts) = (from, 0);
        while (found.Count < AtOnce && (at < deck.Picks.Count || (parts < MostParts && !deck.IsDone)))
        {
            stop.ThrowIfCancellationRequested();
            if (at >= deck.Picks.Count)
            {
                deck.Look(part => titles.Look(part, group));
                parts++;
            }
            else if (titles.Check(deck.Picks[at++].Id, group) is { } offer)
            {
                found.Add((deck.Picks[at - 1], offer));
            }
        }

        round.Show(found.Select(one => one.Offer.Id), group.Kind, minutes);
        return new
        {
            state = Ready,
            titles = found.Select(one => new
            {
                id = Write(one.Offer.Id),
                start = Write(one.Offer.Start),
                versions = one.Offer.Versions.Select(Write),
                why = new { genre = one.Pick.Genre, rating = one.Pick.Rating },
            }),
            next = at < deck.Picks.Count || !deck.IsDone ? at : (int?)null,
        };
    }

    /// <summary>Asks once more whether a title suits everybody, and from then on it is played for all of them on this device.</summary>
    private IResult Play(string round, Choice choice, Person person, HttpContext request)
    {
        string? device = request.User.FindFirstValue("Jellyfin-DeviceId");
        if (!Guid.TryParse(choice.Title, out var title) || string.IsNullOrEmpty(device))
        {
            return Results.BadRequest();
        }

        if (rounds.Find(round) is not { } found || FindPeople(found, person) is not { } people)
        {
            return SayGone();
        }

        if (found.FindShown(title) is not var (kind, minutes) || FindGroup(people, kind, minutes) is not { } group || titles.Check(title, group) is not { } offer)
        {
            return Say(new { state = NotForYou });
        }

        together.Add(round, device, person.Id, offer.Versions, [.. people.Where(one => one != person.Id)]);

        // Whoever left while that was looked up was not in it yet, so nothing has taken them out.
        foreach (var gone in people.Except(found.People))
        {
            together.Leave(round, gone);
        }

        return Say(new { state = Ready, start = Write(offer.Start), versions = offer.Versions.Select(Write) });
    }

    /// <summary>Jellyfin notes only for the one who has played it that a film was seen.</summary>
    private void Note(object? sender, PlaybackStopEventArgs stopped)
    {
        if (stopped is not { PlayedToCompletion: true, Item.Id: var title, DeviceId: { } device, Session.UserId: var player })
        {
            return;
        }

        foreach (var other in together.FindOthers(device, player, title))
        {
            try
            {
                if (users.GetUserById(other) is { } person)
                {
                    titles.MarkSeen(title, person);
                }
            }
            catch (Exception e)
            {
                logger.LogWarning(e, "Everyfin could not note for somebody that they have seen a title");
            }
        }
    }

    /// <summary>Everybody in a round at this moment. Null for whoever is not among them, who hears the same as for a round that never was.</summary>
    private static Guid[]? FindPeople(Round round, Person person) => round.People is var people && people.Contains(person.Id) ? people : null;

    /// <summary>The same people as they are now. Null when one of them has no account any more.</summary>
    private Group? FindGroup(Guid[] ids, Kind kind, int? minutes)
    {
        User[] people = [.. ids.Select(users.GetUserById).OfType<User>()];
        if (people.Length == 0 || people.Length < ids.Length)
        {
            return null;
        }

        var longest = ids.Select(time.Of).Append(minutes is { } asked ? TimeSpan.FromMinutes(asked) : null).Min();
        return new(people, kind, longest, kind == Kind.Series ? people.SelectMany(titles.FindBegun).ToHashSet() : []);
    }

    private Deck GetDeck(Round round, Group group, int? minutes, CancellationToken stop)
    {
        Guid[] people = [.. group.People.Select(person => person.Id)];
        if (round.Deck is { } deck && deck.IsFor(group.Kind, minutes, people))
        {
            return deck;
        }

        List<Reader> readers = [];
        foreach (var person in group.People)
        {
            stop.ThrowIfCancellationRequested();
            if (!round.Readers.TryGetValue((person.Id, group.Kind), out var reader))
            {
                round.Readers.Add((person.Id, group.Kind), reader = titles.Read(person, group.Kind));
            }

            readers.Add(reader);
        }

        Guid[] forAll = [.. readers.MinBy(reader => reader.Titles.Count)!.Titles.Where(title => readers.All(reader => reader.Titles.Contains(title)))];
        return new(group.Kind, minutes, people, forAll, [.. readers.Select(reader => reader.Taste)], Random.Shared);
    }

    // As Jellyfin writes them.
    private static string Write(Guid id) => id.ToString("N");
}

/// <summary>What an app is about to play for everybody in a round.</summary>
internal sealed record Choice(string? Title);
