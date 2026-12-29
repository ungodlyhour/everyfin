using System.Diagnostics;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Subtitles;
using Microsoft.AspNetCore.Mvc.Filters;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Subtitles;

// What other tests have started meanwhile would count as a conversion.
[CollectionDefinition(nameof(TrickleTests), DisableParallelization = true)]
[Collection(nameof(TrickleTests))]
public sealed class TrickleTests : IDisposable
{
    private static readonly TimeSpan Resting = TimeSpan.FromMilliseconds(800);
    private static readonly TimeSpan Reading = TimeSpan.FromMilliseconds(200);

    private readonly Inside _jellyfin = new();
    private readonly CancellationTokenSource _stop = new();
    private readonly TaskCompletionSource _read = new();
    private readonly Process _reader = Open("read never");
    private readonly Watching _watching;
    private readonly Trickle _sut;

    public TrickleTests()
    {
        _watching = _jellyfin.NewWatching();
        _sut = new(_watching, _jellyfin.Clock);
    }

    private static CancellationToken Now => TestContext.Current.CancellationToken;

    public void Dispose()
    {
        _reader.Kill(entireProcessTree: true);
        _reader.Dispose();
        _stop.Dispose();
        _jellyfin.Dispose();
    }

    [Fact]
    public async Task It_reads_for_a_fifth_of_the_time()
    {
        var following = Follow();
        for (var turn = 0; turn < 3; turn++)
        {
            await PassWhile(isStanding: true, Resting);
            await PassWhile(isStanding: false, Reading);
        }

        await Until(() => IsStanding(_reader.Id));
        _read.SetResult();
        await Soon(following);
    }

    [Fact]
    public async Task While_a_film_waits_for_the_server_it_stands_still()
    {
        var following = Follow();
        var film = Ask();
        await PassWhile(isStanding: true, Resting);
        await PassWhile(isStanding: true, Resting);

        await film.End();
        await PassWhile(isStanding: true, Resting);
        await PassWhile(isStanding: false, Reading);

        _read.SetResult();
        await Soon(following);
    }

    [Theory]
    [InlineData(480, false)]
    [InlineData(481, true)]
    public async Task A_film_may_wait_for_most_of_the_time(int milliseconds, bool isTooLong)
    {
        var following = Follow();
        await Until(() => IsStanding(_reader.Id) && _jellyfin.Clock.IsWaitingFor(Resting));
        var film = Ask();
        var waits = TimeSpan.FromMilliseconds(milliseconds);
        _jellyfin.Clock.Pass(waits);
        await film.End();

        _jellyfin.Clock.Pass(Resting - waits);

        await Until(() => _jellyfin.Clock.IsWaitingFor(isTooLong ? Resting : Reading));
        Assert.Equal(isTooLong, IsStanding(_reader.Id));
        _read.SetResult();
        await Soon(following);
    }

    // It reads ahead as fast as it can, so that whoever jumps finds the film there. Once that is done, or has a rest, it needs nothing.
    [Fact]
    public async Task While_the_server_converts_a_film_it_stands_still()
    {
        using var converts = Open("while read line; do head -c 100 /dev/zero >/dev/null; echo $line; done");
        var following = Follow();
        for (var turn = 0; turn < 2; turn++)
        {
            await Until(() => IsStanding(_reader.Id) && _jellyfin.Clock.IsWaitingFor(Resting));
            await converts.StandardInput.WriteLineAsync("more");
            Assert.Equal("more", await converts.StandardOutput.ReadLineAsync(Now));
            _jellyfin.Clock.Pass(Resting);
        }

        await PassWhile(isStanding: true, Resting);
        await PassWhile(isStanding: false, Reading);

        await Until(() => IsStanding(_reader.Id));
        _read.SetResult();
        await Soon(following);
        converts.Kill();
    }

    [Fact]
    public async Task What_a_script_around_it_has_started_stands_still_with_it()
    {
        using var script = Open("sh -c 'echo $$; read never'; true");
        var inner = int.Parse((await script.StandardOutput.ReadLineAsync(Now))!, System.Globalization.CultureInfo.InvariantCulture);

        var following = Follow(() => script.Id);
        await Until(() => IsStanding(script.Id) && IsStanding(inner) && _jellyfin.Clock.IsWaitingFor(Resting));
        _jellyfin.Clock.Pass(Resting);
        await Until(() => !IsStanding(script.Id) && !IsStanding(inner));

        _read.SetResult();
        await Soon(following);
        script.Kill(entireProcessTree: true);
    }

    [Fact]
    public async Task It_waits_for_one_that_has_not_begun_yet()
    {
        int? reader = null;
        var following = Follow(() => reader);
        await Until(() => _jellyfin.Clock.IsWaitingFor(TimeSpan.FromMilliseconds(100)));
        Assert.False(IsStanding(_reader.Id));

        reader = _reader.Id;
        _jellyfin.Clock.Pass(TimeSpan.FromMilliseconds(100));
        await Until(() => IsStanding(_reader.Id));

        _read.SetResult();
        await Soon(following);
    }

    [Fact]
    public async Task When_it_is_told_to_stop_it_leaves_at_once()
    {
        var following = Follow();
        await Until(() => IsStanding(_reader.Id) && _jellyfin.Clock.IsWaitingFor(Resting));

        await _stop.CancelAsync();

        var letGo = await following.WaitAsync(TimeSpan.FromSeconds(10), Now);
        Assert.True(IsStanding(_reader.Id));
        letGo();
        Assert.False(IsStanding(_reader.Id));
    }

