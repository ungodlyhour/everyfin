using Microsoft.AspNetCore.Http;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// A film that goes out to somebody whose time is counted, over all the requests that it takes. It adds up how much of the film that is, for as
/// long as no player tells of it.
/// </summary>
internal sealed class Showing(Film film, IReadOnlyCollection<Guid> who, TimeProvider clock)
{
    /// <summary>A film without a known length lasts as long as it goes out. Whoever takes nothing for so long is not watching it.</summary>
    private static readonly TimeSpan LongestPause = TimeSpan.FromSeconds(10);

    /// <summary>What comes so soon after a word of the player was still for what it told of, also when that was its last one.</summary>
    private static readonly TimeSpan LastingWord = TimeSpan.FromSeconds(5);

    private readonly Lock _turn = new();
    private readonly List<HttpContext> _open = [];
    private TimeSpan _length;
    private long _silentSince = clock.GetTimestamp();
    private bool _wasReported;
    private long _last = clock.GetTimestamp();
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
            var passed = clock.GetElapsedTime(_last);
            var isReported = _wasReported && clock.GetElapsedTime(_silentSince) < LastingWord;
            _length += isReported ? TimeSpan.Zero : length ?? (passed < LongestPause ? passed : TimeSpan.Zero);
            _last = clock.GetTimestamp();
            _lastAt = clock.GetUtcNow();
        }
    }

    /// <summary>A player tells of it, so what goes out says nothing.</summary>
    public void Forget()
    {
        lock (_turn)
        {
            (_length, _silentSince, _wasReported) = (TimeSpan.Zero, clock.GetTimestamp(), true);
        }
    }

    /// <summary>How much went out that no player has told of, once it has had the time to do so.</summary>
    public TimeSpan Take(TimeSpan patience)
    {
        lock (_turn)
        {
            if (clock.GetElapsedTime(_silentSince) < patience)
            {
                return TimeSpan.Zero;
            }

            var taken = _length;
            _length = TimeSpan.Zero;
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
            return _open.Count == 0 && clock.GetElapsedTime(_last) >= patience;
        }
    }
}
