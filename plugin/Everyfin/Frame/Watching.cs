using System.Collections.Concurrent;
using Jellyfin.Data.Enums;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Session;
using MediaBrowser.Model.Session;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// Who watches: what the players report, and what goes out without a report, as to an app that keeps that to itself. Music does not count,
/// unless it is downloaded. The frame shows it every request as soon as one feature needs this class. Whose a film is and how much of it goes
/// out is looked up only for people whose time is counted.
/// </summary>
public sealed class Watching
{
    /// <summary>Within this time a player tells of a film that it has begun to load.</summary>
    internal static readonly TimeSpan TimeToTell = TimeSpan.FromSeconds(30);

    /// <summary>Within this time a player stops that was told to. Then what it loads is cut.</summary>
    internal static readonly TimeSpan TimeToStop = TimeSpan.FromSeconds(10);

    /// <summary>What was loaded long ago has been counted.</summary>
    private static readonly TimeSpan TimeToForget = TimeSpan.FromMinutes(5);

    private readonly ISessionManager _sessions;
    private readonly ILibraryManager _library;
    private readonly Viewers _viewers;
    private readonly Together _together;
    private readonly TimeProvider _clock;

    private readonly ConcurrentDictionary<Load, Sent> _loads = new();

    /// <summary>What goes out to people whose time is counted.</summary>
    private readonly ConcurrentDictionary<(Load Load, string Who), Showing> _showings = new();

    private readonly Waits _waits;
    private long _began;

    public Watching(ISessionManager sessions, ILibraryManager library, Viewers viewers, Together together, TimeProvider clock)
    {
        (_sessions, _library, _viewers, _together, _clock) = (sessions, library, viewers, together, clock);
        (_waits, _began) = (new(clock), clock.GetTimestamp());
        sessions.PlaybackStart += (_, _) => TellBegan();
        sessions.PlaybackStopped += (_, stopped) => Forget(stopped);
    }

    /// <summary>Somebody has pressed play. It is called while they wait, so it has to be quick.</summary>
    public event Action? Began;

    /// <summary>Whoever pauses for so long, or takes no more of a film, watches no more.</summary>
    internal TimeSpan Patience { get; set; } = TimeSpan.FromMinutes(5);

    /// <summary>Whose time is counted. While there is nobody, nothing more is looked up.</summary>
    internal IReadOnlySet<Guid> Counted { get; set; } = new HashSet<Guid>();

    /// <summary>Whether somebody whose time is counted may have a film, or a part of it.</summary>
    internal Func<Guid, Film, bool> MayHave { get; set; } = (_, _) => true;

    /// <summary>How long nobody has pressed play.</summary>
    public TimeSpan SinceBegan => _clock.GetElapsedTime(LastBegan);

    /// <summary>When somebody has pressed play last. It is another one each time.</summary>
    internal long LastBegan => Interlocked.Read(ref _began);

    /// <summary>
    /// How long films have made somebody wait since the start of the server, all of it together. While it hardly grows, the server and its disks
    /// can do more than is asked of them.
    /// </summary>
    public TimeSpan Waited => _waits.Total;

    public bool IsSomebody => _loads.Values.Any(sent => IsRecent(sent.At)) || _sessions.Sessions.Any(IsWatching);

    /// <summary>
    /// Notes what goes out of a film, from the first bit to the last. It is refused when everybody it could be for may not have it, so that nobody
    /// else's film stops.
    /// </summary>
    internal void Look(ResourceExecutingContext request)
    {
        if (Film.Find(request) is not { } film)
        {
            return;
        }

        var who = FindCounted(film, request.HttpContext);
        if (who.Count > 0 && !who.Any(person => MayHave(person, film)))
        {
            request.Result = new StatusCodeResult(StatusCodes.Status403Forbidden);
            return;
        }

        var load = new Load(film.Title, film.Device, film.Playback);
        var isNew = !_loads.TryGetValue(load, out var last) || !IsRecent(last.At);
        Note(load, film);
        var count = who.Count > 0 ? NewCount(load, who, film, request.HttpContext) : null;
        var answer = request.HttpContext.Response;
        var outflow = new Outflow(answer.Body, _waits, bytes =>
        {
            Note(load, film);
            count?.Invoke(bytes);
        });
        answer.Body = outflow;
        answer.OnCompleted(() =>
        {
            outflow.End();
            return Task.CompletedTask;
        });
        if (isNew)
        {
            ForgetOld();
            TellBegan();
        }
    }

