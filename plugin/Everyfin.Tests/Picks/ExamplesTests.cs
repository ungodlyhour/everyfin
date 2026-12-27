using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Picks;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Picks;

/// <summary>The answers in plugin/examples, which the app's tests read, are what the plugin says to two people who choose together.</summary>
public sealed class ExamplesTests : IAsyncLifetime
{
    private static readonly string Examples = Path.Combine(AppContext.BaseDirectory, "examples");
    private static readonly string Round = (string)Read("opened")["says"]!["id"]!;

    private readonly Household _jellyfin = new();
    private readonly WebServer _sut;
    private readonly string _anna;
    private readonly string _ben;
    private string _round = "";
    private int _checked;

    public ExamplesTests()
    {
        _sut = new([typeof(PicksFeature)], jellyfin: _jellyfin);
        (_anna, _ben) = (_sut.AddAccount("anna"), _sut.AddAccount("ben"));
    }

    public async ValueTask InitializeAsync() => await _sut.InitializeAsync();

    public async ValueTask DisposeAsync()
    {
        await _sut.DisposeAsync();
        _jellyfin.Dispose();
    }

    [Fact]
    public async Task What_it_says_is_as_in_the_examples()
    {
        foreach (var person in new[] { _anna, _ben })
        {
            _jellyfin.Watch(person, _jellyfin.AddFilm("seen", null, 100, "Crime"));
        }

        var (films, series) = (Read("films")["says"]!["titles"]!, Read("series")["says"]!["titles"]![0]!);
        foreach (var id in new[] { films[0]!["versions"]![0], films[0]!["versions"]![1], films[1]!["id"], series["id"], series["start"] })
        {
            _jellyfin.Ids.Enqueue(Guid.Parse((string)id!));
        }

        var film = _jellyfin.AddFilm("good", 8.1f, 100, "Drama", "Crime");
        _jellyfin.AddVersion(film, "good, in colour");
        _jellyfin.AddFilm("unrated");
        _jellyfin.AddEpisode(_jellyfin.AddSeries("new", 7), 1, 1);

        await Check(_anna, "opened");
        await Check(_ben, "joined");
        await Check(_anna, "films");
        await Check(_anna, "series");
        await Check(_anna, "nothing-left");
        await Check(_anna, "play");
        _jellyfin.Hide(film, _ben);
        await Check(_anna, "not-for-all");
        await Check(_anna, "gone");
        await Check(_ben, "left");
        Assert.Equal(Directory.EnumerateFiles(Path.Combine(Examples, "picks")).Count(), _checked);
    }

    [Fact]
    public async Task What_is_said_about_the_plugin_is_as_in_the_example()
    {
        var (_, says) = await _sut.AskAs(_anna, "/everyfin/api/about");

        Assert.Equal(Read("with-picks", "about")["features"]!.ToJsonString(), says!["features"]!.ToJsonString());
    }

    private static JsonNode Read(string name, string folder = "picks") => JsonNode.Parse(File.ReadAllText(Path.Combine(Examples, folder, $"{name}.json")))!;

    /// <summary>Asks as in an example, with the round of now in place of the one in there.</summary>
    private async Task Check(string who, string name)
    {
        var example = Read(name);
        var asked = ((string)example["asked"]!).Replace(Round, _round, StringComparison.Ordinal).Split(' ');

        var (status, says) = await _sut.AskAs(who, asked[1], new(asked[0]), example["with"]);

        if (says!["id"] is { } round)
        {
            _round = (string)round!;
            says["id"] = Round;
        }

        Assert.Equal((name, (int)example["status"]!, example["says"]!.ToJsonString()), (name, (int)status, says.ToJsonString()));
        _checked++;
    }
}
