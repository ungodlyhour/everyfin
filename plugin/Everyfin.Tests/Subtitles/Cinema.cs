using System.Collections.Concurrent;
using System.Text.RegularExpressions;
using Jellyfin.Data;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Subtitles;
using MediaBrowser.Common;
using MediaBrowser.Controller;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.IO;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.LiveTv;
using MediaBrowser.Controller.MediaEncoding;
using MediaBrowser.Controller.Session;
using MediaBrowser.Controller.TV;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.Entities;
using MediaBrowser.Model.MediaInfo;
using MediaBrowser.Model.Querying;
using MediaBrowser.Model.Tasks;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using FfmpegReport = Jellyfin.Plugin.Everyfin.Subtitles.Report;

namespace Jellyfin.Plugin.Everyfin.Tests.Subtitles;

/// <summary>A Jellyfin with films, with people who watch them, and with an ffmpeg that takes out of each film what a test has put into it.</summary>
public sealed partial class Cinema : IPlace, IDisposable
{
    /// <summary>The ends of what ffmpeg 7.1 says when all went well, when the disk gives it no more, and when it is ended from outside.</summary>
    public const string WholeReport = """
        [in#0/matroska,webm @ 0x7f92d4a0e140] EOF while reading input
        [out#0/srt @ 0x7f8473a77040] Terminating thread with return code 0 (success)
        [in#0/matroska,webm @ 0x7f92d4a0e140]   Total: 598 packets (9950 bytes) demuxed
        """;

    public const string BrokenReport = """
        [in#0/matroska,webm @ 0x7f92d4a0e140] Error during demuxing: Input/output error
        [out#0/srt @ 0x7f8473a77040] Terminating thread with return code 0 (success)
        [in#0/matroska,webm @ 0x7f92d4a0e140]   Total: 229 packets (3795 bytes) demuxed
        """;

    public const string FullDiskReport = """
        [out#0/srt @ 0x7f8473a77040] Error writing trailer: No space left on device
        [in#0/matroska,webm @ 0x7f92d4a0e140]   Total: 598 packets (9950 bytes) demuxed
        Conversion failed!
        """;

    public const string CutReport = "size=       6KiB time=00:03:49.00 bitrate=   0.2kbits/s speed=4.1e+04x";

    private readonly Dictionary<Guid, MediaSourceInfo[]> _files = [];
    private readonly IUserManager _users;
    private readonly ILibraryManager _library;
    private readonly ITVSeriesManager _series;
    private readonly IUserDataManager _data;
    private readonly IMediaSourceManager _sources;
    private readonly ISubtitleEncoder _subtitles;
    private readonly IAttachmentExtractor _fonts;
    private readonly IServerApplicationHost _host;
    private EventHandler<ItemChangeEventArgs>? _added;
    private EventHandler<ItemChangeEventArgs>? _updated;

    public Cinema()
    {
        _users = JellyfinStub.Create<IUserManager>(("get_UsersIds", _ => People.Keys.ToArray()), ("GetUserById", given => FindPerson((Guid)given[0]!)));
        _library = JellyfinStub.Create<ILibraryManager>(
            ("get_IsScanRunning", _ => false),
            ("GetItemList", given => Find((InternalItemsQuery)given[0]!)),
            ("GetItemById", given => Items.Find(item => item.Id.Equals(given[0]))),
            ("add_ItemAdded", given => _added += (EventHandler<ItemChangeEventArgs>)given[0]!),
            ("add_ItemUpdated", given => _updated += (EventHandler<ItemChangeEventArgs>)given[0]!));
        _series = JellyfinStub.Create<ITVSeriesManager>(("GetNextUp", _ => new QueryResult<BaseItem>(NextUp)));
        _data = JellyfinStub.Create<IUserDataManager>(
            ("GetUserData", _ => new UserItemData { Key = "last", LastPlayedDate = LastWatched?.UtcDateTime }), ("add_UserDataSaved", _ => null));
        _sources = JellyfinStub.Create<IMediaSourceManager>(("GetStaticMediaSources", given => _files.GetValueOrDefault(((BaseItem)given[0]!).Id, [])));
        _subtitles = JellyfinStub.Create<ISubtitleEncoder>(
            ("GetSubtitleFilePath", given => Task.FromResult(GetPlace((MediaStream)given[0]!, (MediaSourceInfo)given[1]!))),
            ("ExtractAllExtractableSubtitles", given => Take((MediaSourceInfo)given[0]!, (CancellationToken)given[1]!)));
        _fonts = JellyfinStub.Create<IAttachmentExtractor>(("ExtractAllAttachments", given => TakeFonts(((MediaSourceInfo)given[1]!).Id, (CancellationToken)given[2]!)));
        Places = JellyfinStub.Create<IPathManager>(
            ("GetSubtitleFolderPath", given => Jellyfin.At($"data/subtitles/{given[0]}")), ("GetAttachmentFolderPath", given => Jellyfin.At($"data/attachments/{given[0]}")));
        _host = JellyfinStub.Create<IServerApplicationHost>(("get_ApplicationVersion", _ => Problem is null ? Version : throw Problem));
        LastWatched = Jellyfin.Clock.GetUtcNow();
        Kept = new(Jellyfin.Paths);
        Shelf = new(Kept, Places, Jellyfin.Clock);
    }

