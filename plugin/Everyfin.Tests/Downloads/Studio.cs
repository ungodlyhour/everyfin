using System.Diagnostics;
using System.Globalization;
using System.Text.Json.Nodes;
using Jellyfin.Data;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Downloads;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Common;
using MediaBrowser.Controller.Configuration;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.IO;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.LiveTv;
using MediaBrowser.Controller.MediaEncoding;
using MediaBrowser.Controller.Session;
using MediaBrowser.Controller.TV;
using MediaBrowser.Model.Configuration;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.Entities;
using MediaBrowser.Model.MediaInfo;
using MediaBrowser.Model.Tasks;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Film = Jellyfin.Plugin.Everyfin.Downloads.Film;
using People = Jellyfin.Plugin.Everyfin.Frame.People;

namespace Jellyfin.Plugin.Everyfin.Tests.Downloads;

/// <summary>
/// A Jellyfin with films and people, whose own code writes the lines for ffmpeg. That is a script here, which makes empty pieces of the names
/// that it is told and does what a test has written into the files beside it.
/// </summary>
internal sealed class Studio : IPlace, IDisposable
{
    public const string Mkv = "matroska";

    /// <summary>Three pieces.</summary>
    public const int Seconds = 180;

    /// <summary>
    /// "hang" has the number of the piece that it never finishes, and "ended" that of the one in which somebody else ends it, so that it ends
    /// its list there. "say" has what it says at its end, and "exit" its exit code.
    /// </summary>
    private const string Script = """
        #!/bin/sh
        here=$(dirname "$0")
        echo "$*" >> "$here/lines"
        echo $$ > "$here/process"
        box() { printf '\000\000\000\020moofAAAAAAAA' > "$1"; }
        case "$*" in
        *whole.mp4)
          if [ -e "$here/hang-sound" ]; then printf half > whole.mp4; exec sleep 60; fi
          box whole.mp4 ;;
        *)
          at=${*##*-start_number }; at=${at%% *}; list=list-$at.m3u8
          box head-$at.mp4; echo '#EXTM3U' > $list
          while [ $at -lt 3 ]; do
            [ "$(cat "$here/hang" 2>/dev/null)" = $at ] && { printf half > $at.mp4.tmp; exec sleep 60; }
            [ "$(cat "$here/ended" 2>/dev/null)" = $at ] && { box $at.mp4; printf '#EXTINF:20.000000,\n%s.mp4\n#EXT-X-ENDLIST\n' $at >> $list; printf half > ended.tmp; exec sleep 60; }
            if [ -e "$here/empty" ]; then : > $at.mp4; else box $at.mp4; fi
            printf '#EXTINF:60.000000,\n%s.mp4\n' $at >> $list; at=$((at + 1))
          done
          echo '#EXT-X-ENDLIST' >> $list ;;
        esac
        [ -e "$here/say" ] && cat "$here/say" >&2
        exit $(cat "$here/exit" 2>/dev/null || echo 0)
        """;

    private readonly IUserManager _users;
    private readonly ILibraryManager _library;
    private readonly IMediaSourceManager _sources;
    private readonly IMediaEncoder _encoder;
    private readonly IServerConfigurationManager _configuration;
    private readonly ISubtitleEncoder _subtitles = JellyfinStub.Create<ISubtitleEncoder>();
    private readonly IPathManager _places = JellyfinStub.Create<IPathManager>();
    private readonly EncodingHelper _helper;

    public Studio()
    {
        Tool("ffmpeg", Script);
        Tool("ffprobe", "#!/bin/sh\necho 0.500000,");
        _users = JellyfinStub.Create<IUserManager>(("get_UsersIds", _ => People.Keys.ToArray()), ("GetUserById", given => People.GetValueOrDefault((Guid)given[0]!)));
        _library = JellyfinStub.Create<ILibraryManager>(
            ("add_ItemAdded", _ => null), ("add_ItemUpdated", _ => null), ("get_IsScanRunning", _ => false), ("GetItemById", given => Films.Find(film => film.Id.Equals(given[0]))));
        _sources = JellyfinStub.Create<IMediaSourceManager>(("GetStaticMediaSources", given => new[] { ((PretendedFilm)given[0]!).File }));
        _configuration = JellyfinStub.Create<IServerConfigurationManager>(("GetConfiguration", _ => Options));
        _encoder = JellyfinStub.Create<IMediaEncoder>(
            ("get_EncoderPath", _ => At("ffmpeg")), ("get_ProbePath", _ => At("ffprobe")), ("get_EncoderVersion", _ => EncoderVersion),
            ("SupportsEncoder", given => Encoders.Contains((string)given[0]!)), ("SupportsDecoder", _ => true), ("SupportsHwaccel", _ => true), ("SupportsFilter", _ => true),
            ("SupportsFilterWithOption", _ => true), ("SupportsBitStreamFilterWithOption", _ => true), ("CanEncodeToAudioCodec", _ => true),
            ("get_IsVaapiDeviceAmd", _ => false), ("get_IsVaapiDeviceInteliHD", _ => true), ("get_IsVaapiDeviceInteli965", _ => false),
            ("GetTimeParameter", given => TimeSpan.FromTicks((long)given[0]!).ToString(@"hh\:mm\:ss\.fff", CultureInfo.InvariantCulture)),
            ("GetInputPathArgument", given => $"file:\"{(given[0] is EncodingJobInfo job ? job.MediaPath : given[0])}\""));
        _helper = new(Jellyfin.Paths, _encoder, _subtitles, new ConfigurationBuilder().Build(), _configuration, _places);
        Kept = new(Jellyfin.Paths);
        Orders = NewOrders();
        Watching = Jellyfin.NewWatching();
        Taking = new(Jellyfin.DeviceManager);
    }

