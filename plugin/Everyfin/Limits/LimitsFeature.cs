using System.Security.Claims;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization;
using System.Text.RegularExpressions;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Model.Dlna;
using MediaBrowser.Model.MediaInfo;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Controllers;
using Microsoft.AspNetCore.Mvc.Filters;

namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>
/// How long somebody may watch in a day, which an administrator sets. It holds in every app for Jellyfin, because it is the server that counts
/// and that says no. README.md has the addresses.
/// </summary>
[Feature("limits", 1)]
internal sealed partial class LimitsFeature(Keeper keeper, Children children, AwayDevices devices, TakingAlong taking, Viewers viewers, TimeProvider clock) : Feature
{
    private const string NoDevice = "Somebody was signed out of the device that was chosen for them. Load this page again.";
    private const string NoSense = "A day has between 0 and 1440 minutes. Leave it empty for no limit.";

    // How it stands for somebody, as apps read it.
    private const string Off = "off";
    private const string On = "on";
    private const string Finishing = "finishing";
    private const string Over = "over";

    /// <summary>An administrator hears that it is on when anybody has a limit, as their app shows what is on, and how many. The minutes are those of the person.</summary>
    public override JsonObject Describe(Person person)
    {
        var minutes = GetMinutes(keeper.Find(person.Id));
        int? people = children.IsAdministrator(person.Id) ? keeper.All.Count() : null;
        bool? isAway = minutes is null ? null : taking.IsAllowed(person.Id, person.Device);
        return new() { ["on"] = minutes is not null || people > 0, ["minutes"] = minutes, ["people"] = people, ["away"] = isAway };
    }

    public override void Map(Addresses addresses)
    {
        addresses.Get("1/me", GetStanding);
        addresses.Post("1/me/away", Report);
        addresses.Get("1/people", () => Say(new { people = children.GetAll().Select(Show) }), Who.Administrators);
        addresses.Put("1/people/{person}", SetPerson, Who.Administrators);
        addresses.Put("1/people/{person}/device", SetDevice, Who.Administrators);
        addresses.Post("1/people/{person}/today", Give, Who.Administrators);
    }

    public override Task Run(CancellationToken stop) => keeper.Run(stop);

    /// <summary>
    /// Sees who asks how to play what. That says later whose a film is that goes out without a sign-in, and is where somebody hears first that
    /// their time is over.
    /// </summary>
    public override Func<ResourceExecutedContext?, Task>? Look(ResourceExecutingContext request)
    {
        if (!keeper.IsNeeded || request.ActionDescriptor is not ControllerActionDescriptor { ControllerName: "MediaInfo" } action)
        {
            return null;
        }

        var isOpening = action.ActionName == "OpenLiveStream";
        if ((!isOpening && action.ActionName is not ("GetPlaybackInfo" or "GetPostedPlaybackInfo")) || Person.Find(request.HttpContext.User) is not { } person)
        {
            return null;
        }

        // What somebody takes along they watch later. Nothing goes out here yet, and the server counts nothing of it.
        if (Film.IsAskedForCopy(request.HttpContext.Request) && taking.IsAllowed(person.Id, taking.FindDevice(request.HttpContext.User)))
        {
            return null;
        }

        var asked = isOpening ? request.HttpContext.Request.Query["ItemId"].ToString() : request.RouteData.Values["itemId"] as string;
        var title = Guid.TryParse(asked, out var id) ? id : Guid.Empty;
        if (keeper.MayBegin(person, title, request.HttpContext.User.FindFirst("Jellyfin-DeviceId")?.Value))
        {
            return done =>
            {
                viewers.Note(person, title, request.HttpContext, (done?.Result as ObjectResult)?.Value);
                return Task.CompletedTask;
            };
        }

        // Every app has words for this answer of Jellyfin's. There is none for a channel that is only opened.
        request.Result = isOpening
            ? new StatusCodeResult(StatusCodes.Status403Forbidden)
            : new ObjectResult(new PlaybackInfoResponse { ErrorCode = PlaybackErrorCode.NotAllowed });
        return null;
    }

    public override object GetSettings() =>
        new { keeper.Settings.Zone, People = children.GetAll().Select(child => ShowForPage(child, GetLimit(keeper.Settings, child.Id))) };

