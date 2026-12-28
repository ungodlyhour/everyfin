using Jellyfin.Plugin.Everyfin.Limits;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Limits;

public sealed class ZonesTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 27, 12, 0, 0, TimeSpan.Zero);

    // Summer time comes in between, and goes the other way round in the south.
    [Theory]
    [InlineData("Europe/Berlin")]
    [InlineData("Europe/London")]
    [InlineData("America/New_York")]
    [InlineData("America/Los_Angeles")]
    [InlineData("Asia/Kolkata")]
    [InlineData("Australia/Sydney")]
    public void The_one_that_is_found_has_the_same_time_all_year(string name)
    {
        var zone = TimeZoneInfo.FindSystemTimeZoneById(name);

        var found = TimeZoneInfo.FindSystemTimeZoneById(Zones.Find(Measure(zone), Now)!);

        Assert.All(Enumerable.Range(0, 365), day => Assert.Equal(zone.GetUtcOffset(Now.AddDays(day)), found.GetUtcOffset(Now.AddDays(day))));
    }

    [Fact]
    public void It_goes_by_the_name_that_is_known_best() => Assert.Equal("Europe/Berlin", Zones.Find(Measure(TimeZoneInfo.FindSystemTimeZoneById("Europe/Vienna")), Now));

    [Fact]
    public void Nonsense_is_no_zone()
    {
        Assert.Null(Zones.Find([], Now));
        Assert.Null(Zones.Find([60, 60, 60], Now));
        Assert.Null(Zones.Find([.. Enumerable.Range(1, 12)], Now));
    }

    private static int[] Measure(TimeZoneInfo zone) =>
        [.. Enumerable.Range(1, 12).Select(month => (int)zone.GetUtcOffset(new DateTimeOffset(2026, month, 1, 12, 0, 0, TimeSpan.Zero)).TotalMinutes)];
}