    /// <summary>
    /// Whoever watches an episode while nobody else watches anything. Null when there is nobody like that, when something goes out that may be for
    /// somebody else, and when nothing goes out of the episode itself: some players take their films from the disk themselves, and nobody knows how
    /// long those wait. They may still ask here for the subtitles.
    /// </summary>
    internal LoneViewer? FindLone()
    {
        var loads = _loads.Where(load => IsRecent(load.Value.At)).ToArray();
        if (_sessions.Sessions.Where(IsWatching).Take(2).ToArray() is not [{ NowPlayingItem: { Type: BaseItemKind.Episode } playing } session]
            || !loads.All(load => load.Key.IsFor(session))
            || !loads.Any(load => load.Key.Title == playing.Id && load.Value.PictureAt is { } last && IsRecent(last)))
        {
            return null;
        }

        return new(session.UserId, playing.Id, FindNext(session, playing.Id), session.PlayState?.SubtitleStreamIndex >= 0);
    }

    /// <summary>
    /// The apps of somebody, and those of others that play something for them as well. One that takes a film gives a sign of itself with every bit.
    /// </summary>
    internal IReadOnlyList<Player> FindPlayers(Guid person) =>
        [.. _sessions.Sessions.Where(session => session.UserId == person || IsWatchedBy(person, session)).Select(session => Describe(session, person))];

    /// <summary>What went out of films to somebody since the last time, and no player has told of it.</summary>
    internal IReadOnlyList<Loaded> TakeUnreported(Guid person, IReadOnlyList<Player> players)
    {
        var taken = new List<Loaded>();
        foreach (var showing in _showings.Values.Where(showing => IsFor(showing, person)))
        {
            // What a player loads ahead is of the next title.
            if (players.Any(player => player.IsTheirs && IsAlive(player) && IsOf(showing, player)))
            {
                showing.Forget();
            }
            else if (showing.Take(TimeToTell) is { } loaded)
            {
                taken.Add(loaded);
            }
        }

        return taken;
    }

    /// <summary>Whether a player still gives signs of itself. One that was switched off says nothing of that.</summary>
    internal bool IsAlive(Player player) => player.Title is not null && _clock.GetUtcNow() - player.LastSign < Patience;

    /// <summary>Cuts what still goes out to people who may not have it any more, and forgets what is over.</summary>
    internal void CutWhatIsOver()
    {
        foreach (var (key, showing) in _showings)
        {
            showing.Cut(!showing.Who.Any(person => MayHave(person, showing.Film)), TimeToStop);
            if (showing.IsGone(TimeToForget))
            {
                _showings.TryRemove(key, out _);
            }
        }
    }

    // The same title can be in there twice, so entries have names. Without them it is taken to be the first. When theirs is not in there, the server
    // still has an earlier queue: Jellyfin 12 only hears of one at the end of a title.
    private static Guid? FindNext(SessionInfo session, Guid title)
    {
        bool IsThis(QueueItem entry) => entry.Id == title
            && (string.IsNullOrEmpty(session.PlaylistItemId) || string.IsNullOrEmpty(entry.PlaylistItemId) || entry.PlaylistItemId == session.PlaylistItemId);

        return session.NowPlayingQueue?.SkipWhile(entry => !IsThis(entry)).Skip(1).FirstOrDefault()?.Id;
    }

    // Only one person can be told what it costs them.
    private static bool IsFor(Showing showing, Guid person) => showing.Who.Count == 1 && showing.Who.Contains(person);

    // A channel that is sent as a file has no title, and what a player loads ahead is another one. When the address does not name the device, the
    // same title may be for this one, although a player that is paused hardly loads any more.
    private static bool IsOf(Showing showing, Player player)
    {
        var film = showing.Film;
        var isThere = film.Device is not null && film.Device == player.Device;
        var mayBeThere = film.Device is null || (film.NamedDevice is null && !player.IsPaused);
        return player.Title is { } title && (isThere || (mayBeThere && film.Title == title));
    }

    private IReadOnlyCollection<Guid> FindCounted(Film film, HttpContext http)
    {
        if (Counted.Count == 0 || film.IsSubtitles || film.IsForTheServer)
        {
            return [];
        }

        var who = _viewers.Find(film, http);
        return who.All(Counted.Contains) ? who : [];
    }

