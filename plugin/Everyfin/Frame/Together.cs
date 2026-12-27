using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Session;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// Who else sits in front of a device and watches what somebody plays there. "Pick for us" notes it, and Jellyfin hears nothing of them. It is
/// over once the title was seen to its end, or when another one begins there.
/// </summary>
public sealed class Together
{
    /// <summary>Whoever goes on with it after that is not likely to have the same people around them.</summary>
    private static readonly TimeSpan AtMost = TimeSpan.FromHours(12);

    /// <summary>What a player shows before a film, such as a trailer, begins by then.</summary>
    private static readonly TimeSpan Before = TimeSpan.FromMinutes(10);

    /// <summary>
    /// And it is no longer than that. Nothing else tells it from what somebody watches instead: what plugins for Jellyfin show before a film are
    /// often films themselves, in a library of their own.
    /// </summary>
    private static readonly TimeSpan MostBefore = TimeSpan.FromMinutes(5);

    /// <summary>Jellyfin tells of each thing on a thread of its own, so the end of a film may be heard after what comes next.</summary>
    private static readonly TimeSpan Afterwards = TimeSpan.FromSeconds(10);

    private readonly Lock _turn = new();
    private readonly Dictionary<string, Show> _shows = [];
    private readonly TimeProvider _clock;

    public Together(ISessionManager sessions, TimeProvider clock)
    {
        _clock = clock;
        sessions.PlaybackStart += (_, started) => Begin(started);
        sessions.PlaybackStopped += (_, stopped) => End(stopped);
    }

    /// <summary>A title was seen to its end, in this version, and these others have watched it. Jellyfin notes that only for the one who has played it.</summary>
    public event Action<Guid, Guid, IReadOnlyCollection<Guid>>? Seen;

    /// <summary>Somebody is about to play a title there, and the others watch it with them.</summary>
    /// <param name="round">What they have chosen it in, by which they can <see cref="Leave"/>.</param>
    /// <param name="versions">The files of it that all of them may see, and from where on each counts as seen to its end. No other counts.</param>
    public void Add(string round, string device, Guid player, IReadOnlyDictionary<Guid, TimeSpan?> versions, IReadOnlyCollection<Guid> others)
    {
        lock (_turn)
        {
            foreach (var (old, _) in _shows.Where(show => IsOver(show.Value)))
            {
                _shows.Remove(old);
            }

            _shows[device] = new(round, player, versions, _clock.GetTimestamp()) { Others = others };
        }
    }

    /// <summary>Somebody does not watch any more what was chosen there. Without the one who plays it, nobody does.</summary>
    public void Leave(string round, Guid person)
    {
        lock (_turn)
        {
            foreach (var show in _shows.Values.Where(show => show.Round == round))
            {
                show.Others = show.Player == person ? [] : [.. show.Others.Where(other => other != person)];
            }
        }
    }

    /// <summary>Who watches with the one who plays it there. Nobody does, as a rule.</summary>
    public IReadOnlyCollection<Guid> FindOthers(string device, Guid player, Guid title)
    {
        lock (_turn)
        {
            return _shows.TryGetValue(device, out var show) && show.Player == player && show.Versions.ContainsKey(title) && !IsOver(show) ? show.Others : [];
        }
    }

    /// <summary>Which version of a title is played there. Null when it is not one that they watch together.</summary>
    private static Guid? FindVersion(Show show, PlaybackProgressEventArgs told)
    {
        if (told.Session?.UserId != show.Player || told.Item?.Id is not { } title || !show.Versions.ContainsKey(title))
        {
            return null;
        }

        // The title may be the film as such, and then only its source says which version of it is played.
        var version = Guid.TryParse(told.MediaSourceId, out var source) ? source : title;
        return show.Versions.ContainsKey(version) ? version : null;
    }

    private static bool IsShort(BaseItem? title) => title?.RunTimeTicks <= MostBefore.Ticks;

    private void Begin(PlaybackProgressEventArgs started)
    {
        lock (_turn)
        {
            if (Find(started) is not { } show)
            {
                return;
            }

            if (FindVersion(show, started) is not null)
            {
                show.HasBegun = true;
            }
            else if (show.HasBegun || started.Session?.UserId != show.Player || !IsShort(started.Item) || _clock.GetElapsedTime(show.Noted) >= Before)
            {
                show.Ended ??= _clock.GetTimestamp();
            }
        }
    }

    private void End(PlaybackStopEventArgs stopped)
    {
        Guid seen;
        IReadOnlyCollection<Guid> others;
        lock (_turn)
        {
            // Jellyfin also says of what was stopped anywhere that it was seen to its end, when it does not know the place or the length.
            if (Find(stopped) is not { } show || IsOver(show) || FindVersion(show, stopped) is not { } version
                || show.Versions[version] is not { } end || !(stopped.PlaybackPositionTicks >= end.Ticks))
            {
                return;
            }

            show.Ended ??= _clock.GetTimestamp();
            (seen, others) = (version, show.Others);
        }

        Seen?.Invoke(stopped.Item.Id, seen, others);
    }

    private Show? Find(PlaybackProgressEventArgs told) => told.DeviceId is { } device ? _shows.GetValueOrDefault(device) : null;

    private bool IsOver(Show show) => _clock.GetElapsedTime(show.Noted) >= AtMost || (show.Ended is { } ended && _clock.GetElapsedTime(ended) >= Afterwards);

    private sealed record Show(string Round, Guid Player, IReadOnlyDictionary<Guid, TimeSpan?> Versions, long Noted)
    {
        public required IReadOnlyCollection<Guid> Others { get; set; }

        public bool HasBegun { get; set; }

        public long? Ended { get; set; }
    }
}
