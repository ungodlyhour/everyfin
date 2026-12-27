using System.Collections.Concurrent;
using System.Security.Claims;
using Jellyfin.Data.Enums;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Session;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc.Controllers;
using Microsoft.AspNetCore.Mvc.Filters;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// Whether somebody watches: what the players report, and what goes out without a report, as to an app that keeps that to itself. Music does
/// not count, unless it is downloaded. The frame shows it every request as soon as one feature needs this class.
/// </summary>
public sealed class Watching
{
    private readonly ISessionManager _sessions;
    private readonly TimeProvider _clock;

    /// <summary>What goes out, and when the last bit of it did.</summary>
    private readonly ConcurrentDictionary<Load, long> _loads = new();

    public Watching(ISessionManager sessions, TimeProvider clock)
    {
        (_sessions, _clock) = (sessions, clock);
        sessions.PlaybackStart += (_, _) => Began?.Invoke();
        sessions.PlaybackStopped += (_, stopped) => Forget(stopped);
    }

    /// <summary>Somebody has pressed play. It is called while they wait, so it has to be quick.</summary>
    public event Action? Began;

    /// <summary>Whoever pauses for so long, or takes no more of a film, watches no more.</summary>
    internal TimeSpan Patience { get; set; } = TimeSpan.FromMinutes(5);

    public bool IsSomebody => _loads.Values.Any(IsRecent) || _sessions.Sessions.Any(IsWatching);

    /// <summary>Notes what goes out of a film, from the first bit to the last.</summary>
    internal void Look(ResourceExecutingContext request)
    {
        if (request.ActionDescriptor is not ControllerActionDescriptor action || !IsFilm(action.ControllerName, action.ActionName))
        {
            return;
        }

        // What has no title, such as a channel, is one for all.
        _ = Guid.TryParse(request.RouteData.Values["itemId"] as string, out var title);
        var load = Load.Of(title, request.HttpContext);
        var isNew = !_loads.TryGetValue(load, out var last) || !IsRecent(last);
        Note(load);
        var answer = request.HttpContext.Response;
        answer.Body = new Outflow(answer.Body, () => Note(load));
        if (isNew)
        {
            ForgetOld();
            Began?.Invoke();
        }
    }

    // By the names in Jellyfin's code, which tool/plugin_tests/subtitles.py holds against real servers. Whoever fetches subtitles waits for them.
    private static bool IsFilm(string controller, string action) => controller switch
    {
        "Videos" => action.Contains("Stream", StringComparison.Ordinal),
        // An app that ends a conversion asks for that in there, too.
        "DynamicHls" or "HlsSegment" => action.StartsWith("Get", StringComparison.Ordinal) && !action.Contains("Audio", StringComparison.Ordinal),
        "LiveTv" => action is "GetLiveStreamFile" or "GetLiveRecordingFile",
        "Library" => action is "GetFile" or "GetDownload",
        "Subtitle" => action.StartsWith("GetSubtitle", StringComparison.Ordinal),
        _ => false,
    };

    private bool IsWatching(SessionInfo session)
    {
        if (session.NowPlayingItem is not { MediaType: MediaType.Video })
        {
            return false;
        }

        return session is not { PlayState.IsPaused: true, LastPausedDate: { } since } || _clock.GetUtcNow() - since < Patience;
    }

    private bool IsRecent(long last) => _clock.GetElapsedTime(last) < Patience;

    private void Note(Load load) => _loads[load] = _clock.GetTimestamp();

    // Who tells of the end watches no more from then on. Somebody else may have the same film, and say nothing.
    private void Forget(PlaybackStopEventArgs stopped)
    {
        foreach (var load in _loads.Keys.Where(load => load.IsOf(stopped)))
        {
            _loads.TryRemove(load, out _);
        }
    }

    private void ForgetOld()
    {
        foreach (var load in _loads.Where(load => !IsRecent(load.Value)))
        {
            _loads.TryRemove(load);
        }
    }

    /// <summary>A film that goes out, and to whom: by the device, and by the number that the server gave the playback. Some apps send neither.</summary>
    private sealed record Load(Guid Title, string? Device, string? Playback)
    {
        public static Load Of(Guid title, HttpContext request)
        {
            string? device = request.Request.Query["DeviceId"];
            return new(title, string.IsNullOrEmpty(device) ? request.User.FindFirstValue("Jellyfin-DeviceId") : device, request.Request.Query["PlaySessionId"]);
        }

        public bool IsOf(PlaybackStopEventArgs stopped) =>
            stopped.Item?.Id == Title && (IsSame(Device, stopped.DeviceId) || IsSame(Playback, stopped.PlaySessionId));

        private static bool IsSame(string? one, string? other) => !string.IsNullOrEmpty(one) && one == other;
    }
}
