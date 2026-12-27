using System.Collections.Concurrent;
using Jellyfin.Data.Enums;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Session;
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

    /// <summary>The titles that go out, and when the last bit of each did.</summary>
    private readonly ConcurrentDictionary<Guid, long> _loads = new();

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
        var isNew = !_loads.TryGetValue(title, out var last) || !IsRecent(last);
        Note(title);
        var answer = request.HttpContext.Response;
        answer.Body = new Outflow(answer.Body, () => Note(title));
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

    private void Note(Guid title) => _loads[title] = _clock.GetTimestamp();

    // Who tells of the end watches no more from then on.
    private void Forget(PlaybackStopEventArgs stopped)
    {
        if (stopped.Item is { } title)
        {
            _loads.TryRemove(title.Id, out _);
        }
    }

    private void ForgetOld()
    {
        foreach (var load in _loads.Where(load => !IsRecent(load.Value)))
        {
            _loads.TryRemove(load);
        }
    }
}
