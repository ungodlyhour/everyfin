using System.Security.Claims;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Common;
using MediaBrowser.Controller.Devices;
using MediaBrowser.Controller.Library;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.Debug;

[Feature("debug", 1)]
internal sealed class DebugFeature(Kept kept, People people, IUserManager users, IDeviceManager devices, Reports reports, Messages messages,
    TimeProvider clock, IApplicationHost host, ILogger<DebugFeature> logger) : Feature
{
    private const int RequestLimit = 256 * 1024;
    private const string Name = "debug";
    private readonly Lock _turn = new();
    private Period? _period = kept.GetNote<Period>(Name);
    private DateTimeOffset _anchor = clock.GetUtcNow();
    private long _stamp = clock.GetTimestamp();

    // A clock correction can shorten a collection, never give it extra time.
    private DateTimeOffset Now
    {
        get
        {
            var stamp = clock.GetTimestamp();
            var elapsed = _anchor + clock.GetElapsedTime(_stamp, stamp);
            var wall = clock.GetUtcNow();
            if (wall <= elapsed)
            {
                return elapsed;
            }

            _stamp = stamp;
            return _anchor = wall;
        }
    }

    private Period? Active
    {
        get
        {
            if (_period is not { Ended: false } period)
            {
                return null;
            }

            var now = Now;
            if (period.Started != default && now >= period.Started && now < period.Until)
            {
                return period;
            }

            try
            {
                Save(period with { Ended = true });
            }
            catch (Exception error) when (error is IOException or UnauthorizedAccessException)
            {
                logger.LogWarning(error, "Everyfin will try again to record the end of debug information");
            }

            return null;
        }
    }

    public override JsonObject Describe(Person person)
    {
        lock (_turn)
        {
            return Active is { } period && period.Includes(person.Id) && !reports.Refused(person, period.Id)
                ? new()
                {
                    ["on"] = true,
                    ["until"] = period.Until,
                    ["remainingMs"] = (long)(period.Until - Now).TotalMilliseconds,
                    ["period"] = period.Id,
                    ["server"] = host.ApplicationVersion.ToString(),
                }
                : new() { ["on"] = false };
        }
    }

    public override void Map(Addresses addresses)
    {
        addresses.Post("1/batch", Receive);
        addresses.Get("1/status", Status, Who.Administrators);
        addresses.Post("1/start", Start, Who.Administrators);
        addresses.Post("1/stop", Stop, Who.Administrators);
        addresses.Get("1/download", Download, Who.Administrators);
        addresses.Delete("1/reports", Delete, Who.Administrators);
    }

    public override async Task Run(CancellationToken stop)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromMinutes(1), clock);
        do
        {
            lock (_turn)
            {
                Clean();
            }
        }
        while (await timer.WaitForNextTickAsync(stop));
    }

    private bool Clean()
    {
        _ = Active;
        return _period is { Ended: true } ended
            ? reports.Clean(Now, ended.Id, ended.Until)
            : reports.Clean(Now, null, null);
    }

    private string? UserName(Guid person) => users.GetUserById(person)?.Username;

    public override object GetSettings()
    {
        lock (_turn)
        {
            Clean();
            var accounts = people.GetIds().Select(id => new { id = id.ToString("D"), name = UserName(id) })
                .Where(one => one.name != null).OrderBy(one => one.name, StringComparer.OrdinalIgnoreCase).ToArray();
            return new
            {
                people = accounts,
                until = Active?.Until,
                selected = Active?.Selected,
                devices = reports.List(Active?.Id, UserName),
            };
        }
    }

    private IResult Status() => Results.Json(GetSettings(), JsonSerializerOptions.Web);

    private async Task<IResult> Start(HttpRequest request)
    {
        if (await Read<Choice>(request) is not { Hours: 1 or 24 or 168 } choice)
        {
            return Results.BadRequest();
        }

        lock (_turn)
        {
            if (Active != null)
            {
                return Results.Conflict();
            }

            if (choice.Selected is { } selected && (selected.Length == 0 || !people.GetIds().IsSupersetOf(selected)))
            {
                return Results.BadRequest();
            }

            if (!Clean())
            {
                return Results.StatusCode(424);
            }

            var now = Now;
            Set(new(Guid.NewGuid(), now, now.AddHours(choice.Hours), choice.Selected));
            return Status();
        }
    }

    private void Save(Period period)
    {
        kept.SetNote(Name, period);
        _period = period;
    }

    private void Set(Period period)
    {
        var before = Active;
        Save(period);
        // On stop and delete the choice belonged to the old period. No details go over the line.
        if ((before ?? Active) is { } changed)
        {
            foreach (var app in messages.Apps.Where(app => changed.Includes(app.UserId)))
            {
                messages.Tell(app.Id, Name);
            }
        }
    }

    private IResult Stop()
    {
        lock (_turn)
        {
            if (Active is { } period)
            {
                var end = Now;
                Set(period with { Until = end, Ended = true });
            }

            return Status();
        }
    }

    private IResult Delete()
    {
        lock (_turn)
        {
            Set(new(Guid.Empty, Now, Now, null, Ended: true));
            return Clean() ? Status() : Results.StatusCode(424);
        }
    }

    private IResult Download()
    {
        lock (_turn)
        {
            Clean();
            return Results.File(reports.Zip(Active?.Id, UserName), "application/zip", "everyfin-debug.zip");
        }
    }

    private async Task<IResult> Receive(HttpRequest request, Person person)
    {
        if (person.Device is not { Length: > 0 } device || request.HttpContext.User.FindFirstValue("Jellyfin-Token") is not { Length: > 0 } token)
        {
            return Results.StatusCode(403);
        }

        if (await Read<Batch>(request) is not { } batch || !batch.Off &&
            (batch.Stream == Guid.Empty || batch.Number < 1 || batch.Text is not { Length: > 0 and <= 200000 }))
        {
            return Results.BadRequest();
        }

        var matches = devices.GetDevices(new() { UserId = person.Id, DeviceId = device, AccessToken = token }).Items;
        if (matches.Count == 0)
        {
            return Results.StatusCode(403);
        }

        lock (_turn)
        {
            return kept.WhileKeeping(() =>
            {
                if (Active is not { } period || !period.Includes(person.Id) || period.Id != batch.Period || !batch.Off && reports.Refused(person, period.Id))
                {
                    return Results.NotFound();
                }

                var signedIn = matches[0];
                var accepted = reports.Add(person, signedIn.DeviceName, signedIn.AppVersion, batch, Now, period.Until);
                return Results.Json(new { state = accepted ? "ok" : "no_room" });
            }) ?? Results.NotFound();
        }
    }

    // A request may come in pieces, without a Content-Length. Bound the bytes before asking JSON to read anything.
    private static async Task<T?> Read<T>(HttpRequest request) where T : class
    {
        if (!request.HasJsonContentType() || request.ContentLength > RequestLimit)
        {
            return null;
        }

        var bytes = new byte[(int)(request.ContentLength ?? RequestLimit) + 1];
        var read = await request.Body.ReadAtLeastAsync(bytes, bytes.Length, throwOnEndOfStream: false, request.HttpContext.RequestAborted);
        try
        {
            return read <= RequestLimit ? JsonSerializer.Deserialize<T>(bytes.AsSpan(0, read), JsonSerializerOptions.Web) : null;
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private sealed record Choice(int Hours, Guid[]? Selected);

    private sealed record Period(Guid Id, DateTimeOffset Started, DateTimeOffset Until, Guid[]? Selected, bool Ended = false)
    {
        public bool Includes(Guid person) => Selected == null || Selected.Contains(person);
    }
}

internal sealed record Batch(Guid Period, Guid Stream, long Number, string? Text, bool Off);
