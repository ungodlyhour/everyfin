using Jellyfin.Plugin.Everyfin.Frame;

namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>
/// When somebody has watched lately. A moment costs the same however many devices play in it. Some of that shows only later: that a player was
/// switched off, and that a film goes on of which no player tells.
/// </summary>
internal sealed class LastMinutes
{
    /// <summary>What was longer ago is forgotten. By then a player has given a sign of itself, and what goes out is for no time before that.</summary>
    private static readonly TimeSpan Longest = TimeSpan.FromMinutes(15);

    private readonly Times _all = new();
    private readonly Times _loaded = new();
    private TimeSpan _now;
    private TimeSpan _lastSign;

    /// <summary>How much is given back when there never comes another sign of a player.</summary>
    public TimeSpan Unconfirmed => _all.GetLengthAfter(_lastSign) - _loaded.GetLengthAfter(_lastSign);

    /// <summary>Time has passed, up to now. Returns what that costs.</summary>
    public TimeSpan Pass(TimeSpan now, TimeSpan passed, bool isPlaying)
    {
        _now = now;
        _all.ForgetBefore(now - Longest);
        _loaded.ForgetBefore(now - Longest);
        return isPlaying ? _all.Add(now - passed, now) : TimeSpan.Zero;
    }

    /// <summary>Something went out that no player tells of. Returns what that costs.</summary>
    public TimeSpan Load(Loaded loaded)
    {
        _loaded.Add(loaded.Watched);
        return loaded.Later + _all.Add(loaded.Watched);
    }

    /// <summary>A player has given a sign of itself.</summary>
    public void Confirm() => _lastSign = _now;

    /// <summary>There comes no other sign. Returns what is given back.</summary>
    public TimeSpan TakeBack()
    {
        var back = Unconfirmed;
        _all.ReplaceAfter(_lastSign, _loaded);
        Confirm();
        return back;
    }
}