    public override Task<string?> SaveSettings(JsonElement settings)
    {
        var sent = settings.Deserialize<PageSettings>(JsonSerializerOptions.Web)!;
        var names = children.GetAll().ToDictionary(child => child.Id, child => child.Name);
        var wishes = (sent.People ?? new Dictionary<Guid, Wish>()).Where(one => names.ContainsKey(one.Key)).ToDictionary();
        if (wishes.Values.Any(wish => !wish.Limit.MakesSense))
        {
            return Task.FromResult<string?>(NoSense);
        }

        if (wishes.Any(wish => !MayBe(wish.Key, wish.Value.Device, GetLimit(keeper.Settings, wish.Key))))
        {
            return Task.FromResult<string?>(NoDevice);
        }

        var zone = sent.Zone?.Trim();
        string? problem = null;
        keeper.Change(now =>
        {
            // The page knows nothing of whoever came after it was loaded.
            var others = GetPeople(now).Where(one => !wishes.ContainsKey(one.Key) && children.IsThere(one.Key));
            var people = Tidy([.. others, .. wishes.Select(one => KeyValuePair.Create(one.Key, one.Value.Limit with { Device = FindDevice(one.Key, one.Value.Device, GetLimit(now, one.Key)) }))]);
            var quicker = wishes.FirstOrDefault(one => one.Value.Rev is { } rev && rev != GetLimit(now, one.Key).Rev);
            problem = quicker.Value is not null ? $"Somebody else has changed the time of {names[quicker.Key]} meanwhile. Load this page again."
                : people.Count > 0 && !IsZone(zone) ? "This is no time zone. One looks like this: Europe/Berlin"
                : null;
            return problem is null ? new(zone, people) : null;
        });
        return Task.FromResult(problem);
    }

    public override string? GetState()
    {
        var names = children.GetAll().ToDictionary(child => child.Id, child => child.Name);
        var watched = keeper.All.Where(one => names.ContainsKey(one.Key)).OrderBy(one => names[one.Key], StringComparer.OrdinalIgnoreCase)
            .Select(one => $"{names[one.Key]} {(int)one.Value.Used.TotalMinutes} of {GetMinutes(one.Value)} minutes")
            .ToArray();
        return watched.Length == 0 ? null : $"Watched today: {string.Join(", ", watched)}. {keeper.Problem}".TrimEnd();
    }

    private static int? GetMinutes(Allowance? allowance) => allowance is null ? null : (int)allowance.Whole.TotalMinutes;

    private static IReadOnlyDictionary<Guid, Limit> GetPeople(LimitsSettings settings) => settings.People ?? new Dictionary<Guid, Limit>();

    private static Limit GetLimit(LimitsSettings settings, Guid person) => GetPeople(settings).GetValueOrDefault(person) ?? new(null);

    private static Dictionary<Guid, Limit> Tidy(IEnumerable<KeyValuePair<Guid, Limit>> people) =>
        people.Select(one => (one.Key, Limit: one.Value.Tidy())).Where(one => one.Limit is not null).ToDictionary(one => one.Key, one => one.Limit!);

    private static bool IsZone(string? zone) => TimeZoneInfo.TryFindSystemTimeZoneById(zone ?? "", out _);

    private static IResult Say(object content) => Results.Json(content, JsonSerializerOptions.Web);

    /// <summary>What a gift is known by, so that one that is sent again counts once.</summary>
    [GeneratedRegex("^[A-Za-z0-9-]{1,64}$")]
    private static partial Regex OrderName();

    /// <summary>With how many minutes they were given for today.</summary>
    private object ShowForPage(Child child, Limit limit) =>
        new { child.Id, child.Name, limit.Minutes, limit.Days, limit.Rev, Extra = (int)(keeper.Find(child.Id)?.Extra.TotalMinutes ?? 0), limit.Device, Devices = devices.GetAll(child.Id), PreviousUntil = PreviousUntil(child.Id, limit) };

    private DateTime? PreviousUntil(Guid person, Limit limit) =>
        limit.Tidy() is null ? null : devices.PreviousUntil(person, limit.Device?.Id, clock.GetUtcNow());

    private Child? FindChild(Guid person) => children.GetAll().FirstOrDefault(child => child.Id == person);

    /// <summary>What an administrator sees of somebody.</summary>
    private object Show(Child child)
    {
        var limit = GetLimit(keeper.Settings, child.Id);
        var allowance = keeper.Find(child.Id);
        var (state, minutes, left, next) = GetStanding(new Person(child.Id));
        return new
        {
            id = child.Id.ToString("N"),
            name = child.Name,
            minutes = limit.Minutes,
            days = limit.Days ?? new Dictionary<string, int>(),
            rev = limit.Rev,
            device = limit.Device,
            devices = devices.GetAll(child.Id),
            previousUntil = PreviousUntil(child.Id, limit),
            today = new { state, minutes, left, next, used = (int?)allowance?.Used.TotalSeconds, extra = (int?)allowance?.Extra.TotalSeconds },
        };
    }

    private IResult SetPerson(Guid person, Wish wish)
    {
        if (FindChild(person) is not { } child)
        {
            return Results.NotFound();
        }

        if (!wish.Limit.MakesSense || wish.Rev is null)
        {
            return Results.BadRequest();
        }

        var isSet = keeper.Change(now =>
        {
            if (GetLimit(now, person).Rev != wish.Rev)
            {
                return null;
            }

            var others = GetPeople(now).Where(one => one.Key != person);

            // Whoever changes something on a journey does not take the days of these people along.
            return new(IsZone(now.Zone) ? now.Zone : FindZone(wish.Offsets), Tidy([.. others, KeyValuePair.Create(person, wish.Limit with { Device = GetLimit(now, person).Device })]));
        });
        return isSet ? Say(Show(child)) : Results.Conflict();
    }

