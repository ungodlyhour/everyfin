namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// How long those who watch have waited for the server: from their question to the first bit, and from one bit to the next. Whatever waits for
/// them does not count, as when their player has enough for now.
/// </summary>
internal sealed class Waits(TimeProvider clock)
{
    private readonly Lock _turn = new();
    private int _waiting;
    private long _since;
    private TimeSpan _before;

    /// <summary>All of it until now. What several have waited for at the same time counts once.</summary>
    public TimeSpan Total
    {
        get
        {
            lock (_turn)
            {
                return _waiting > 0 ? _before + clock.GetElapsedTime(_since) : _before;
            }
        }
    }

    public void Begin()
    {
        lock (_turn)
        {
            if (_waiting++ == 0)
            {
                _since = clock.GetTimestamp();
            }
        }
    }

    public void End()
    {
        lock (_turn)
        {
            if (--_waiting == 0)
            {
                _before += clock.GetElapsedTime(_since);
            }
        }
    }
}
