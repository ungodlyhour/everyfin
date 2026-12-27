using Jellyfin.Data.Enums;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Common.Configuration;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.LiveTv;
using MediaBrowser.Controller.Session;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.LiveTv;
using MediaBrowser.Model.Querying;
using MediaBrowser.Model.Tasks;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Abstractions;

namespace Jellyfin.Plugin.Everyfin.Tests;

/// <summary>What the frame asks of Jellyfin. Nothing goes on in there until a test wants it.</summary>
public sealed class Inside : IDisposable
{
    private readonly DirectoryInfo _folder = Directory.CreateTempSubdirectory("everyfin-");
    private EventHandler<PlaybackProgressEventArgs>? _started;
    private EventHandler<PlaybackStopEventArgs>? _stopped;

    public Inside()
    {
        foreach (var name in new[] { "config", "data", "cache" })
        {
            _folder.CreateSubdirectory(name);
        }

        Paths = JellyfinStub.Create<IApplicationPaths>(
            ("get_ConfigurationDirectoryPath", _ => At("config")), ("get_DataPath", _ => At("data")), ("get_CachePath", _ => At("cache")));
        SessionManager = JellyfinStub.Create<ISessionManager>(
            ("get_Sessions", _ => Sessions),
            ("add_PlaybackStart", given => _started += (EventHandler<PlaybackProgressEventArgs>)given[0]!),
            ("add_PlaybackStopped", given => _stopped += (EventHandler<PlaybackStopEventArgs>)given[0]!),
            ("remove_PlaybackStopped", given => _stopped -= (EventHandler<PlaybackStopEventArgs>)given[0]!));
        TaskManager = JellyfinStub.Create<ITaskManager>(("get_ScheduledTasks", _ => Tasks.Select(NewTask).ToArray()));
        Tv = JellyfinStub.Create<ILiveTvManager>(("GetTimers", given => FindTimers((TimerQuery)given[0]!, (CancellationToken)given[1]!)));
    }

    public StandingClock Clock { get; } = new();

    public IApplicationPaths Paths { get; }

    public ISessionManager SessionManager { get; }

    public ITaskManager TaskManager { get; }

    public ILiveTvManager Tv { get; }

    public List<SessionInfo> Sessions { get; } = [];

    /// <summary>What each of the tasks of Jellyfin does.</summary>
    public List<TaskState> Tasks { get; } = [TaskState.Idle];

    /// <summary>How many channels are being recorded.</summary>
    public int Recordings { get; set; }

    /// <summary>What its services for TV take their time for.</summary>
    public Func<CancellationToken, Task>? AskingForRecordings { get; set; }

    public string At(string path) => Path.Combine(_folder.FullName, path);

    public SessionInfo Play(MediaType kind = MediaType.Video, DateTimeOffset? pausedAt = null)
    {
        var session = new SessionInfo(SessionManager, NullLogger.Instance)
        {
            NowPlayingItem = new() { MediaType = kind },
            LastPausedDate = pausedAt?.UtcDateTime,
        };
        session.PlayState.IsPaused = pausedAt is not null;
        Sessions.Add(session);
        _started?.Invoke(this, new());
        return session;
    }

    /// <summary>A player says that it has ended.</summary>
    public void Stop(Guid title, string device = "phone", string? playback = null) =>
        _stopped?.Invoke(this, new() { Item = new Movie { Id = title }, DeviceId = device, PlaySessionId = playback });

    /// <summary>Somebody begins a title there, as the player says, in this version of it.</summary>
    public void Begin(Guid person, BaseItem title, string device = WebServer.Device, BaseItem? version = null) =>
        _started?.Invoke(this, new() { Item = title, MediaSourceId = Write(version ?? title), DeviceId = device, Session = NewSession(person) });

    /// <summary>Somebody ends a title there, at its end or halfway through.</summary>
    public void End(Guid person, BaseItem title, bool isSeen = true, string device = WebServer.Device, BaseItem? version = null) =>
        EndAt((version ?? title).RunTimeTicks / (isSeen ? 1 : 2), person, title, isSeen, device, version);

    /// <summary>The same at any place or at none, with what Jellyfin makes of it.</summary>
    public void EndAt(long? place, Guid person, BaseItem title, bool isSeen = true, string device = WebServer.Device, BaseItem? version = null, string? source = null) =>
        _stopped?.Invoke(this, new()
        {
            Item = title,
            MediaSourceId = source ?? Write(version ?? title),
            DeviceId = device,
            Session = NewSession(person),
            PlaybackPositionTicks = place,
            PlayedToCompletion = isSeen,
        });

    public void Dispose() => _folder.Delete(recursive: true);

    private static string Write(BaseItem version) => $"{version.Id:N}";

    private SessionInfo NewSession(Guid person) => new(SessionManager, NullLogger.Instance) { UserId = person };

    private static IScheduledTaskWorker NewTask(TaskState state) => JellyfinStub.Create<IScheduledTaskWorker>(("get_State", _ => state));

    private async Task<QueryResult<TimerInfoDto>> FindTimers(TimerQuery asked, CancellationToken stop)
    {
        await (AskingForRecordings?.Invoke(stop) ?? Task.CompletedTask);
        return new([.. Enumerable.Repeat(new TimerInfoDto(), asked.IsActive == true ? Recordings : Recordings + 1)]);
    }
}
