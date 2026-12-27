using Jellyfin.Plugin.Everyfin.Subtitles;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Subtitles;

public sealed class ReportTests : IDisposable
{
    private readonly DirectoryInfo _folder = Directory.CreateTempSubdirectory("everyfin-");

    public void Dispose() => _folder.Delete(recursive: true);

    // As ffmpeg 7.1 has read it in a trial. Without that, the report of a server on Windows would lie elsewhere.
    [Fact]
    public async Task What_means_something_to_ffmpeg_is_marked_and_what_was_set_before_comes_back()
    {
        var (said, after) = ((string?)null, (string?)null);
        var sut = new Report(Path.Combine(_folder.FullName, @"C:\a'b %t", "ffmpeg.log"));

        Task following;
        lock (Report.Turn)
        {
            Environment.SetEnvironmentVariable("FFREPORT", "level=16");
            following = sut.Follow(() =>
            {
                said = Environment.GetEnvironmentVariable("FFREPORT");
                return Task.CompletedTask;
            });
            after = Environment.GetEnvironmentVariable("FFREPORT");
            Environment.SetEnvironmentVariable("FFREPORT", null);
        }

        await following;

        Assert.Equal(($@"file={_folder.FullName}/C\:\\a\'b %%t/ffmpeg.log:level=40", "level=16"), (said, after));
    }
}
