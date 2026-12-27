using System.Globalization;
using Jellyfin.Plugin.Everyfin.Limits;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Limits;

public sealed class DaysTests
{
    // An evening belongs to the day that it began on, in the zone of these people and not in that of the server.
    [Theory]
    [InlineData("Europe/Berlin", "2026-12-27T20:00Z", "2026-12-27")]
    [InlineData("Europe/Berlin", "2026-12-28T02:59Z", "2026-12-27")]
    [InlineData("Europe/Berlin", "2026-12-28T03:00Z", "2026-12-28")]
    [InlineData("America/New_York", "2026-12-28T08:59Z", "2026-12-27")]
    [InlineData("America/New_York", "2026-12-28T09:00Z", "2026-12-28")]
    [InlineData("Pacific/Auckland", "2026-12-27T15:00Z", "2026-12-28")]
    // The clocks go forward and back in these nights.
    [InlineData("Europe/Berlin", "2026-03-29T01:59Z", "2026-03-28")]
    [InlineData("Europe/Berlin", "2026-03-29T02:00Z", "2026-03-29")]
    [InlineData("Europe/Berlin", "2026-10-25T02:59Z", "2026-10-24")]
    [InlineData("Europe/Berlin", "2026-10-25T03:00Z", "2026-10-25")]
    public void A_day_begins_at_four_in_the_morning(string zone, string now, string day) => Assert.Equal(ReadDay(day), NewSut(zone).Find(ReadTime(now)));

    [Theory]
    [InlineData("Europe/Berlin", "2026-12-27", "2026-12-28T03:00Z")]
    [InlineData("Europe/Berlin", "2026-03-28", "2026-03-29T02:00Z")]
    [InlineData("Europe/Berlin", "2026-10-24", "2026-10-25T03:00Z")]
    [InlineData("America/New_York", "2026-12-27", "2026-12-28T09:00Z")]
    public void It_ends_when_the_next_one_begins(string zone, string day, string end)
    {
        var sut = NewSut(zone);
        var found = sut.GetEnd(ReadDay(day));

        Assert.Equal(ReadTime(end), found);
        Assert.Equal(ReadDay(day).AddDays(1), sut.Find(found));
        Assert.Equal(ReadDay(day), sut.Find(found.AddTicks(-1)));
    }

    private static DateOnly ReadDay(string day) => DateOnly.Parse(day, CultureInfo.InvariantCulture);

    private static DateTimeOffset ReadTime(string time) => DateTimeOffset.Parse(time, CultureInfo.InvariantCulture);

    private static Days NewSut(string zone) => new(TimeZoneInfo.FindSystemTimeZoneById(zone));
}
