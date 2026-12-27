using System.Text.Json;
using System.Text.Json.Nodes;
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
internal sealed class LimitsFeature(Keeper keeper, Children children, Viewers viewers) : Feature
{
    private const int MostMinutes = 24 * 60;

    // How it stands for somebody, as apps read it.
    private const string Off = "off";
    private const string On = "on";
    private const string Finishing = "finishing";
    private const string Over = "over";

    /// <summary>An administrator hears that it is on when anybody has a limit, as their app shows what is on. The minutes are those of the person.</summary>
    public override JsonObject Describe(Person person)
    {
        var minutes = GetMinutes(keeper.Find(person.Id));
        return new() { ["on"] = minutes is not null || (keeper.IsNeeded && children.IsAdministrator(person.Id)), ["minutes"] = minutes };
    }

    public override void Map(Addresses addresses) => addresses.Get("1/me", GetStanding);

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
        new { keeper.Settings.Zone, People = children.GetAll().Select(child => new { child.Id, child.Name, keeper.Settings.People?.GetValueOrDefault(child.Id)?.Minutes }) };

    public override Task<string?> SaveSettings(JsonElement settings)
    {
        var sent = settings.Deserialize<LimitsSettings>(JsonSerializerOptions.Web)!;
        var allowed = children.GetAll().Select(child => child.Id).ToHashSet();
        var people = (sent.People ?? new Dictionary<Guid, Limit>()).Where(one => allowed.Contains(one.Key) && one.Value.Minutes is not null).ToDictionary();
        if (people.Values.Any(limit => limit.Minutes is < 1 or > MostMinutes))
        {
            return Task.FromResult<string?>($"A day has between 1 and {MostMinutes} minutes. Leave it empty for no limit.");
        }

        var zone = sent.Zone?.Trim();
        if (people.Count > 0 && !TimeZoneInfo.TryFindSystemTimeZoneById(zone ?? "", out _))
        {
            return Task.FromResult<string?>("This is no time zone. One looks like this: Europe/Berlin");
        }

        keeper.Change(new(zone, people));
        return Task.FromResult<string?>(null);
    }

    public override string? GetState()
    {
        var names = children.GetAll().ToDictionary(child => child.Id, child => child.Name);
        var watched = keeper.All.Where(one => names.ContainsKey(one.Key)).OrderBy(one => names[one.Key], StringComparer.OrdinalIgnoreCase)
            .Select(one => $"{names[one.Key]} {(int)(one.Value.Limit - one.Value.Left).TotalMinutes} of {GetMinutes(one.Value)} minutes")
            .ToArray();
        return watched.Length == 0 ? null : $"Watched today: {string.Join(", ", watched)}. {keeper.Problem}".TrimEnd();
    }

    private static int? GetMinutes(Allowance? allowance) => allowance is null ? null : (int)allowance.Limit.TotalMinutes;

    /// <summary>What an app shows to the person themselves.</summary>
    internal Standing GetStanding(Person person)
    {
        if (keeper.Find(person.Id) is not { } allowance)
        {
            return new Standing(Off, null, null, null);
        }

        var left = (int)allowance.Left.TotalSeconds;
        var state = allowance.IsFinishing ? Finishing : left > 0 ? On : Over;
        return new Standing(state, GetMinutes(allowance), left, keeper.GetEndOfDay(allowance).UtcDateTime);
    }

    /// <param name="Left">In seconds.</param>
    /// <param name="Next">When the next day begins.</param>
    internal sealed record Standing(string State, int? Minutes, int? Left, DateTime? Next);
}