    // Whoever waits for its end would wait for ever.
    [Fact]
    public async Task What_goes_wrong_leaves_nothing_standing()
    {
        var sut = new Trickle(_watching, new BrokenClock());

        await Assert.ThrowsAsync<InvalidOperationException>(() => Soon(sut.Follow(_read.Task, () => _reader.Id, _stop.Token)));

        Assert.False(IsStanding(_reader.Id));
    }

    // As when the server has too many files open. What stands still by then is known.
    [Fact]
    public async Task When_nothing_can_be_read_about_them_any_more_nothing_is_left_standing()
    {
        var list = _jellyfin.At("processes");
        Directory.CreateSymbolicLink(list, "/proc");
        var following = new Trickle(_watching, _jellyfin.Clock) { Processes = list }.Follow(_read.Task, () => _reader.Id, _stop.Token);
        await Until(() => IsStanding(_reader.Id) && _jellyfin.Clock.IsWaitingFor(Resting));

        File.Delete(list);
        _jellyfin.Clock.Pass(Resting);

        await Assert.ThrowsAsync<DirectoryNotFoundException>(() => Soon(following));
        Assert.False(IsStanding(_reader.Id));
    }

    [Fact]
    public async Task It_lets_go_also_when_nothing_can_be_read_about_them_any_more()
    {
        var list = _jellyfin.At("processes");
        Directory.CreateSymbolicLink(list, "/proc");
        var following = new Trickle(_watching, _jellyfin.Clock) { Processes = list }.Follow(_read.Task, () => _reader.Id, _stop.Token);
        await Until(() => IsStanding(_reader.Id) && _jellyfin.Clock.IsWaitingFor(Resting));
        await _stop.CancelAsync();
        var letGo = await following.WaitAsync(TimeSpan.FromSeconds(10), Now);

        // Linux says no more of it, as when the server has too many files open.
        File.Delete(list);
        Directory.CreateDirectory(list);
        letGo();

        Assert.False(IsStanding(_reader.Id));
    }

    [Fact]
    public async Task One_that_has_ended_is_no_problem()
    {
        var following = Follow();
        await Until(() => IsStanding(_reader.Id) && _jellyfin.Clock.IsWaitingFor(Resting));
        _reader.Kill();
        await _reader.WaitForExitAsync(Now);
        _jellyfin.Clock.Pass(Resting);

        _read.SetResult();
        await Soon(following);
    }

    // As on a server that keeps from everybody what others run. A folder in place of the file is refused in the same way.
    [Fact]
    public async Task What_nobody_may_look_at_is_no_problem()
    {
        var list = _jellyfin.At("processes");
        Directory.CreateDirectory(Path.Combine(list, "1", "stat"));
        Directory.CreateSymbolicLink(Path.Combine(list, $"{_reader.Id}"), $"/proc/{_reader.Id}");
        var following = new Trickle(_watching, _jellyfin.Clock) { Processes = list }.Follow(_read.Task, () => _reader.Id, _stop.Token);

        await PassWhile(isStanding: true, Resting);
        await PassWhile(isStanding: false, Reading);

        _read.SetResult();
        await Soon(following);
    }

    // For a moment that is so with each one that ends, and Linux lets nobody see any more how much it has read. This one stays like that, because
    // the one that has started it does not ask for its end.
    [Fact]
    public async Task One_that_is_about_to_end_is_no_problem()
    {
        using var other = Open("sh -c 'echo $$' & exec sleep 1000");
        var ending = int.Parse((await other.StandardOutput.ReadLineAsync(Now))!, System.Globalization.CultureInfo.InvariantCulture);
        await Until(() => GetState(ending) == 'Z');

        var following = Follow();
        await PassWhile(isStanding: true, Resting);
        await PassWhile(isStanding: false, Reading);

        _read.SetResult();
        await Soon(following);
        other.Kill();
    }

    private static Process Open(string script) => Process.Start(new ProcessStartInfo("sh", ["-c", script]) { RedirectStandardInput = true, RedirectStandardOutput = true })!;

    private static char GetState(int id) => File.ReadAllText($"/proc/{id}/stat").Split(") ")[^1][0];

    internal static bool IsStanding(int id) => GetState(id) == 'T';

    private static Task Soon(Task task) => task.WaitAsync(TimeSpan.FromSeconds(10), Now);

    internal static async Task Until(Func<bool> isSo)
    {
        for (var left = StandingClock.AtMost / TimeSpan.FromMilliseconds(10); !isSo(); left--)
        {
            Assert.True(left > 0);
            await Task.Delay(10, Now);
        }
    }

    private Task<Action> Follow(Func<int?>? find = null) => _sut.Follow(_read.Task, find ?? (() => _reader.Id), _stop.Token);

    /// <summary>Somebody waits for a film.</summary>
    private ResourceExecutingContext Ask()
    {
        var request = FilmRequest.New(Guid.NewGuid(), "Videos", "GetVideoStream");
        _watching.Look(request);
        return request;
    }

    /// <summary>It is like that until so much time has passed.</summary>
    private async Task PassWhile(bool isStanding, TimeSpan time)
    {
        await Until(() => IsStanding(_reader.Id) == isStanding && _jellyfin.Clock.IsWaitingFor(time));
        _jellyfin.Clock.Pass(time);
    }
}

/// <summary>With it, whatever waits for a moment fails.</summary>
internal sealed class BrokenClock : TimeProvider
{
    public override ITimer CreateTimer(TimerCallback callback, object? state, TimeSpan dueTime, TimeSpan period) => throw new InvalidOperationException("broken");
}
