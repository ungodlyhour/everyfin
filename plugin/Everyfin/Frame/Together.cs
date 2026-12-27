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

    /// <summary>Somebody is about to play one of these files of a title there, and the others watch it with them.</summary>
    /// <param name="round">What they have chosen it in, by which they can <see cref="Leave"/>.</param>
    public void Add(string round, string device, Guid player, IReadOnlyCollection<Guid> files, IReadOnlyCollection<Guid> others)
    {
        lock (_turn)
        {
            foreach (var (old, _) in _shows.Where(show => IsOver(show.Value)))
            {
                _shows.Remove(old);
            }

            _shows[device] = new(round, player, files, _clock.GetTimestamp()) { Others = others };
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
            return _shows.TryGetValue(device, out var show) && show.IsOf(player, title) && !IsOver(show) ? show.Others : [];
        }
    }

    private void Begin(PlaybackProgressEventArgs started)
    {
        lock (_turn)
        {
            if (Find(started) is not { } show)
            {
                return;
            }

            if (show.IsOf(started.Session?.UserId, started.Item?.Id))
            {
                show.HasBegun = true;
            }
            else if (show.HasBegun || _clock.GetElapsedTime(show.Noted) >= Before)
            {
                show.Ended ??= _clock.GetTimestamp();
            }
        }
    }

    private void End(PlaybackStopEventArgs stopped)
    {
        lock (_turn)
        {
            if (stopped.PlayedToCompletion && Find(stopped) is { } show && show.IsOf(stopped.Session?.UserId, stopped.Item?.Id))
            {
                show.Ended ??= _clock.GetTimestamp();
            }
        }
    }

    private Show? Find(PlaybackProgressEventArgs told) => told.DeviceId is { } device ? _shows.GetValueOrDefault(device) : null;

    private bool IsOver(Show show) => _clock.GetElapsedTime(show.Noted) >= AtMost || (show.Ended is { } ended && _clock.GetElapsedTime(ended) >= Afterwards);

    private sealed record Show(string Round, Guid Player, IReadOnlyCollection<Guid> Files, long Noted)
    {
        public required IReadOnlyCollection<Guid> Others { get; set; }

        public bool HasBegun { get; set; }

        public long? Ended { get; set; }

        public bool IsOf(Guid? player, Guid? title) => player == Player && title is { } one && Files.Contains(one);
    }
}
