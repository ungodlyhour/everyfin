using System.Globalization;

namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>
/// What somebody has watched without the server, as their device has counted it. It says all of a day each time, so what comes twice or late
/// counts once. A device whose clock was put forward has watched on a day that is still to come, and that costs the time of that day.
/// </summary>
/// <param name="note">What was noted of it. Null when there was nothing.</param>
internal sealed class Away(string? note = null)
{
    /// <summary>So many days of all devices together. Nobody has more, unless they make them up.</summary>
    private const int Most = 200;

    private readonly Dictionary<(DateOnly Day, string Name), double> _seconds = note?.Split(' ').Select(Read).ToDictionary(one => (one.Day, one.Name), one => one.Seconds) ?? [];

    public string? Note => _seconds.Count == 0
        ? null
        : string.Join(' ', _seconds.OrderBy(one => one.Key).Select(one => string.Create(CultureInfo.InvariantCulture, $"{one.Key.Day:yyyy-MM-dd}@{one.Key.Name}={one.Value}")));

    /// <summary>Of this day, on all devices.</summary>
    public TimeSpan On(DateOnly day) => TimeSpan.FromSeconds(_seconds.Where(one => one.Key.Day == day).Sum(one => one.Value));

    /// <summary>What is known of this one alone.</summary>
    public TimeSpan On(DateOnly day, string name) => TimeSpan.FromSeconds(_seconds.GetValueOrDefault((day, name)));

    /// <summary>Returns how much of it is new.</summary>
    public TimeSpan Add(DateOnly day, string name, TimeSpan watched)
    {
        var known = On(day, name);
        if (watched <= known || (known == TimeSpan.Zero && _seconds.Count == Most))
        {
            return TimeSpan.Zero;
        }

        _seconds[(day, name)] = watched.TotalSeconds;
        return watched - known;
    }

    public void ForgetBefore(DateOnly day)
    {
        foreach (var old in _seconds.Keys.Where(one => one.Day < day).ToArray())
        {
            _seconds.Remove(old);
        }
    }

    private static (DateOnly Day, string Name, double Seconds) Read(string text) => text.Split('@', '=') is [var day, var name, var seconds]
        ? (DateOnly.ParseExact(day, "yyyy-MM-dd", CultureInfo.InvariantCulture), name, double.Parse(seconds, CultureInfo.InvariantCulture))
        : throw new FormatException("Nobody was away then");
}
