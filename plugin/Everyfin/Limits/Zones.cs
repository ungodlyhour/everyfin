namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>Finds the time zone of an app that does not know its name, by how far that is from UTC in each month.</summary>
internal static class Zones
{
    /// <param name="offsets">In minutes, at noon in UTC on the first day of each month of this year.</param>
    /// <returns>Null when there is no such zone.</returns>
    public static string? Find(IReadOnlyList<int> offsets, DateTimeOffset now)
    {
        if (offsets.Count != 12)
        {
            return null;
        }

        var moments = offsets.Select((_, month) => new DateTimeOffset(now.UtcDateTime.Year, month + 1, 1, 12, 0, 0, TimeSpan.Zero)).ToArray();
        bool Fits(TimeZoneInfo zone) => moments.Zip(offsets).All(one => (int)zone.GetUtcOffset(one.First).TotalMinutes == one.Second);

        // Where the server knows where it is, that is nearly always the place.
        if (Fits(TimeZoneInfo.Local) && TimeZoneInfo.TryFindSystemTimeZoneById(TimeZoneInfo.Local.Id, out _))
        {
            return TimeZoneInfo.Local.Id;
        }

        // Many places have the same time, and the name that most of them go by is the best known.
        return TimeZoneInfo.GetSystemTimeZones().Where(Fits).GroupBy(FindBestKnown).OrderByDescending(same => same.Count()).FirstOrDefault()?.Key;
    }

    private static string FindBestKnown(TimeZoneInfo zone) =>
        TimeZoneInfo.TryConvertIanaIdToWindowsId(zone.Id, out var name) && TimeZoneInfo.TryConvertWindowsIdToIanaId(name, out var known) ? known : zone.Id;
}
