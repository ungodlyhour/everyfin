namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>When films may be converted, by the clock of one place. Between two times that are the same lies a whole day.</summary>
public sealed class Hours(TimeOnly from, TimeOnly to, TimeZoneInfo zone)
{
    public bool Has(DateTimeOffset now) => FindOpen(now).Begin <= now;

    /// <summary>When so much work is done that is begun now.</summary>
    public DateTimeOffset Finish(DateTimeOffset now, TimeSpan work)
    {
        while (true)
        {
            var (begin, end) = FindOpen(now);
            var start = begin > now ? begin : now;
            if (work <= end - start)
            {
                return start + work;
            }

            (now, work) = (end, work - (end - start));
        }
    }

    /// <summary>The hours that it is in, or the next ones.</summary>
    private (DateTimeOffset Begin, DateTimeOffset End) FindOpen(DateTimeOffset now)
    {
        // Those of yesterday may go on until today.
        for (var day = DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(now, zone).DateTime).AddDays(-1); ; day = day.AddDays(1))
        {
            var end = At(to > from ? day : day.AddDays(1), to);
            if (end > now)
            {
                return (At(day, from), end);
            }
        }
    }

    // A time that is left out when the clocks change is still some time.
    private DateTimeOffset At(DateOnly day, TimeOnly time)
    {
        var local = day.ToDateTime(time);
        return new(local, zone.GetUtcOffset(local));
    }
}
