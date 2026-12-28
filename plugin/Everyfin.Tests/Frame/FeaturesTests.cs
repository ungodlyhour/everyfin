using System.Net;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Clumsy;
using Jellyfin.Plugin.Everyfin.Echo;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.LostMember;
using Jellyfin.Plugin.Everyfin.LostMethod;
using Jellyfin.Plugin.Everyfin.LostParameter;
using Jellyfin.Plugin.Everyfin.LostService;
using Jellyfin.Plugin.Everyfin.Slow;
using Jellyfin.Plugin.Everyfin.Worker;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Frame;

/// <summary>A server in which one feature works and every other one fails in a way of its own.</summary>
public sealed class FeaturesTests : IAsyncLifetime
{
    private const string DoesNotFit = "Does not work with this version of Jellyfin. The log says why.";

    private readonly WebServer _sut = new([
        typeof(LostParameterFeature), typeof(LostMethodFeature), typeof(LostServiceFeature), typeof(WorkerFeature), typeof(ClumsyFeature), typeof(EchoFeature),
    ]);

    public ValueTask InitializeAsync() => _sut.InitializeAsync();

    public ValueTask DisposeAsync() => _sut.DisposeAsync();

    [Fact]
    public async Task An_app_hears_which_features_there_are_for_whoever_asks()
    {
        await WaitForTheWorker();

        var (status, says) = await _sut.AskAs("kim", "/everyfin/api/about");

        Assert.Equal(HttpStatusCode.OK, status);
        Assert.Equal(
            """
            {"lost-parameter":{"on":false,"v":[1]},"lost-method":{"on":false,"v":[1]},"lost-service":{"on":false,"v":[1]},"worker":{"on":false,"v":[1]},"clumsy":{"on":false,"v":[1,2]},"echo":{"on":true,"word":"Hello","v":[1]}}
            """,
            says!["features"]!.ToJsonString());
    }

    [Fact]
    public async Task The_page_says_why_one_is_off()
    {
        await WaitForTheWorker();

        var (status, says) = await _sut.AskAs("administrator", "/everyfin/api/settings");

        Assert.Equal(HttpStatusCode.OK, status);
        var problems = says!["features"]!.AsObject().ToDictionary(one => one.Key, one => (string?)one.Value!["problem"]);
        Assert.Equal(
            new()
            {
                ["lost-parameter"] = DoesNotFit,
                ["lost-method"] = DoesNotFit,
                ["lost-service"] = DoesNotFit,
                ["worker"] = "Stopped because of an error, until Jellyfin starts again. The log says more.",
                ["clumsy"] = "Its settings cannot be shown. The log says why.",
                ["echo"] = null,
            },
            problems);
        Assert.Equal("""{"settings":{"word":"Hello","times":1,"isLoud":false},"state":"0 answers looked at."}""", says["features"]!["echo"]!.ToJsonString());
    }

    [Fact]
    public async Task The_log_names_what_is_missing()
    {
        await WaitForTheWorker();

        Assert.Contains(_sut.Log.Lines, line => line.StartsWith("lost-parameter of Everyfin has failed", StringComparison.Ordinal) && line.Contains("'Gone,", StringComparison.Ordinal));
        Assert.Contains(_sut.Log.Lines, line => line.StartsWith("lost-method of Everyfin has failed", StringComparison.Ordinal) && line.Contains("'Gone,", StringComparison.Ordinal));
        Assert.Contains(_sut.Log.Lines, line => line.StartsWith("lost-service of Everyfin has failed", StringComparison.Ordinal) && line.Contains("IDisposable", StringComparison.Ordinal));
        Assert.Contains("worker of Everyfin has failed. The server and the rest of Everyfin go on: The work has failed", _sut.Log.Lines);
    }

    [Theory]
    [InlineData("lost-method/1/count")]
    [InlineData("worker/1/anything")]
    [InlineData("nobody/1/word")]
    [InlineData("echo/2/word")]
    [InlineData("echo/1")]
    [InlineData("echo/1/word/more")]
    [InlineData("echo")]
    [InlineData("echo/1/said")]
    public async Task What_is_off_or_unknown_is_not_there(string address) =>
        Assert.Equal((HttpStatusCode.NotFound, null), await _sut.AskAs("kim", $"/everyfin/api/{address}"));

    [Fact]
    public async Task An_answer_that_fails_is_no_server_that_is_away()
    {
        var (status, says) = await _sut.AskAs("kim", "/everyfin/api/clumsy/1/fails");

        Assert.Equal(HttpStatusCode.FailedDependency, status);
        Assert.Equal("""{"state":"failed"}""", says!.ToJsonString());
    }

