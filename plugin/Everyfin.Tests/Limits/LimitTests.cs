using Jellyfin.Plugin.Everyfin.Limits;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Limits;

public sealed class LimitTests
{
    // A Sunday.
    private static readonly DateOnly Today = new(2026, 12, 27);

    [Fact]
    public void A_day_has_its_own_time_or_that_of_every_day()
    {
        var sut = New(120, ("sun", 180), ("wed", 0));

        Assert.Equal([180, 120, 120, 0, 120, 120, 120, 180], Enumerable.Range(0, 8).Select(day => sut.On(Today.AddDays(day)).TotalMinutes));
    }

    [Fact]
    public void Without_a_time_there_is_all_of_a_day() => Assert.Equal([60, 1440], Enumerable.Range(0, 2).Select(day => New(null, ("sun", 60)).On(Today.AddDays(day)).TotalMinutes));

    [Fact]
    public void What_says_nothing_is_left_out()
    {
        Assert.Equal("120.sun60", New(120, ("sun", 60), ("mon", 120)).Tidy()!.Rev);
        Assert.Equal(".sun60", New(1440, ("sun", 60), ("mon", 1440)).Tidy()!.Rev);
        Assert.Equal("120", New(120, ("mon", 120)).Tidy()!.Rev);
        Assert.Null(New(null).Tidy());
        Assert.Null(New(1440, ("sun", 1440)).Tidy());
    }

    [Theory]
    [InlineData(true, null, "mon", 0)]
    [InlineData(true, 0, "sun", 1440)]
    [InlineData(false, -1, "sun", 60)]
    [InlineData(false, 1441, "sun", 60)]
    [InlineData(false, 60, "sun", 1441)]
    [InlineData(false, null, "sun", -1)]
    [InlineData(false, 60, "sunday", 60)]
    public void Only_days_and_minutes_make_sense(bool makesSense, int? minutes, string day, int own) => Assert.Equal(makesSense, New(minutes, (day, own)).MakesSense);

    [Fact]
    public void The_next_day_is_one_with_any_time()
    {
        Assert.Equal(Today.AddDays(1), Days.FindNext(Today, New(60)));
        Assert.Equal(Today.AddDays(3), Days.FindNext(Today, New(60, ("mon", 0), ("tue", 0))));
        Assert.Equal(Today.AddDays(7), Days.FindNext(Today, New(0, ("sun", 60))));
        Assert.Null(Days.FindNext(Today, New(0)));
    }

    private static Limit New(int? minutes, params (string Day, int Minutes)[] days) => new(minutes, days.ToDictionary(one => one.Day, one => one.Minutes));
}
