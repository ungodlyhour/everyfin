namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>When a day begins. An evening belongs to the day that it began on, however late it gets.</summary>
internal sealed class Days(TimeZoneInfo zone)
{
    private static readonly TimeOnly Start = new(4, 0);

    public DateOnly Find(DateTimeOffset time) => DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(time, zone).DateTime - Start.ToTimeSpan());

    public DateTimeOffset GetEnd(DateOnly day)
    {
        var end = day.AddDays(1).ToDateTime(Start);
        return new(end, zone.GetUtcOffset(end));
    }

    public DateTimeOffset GetStart(DateOnly day) => GetEnd(day.AddDays(-1));

    /// <summary>The next day after this one on which somebody may watch. Null when there is none in the whole week.</summary>
    public static DateOnly? FindNext(DateOnly day, Limit rule) => Enumerable.Range(1, 7).Select(day.AddDays).Where(one => rule.On(one) > TimeSpan.Zero).Select(one => (DateOnly?)one).FirstOrDefault();
}