    /// <summary>Returns what is told of every bit that goes out. Null for what costs nothing: a list, and a download that they may have.</summary>
    private Action<int>? NewCount(Load load, IReadOnlyCollection<Guid> who, Film film, HttpContext http)
    {
        if (film.IsDownload || film.IsList)
        {
            return null;
        }

        var showing = _showings.GetOrAdd((load, string.Join(' ', who.Order())), _ => new(film, who, _clock));
        showing.Open(http);
        if (film.Piece is { } piece)
        {
            var isCounted = 0;
            return _ => showing.Add(Interlocked.Exchange(ref isCounted, 1) == 0 ? piece : TimeSpan.Zero);
        }

        if (film.IsWhole && _library.GetItemById<BaseItem>(film.Version) is { RunTimeTicks: { } ticks, Size: > 0 and var size })
        {
            var length = TimeSpan.FromTicks(ticks);
            return bytes => showing.Add(length * Math.Min(1, (double)bytes / size));
        }

        return _ => showing.Add(null);
    }

    private bool IsWatchedBy(Guid person, SessionInfo session) =>
        session is { DeviceId: { } device, NowPlayingItem.Id: var title } && _together.FindOthers(device, session.UserId, title).Contains(person);

    private Player Describe(SessionInfo session, Guid person)
    {
        var playing = session.NowPlayingItem is { MediaType: MediaType.Video } video ? video : null;
        var rest = playing is { Type: BaseItemKind.Episode, RunTimeTicks: { } length } && session.PlayState?.PositionTicks is { } position ? length - position : (long?)null;
        var theirs = _showings.Values.Where(showing => IsFor(showing, person)).ToArray();
        var player = new Player(
            session.Id,
            session.DeviceId,
            playing?.Id,
            session.PlayState?.IsPaused == true,
            new(session.LastPlaybackCheckIn, TimeSpan.Zero),
            rest is null ? null : TimeSpan.FromTicks(rest.Value),
            // One that tells of music has come to the end of its film.
            session.NowPlayingItem is null && theirs.Any(showing => showing.Film.Device == session.DeviceId && _clock.GetUtcNow() - showing.LastAt < Patience),
            session.UserId == person);
        return player with { LastSign = theirs.Where(showing => IsOf(showing, player)).Select(showing => showing.LastAt).Append(player.LastSign).Max() };
    }

    private bool IsWatching(SessionInfo session)
    {
        if (session.NowPlayingItem is not { MediaType: MediaType.Video })
        {
            return false;
        }

        return session is not { PlayState.IsPaused: true, LastPausedDate: { } since } || _clock.GetUtcNow() - since < Patience;
    }

    private void TellBegan()
    {
        Interlocked.Exchange(ref _began, _clock.GetTimestamp());
        Began?.Invoke();
    }

    private bool IsRecent(long last) => _clock.GetElapsedTime(last) < Patience;

    private void Note(Load load, Film film)
    {
        var now = _clock.GetTimestamp();
        _loads.AddOrUpdate(
            load,
            static (_, sent) => sent,
            static (_, last, sent) => sent with { PictureAt = sent.PictureAt ?? last.PictureAt },
            new Sent(now, film.IsPicture ? now : null));
    }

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
        foreach (var load in _loads.Where(load => !IsRecent(load.Value.At)))
        {
            _loads.TryRemove(load);
        }
    }

    /// <summary>When the last bit of something went out, and the last one of its picture.</summary>
    private readonly record struct Sent(long At, long? PictureAt);

    /// <summary>A film that goes out, and to whom: by the device, and by the number that the server gave the playback. Some apps send neither.</summary>
    private sealed record Load(Guid Title, string? Device, string? Playback)
    {
        public bool IsOf(PlaybackStopEventArgs stopped) =>
            stopped.Item?.Id == Title && (IsSame(Device, stopped.DeviceId) || IsSame(Playback, stopped.PlaySessionId));

        /// <summary>Whether it goes to this player. Without a device it is taken to be so when the title is the one that plays there.</summary>
        public bool IsFor(SessionInfo session) => string.IsNullOrEmpty(Device) ? Title == session.NowPlayingItem.Id : Device == session.DeviceId;

        private static bool IsSame(string? one, string? other) => !string.IsNullOrEmpty(one) && one == other;
    }
}
