using Jellyfin.Data.Enums;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Data.Dtos;
using Jellyfin.Data.Queries;
using Jellyfin.Database.Implementations.Entities.Security;
using MediaBrowser.Common.Configuration;
using MediaBrowser.Controller.Devices;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.LiveTv;
using MediaBrowser.Controller.Session;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.LiveTv;
using MediaBrowser.Model.Querying;
using MediaBrowser.Model.Session;
using MediaBrowser.Model.Tasks;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Abstractions;

namespace Jellyfin.Plugin.Everyfin.Tests;

/// <summary>What the frame asks of Jellyfin. Nothing goes on in there until a test wants it.</summary>
public sealed class Inside : IDisposable
{
    private readonly DirectoryInfo _folder = Directory.CreateTempSubdirectory("everyfin-");
    private EventHandler<PlaybackProgressEventArgs>? _started;
    private EventHandler<ItemChangeEventArgs>? _removed;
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
            ("SendGeneralCommand", given => Send((string)given[1]!, ((GeneralCommand)given[2]!).Arguments)),
            ("SendPlaystateCommand", given => Send((string)given[1]!, $"{((PlaystateRequest)given[2]!).Command}")),
            ("add_PlaybackStart", given => _started += (EventHandler<PlaybackProgressEventArgs>)given[0]!),
            ("remove_PlaybackStart", given => _started -= (EventHandler<PlaybackProgressEventArgs>)given[0]!),
            ("add_PlaybackStopped", given => _stopped += (EventHandler<PlaybackStopEventArgs>)given[0]!),
            ("remove_PlaybackStopped", given => _stopped -= (EventHandler<PlaybackStopEventArgs>)given[0]!));
        TaskManager = JellyfinStub.Create<ITaskManager>(("get_ScheduledTasks", _ => Tasks.Select(NewTask).ToArray()));
        Library = JellyfinStub.Create<ILibraryManager>(
            ("GetItemById", asked => FindTitle((Guid)asked[0]!)),
            ("RetrieveItem", asked => FindTitle((Guid)asked[0]!)),
            ("add_ItemRemoved", given => _removed += (EventHandler<ItemChangeEventArgs>)given[0]!),
            ("remove_ItemRemoved", given => _removed -= (EventHandler<ItemChangeEventArgs>)given[0]!));
        DeviceManager = JellyfinStub.Create<IDeviceManager>(
            ("GetDevices", asked => new QueryResult<Device>([.. Devices.Where(device => Fits(device, (DeviceQuery)asked[0]!))])),
            ("GetDeviceOptions", asked => DeviceNames.TryGetValue((string)asked[0]!, out var name) ? new DeviceOptionsDto { CustomName = name } : null));
        Tv = JellyfinStub.Create<ILiveTvManager>(("GetTimers", given => FindTimers((TimerQuery)given[0]!, (CancellationToken)given[1]!)));
    }

    public StandingClock Clock { get; } = new();

    public IApplicationPaths Paths { get; }

    public ISessionManager SessionManager { get; }

    public ITaskManager TaskManager { get; }

    public ILibraryManager Library { get; }

    public ILiveTvManager Tv { get; }

    public IDeviceManager DeviceManager { get; }

    /// <summary>Where people are signed in.</summary>
    public List<Device> Devices { get; } = [];

    /// <summary>What an administrator calls some of them.</summary>
    public Dictionary<string, string> DeviceNames { get; } = [];

    public List<SessionInfo> Sessions { get; } = [];

    /// <summary>What the server has sent to which app.</summary>
    public List<(string App, string What)> Sent { get; } = [];

    /// <summary>What is on the way there.</summary>
    public Func<string, Task>? WhenSending { get; set; }

    /// <summary>What is in the library, by its IDs.</summary>
    public Dictionary<Guid, BaseItem> Titles { get; } = [];

    /// <summary>What each of the tasks of Jellyfin does.</summary>
    public List<TaskState> Tasks { get; } = [TaskState.Idle];

    /// <summary>How many channels are being recorded.</summary>
    public int Recordings { get; set; }

    /// <summary>What its services for TV take their time for.</summary>
    public Func<CancellationToken, Task>? AskingForRecordings { get; set; }

    public string At(string path) => Path.Combine(_folder.FullName, path);

    /// <summary>Somebody signs in on a device, and gets a token for it.</summary>
    public string SignIn(Guid person, string device, string name = "Tablet", string app = "Everyfin")
    {
        var signedIn = new Device(person, app, "1.0", name, device) { DateLastActivity = Clock.GetUtcNow().UtcDateTime };
        Devices.Add(signedIn);
        return signedIn.AccessToken;
    }

    public Watching NewWatching(Together? together = null) => new(SessionManager, Library, new(SessionManager, Clock), together ?? new(SessionManager, Clock), Clock);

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

    /// <summary>An app of somebody, which tells of what it plays from now on when there is a title.</summary>
    public SessionInfo Open(Guid person, string device, string address = "192.168.1.20", Guid? title = null, BaseItemKind kind = BaseItemKind.Movie)
    {
        var session = new SessionInfo(SessionManager, NullLogger.Instance) { Id = device, UserId = person, DeviceId = device, RemoteEndPoint = address };
        Sessions.Add(session);
        if (title is { } id)
        {
            session.NowPlayingItem = new() { Id = id, MediaType = MediaType.Video, Type = kind, RunTimeTicks = TimeSpan.FromMinutes(100).Ticks };
            Report(session);
        }

        return session;
    }

    public void Report(SessionInfo session, TimeSpan at = default, bool isPaused = false)
    {
        session.LastPlaybackCheckIn = Clock.GetUtcNow().UtcDateTime;
        (session.PlayState.PositionTicks, session.PlayState.IsPaused) = (at.Ticks, isPaused);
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

    public void Delete(BaseItem title)
    {
        Titles.Remove(title.Id);
        _removed?.Invoke(this, new() { Item = title });
    }

    public void Dispose() => _folder.Delete(recursive: true);

    private static bool Fits(Device device, DeviceQuery query) =>
        (query.UserId is null || device.UserId == query.UserId) && (query.DeviceId is null || device.DeviceId == query.DeviceId) && (query.AccessToken is null || device.AccessToken == query.AccessToken);

    private static string Write(BaseItem version) => $"{version.Id:N}";

    private SessionInfo NewSession(Guid person) => new(SessionManager, NullLogger.Instance) { UserId = person };

    private BaseItem? FindTitle(Guid id) => id == Guid.Empty ? throw new ArgumentException("Guid can't be empty") : Titles.GetValueOrDefault(id);

    private Task Send(string app, Dictionary<string, string> arguments) =>
        Send(app, arguments.TryGetValue("Text", out var text) ? text : arguments["Everyfin"]);

    private async Task Send(string app, string what)
    {
        await (WhenSending?.Invoke(app) ?? Task.CompletedTask);
        Sent.Add((app, what));
    }

    private static IScheduledTaskWorker NewTask(TaskState state) => JellyfinStub.Create<IScheduledTaskWorker>(("get_State", _ => state));

    private async Task<QueryResult<TimerInfoDto>> FindTimers(TimerQuery asked, CancellationToken stop)
    {
        await (AskingForRecordings?.Invoke(stop) ?? Task.CompletedTask);
        return new([.. Enumerable.Repeat(new TimerInfoDto(), asked.IsActive == true ? Recordings : Recordings + 1)]);
    }
}
