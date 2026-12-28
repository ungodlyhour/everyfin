using System.Net;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Requests;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Requests;

/// <summary>
/// What stays of answers of the real Seerr. The ones in the folder seerr are its own, and those in plugin/examples are what the plugin hands on,
/// which the app's tests read.
/// </summary>
public sealed class ExamplesTests : IAsyncLifetime
{
    private const string Requests = "/everyfin/api/requests/1";

    private static readonly string Recorded = Path.Combine(AppContext.BaseDirectory, "Requests", "seerr");
    private static readonly string Examples = Path.Combine(AppContext.BaseDirectory, "examples", "requests");

    private readonly WebServer _sut = new([typeof(RequestsFeature)]);
    private readonly PretendedSeerr _seerr = new();
    private readonly string _anna;

    public ExamplesTests() => _anna = _sut.AddAccount("anna");

    public static TheoryData<string> Names => [.. Directory.EnumerateFiles(Recorded).Select(file => Path.GetFileNameWithoutExtension(file)).Order()];

    public async ValueTask InitializeAsync()
    {
        await _seerr.InitializeAsync();
        await _sut.InitializeAsync();
    }

    public async ValueTask DisposeAsync()
    {
        await _sut.DisposeAsync();
        await _seerr.DisposeAsync();
    }

    [Theory]
    [MemberData(nameof(Names))]
    public async Task What_Seerr_says_is_handed_on_as_in_the_examples(string name)
    {
        var (recorded, example) = (Read(Recorded, name), Read(Examples, name));
        var (method, question) = Split((string)recorded["asked"]!);
        _seerr.People[_anna] = ((int)recorded["by"]!["id"]!, (int)recorded["by"]!["permissions"]!);
        _seerr.Answers[$"{method} {question.Split('?')[0]}"] = ((int)recorded["status"]!, recorded["says"]!.ToJsonString());
        if (recorded["by"]!["createdAt"] is { } createdAt)
        {
            _seerr.Facts["mediaServerType"] = 1;
            var (id, rights) = _seerr.People[_anna];
            _seerr.Add(id, "keeper", rights)["createdAt"] = createdAt.DeepClone();
            await Save(matching: new Matching(_seerr.Address, 1, new Dictionary<Guid, SeerrAccount?>
            {
                [Guid.Parse(_anna)] = new(id, (DateTimeOffset)createdAt),
            }));
        }
        else
        {
            await Save();
        }

        var (status, says) = await _sut.AskAs(_anna, $"{Requests}/api/v1/{question}", method, recorded["with"]);

        Assert.Equal($"{method} /api/v1/{question}", (string?)example["asked"]);
        Assert.Equal((int)example["status"]!, (int)status);
        Assert.True(JsonNode.DeepEquals(example["says"], says), $"{name} is {example["says"]!.ToJsonString()}, and the answer {says?.ToJsonString()}");
    }

    [Theory]
    [InlineData("on")]
    [InlineData("off")]
    [InlineData("not_for_you")]
    [InlineData("unknown_there")]
    [InlineData("unreachable")]
    [InlineData("failed")]
    public async Task How_it_stands_is_said_as_in_the_examples(string state)
    {
        if (state == "unknown_there")
        {
            _seerr.Facts["newPlexLogin"] = false;
        }
        else
        {
            _seerr.People[_anna] = (7, 32);
        }

        _seerr.Answers["GET movie/603"] = _seerr.Answers["POST request"] = (500, """{"message":"Unable to retrieve movie."}""");
        if (state != "off")
        {
            await Save(state == "not_for_you" ? _anna : null);
        }

        if (state == "unreachable")
        {
            await _seerr.Stop();
        }

        foreach (var (asked, expected) in Read(Examples, "states")[state]!.AsObject())
        {
            var (method, address) = Split(asked);
            var content = method == HttpMethod.Post ? new { mediaType = "movie", mediaId = 603 } : null;

            var (status, says) = await _sut.AskAs(_anna, Requests + address, method, content);

            Assert.Equal((asked, (HttpStatusCode)(int)expected!, $$"""{"state":"{{state}}"}"""), (asked, status, says?.ToJsonString()));
        }
    }

    [Fact]
    public async Task What_is_said_about_the_plugin_is_as_in_the_example()
    {
        await Save();

        var (_, says) = await _sut.AskAs(_anna, "/everyfin/api/about");

        var example = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "examples", "about", "with-requests.json")))!;
        Assert.Equal(example["features"]!.ToJsonString(), says!["features"]!.ToJsonString());
    }

    private static JsonNode Read(string folder, string name) => JsonNode.Parse(File.ReadAllText(Path.Combine(folder, $"{name}.json")))!;

    private static (HttpMethod Method, string Address) Split(string asked) => asked.Split(' ') is [var method, var address] ? (new(method), address) : throw new ArgumentException(asked);

    private async Task Save(string? without = null, Matching? matching = null)
    {
        var settings = new { matching, address = _seerr.Address, key = PretendedSeerr.Key, without = without is null ? [] : new[] { Guid.Parse(without) } };
        var (_, says) = await _sut.AskAs("administrator", "/everyfin/api/settings/requests", HttpMethod.Post, settings);
        Assert.Null(says!["problem"]);
    }
}