    public Inside Jellyfin { get; } = new();

    public ServerLog Log { get; } = new();

    public Dictionary<Guid, User> People { get; } = [];

    public List<PretendedFilm> Films { get; } = [];

    /// <summary>What an administrator has set in Jellyfin about converting.</summary>
    public EncodingOptions Options { get; } = new() { AllowHevcEncoding = true, AllowAv1Encoding = true };

    public List<string> Encoders { get; } = ["libx264", "libx265", "libsvtav1", "aac", "libfdk_aac"];

    public Version EncoderVersion { get; set; } = new(7, 1);

    public Kept Kept { get; }

    public Watching Watching { get; }

    public TakingAlong Taking { get; }

    public Orders Orders { get; private set; }

    /// <summary>What ffmpeg was told, one after the other.</summary>
    public string[] Told => File.Exists(At("lines")) ? File.ReadAllLines(At("lines")) : [];

    /// <summary>Whether the last ffmpeg is still there.</summary>
    public bool IsRunning => Process.GetProcesses().Any(process => process.Id == int.Parse(File.ReadAllText(At("process")), CultureInfo.InvariantCulture));

    /// <summary>All that lies there of films, with the names of folders and orders left out.</summary>
    public string[] Files => Directory.Exists(Downloads)
        ? [.. Directory.EnumerateFiles(Downloads, "*", SearchOption.AllDirectories).Select(file => Path.GetDirectoryName(file) == Downloads ? "film" : Path.GetFileName(file)).Order()]
        : [];

    private string Downloads => Jellyfin.At("cache/everyfin/downloads");

    public string At(string tool) => Path.Combine(Directory.CreateDirectory(Jellyfin.At("tools")).FullName, tool);

    /// <summary>Has ffmpeg behave in some way.</summary>
    public void Tell(string how, string what = "") => File.WriteAllText(At(how), what);

    public void Untell(string how) => File.Delete(At(how));

    public Person AddPerson(params PermissionKind[] without)
    {
        var user = new User($"{People.Count}", "none", "none") { Id = Guid.NewGuid() };
        user.AddDefaultPermissions();
        user.AddDefaultPreferences();
        Allow(user, false, without);
        People.Add(user.Id, user);
        return new(user.Id);
    }

    public void Allow(Person person, bool isAllowed, params PermissionKind[] rights) => Allow(People[person.Id], isAllowed, rights);

    /// <summary>In 1080p, with sound that every device plays as its first track.</summary>
    public PretendedFilm AddFilm(params MediaStream[] more)
    {
        var id = Guid.NewGuid();
        var path = Path.Combine(Directory.CreateDirectory(Jellyfin.At("films")).FullName, $"{id:N}.mkv");
        var seen = Jellyfin.Clock.GetUtcNow().UtcDateTime;
        File.WriteAllText(path, "film");
        File.SetLastWriteTimeUtc(path, seen);
        MediaStream[] tracks =
        [
            new() { Type = MediaStreamType.Video, Codec = "hevc", Width = 1920, Height = 800, BitRate = 12_000_000, BitDepth = 8, RealFrameRate = 25, AverageFrameRate = 25 },
            new() { Type = MediaStreamType.Audio, Codec = "aac", Channels = 2, BitRate = 128_000, SampleRate = 48000, IsDefault = true },
            .. more,
        ];
        for (var at = 0; at < tracks.Length; at++)
        {
            tracks[at].Index = at;
        }

        var film = new PretendedFilm
        {
            Id = id,
            Path = path,
            Size = 1000,
            DateModified = seen,
            File = new()
            {
                Id = id.ToString("N"),
                Path = path,
                Protocol = MediaProtocol.File,
                VideoType = VideoType.VideoFile,
                Container = Mkv,
                Size = 1000,
                RunTimeTicks = TimeSpan.FromSeconds(Seconds).Ticks,
                MediaStreams = tracks,
                MediaAttachments = [],
            },
        };
        Films.Add(film);
        return film;
    }

