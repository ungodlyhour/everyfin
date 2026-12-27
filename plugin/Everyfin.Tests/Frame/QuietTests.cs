using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Library;
using MediaBrowser.Model.Tasks;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Frame;

public sealed class QuietTests : IDisposable
{
    private readonly Inside _jellyfin = new();
    private readonly Quiet _sut;
    private bool _isScanning;

    public QuietTests()
    {
        var library = JellyfinStub.Create<ILibraryManager>(("get_IsScanRunning", _ => _isScanning));
        _sut = new(_jellyfin.Paths, library, _jellyfin.TaskManager, _jellyfin.Tv, _jellyfin.Clock);
        _jellyfin.Clock.Pass(_sut.Head);
    }

    private static CancellationToken Now => TestContext.Current.CancellationToken;

    public void Dispose() => _jellyfin.Dispose();

    [Fact]
    public async Task It_is_quiet_when_nothing_goes_on() => Assert.True(await _sut.IsSo(Now));

    [Fact]
    public async Task Not_in_the_first_five_minutes()
    {
        var library = JellyfinStub.Create<ILibraryManager>(("get_IsScanRunning", _ => false));
        var sut = new Quiet(_jellyfin.Paths, library, _jellyfin.TaskManager, _jellyfin.Tv, _jellyfin.Clock);

        _jellyfin.Clock.Pass(TimeSpan.FromMinutes(4.9));
        Assert.False(await sut.IsSo(Now));

        _jellyfin.Clock.Pass(TimeSpan.FromMinutes(0.1));
        Assert.True(await sut.IsSo(Now));
    }

    [Fact]
    public async Task Not_during_a_scan()
    {
        _isScanning = true;

        Assert.False(await _sut.IsSo(Now));
    }

    [Theory]
    [InlineData(TaskState.Running)]
    [InlineData(TaskState.Cancelling)]
    public async Task Not_during_a_task_of_Jellyfin(TaskState state)
    {
        _jellyfin.Tasks.Add(state);

        Assert.False(await _sut.IsSo(Now));
    }

    [Fact]
    public async Task Not_while_a_channel_is_recorded()
    {
        _jellyfin.Recordings = 1;

        Assert.False(await _sut.IsSo(Now));
    }

    // Jellyfin waits for each of its services for TV, however long that takes.
    [Fact]
    public async Task Not_when_nobody_can_say_whether_something_is_recorded()
    {
        var answer = new TaskCompletionSource();
        CancellationToken asked = default;
        _jellyfin.AskingForRecordings = stop =>
        {
            asked = stop;
            return answer.Task;
        };

        var looking = _sut.IsSo(Now);
        Assert.False(looking.IsCompleted);
        _jellyfin.Clock.Pass(TimeSpan.FromSeconds(30));

        Assert.False(await looking.WaitAsync(TimeSpan.FromSeconds(10), Now));
        Assert.True(asked.IsCancellationRequested);

        answer.SetResult();
        Assert.True(await _sut.IsSo(Now));
    }

    [Theory]
    [InlineData("data/subtitles")]
    [InlineData("data/attachments")]
    [InlineData("cache")]
    public async Task Not_when_one_of_the_disks_is_nearly_full(string place)
    {
        if (Directory.Exists(_jellyfin.At(place)))
        {
            Directory.Delete(_jellyfin.At(place));
        }

        // It has no room at all, in every container and on every Linux.
        Directory.CreateSymbolicLink(_jellyfin.At(place), "/proc");

        Assert.False(_sut.HasRoom);
        Assert.False(await _sut.IsSo(Now));
    }
}