    public Inside Jellyfin { get; } = new();

    public ServerLog Log { get; } = new();

    public Version Version { get; set; } = new(12, 4, 0);

    /// <summary>Why nothing works in it.</summary>
    public Exception? Problem { get; set; }

    /// <summary>Who has an account.</summary>
    public Dictionary<Guid, User> People { get; } = [];

    /// <summary>When everybody has watched something for the last time.</summary>
    public DateTimeOffset? LastWatched { get; set; }

    public List<BaseItem> Items { get; } = [];

    /// <summary>What is there, but in a library that is not for the people here.</summary>
    public HashSet<BaseItem> Hidden { get; } = [];

    /// <summary>What somebody goes on with, what comes next in a series, and what is new. The rest of a series is found by its numbers.</summary>
    public List<BaseItem> Begun { get; } = [];

    public List<BaseItem> NextUp { get; } = [];

    public List<BaseItem> New { get; } = [];

    public Action? AfterFindingNew { get; set; }

    /// <summary>What was asked of the library.</summary>
    public ConcurrentQueue<InternalItemsQuery> Asked { get; } = [];

    /// <summary>What a film has inside by the number of the track, where it is not simply there.</summary>
    public Dictionary<int, string> Inside { get; } = [];

    /// <summary>Which tracks were taken out of which film, one for each time that it was read.</summary>
    public ConcurrentQueue<string> Read { get; } = [];

    /// <summary>What happens while a film is read, instead of what its ffmpeg does otherwise.</summary>
    public Func<string[], CancellationToken, Task>? Reading { get; set; }

    /// <summary>What somebody else does with the files while whoever asks for them now waits for that.</summary>
    public Func<CancellationToken, Task>? OnTurn { get; set; }

    public Func<string, CancellationToken, Task>? ReadingFonts { get; set; }

    /// <summary>What the ffmpeg says that reads a film, as the real one does. Null when it does not come to that.</summary>
    public string? Report { get; set; } = WholeReport;

    internal Kept Kept { get; }

    internal Shelf Shelf { get; }

    internal IPathManager Places { get; }

    internal Extraction NewExtraction(string processes = "/proc", TimeProvider? clock = null) =>
        new(_subtitles, _fonts, Places, Shelf, Kept, _host) { Processes = processes, Clock = clock ?? TimeProvider.System };

    internal Titles NewTitles() => new(_library, _series, _users, _data, _sources, new(_users), Jellyfin.Clock);

    internal Preparation NewPreparation() => new(NewTitles(), NewExtraction(), Shelf, _library, _data, Jellyfin.Clock, NewLogger<Preparation>()) { IsOn = true };

    internal Trickle NewTrickle(Watching watching) => new(watching, Jellyfin.Clock);

    internal NextEpisode NewNextEpisode(Watching watching, Preparation preparation) =>
        new(NewTitles(), NewExtraction(), NewTrickle(watching), Shelf, preparation, watching, Jellyfin.Clock);

    internal Quiet NewQuiet() => new(Jellyfin.Paths, _library, Jellyfin.TaskManager, Jellyfin.Tv, Jellyfin.Clock);