    [Fact]
    public async Task An_answer_that_fails_halfway_is_cut_off()
    {
        await Assert.ThrowsAsync<HttpRequestException>(() => _sut.AskAs("kim", "/everyfin/api/clumsy/1/breaks"));

        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs("kim", "/everyfin/api/echo/1/word")).Status);
    }

    [Fact]
    public async Task Jellyfin_and_the_web_app_answer_whatever_a_feature_throws()
    {
        await WaitForTheWorker();
        foreach (var headers in new[] { [], new[] { "X-Clumsy-Later: yes" }, ["X-Echo: look"] })
        {
            using var jellyfin = await _sut.Ask("/jellyfin", headers);
            using var web = await _sut.Ask("/everyfin/", headers);

            Assert.Equal((HttpStatusCode.OK, HttpStatusCode.OK), (jellyfin.StatusCode, web.StatusCode));
        }

        Assert.Contains(_sut.Log.Lines, line => line.EndsWith("Cannot look", StringComparison.Ordinal));
    }

    [Fact]
    public async Task The_same_fault_is_in_the_log_once()
    {
        await _sut.AskAs("kim", "/everyfin/api/about");

        for (var i = 0; i < 3; i++)
        {
            using var answer = await _sut.Ask("/jellyfin");
        }

        Assert.Single(_sut.Log.Lines, line => line.EndsWith("Cannot look", StringComparison.Ordinal));
    }

    [Fact]
    public async Task A_feature_can_refuse_a_request_and_sees_how_the_others_ended()
    {
        await _sut.AskAs("kim", "/everyfin/api/about");

        using var refused = await _sut.Ask("/jellyfin", ["X-Echo: refuse"]);
        using var seen = await _sut.Ask("/jellyfin", ["X-Echo: look"]);
        using var other = await _sut.Ask("/jellyfin");

        Assert.Equal(HttpStatusCode.Forbidden, refused.StatusCode);
        Assert.Equal(HttpStatusCode.OK, seen.StatusCode);
        await CheckThatOneAnswerWasLookedAt();
    }

    [Fact]
    public async Task One_that_fails_after_an_answer_does_not_keep_it_from_the_others()
    {
        await _sut.AskAs("kim", "/everyfin/api/about");

        using var seen = await _sut.Ask("/jellyfin", ["X-Clumsy-Later: yes", "X-Echo: look"]);

        await CheckThatOneAnswerWasLookedAt();
        Assert.Contains(_sut.Log.Lines, line => line.EndsWith("Cannot look at the answer", StringComparison.Ordinal));
    }

    [Fact]
    public async Task A_Jellyfin_that_has_lost_everything_still_has_the_web_app()
    {
        await using var sut = new WebServer([typeof(EchoFeature)], hasLostEverything: true);
        await sut.InitializeAsync();

        using var jellyfin = await sut.Ask("/jellyfin");
        using var web = await sut.Ask("/everyfin/");

        Assert.Equal((HttpStatusCode.OK, HttpStatusCode.OK), (jellyfin.StatusCode, web.StatusCode));
        Assert.Equal("""{"echo":{"on":false,"v":[1]}}""", (await sut.AskAs("kim", "/everyfin/api/about")).Says!["features"]!.ToJsonString());
        Assert.Equal("Nothing could be deleted. The log says why.", (string?)(await sut.AskAs("administrator", "/everyfin/api/settings", HttpMethod.Delete)).Says!["problem"]);
        Assert.Contains(sut.Log.Lines, line => line.StartsWith("Everyfin cannot forget", StringComparison.Ordinal));
    }

    [Fact]
    public async Task A_part_that_a_Jellyfin_has_is_handed_to_a_feature()
    {
        await using var sut = new WebServer([typeof(LostMemberFeature)]);
        await sut.InitializeAsync();

        Assert.Equal("""{"lost-member":{"on":true,"v":[1]}}""", (await sut.AskAs("kim", "/everyfin/api/about")).Says!["features"]!.ToJsonString());
    }

    [Fact]
    public async Task Settings_that_cannot_be_read_turn_off_who_needs_them_and_are_named()
    {
        await using var sut = new WebServer([typeof(EchoFeature)]);
        Directory.CreateDirectory(sut.At("config"));
        await File.WriteAllTextAsync(sut.At("config/everyfin.json"), "{", TestContext.Current.CancellationToken);
        await sut.InitializeAsync();

        var (_, says) = await sut.AskAs("administrator", "/everyfin/api/settings");

        Assert.Equal(
            $"{sut.At("config/everyfin.json")} cannot be read. Mend it and restart Jellyfin, or delete everything.",
            (string?)says!["features"]!["echo"]!["problem"]);
    }

    [Fact]
    public async Task Settings_are_kept_and_count_at_once()
    {
        var saved = await _sut.AskAs("administrator", "/everyfin/api/settings/echo", HttpMethod.Post, new { word = "Ahoy", times = 2, isLoud = true });

        Assert.Equal((HttpStatusCode.OK, """{"problem":null}"""), (saved.Status, saved.Says!.ToJsonString()));
        Assert.Equal("Ahoy Ahoy", (string?)(await _sut.AskAs("kim", "/everyfin/api/echo/1/word")).Says!["word"]);
        Assert.Equal("Ahoy", (string?)JsonNode.Parse(await File.ReadAllTextAsync(_sut.At("config/everyfin.json"), TestContext.Current.CancellationToken))!["echo"]!["word"]);
    }

    [Theory]
    [InlineData("echo", "{\"word\":\" \",\"times\":1}", "It needs a word.")]
    [InlineData("clumsy", "{}", "Not saved: No room")]
    public async Task What_is_wrong_with_settings_is_said(string feature, string settings, string problem)
    {
        var (status, says) = await _sut.AskAs("administrator", $"/everyfin/api/settings/{feature}", HttpMethod.Post, JsonNode.Parse(settings));

        Assert.Equal((HttpStatusCode.OK, problem), (status, (string?)says!["problem"]));
        Assert.False(File.Exists(_sut.At("config/everyfin.json")));
    }

    [Fact]
    public async Task What_is_off_takes_no_settings()
    {
        Assert.Equal((HttpStatusCode.NotFound, null), await _sut.AskAs("administrator", "/everyfin/api/settings/lost-method", HttpMethod.Post, new { }));
        Assert.Equal((HttpStatusCode.NotFound, null), await _sut.AskAs("administrator", "/everyfin/api/settings/nobody", HttpMethod.Post, new { }));
        Assert.Equal((HttpStatusCode.NotFound, null), await _sut.AskAs("administrator", "/everyfin/api/settings/lost-method/test", HttpMethod.Post, new { }));
        Assert.Equal((HttpStatusCode.NotFound, null), await _sut.AskAs("administrator", "/everyfin/api/settings/nobody/test", HttpMethod.Post, new { }));
    }

    [Fact]
    public async Task A_test_that_fails_does_not_stop_the_next_one()
    {
        const string path = "/everyfin/api/settings/echo/test";
        var failed = await _sut.AskAs("administrator", path, HttpMethod.Post, new { });
        Assert.Equal("Could not test these settings. The log says why.", (string?)failed.Says!["problem"]);
        var next = await _sut.AskAs("administrator", path, HttpMethod.Post, new { word = "Ahoy" });
        Assert.Equal("Ahoy", (string?)next.Says!["answer"]);
        Assert.False(File.Exists(_sut.At("config/everyfin.json")));
    }

    [Theory]
    [InlineData("people")]
    [InlineData("people/7a1d3c526f0e4b7b9d5e0c1f2a3b4c5e")]
    public async Task Whoever_could_not_be_forgotten_is_a_day_later(string closed)
    {
        await using var sut = new WebServer([typeof(EchoFeature)]);
        new Kept(sut.Paths).SetNote("echo", new EchoNote(1), new(new("7a1d3c52-6f0e-4b7b-9d5e-0c1f2a3b4c5e")));
        var people = sut.At("data/everyfin/people");
        File.SetUnixFileMode(sut.At($"data/everyfin/{closed}"), UnixFileMode.None);
        await sut.InitializeAsync();
        await sut.AskAs("kim", "/everyfin/api/about");
        File.SetUnixFileMode(sut.At($"data/everyfin/{closed}"), UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        Assert.Single(Directory.EnumerateDirectories(people));

        sut.Clock.PassADay();

        await WaitUntil(() => !Directory.EnumerateDirectories(people).Any());
        Assert.Empty(Directory.EnumerateDirectories(people));
        Assert.Single(sut.Log.Lines, line => line.StartsWith("Everyfin cannot forget", StringComparison.Ordinal));
    }

    // A service is told only once every request is over, and Jellyfin waits for a film for half a minute.
    [Fact]
    public async Task Whoever_works_is_told_to_stop_while_somebody_still_watches()
    {
        await _sut.AskAs("kim", "/everyfin/api/about");
        using var film = await _sut.Watch();

        var stopping = _sut.Stop();

        await WaitUntil(() => File.Exists(_sut.At("data/everyfin/echo.json")));
        Assert.True(File.Exists(_sut.At("data/everyfin/echo.json")));
        Assert.False(stopping.IsCompleted);
        film.Dispose();
        await stopping;
    }

    [Fact]
    public async Task A_server_that_ends_as_it_begins_leaves_nobody_at_work()
    {
        using var start = new SlowStart();
        await using var sut = new WebServer([typeof(SlowFeature), typeof(EchoFeature)], configure: services => services.AddSingleton<IStart>(start));
        await sut.InitializeAsync();
        await start.Began.Task.WaitAsync(TimeSpan.FromSeconds(10), TestContext.Current.CancellationToken);

        var stopping = sut.Stop();
        Assert.False(stopping.IsCompleted);
        start.Continue();
        await stopping;

        Assert.True(File.Exists(sut.At("data/everyfin/echo.json")));
        Assert.Empty(sut.Log.Lines);
    }

    [Fact]
    public async Task After_deleting_everything_nothing_is_there_nor_comes_back()
    {
        await _sut.AskAs("administrator", "/everyfin/api/settings/echo", HttpMethod.Post, new { word = "Ahoy", times = 1 });
        await _sut.AskAs("kim", "/everyfin/api/echo/1/said", HttpMethod.Post, new { times = 1 });
        Directory.CreateDirectory(_sut.At("cache/everyfin/films"));
        await File.WriteAllTextAsync(_sut.At("config/network.xml"), "Jellyfin's", TestContext.Current.CancellationToken);

        var (status, says) = await _sut.AskAs("administrator", "/everyfin/api/settings", HttpMethod.Delete);

        Assert.Equal((HttpStatusCode.OK, """{"problem":null}"""), (status, says!.ToJsonString()));
        var (_, settings) = await _sut.AskAs("administrator", "/everyfin/api/settings");
        Assert.Equal("Everything was deleted. It begins anew when Jellyfin starts again.", (string?)settings!["features"]!["echo"]!["problem"]);
        Assert.Equal(DoesNotFit, (string?)settings["features"]!["lost-method"]!["problem"]);
        Assert.Equal((HttpStatusCode.NotFound, null), await _sut.AskAs("kim", "/everyfin/api/echo/1/said", HttpMethod.Post, new { times = 1 }));
        await _sut.Stop();
        Assert.Equal([_sut.At("config/network.xml")], Directory.EnumerateFileSystemEntries(_sut.At("."), "*everyfin*", SearchOption.AllDirectories)
            .Concat(Directory.EnumerateFiles(_sut.At("config"))));
    }

    // That happens when the answer is out already.
    private async Task CheckThatOneAnswerWasLookedAt()
    {
        string? state = null;
        for (var i = 0; i < 200 && state != "1 answers looked at."; i++)
        {
            await Task.Delay(50, TestContext.Current.CancellationToken);
            state = (string?)(await _sut.AskAs("administrator", "/everyfin/api/settings")).Says!["features"]!["echo"]!["state"];
        }

        Assert.Equal("1 answers looked at.", state);
    }

    // The failure is logged before the worker turns off.
    private async Task WaitForTheWorker()
    {
        var worker = await _sut.Services.GetRequiredService<Features>().Find("worker");
        Assert.NotNull(worker);
        await worker.Work.WaitAsync(TimeSpan.FromSeconds(10), TestContext.Current.CancellationToken);
        Assert.Contains(_sut.Log.Lines, line => line.StartsWith("worker", StringComparison.Ordinal));
    }

    private sealed class SlowStart : IStart, IDisposable
    {
        private readonly ManualResetEventSlim _go = new();

        public TaskCompletionSource Began { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);

        public void Wait()
        {
            Began.SetResult();
            if (!_go.Wait(TimeSpan.FromSeconds(10)))
            {
                throw new TimeoutException();
            }
        }

        public void Continue() => _go.Set();

        public void Dispose() => _go.Dispose();
    }

    private static async Task WaitUntil(Func<bool> isSo)
    {
        for (var i = 0; i < 200 && !isSo(); i++)
        {
            await Task.Delay(50, TestContext.Current.CancellationToken);
        }
    }
}
