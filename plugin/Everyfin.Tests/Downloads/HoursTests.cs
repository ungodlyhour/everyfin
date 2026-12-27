using Jellyfin.Plugin.Everyfin.Downloads;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Downloads;

public sealed class HoursTests
{
    private static readonly TimeZoneInfo Berlin = TimeZoneInfo.FindSystemTimeZoneById("Europe/Berlin");

    [Theory]
    [InlineData("01:00", "07:00", "2026-12-27T00:30Z", true)]
    [InlineData("01:00", "07:00", "2026-12-26T23:59Z", false)]
    [InlineData("01:00", "07:00", "2026-12-27T00:00Z", true)]
    [InlineData("01:00", "07:00", "2026-12-27T06:00Z", false)]
    [InlineData("23:00", "05:00", "2026-12-27T21:59Z", false)]
    [InlineData("23:00", "05:00", "2026-12-27T22:00Z", true)]
    [InlineData("23:00", "05:00", "2026-12-28T03:59Z", true)]
    [InlineData("23:00", "05:00", "2026-12-28T04:00Z", false)]
    [InlineData("00:00", "00:00", "2026-12-27T12:00Z", true)]
    [InlineData("07:00", "07:00", "2026-12-27T06:00Z", true)]
    public void They_go_by_the_clock_of_their_place(string from, string to, string now, bool expected) =>
        Assert.Equal(expected, new Hours(TimeOnly.Parse(from, null), TimeOnly.Parse(to, null), Berlin).Has(DateTimeOffset.Parse(now, null)));

    [Theory]
    [InlineData("2026-12-27T12:00Z", 2, "2026-12-28T02:00Z")]
    [InlineData("2026-12-27T03:00Z", 1, "2026-12-27T04:00Z")]
    [InlineData("2026-12-27T05:00Z", 3, "2026-12-28T02:00Z")]
    [InlineData("2026-12-27T00:00Z", 6, "2026-12-27T06:00Z")]
    [InlineData("2026-12-27T00:00Z", 20, "2026-12-30T02:00Z")]
    // The clocks go forward from 2:00 to 3:00 in the first of these nights.
    [InlineData("2026-03-29T00:00Z", 6, "2026-03-30T00:00Z")]
    public void Work_goes_on_the_next_night(string now, int hours, string expected) =>
        Assert.Equal(DateTimeOffset.Parse(expected, null), new Hours(new(1, 0), new(7, 0), Berlin).Finish(DateTimeOffset.Parse(now, null), TimeSpan.FromHours(hours)));
}
