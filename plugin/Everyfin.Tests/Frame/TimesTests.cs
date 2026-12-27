using Jellyfin.Plugin.Everyfin.Frame;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Frame;

public sealed class TimesTests
{
    private readonly Times _sut = New((10, 20), (30, 40));

    [Theory]
    [InlineData(0, 5, 5)]
    [InlineData(12, 18, 0)]
    [InlineData(15, 25, 5)]
    [InlineData(20, 30, 10)]
    [InlineData(0, 50, 30)]
    [InlineData(5, 5, 0)]
    [InlineData(9, 5, 0)]
    public void No_moment_counts_twice(int from, int to, int added)
    {
        Assert.Equal(At(added), _sut.Add(At(from), At(to)));
        Assert.Equal(At(20 + added), _sut.Length);
        Assert.Equal(TimeSpan.Zero, _sut.Add(At(from), At(to)));
    }

    [Fact]
    public void Others_are_added_as_far_as_they_are_new() => Assert.Equal(At(7), _sut.Add(New((15, 22), (35, 45))));

    [Theory]
    [InlineData(0, 20)]
    [InlineData(15, 15)]
    [InlineData(20, 10)]
    [InlineData(40, 0)]
    public void It_knows_what_came_after_a_moment(int time, int length) => Assert.Equal(At(length), _sut.GetLengthAfter(At(time)));

    [Fact]
    public void From_a_moment_on_it_can_have_others_instead()
    {
        _sut.ReplaceAfter(At(15), New((0, 17), (35, 36)));

        Assert.Equal((At(8), At(3), At(1)), (_sut.Length, _sut.GetLengthAfter(At(15)), _sut.GetLengthAfter(At(17))));
    }

    [Fact]
    public void What_is_over_is_forgotten()
    {
        _sut.ForgetBefore(At(25));

        Assert.Equal(At(10), _sut.Length);
    }

    private static TimeSpan At(int seconds) => TimeSpan.FromSeconds(seconds);

    private static Times New(params (int From, int To)[] all)
    {
        var times = new Times();
        foreach (var (from, to) in all)
        {
            times.Add(At(from), At(to));
        }

        return times;
    }
}
