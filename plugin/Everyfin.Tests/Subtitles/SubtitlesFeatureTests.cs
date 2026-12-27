using System.Net;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Subtitles;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;
using static Jellyfin.Plugin.Everyfin.Tests.Subtitles.Tracks;

namespace Jellyfin.Plugin.Everyfin.Tests.Subtitles;

public sealed class SubtitlesFeatureTests : IDisposable
{
    private readonly Cinema _jellyfin = new();
    private readonly List<Workshop> _made = [];

    public void Dispose()
    {
        _made.ForEach(workshop => workshop.Dispose());
        _jellyfin.Dispose();
    }

    [Fact]
    public async Task It_is_on_until_somebody_turns_it_off_and_stays_off()
    {
        var sut = NewSut();
        Assert.Equal(("""{"on":true}""", new SubtitlesSettings(true)), (Describe(sut), sut.GetSettings()));

        Assert.Null(await sut.SaveSettings(JsonSerializer.SerializeToElement(new { isOn = false })));

        Assert.Equal(("""{"on":false}""", new SubtitlesSettings(false)), (Describe(sut), sut.GetSettings()));
        Assert.Equal("""{"on":false}""", Describe(NewSut()));
    }

    [Theory]
    [InlineData(0, 0, "Nothing is ready yet.")]
    [InlineData(1, 100, "Ready: 1 title, 1 MB.")]
    [InlineData(2, 26_900_000, "Ready: 2 titles, 53 MB.")]
    [InlineData(214, 14_000_000, "Ready: 214 titles, 3 GB.")]
    public void The_page_says_how_many_are_ready(int count, long bytes, string expected)
    {
        for (var at = 0; at < count; at++)
        {
            using (var file = File.Create(Path.Combine(Directory.CreateDirectory(_jellyfin.Jellyfin.At($"data/subtitles/{at}")).FullName, "1.srt")))
            {
                file.SetLength(bytes);
            }

            _jellyfin.Shelf.Add(new($"{at}", "first", []));
        }

        Assert.Equal(expected, NewSut().GetState());
    }

    [Theory]
    [InlineData(true, "Nothing is ready yet. It goes on once 5 GB are free.")]
    [InlineData(false, "Nothing is ready yet.")]
    public async Task The_page_says_when_a_disk_is_full(bool isOn, string expected)
    {
        Directory.CreateSymbolicLink(_jellyfin.Jellyfin.At("data/attachments"), "/proc");
        var sut = NewSut();
        await sut.SaveSettings(JsonSerializer.SerializeToElement(new { isOn }));

        Assert.Equal(expected, sut.GetState());
    }

    [Fact]
    public async Task In_the_plugin_it_makes_them_ready_when_the_server_is_quiet()
    {
        var film = _jellyfin.AddFilm("New", Words());
        _jellyfin.New.Add(film);
        await using var server = new WebServer([typeof(SubtitlesFeature), typeof(Hurry.HurryFeature)], jellyfin: _jellyfin);
        await server.InitializeAsync();

        string[] ready = ["1.srt: words", "1.srt.meta: note"];
        for (var left = 500; !_jellyfin.ListFiles(film).SequenceEqual(ready); left--)
        {
            Assert.True(left > 0, string.Join(Environment.NewLine, [.. _jellyfin.ListFiles(film), .. server.Log.Lines]));
            await Task.Delay(20, TestContext.Current.CancellationToken);
        }

        Assert.Empty(server.Log.Lines);
    }

    [Fact]
    public async Task Where_it_cannot_work_the_page_says_what_is_needed()
    {
        _jellyfin.Problem = new PlatformNotSupportedException("Needs Jellyfin 12.");
        await using var server = new WebServer([typeof(SubtitlesFeature)], jellyfin: _jellyfin);
        await server.InitializeAsync();

        var (status, says) = await server.AskAs("administrator", "/everyfin/api/settings");

        Assert.Equal((HttpStatusCode.OK, """{"subtitles":{"problem":"Needs Jellyfin 12."}}"""), (status, says!["features"]!.ToJsonString()));
    }

    [Fact]
    public async Task What_an_app_hears_is_as_in_the_example()
    {
        await using var server = new WebServer([typeof(SubtitlesFeature)], jellyfin: _jellyfin);
        await server.InitializeAsync();

        var (_, says) = await server.AskAs("kim", "/everyfin/api/about");

        var example = JsonNode.Parse(await File.ReadAllTextAsync(Path.Combine(AppContext.BaseDirectory, "examples", "about", "with-subtitles.json"), TestContext.Current.CancellationToken))!;
        Assert.Equal(example["features"]!.ToJsonString(), says!["features"]!.ToJsonString());
    }

    private static string Describe(SubtitlesFeature sut) => sut.Describe(new(Guid.Empty)).ToJsonString();

    private SubtitlesFeature NewSut()
    {
        var quiet = _jellyfin.NewQuiet();
        var kept = new Kept(_jellyfin.Jellyfin.Paths);
        var workshop = new Workshop(quiet, new(_jellyfin.Jellyfin.SessionManager, _jellyfin.Jellyfin.Clock), kept, NullLogger<Workshop>.Instance);
        _made.Add(workshop);
        return new(kept, _jellyfin.NewPreparation(), _jellyfin.Shelf, quiet, workshop);
    }
}