    public static Wish NewWish(PretendedFilm film) => new(film.Id.ToString("N"), "h264", 4_000_000, 1280, 720, 1, ["aac"], 2);

    /// <summary>The same as an app sends it.</summary>
    public static JsonObject NewOrderOf(PretendedFilm film) => new()
    {
        ["source"] = film.Id.ToString("N"),
        ["codec"] = "h264",
        ["bitrate"] = 4_000_000,
        ["width"] = 1280,
        ["height"] = 720,
        ["sound"] = 1,
        ["soundCodecs"] = new JsonArray("aac"),
        ["channels"] = 2,
    };

    public Recipe Plan(PretendedFilm film, Func<Wish, Wish>? change = null) => TryPlan(film, change) ?? throw new InvalidOperationException("It cannot be made");

    public Recipe? TryPlan(PretendedFilm film, Func<Wish, Wish>? change = null)
    {
        var (file, of) = NewVersions().Find(film.Id)!.Value;
        return NewLines().Plan(film.Id, of, file, (change ?? (wish => wish))(NewWish(film)));
    }

    public Film Order(Person person, PretendedFilm film, string device = "phone") => Orders.Add(person, device, Plan(film))!.Film;

    public Film Find(Film film) => Orders.Films.Single(one => one.Id == film.Id);

    public Versions NewVersions() => new(_library, _users, _sources, Taking);

    public Lines NewLines() => new(_helper, _encoder, _configuration);

    public Stock NewStock() => new(Kept, Orders);

    /// <summary>As after the server has started anew.</summary>
    public Orders NewOrders() => Orders = new(Kept, new(_users), Jellyfin.Clock);

    public Quiet NewQuiet() => new(Jellyfin.Paths, _library, Jellyfin.TaskManager, Jellyfin.Tv, Jellyfin.Clock);

    /// <summary>With as much room as there is, and at any time.</summary>
    public Conversion NewConversion() => new(Orders, NewVersions(), NewLines(), NewStock(), new(_encoder, Jellyfin.Clock), Jellyfin.Clock, LoggerFactory.Create(builder => builder.AddProvider(Log)).CreateLogger<Conversion>())
    {
        Setup = new(new(default, default, TimeZoneInfo.Utc), long.MaxValue),
    };

    /// <summary>Everything of Jellyfin that the feature needs, and in the last line what subtitles do, which the tests hurry as well.</summary>
    public void AddTo(IServiceCollection services) => services
        .AddSingleton(_users).AddSingleton(_library).AddSingleton(_sources).AddSingleton(_encoder).AddSingleton(_configuration).AddSingleton(_helper)
        .AddSingleton<ISessionManager>(Jellyfin.SessionManager).AddSingleton<ITaskManager>(Jellyfin.TaskManager).AddSingleton(Jellyfin.DeviceManager).AddSingleton<ILiveTvManager>(Jellyfin.Tv)
        .AddSingleton(_subtitles).AddSingleton(_places).AddSingleton(JellyfinStub.Create<IAttachmentExtractor>()).AddSingleton(JellyfinStub.Create<ITVSeriesManager>())
        .AddSingleton(JellyfinStub.Create<IUserDataManager>(("add_UserDataSaved", _ => null))).AddSingleton(JellyfinStub.Create<IApplicationHost>(("get_ApplicationVersion", _ => new Version(12, 4, 0))));

    public void Dispose() => Jellyfin.Dispose();

    private static void Allow(User user, bool isAllowed, PermissionKind[] rights) => Array.ForEach(rights, right => user.SetPermission(right, isAllowed));

    private void Tool(string name, string script)
    {
        File.WriteAllText(At(name), script);
        File.SetUnixFileMode(At(name), UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
    }
}

/// <summary>A film of which a test says who may see it.</summary>
internal sealed class PretendedFilm : Movie
{
    public required MediaSourceInfo File { get; init; }

    public HashSet<Guid> HiddenFrom { get; } = [];

    public override bool IsVisibleStandalone(User user) => !HiddenFrom.Contains(user.Id);

    public override bool CanDownload() => true;

    // Jellyfin's own asks the disk through a part of it that is not there.
    public override bool RequiresRefresh() => DateModified != System.IO.File.GetLastWriteTimeUtc(Path);

    /// <summary>Somebody has laid another file in its place, which Jellyfin sees only when it looks the next time.</summary>
    public void Replace() => System.IO.File.WriteAllText(Path, "another film");

    /// <summary>Jellyfin has looked at it again.</summary>
    public void Scan()
    {
        Size++;
        DateModified = System.IO.File.GetLastWriteTimeUtc(Path);
    }
}
