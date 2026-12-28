using System.Net;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Echo;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Frame;

public sealed class ApiControllerTests : IAsyncLifetime
{
    private readonly WebServer _sut = new([typeof(EchoFeature)]);

    public ValueTask InitializeAsync() => _sut.InitializeAsync();

    public ValueTask DisposeAsync() => _sut.DisposeAsync();

    [Fact]
    public async Task Without_a_feature_there_is_nothing_to_say()
    {
        await using var sut = new WebServer([]);
        await sut.InitializeAsync();

        CheckExample("about/without-features.json", (await sut.AskAs("kim", "/everyfin/api/about")).Says!);
        CheckExample("settings/without-features.json", (await sut.AskAs("administrator", "/everyfin/api/settings")).Says!);
    }

    [Theory]
    [InlineData("GET", "about")]
    [InlineData("GET", "settings")]
    [InlineData("POST", "settings/echo")]
    [InlineData("POST", "settings/echo/test")]
    [InlineData("DELETE", "settings")]
    [InlineData("GET", "echo/1/word")]
    [InlineData("GET", "nothing")]
    public async Task A_stranger_hears_nothing(string method, string address)
    {
        using var answer = await _sut.Ask($"/everyfin/api/{address}", method: new(method), content: method == "POST" ? new { } : null);

        Assert.Equal(HttpStatusCode.Unauthorized, answer.StatusCode);
    }

    [Theory]
    [InlineData("GET", "settings")]
    [InlineData("POST", "settings/echo")]
    [InlineData("POST", "settings/echo/test")]
    [InlineData("DELETE", "settings")]
    [InlineData("GET", "echo/1/people/7a1d3c52-6f0e-4b7b-9d5e-0c1f2a3b4c5d")]
    public async Task Only_an_administrator_may(string method, string address)
    {
        var content = method == "POST" ? new { word = "Mine" } : null;

        Assert.Equal((HttpStatusCode.Forbidden, null), await _sut.AskAs("kim", $"/everyfin/api/{address}", new(method), content));
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs("administrator", $"/everyfin/api/{address}", new(method), content)).Status);
    }

    [Fact]
    public async Task An_API_key_is_nobody_but_may_do_what_an_administrator_may()
    {
        Assert.Equal((HttpStatusCode.Forbidden, null), await _sut.AskAs("key", "/everyfin/api/about"));
        Assert.Equal((HttpStatusCode.Forbidden, null), await _sut.AskAs("key", "/everyfin/api/echo/1/word"));
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs("key", $"/everyfin/api/echo/1/people/{WebServer.Kim}")).Status);
    }

    [Theory]
    [InlineData("GET", "about", null, "about/with-a-feature.json")]
    [InlineData("GET", "settings", null, "settings/with-a-feature.json")]
    [InlineData("GET", "echo/1/word", null, "echo/word.json")]
    [InlineData("GET", "ECHO/1/Word", null, "echo/word.json")]
    [InlineData("POST", "echo/1/said", "{\"times\":3,\"unknown\":true}", "echo/said.json")]
    public async Task An_answer_is_as_in_the_examples(string method, string address, string? content, string example)
    {
        var (status, says) = await _sut.AskAs("administrator", $"/everyfin/api/{address}", new(method), content is null ? null : JsonNode.Parse(content));

        Assert.Equal(HttpStatusCode.OK, status);
        CheckExample(example, says!);
    }

    [Theory]
    [InlineData("GET", "echo/1/people/nobody")]
    [InlineData("POST", "echo/1/said")]
    [InlineData("POST", "settings/echo")]
    [InlineData("POST", "settings/echo/test")]
    public async Task What_makes_no_sense_is_refused(string method, string address)
    {
        using var answer = await _sut.Ask($"/everyfin/api/{address}", ["X-Who: administrator"], new(method));

        // Without a content it is not even JSON.
        Assert.Contains(answer.StatusCode, new[] { HttpStatusCode.BadRequest, HttpStatusCode.UnsupportedMediaType });
    }

    [Fact]
    public async Task No_answer_is_kept_on_the_way()
    {
        using var about = await _sut.Ask("/everyfin/api/about", ["X-Who: kim"]);
        using var word = await _sut.Ask("/everyfin/api/echo/1/word", ["X-Who: kim"]);

        Assert.True(about.Headers.CacheControl!.NoStore);
        Assert.True(word.Headers.CacheControl!.NoStore);
    }

    // Only the version is another one with each build.
    private static void CheckExample(string name, JsonNode says)
    {
        var example = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "examples", name)))!;
        if (example["plugin"] is not null)
        {
            Assert.Matches(@"^\d+\.\d+", (string?)says["plugin"]);
            says["plugin"] = example["plugin"]!.DeepClone();
        }

        Assert.True(JsonNode.DeepEquals(example, says), $"{name} is {example.ToJsonString()}, and the answer {says.ToJsonString()}");
    }
}
