using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;
using Microsoft.AspNetCore.Http;
using User = Jellyfin.Database.Implementations.Entities.User;

namespace Jellyfin.Plugin.Everyfin.Care;

[Feature("care", 1)]
internal sealed class CareFeature(HomeCare care) : Feature
{
    public override JsonObject Describe(Person person)
    {
        var user = care.Active(person.Id);
        var administrator = user is not null && HomeCare.IsAdministrator(user);
        var looksAfter = administrator || (user is not null && care.LookedAfterBy(user).Any());
        var hasHelpers = user is not null && care.HelpersOf(person.Id).Any();
        return new() { ["on"] = looksAfter || hasHelpers, ["administrator"] = administrator, ["looksAfter"] = looksAfter, ["hasHelpers"] = hasHelpers };
    }

    public override void Map(Addresses addresses)
    {
        addresses.Get("1/me", Me);
        addresses.Get("1/people/{id}", Find);
        addresses.Get("1/people", () => Say(GetSettings()), Who.Administrators);
        addresses.Put("1/people/{id}", Set, Who.Administrators);
    }

    public override Task Run(CancellationToken stop)
    {
        stop.Register(care.Close);
        return Task.CompletedTask;
    }

    public override object GetSettings() => new { people = care.Accounts() };

    public override Task<string?> SaveSettings(JsonElement settings)
    {
        var sent = settings.Deserialize<PageSettings>(JsonSerializerOptions.Web);
        var problem = sent?.People switch
        {
            null => Problem.Invalid,
            { Count: 0 } => null,
            var changes => care.Change(changes).Problem,
        };
        return Task.FromResult(problem switch
        {
            Problem.Invalid => "Choose each person once and leave out the person whose home page it is.",
            Problem.Gone => "An account has been disabled or deleted. Load this page again.",
            Problem.Changed => "Somebody else has changed who looks after a home page. Load this page again.",
            _ => null,
        });
    }

    private static IResult Say(object answer) => Results.Json(answer, JsonSerializerOptions.Web);

    private static object Show(User user) => new { id = user.Id.ToString("N"), name = user.Username };

    private IResult Me(Person person)
    {
        if (care.Active(person.Id) is not { } user)
        {
            return Results.NotFound();
        }

        return Say(new
        {
            people = care.LookedAfterBy(user).OrderBy(one => one.Username, StringComparer.OrdinalIgnoreCase).Select(Show),
            helpers = care.HelpersOf(person.Id).Select(one => one.Username).Order(StringComparer.OrdinalIgnoreCase),
        });
    }

    private IResult Find(Person person, string id) =>
        Guid.TryParse(id, out var whom) && care.MayLookAfter(person.Id, whom) && care.Active(whom) is { } user
            ? Say(Show(user)) : Results.NotFound();

    private IResult Set(string id, Choice choice)
    {
        var (problem, saved) = care.Change(new() { [id] = choice });
        return problem switch
        {
            Problem.Invalid => Results.BadRequest(),
            Problem.Gone => Results.NotFound(),
            Problem.Changed => Results.Conflict(),
            _ => Say(saved!),
        };
    }

    private sealed record PageSettings(Dictionary<string, Choice>? People);
}