    /// <summary>Everything of Jellyfin that the feature needs.</summary>
    public void AddTo(IServiceCollection services) => services
        .AddSingleton(_users).AddSingleton(_library).AddSingleton(_series).AddSingleton(_data).AddSingleton(_sources).AddSingleton(_subtitles).AddSingleton(_fonts)
        .AddSingleton(Places).AddSingleton<IApplicationHost>(_host).AddSingleton<ISessionManager>(Jellyfin.SessionManager)
        .AddSingleton<ITaskManager>(Jellyfin.TaskManager).AddSingleton(Jellyfin.DeviceManager).AddSingleton<ILiveTvManager>(Jellyfin.Tv);

    public User AddPerson()
    {
        var person = new User("Kim", "none", "none") { LastActivityDate = Jellyfin.Clock.GetUtcNow().UtcDateTime };
        person.AddDefaultPermissions();
        person.AddDefaultPreferences();
        People.Add(person.Id, person);
        return person;
    }

    public Movie AddFilm(string name, params MediaStream[] tracks) => Add(new Movie { Id = Guid.NewGuid(), Name = name }, tracks);

    public Episode AddEpisode(int number, params MediaStream[] tracks) =>
        Add(new Part(this) { Id = Guid.NewGuid(), Name = $"Episode {number}", SeriesId = Guid.Empty, ParentIndexNumber = 1, IndexNumber = number }, tracks);

    /// <summary>Another file of the same episode.</summary>
    public Episode AddVersion(Episode of, params MediaStream[] tracks)
    {
        var version = Add(new Part(this) { Id = Guid.NewGuid(), Name = $"{of.Name} again" }, tracks);
        _files[of.Id] = [.. _files[of.Id], GetFile(version)];
        return version;
    }

    public MediaSourceInfo GetFile(BaseItem item) => _files[item.Id][0];

    /// <summary>The library has something new.</summary>
    public void TellNews() => _added?.Invoke(this, new());

    /// <summary>Somebody has laid a file with subtitles beside a film. Jellyfin puts that first, so all others get another number.</summary>
    public void AddBeside(BaseItem item)
    {
        foreach (var track in GetFile(item).MediaStreams)
        {
            track.Index++;
        }

        _updated?.Invoke(this, new() { Item = item });
    }

    /// <summary>What lies there of a title: names and contents.</summary>
    public string[] ListFiles(BaseItem item, string kind = "subtitles")
    {
        var folder = Jellyfin.At($"data/{kind}/{item.Id:N}");
        return Directory.Exists(folder) ? [.. Directory.GetFiles(folder).Order().Select(file => $"{Path.GetFileName(file)}: {File.ReadAllText(file)}")] : [];
    }

    public void Dispose() => Jellyfin.Dispose();

    private User? FindPerson(Guid id) => id == Guid.Empty ? throw new ArgumentException("Guid can't be empty") : People.GetValueOrDefault(id);

    private ILogger<T> NewLogger<T>() => LoggerFactory.Create(builder => builder.AddProvider(Log)).CreateLogger<T>();

    private T Add<T>(T item, MediaStream[] tracks)
        where T : BaseItem
    {
        Items.Add(item);
        for (var at = 0; at < tracks.Length; at++)
        {
            tracks[at].Index = at + 1;
        }

        var path = Path.Combine(Directory.CreateDirectory(Jellyfin.At("films")).FullName, $"{item.Name}.mkv");
        File.WriteAllText(path, "film");
        _files[item.Id] =
        [
            new()
            {
                Id = item.Id.ToString("N"), Path = path, Protocol = MediaProtocol.File, VideoType = VideoType.VideoFile, Size = 1000, ETag = "first",
                MediaStreams = tracks, MediaAttachments = [],
            },
        ];
        return item;
    }

    private BaseItem[] Find(InternalItemsQuery asked)
    {
        Asked.Enqueue(asked);
        BaseItem[] found = asked switch
        {
            { IsResumable: true } => [.. Begun],
            { MinDateCreated: not null } => [.. New],
            { MinParentAndIndexNumber: var (season, number) } =>
                [.. Items.OfType<Episode>().Where(episode => episode.ParentIndexNumber == season && episode.IndexNumber >= number).Take(asked.Limit ?? 0)],
            _ => LastWatched is null ? [] : [new Movie()],
        };
        if (asked.MinDateCreated is not null)
        {
            AfterFindingNew?.Invoke();
        }

        return found;
    }

