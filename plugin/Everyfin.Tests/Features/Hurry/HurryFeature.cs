using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Limits;
using Jellyfin.Plugin.Everyfin.Subtitles;
using MediaBrowser.Controller;
using MediaBrowser.Controller.Session;

namespace Jellyfin.Plugin.Everyfin.Hurry;

/// <summary>Has what waits for minutes begin at once, so that tool/test_plugin_in_jellyfin.py need not wait, too. It is only in the tests.</summary>
[Feature("hurry", 1)]
internal sealed class HurryFeature : Feature
{
    private readonly Quiet _quiet;
    private readonly Watching _watching;
    private readonly Preparation _preparation;
    private readonly NextEpisode _next;
    private readonly Shelf _shelf;
    private readonly Keeper _keeper;
    private readonly TimeProvider _clock;
    private readonly IServerApplicationHost _jellyfin;
    private int _stops;

    public HurryFeature(
        Quiet quiet, Watching watching, Workshop workshop, Preparation preparation, NextEpisode next, Shelf shelf, Keeper keeper, TimeProvider clock,
        IServerApplicationHost jellyfin, ISessionManager sessions)
    {
        (_quiet, _watching, _shelf, _keeper, _clock, _jellyfin) = (quiet, watching, shelf, keeper, clock, jellyfin);
        (_preparation, _next) = (preparation, next);
        sessions.PlaybackStopped += (_, _) => Interlocked.Increment(ref _stops);
        watching.Patience = TimeSpan.FromSeconds(3);
        workshop.Pace = TimeSpan.FromSeconds(1);
        preparation.BetweenLooks = TimeSpan.FromSeconds(1);
        next.Head = TimeSpan.FromSeconds(1);
    }

    public override void Map(Addresses addresses)
    {
        addresses.Get("1/watching", () => new { isSomebody = _watching.IsSomebody }, Who.Administrators);
        addresses.Get("1/subtitles", () => new
        {
            stops = Volatile.Read(ref _stops),
            seen = _preparation.Seen,
            waiting = _preparation.IsWaiting,
            loaded = _watching.SinceBegan >= _next.Head,
            subtitles = _watching.FindLone()?.HasSubtitles,
        }, Who.Administrators);
        addresses.Post("1/most", SetMost, Who.Administrators);
        addresses.Post("1/left", SetLeft, Who.Administrators);
        addresses.Post("1/look", LookNow, Who.Administrators);
    }

    /// <summary>Jellyfin looks for its ffmpeg only once the features run. Nobody notices that who waits for minutes.</summary>
    public override async Task Run(CancellationToken stop)
    {
        while (!_jellyfin.CoreStartupHasCompleted)
        {
            await Task.Delay(TimeSpan.FromMilliseconds(100), stop);
        }

        _quiet.Head = TimeSpan.Zero;
    }

    /// <summary>The room that subtitles may take.</summary>
    private object SetMost(HurryRoom room)
    {
        _shelf.Most = room.Bytes;
        return new { state = "set" };
    }

    /// <summary>Time has passed, and nobody waits for the next second.</summary>
    private object LookNow()
    {
        _keeper.Look();
        return new { state = "set" };
    }

    /// <summary>Somebody has watched so much today that they have so much left.</summary>
    private object SetLeft(HurryLeft left)
    {
        var allowance = _keeper.Find(left.Person)!;
        var loaded = new Loaded(allowance.Left - TimeSpan.FromSeconds(left.Seconds), new());
        allowance.Count(_keeper.Calendar, _clock.GetUtcNow(), _clock.GetElapsedTime(0), TimeSpan.Zero, [], [], [loaded]);
        return new { state = "set" };
    }
}

public sealed record HurryRoom(long Bytes);

public sealed record HurryLeft(Guid Person, double Seconds);
