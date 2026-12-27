using Microsoft.AspNetCore.Http;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// A film that goes out to somebody whose time is counted, over all the requests that it takes. It adds up how much of the film that is, for as
/// long as no player tells of it, and when that can have been watched: as soon as it is there, one thing after the other.
/// </summary>
internal sealed class Showing(Film film, IReadOnlyCollection<Guid> who, TimeProvider clock)
{
    /// <summary>A film without a known length lasts as long as it goes out. Whoever takes nothing for so long is not watching it.</summary>
    private static readonly TimeSpan LongestPause = TimeSpan.FromSeconds(10);

    /// <summary>What comes so soon after a word of the player was still for what it told of, also when that was its last one.</summary>
    private static readonly TimeSpan LastingWord = TimeSpan.FromSeconds(5);

    /// <summary>Few load more than that at once. Whoever did so an hour ago has not watched all of that hour because of it.</summary>
    private static readonly TimeSpan MostAtOnce = TimeSpan.FromMinutes(10);

    private readonly Lock _turn = new();
    private readonly List<HttpContext> _open = [];

    // What no player has told of.
    private TimeSpan _later;
    private Times _watched = new();

    // How much lies ahead now, and how much that was at most.
    private TimeSpan _ahead;
    private TimeSpan _mostAhead;
    private long _silentSince = clock.GetTimestamp();
    private bool _wasReported;
    private TimeSpan _last = clock.GetElapsedTime(0);
    private DateTimeOffset _lastAt = clock.GetUtcNow();
    private long? _overSince;

    public Film Film => film;

    /// <summary>Everybody it could be for. All of them have their time counted.</summary>
    public IReadOnlyCollection<Guid> Who => who;

    /// <summary>When the last bit of it went out.</summary>
    public DateTimeOffset LastAt
    {
        get
        {
            lock (_turn)
            {
                return _lastAt;
            }
        }
    }

    /// <summary>Keeps the request, so that it can be cut, until its answer is out.</summary>
    public void Open(HttpContext http)
    {
        lock (_turn)
        {
            _open.Add(http);
        }

        // Afterwards it is that of another request.
        http.Response.OnCompleted(() =>
        {
            lock (_turn)
            {
                _open.Remove(http);
            }

            return Task.CompletedTask;
        });
    }

    /// <summary>Something went out. It is as long as it is known to be, and else as long as it took since the last time.</summary>
    public void Add(TimeSpan? length)
    {
        lock (_turn)
        {
            var now = clock.GetElapsedTime(0);
            var passed = now - _last;
            (_last, _lastAt) = (now, clock.GetUtcNow());
            _ahead = _ahead > passed ? _ahead - passed : TimeSpan.Zero;
            if (!_wasReported || clock.GetElapsedTime(_silentSince) >= LastingWord)
            {
                Note(now, length ?? (passed < LongestPause ? passed : TimeSpan.Zero));
            }
        }
    }

    /// <summary>A player tells of it, so what goes out says nothing.</summary>
    public void Forget()
    {
        lock (_turn)
        {
            (_later, _watched, _silentSince, _wasReported) = (TimeSpan.Zero, new(), clock.GetTimestamp(), true);
        }
    }

    /// <summary>What went out since the last time that no player has told of, once it has had the time to do so. Null when nothing did.</summary>
    public Loaded? Take(TimeSpan patience)
    {
        lock (_turn)
        {
            var taken = new Loaded(_later, _watched);
            if (taken.Length == TimeSpan.Zero || clock.GetElapsedTime(_silentSince) < patience)
            {
                return null;
            }

            (_later, _watched) = (TimeSpan.Zero, new());
            return taken;
        }
    }

    /// <summary>Cuts what still goes out, after a while in which the player can stop by itself. It has to be over all that time.</summary>
    public void Cut(bool isOver, TimeSpan patience)
    {
        lock (_turn)
        {
            _overSince = isOver ? _overSince ?? clock.GetTimestamp() : null;
            if (_overSince is { } since && clock.GetElapsedTime(since) >= patience)
            {
                foreach (var http in _open.ToArray())
                {
                    http.Abort();
                }
            }
        }
    }

    public bool IsGone(TimeSpan patience)
    {
        lock (_turn)
        {
            return _open.Count == 0 && clock.GetElapsedTime(0) - _last >= patience;
        }
    }

    // A player that loads five minutes ahead does so again when they are over, and that is for the five minutes in between. Only what goes beyond
    // the most that ever lay ahead is for later.
    private void Note(TimeSpan now, TimeSpan length)
    {
        _mostAhead = _mostAhead - _ahead < MostAtOnce ? _mostAhead : _ahead + MostAtOnce;
        var missing = _mostAhead - _ahead;
        var watched = length < missing ? length : missing;
        var later = length - watched;
        // Nobody takes it when it could be for several people.
        _watched.ForgetBefore(now - (2 * MostAtOnce));
        _watched.Add(now - missing, now - missing + watched);
        (_later, _ahead, _mostAhead) = (_later + later, _ahead + length, _mostAhead + later);
    }
}