    private string GetPlace(MediaStream track, MediaSourceInfo file)
    {
        var kind = track.Codec switch { "subrip" => "srt", "PGSSUB" => "sup", var other => other };
        return Path.Combine(Places.GetSubtitleFolderPath(file.Id), $"{track.Index}.{kind}");
    }

    /// <summary>As Jellyfin does it: first what is inside of the film, then each file beside it, and nothing more after one with an empty track.</summary>
    private async Task Take(MediaSourceInfo file, CancellationToken stop)
    {
        try
        {
            await (OnTurn?.Invoke(stop) ?? Task.CompletedTask);
        }
        catch (OperationCanceledException)
        {
            // It only writes that into its log.
            return;
        }

        var tracks = file.MediaStreams.Where(track => track.SupportsExternalStream && !IsDone(GetPlace(track, file))).ToArray();
        foreach (var source in tracks.OrderBy(track => track.IsExternal).GroupBy(track => track.Path ?? file.Path))
        {
            if (!await Take(file, source.Key, [.. source], stop))
            {
                return;
            }
        }
    }

    /// <summary>Before Jellyfin 12, whatever is there is done. That one wants a note beside it, which only a whole reading without a fault leaves.</summary>
    private bool IsDone(string place) => IsThere(place) && (Version.Major < 12 || File.Exists($"{place}.meta"));

    /// <summary>The first 10.11 is content with a file that has nothing in it.</summary>
    private bool IsThere(string place) => new FileInfo(place) is { Exists: true } file && (file.Length > 0 || Version == new Version(10, 11, 0));

    private async Task<bool> Take(MediaSourceInfo file, string source, MediaStream[] tracks, CancellationToken stop)
    {
        Read.Enqueue($"{Path.GetFileNameWithoutExtension(source)}: {string.Join(", ", tracks.Select(track => track.Index))}");
        // After a wait for somebody else's turn, FFREPORT may belong to another cinema.
        if (FfmpegReport.Turn.IsHeldByCurrentThread)
        {
            WriteReport();
        }

        var places = tracks.Select(track => GetPlace(track, file)).ToArray();
        Directory.CreateDirectory(Places.GetSubtitleFolderPath(file.Id));
        if (Reading is not null)
        {
            try
            {
                await Reading(places, stop);
            }
            catch (Exception)
            {
                // It only writes that into its log.
                return false;
            }
        }

        foreach (var (track, place) in tracks.Zip(places))
        {
            if (Version.Major >= 12 || !File.Exists(place))
            {
                File.WriteAllText(place, Inside.GetValueOrDefault(track.Index, "words"));
            }
        }

        if (!places.All(IsThere))
        {
            Array.ForEach([.. places.Where(place => !IsThere(place))], File.Delete);
            return false;
        }

        if (Version.Major >= 12)
        {
            Array.ForEach(places, place => File.WriteAllText($"{place}.meta", "note"));
        }

        return true;
    }

    /// <summary>Jellyfin starts it before it gives the call back, and it writes where the environment says at that moment.</summary>
    private void WriteReport()
    {
        if (Report is not null && Environment.GetEnvironmentVariable("FFREPORT") is { } said && Said().Match(said) is { Success: true } match)
        {
            File.WriteAllText(Escaped().Replace(match.Groups[1].Value, "$1").Replace("%%", "%", StringComparison.Ordinal), Report);
        }
    }

    // As ffmpeg reads it: the level is verbose or more, without which it does not say how much it has read.
    [GeneratedRegex(@"^file=((?:\\.|[^\\:'])+):level=40$")]
    private static partial Regex Said();

    [GeneratedRegex(@"\\(.)")]
    private static partial Regex Escaped();

    private async Task TakeFonts(string id, CancellationToken stop)
    {
        var folder = Places.GetAttachmentFolderPath(id);
        Directory.CreateDirectory(folder);
        File.WriteAllText(Path.Combine(folder, "font.ttf"), "font");
        if (ReadingFonts is not null)
        {
            await ReadingFonts(folder, stop);
        }
    }

    private sealed class Part(Cinema cinema) : Episode
    {
        public override bool IsVisibleStandalone(User user) => !cinema.Hidden.Contains(this);
    }
}