    /// <summary>Whether somebody can have this device: one of those that count by themselves, the one that they have, "" for none, or null for no change.</summary>
    private bool MayBe(Guid person, string? device, Limit limit) =>
        string.IsNullOrEmpty(device) || device == limit.Device?.Id || devices.Find(person, device) is not null;

    private AwayDevice? FindDevice(Guid person, string? device, Limit limit) => device switch
    {
        null => limit.Device,
        "" => null,
        _ => devices.Find(person, device) is { } found ? new(device, found.Name) : limit.Device,
    };

    /// <summary>Names the one device on which somebody may take films along, or none.</summary>
    private IResult SetDevice(Guid person, DeviceWish wish)
    {
        var before = GetLimit(keeper.Settings, person);
        if (FindChild(person) is not { } child || before.Tidy() is null)
        {
            return Results.NotFound();
        }

        if (wish.Rev is null || !MayBe(person, wish.Device ?? "", before))
        {
            return Results.BadRequest();
        }

        var isSet = keeper.Change(now =>
        {
            var limit = GetLimit(now, person);
            return limit.Rev != wish.Rev
                ? null
                : now with { People = GetPeople(now).ToDictionary(one => one.Key, one => one.Key == person ? limit with { Device = FindDevice(person, wish.Device ?? "", limit) } : one.Value) };
        });
        return isSet ? Say(Show(child)) : Results.Conflict();
    }

    /// <summary>
    /// A device that can count by itself says what it has counted, and hears by what it goes on. What was watched counts from every one of them,
    /// also when somebody has chosen another one meanwhile.
    /// </summary>
    private IResult Report(Person person, ClaimsPrincipal who, AwayReport report)
    {
        if (report.Watched?.Any(one => one is null || one.From >= one.To) == true)
        {
            return Results.BadRequest();
        }

        var away = keeper.Report(person.Id, taking.FindDevice(who), report, devices);
        var (state, minutes, left, next) = GetStanding(person);
        return Say(new { state, minutes, left, next, away });
    }

    /// <summary>Without a zone the days turn as the server has it.</summary>
    private string? FindZone(IReadOnlyList<int>? offsets) => Zones.Find(offsets ?? [], clock.GetUtcNow()) ?? (IsZone(TimeZoneInfo.Local.Id) ? TimeZoneInfo.Local.Id : null);

    private IResult Give(Guid person, Gift gift)
    {
        if (FindChild(person) is not { } child)
        {
            return Results.NotFound();
        }

        if (gift.More is 0 or < -Limit.WholeDay or > Limit.WholeDay || !OrderName().IsMatch(gift.Order ?? ""))
        {
            return Results.BadRequest();
        }

        keeper.Give(person, gift.More, gift.Order!);
        return Say(Show(child));
    }

    /// <summary>What an app shows to the person themselves.</summary>
    internal Standing GetStanding(Person person)
    {
        if (keeper.Find(person.Id) is not { } allowance)
        {
            return new Standing(Off, null, null, null);
        }

        var left = (int)allowance.Left.TotalSeconds;
        var state = allowance.IsFinishing ? Finishing : left > 0 ? On : Over;
        return new Standing(state, GetMinutes(allowance), left, keeper.FindNext(allowance)?.UtcDateTime);
    }

    /// <param name="Left">In seconds.</param>
    /// <param name="Next">When the next day begins on which they may watch. Null when there is none.</param>
    internal sealed record Standing(string State, int? Minutes, int? Left, DateTime? Next);

    /// <summary>What the page sends for everybody at once.</summary>
    internal sealed record PageSettings(string? Zone, IReadOnlyDictionary<Guid, Wish>? People);
}

/// <summary>How long somebody shall be able to watch from now on.</summary>
/// <param name="Rev">Of the limit that whoever changes it has seen.</param>
/// <param name="Offsets">Where they are, see <see cref="Zones"/>. It counts only while nobody has set a time zone.</param>
/// <param name="Device">Only the page says it here. "" is for none, and null for the one that there is.</param>
public sealed record Wish(int? Minutes, IReadOnlyDictionary<string, int>? Days, string? Rev, IReadOnlyList<int>? Offsets, string? Device)
{
    internal Limit Limit => new(Minutes, Days);
}

/// <summary>On which device somebody shall be able to take films along from now on. Null is for none.</summary>
/// <param name="Rev">Of the limit that whoever changes it has seen.</param>
public sealed record DeviceWish(string? Device, string? Rev);

/// <summary>Everything this device watched that the server has yet to acknowledge.</summary>
/// <param name="Until">End of the plan the device still holds, or null when it has none.</param>
public sealed record AwayReport(IReadOnlyList<Viewing>? Watched, [property: JsonRequired] DateTimeOffset? Until);

/// <summary>From the first moment until, but not including, the last, by the clock of the server.</summary>
public sealed record Viewing(DateTimeOffset From, DateTimeOffset To);

/// <summary>More time for today, or less when it is below 0.</summary>
/// <param name="Order">Any name for it that is not used twice. The same one counts once.</param>
public sealed record Gift(int More, string? Order);
