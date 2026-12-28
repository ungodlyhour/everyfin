using System.Globalization;
using Jellyfin.Plugin.Everyfin.Frame;

namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>One day's stretches in UTC. What a player has not yet confirmed can still be given back, even after a report from another device.</summary>
internal sealed class Watched
{
    private Times _known = new();
    private Times? _includingPlayer;

    public TimeSpan Certain => _known.Length;

    public TimeSpan Used => _includingPlayer?.Length ?? Certain;

    public IEnumerable<Covered> Since(DateTimeOffset since) =>
        from part in (_includingPlayer ?? _known).Stretches
        where part.To.Ticks > since.UtcTicks
        orderby part.From
        select new Covered(new(Math.Max(since.UtcTicks, part.From.Ticks), DateTimeKind.Utc), new(part.To.Ticks, DateTimeKind.Utc));

    public void Add(TimeSpan from, TimeSpan to, bool isCertain)
    {
        if (isCertain)
        {
            _known.Add(from, to);
        }
        else if (_includingPlayer is null)
        {
            _includingPlayer = new();
            _includingPlayer.Add(_known);
        }

        _includingPlayer?.Add(from, to);
    }

    public void Settle(bool confirmed)
    {
        if (confirmed && _includingPlayer is not null)
        {
            _known = _includingPlayer;
        }

        _includingPlayer = null;
    }

    public static string? Write(Dictionary<DateOnly, Watched> days)
    {
        var all = days.SelectMany(day => day.Value._known.Stretches.Select(one =>
            string.Create(CultureInfo.InvariantCulture, $"{day.Key.DayNumber}:{one.From.Ticks}:{one.To.Ticks}")));
        return string.Join(' ', all) is { Length: > 0 } note ? note : null;
    }

    public static Dictionary<DateOnly, Watched> Read(string? note)
    {
        Dictionary<DateOnly, Watched> days = [];
        foreach (var part in note?.Split(' ') ?? [])
        {
            if (part.Split(':') is [var date, var from, var to]
                && int.TryParse(date, CultureInfo.InvariantCulture, out var number) && number >= 0 && number <= DateOnly.MaxValue.DayNumber
                && long.TryParse(from, CultureInfo.InvariantCulture, out var start) && long.TryParse(to, CultureInfo.InvariantCulture, out var end) && start >= 0 && end <= DateTime.MaxValue.Ticks)
            {
                var day = DateOnly.FromDayNumber(number);
                days.TryAdd(day, new());
                days[day]._known.Add(TimeSpan.FromTicks(start), TimeSpan.FromTicks(end));
            }
        }

        return days;
    }
}
