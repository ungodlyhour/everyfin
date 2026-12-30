using System.IO.Compression;
using System.IO.Pipelines;
using System.Net;
using System.Security.Claims;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Debug;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Tests.Subtitles;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Debug;

public sealed class DebugTests : IAsyncLifetime
{
    private const string Path = "/everyfin/api/debug/1/";
    private const string Admin = "administrator";
    private readonly Cinema _cinema = new();
    private readonly Guid _stream = Guid.NewGuid();
    private readonly string _token;
    private readonly string _kim;
    private WebServer _server;
    private StandingClock Clock => _cinema.Jellyfin.Clock;

    public DebugTests()
    {
        _server = Make();
        _kim = _server.AddAccount("Kim");
        _cinema.People.Add(Guid.Parse(_kim), _server.Accounts[Guid.Parse(_kim)]);
        _token = _cinema.Jellyfin.SignIn(Guid.Parse(_kim), WebServer.Device, "../../ bad: name");
    }

    private WebServer Make() => new([typeof(DebugFeature)], jellyfin: _cinema);

    public ValueTask InitializeAsync() => _server.InitializeAsync();

    public async ValueTask DisposeAsync()
    {
        await _server.DisposeAsync();
        _cinema.Dispose();
    }

    private async Task Restart()
    {
        await _server.DisposeAsync();
        _server = Make();
        await _server.InitializeAsync();
    }

    private async Task<JsonNode> Ask(string path, HttpMethod? method = null, object? body = null)
    {
        var (status, answer) = await _server.AskAs(Admin, Path + path, method, body);
        Assert.True(status == HttpStatusCode.OK, $"{status}\n{string.Join('\n', _server.Log.Lines)}");
        return answer!;
    }

    private async Task<JsonNode> Offer(string person) =>
        (await _server.AskAs(person, "/everyfin/api/about")).Says!["features"]!["debug"]!;

    private async Task<Guid> Start(int hours = 24)
    {
        await Ask("start", HttpMethod.Post, new { hours, selected = new[] { Guid.Parse(_kim) } });
        return Guid.Parse((string)(await Offer(_kim))["period"]!);
    }

    private Task<(HttpStatusCode Status, JsonNode? Says)> Send(Guid period, int number, string text, string? token = null, bool off = false) =>
        _server.AskAs(_kim, Path + "batch", HttpMethod.Post, new { period, stream = _stream, number, text, off, device = "elsewhere" },
            [$"X-Token: {token ?? _token}"]);

    private async Task<string> Download()
    {
        using var answer = await _server.Ask(Path + "download", ["X-Who: administrator"]);
        Assert.Equal("application/zip", answer.Content.Headers.ContentType!.MediaType);
        using var zip = new ZipArchive(await answer.Content.ReadAsStreamAsync(TestContext.Current.CancellationToken));
        var entry = Assert.Single(zip.Entries, entry => entry.FullName != "devices.json");
        Assert.Matches("^device-[0-9a-f]{32}[.]txt$", entry.FullName);
        using var reader = new StreamReader(entry.Open());
        return await reader.ReadToEndAsync(TestContext.Current.CancellationToken);
    }

    [Theory]
    [InlineData("GET", "status")]
    [InlineData("GET", "download")]
    [InlineData("POST", "start")]
    [InlineData("POST", "stop")]
    [InlineData("DELETE", "reports")]
    public async Task Only_administrators_may_use_the_page(string method, string path)
    {
        Assert.Equal(HttpStatusCode.Unauthorized, (await _server.Ask(Path + path, method: new(method))).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await _server.AskAs(_kim, Path + path, new(method))).Status);
    }

    [Fact]
    public async Task The_examples_match_the_offer_and_the_page()
    {
        var example = System.IO.Path.Combine(AppContext.BaseDirectory, "examples");
        var about = JsonNode.Parse(File.ReadAllText(System.IO.Path.Combine(example, "about", "with-debug.json")))!["features"]!["debug"]!;
        var status = JsonNode.Parse(File.ReadAllText(System.IO.Path.Combine(example, "debug", "status.json")))!;
        var start = await Ask("start", HttpMethod.Post, new { hours = 24 });
        var offer = await Offer(_kim);
        Assert.Equal(Clock.GetUtcNow().AddDays(1), DateTimeOffset.Parse((string)offer["until"]!, System.Globalization.CultureInfo.InvariantCulture));
        about["period"] = (string)offer["period"]!;
        about["until"] = (string)start["until"]!;
        Assert.True(JsonNode.DeepEquals(about, offer));
        var receipt = await Send(Guid.Parse((string)offer["period"]!), 1, "Everyfin on TV\n");
        Assert.True(JsonNode.DeepEquals(JsonNode.Parse(File.ReadAllText(System.IO.Path.Combine(example, "debug", "accepted.json"))), receipt.Says));
        status["people"]![0]!["id"] = Guid.Parse(_kim).ToString("D");
        status["until"] = (string)start["until"]!;
        status["devices"]![0]!["device"] = "../../ bad: name";
        status["devices"]![0]!["last"] = Clock.GetUtcNow();
        var listed = await Ask("status");
        status["devices"]![0]!["file"] = (string)listed["devices"]![0]!["file"]!;
        Assert.True(JsonNode.DeepEquals(status, listed));
    }

    [Fact]
    public async Task Only_their_open_apps_hear_of_a_change()
    {
        var server = _cinema.Jellyfin;
        var person = Guid.Parse(_kim);
        server.Open(person, "tv").Client = "Everyfin";
        server.Open(person, "phone").Client = "Everyfin";
        server.Open(person, "car").Client = "Everyfin video";
        server.Open(person, "web").Client = "Jellyfin Web";
        server.Open(Guid.NewGuid(), "other").Client = "Everyfin";

        await Start();
        Assert.Equal([("tv", "debug"), ("phone", "debug"), ("car", "debug")], server.Sent);
        server.Sent.Clear();
        await Ask("stop", HttpMethod.Post);
        Assert.Equal([("tv", "debug"), ("phone", "debug"), ("car", "debug")], server.Sent);
        server.Sent.Clear();
        await Start();
        server.Sent.Clear();
        await Ask("reports", HttpMethod.Delete);
        Assert.Equal([("tv", "debug"), ("phone", "debug"), ("car", "debug")], server.Sent);
        server.Sent.Clear();
        await Ask("start", HttpMethod.Post, new { hours = 24 });
        Assert.Equal([("tv", "debug"), ("phone", "debug"), ("car", "debug"), ("other", "debug")], server.Sent);
    }

    [Fact]
    public async Task Only_the_chosen_person_from_the_device_of_their_sign_in_can_send()
    {
        Assert.Equal(HttpStatusCode.NotFound, (await Send(Guid.NewGuid(), 1, "early")).Status);
        Assert.Equal(HttpStatusCode.BadRequest, (await _server.AskAs(Admin, Path + "start", HttpMethod.Post, new { hours = 2 })).Status);
        var period = await Start();
        Assert.False((bool)(await Offer(Admin))["on"]!);
        var token = _cinema.Jellyfin.SignIn(WebServer.Kim, WebServer.Device);
        var batch = new { period, stream = _stream, number = 1, text = "other" };
        Assert.Equal(HttpStatusCode.NotFound, (await _server.AskAs(Admin, Path + "batch", HttpMethod.Post, batch, [$"X-Token: {token}"])).Status);
        Assert.Equal(HttpStatusCode.Forbidden, (await _server.AskAs("key", Path + "batch", HttpMethod.Post, batch)).Status);
        Assert.Equal(HttpStatusCode.Forbidden, (await Send(period, 1, "other", token)).Status);
        var phone = _cinema.Jellyfin.SignIn(Guid.Parse(_kim), "phone");
        Assert.Equal(HttpStatusCode.Forbidden, (await Send(period, 1, "phone", phone)).Status);
        Assert.Equal(HttpStatusCode.OK, (await Send(period, 1, "yes")).Status);
        Assert.Equal(HttpStatusCode.OK, (await Send(period, 2, "", off: true)).Status);
        Assert.False((bool)(await Offer(_kim))["on"]!);
        Assert.Equal(HttpStatusCode.NotFound, (await Send(period, 2, "late")).Status);
        var row = Assert.Single((await Ask("status"))["devices"]!.AsArray())!;
        Assert.Equal(("Kim", "../../ bad: name", "1.0", true), ((string?)row["person"], (string?)row["device"], (string?)row["version"], (bool)row["off"]!));
        Assert.Equal("yes", await Download());
    }

    [Theory]
    [InlineData("stop")]
    [InlineData("reports")]
    [InlineData("expiry")]
    public async Task Turning_back_the_clock_never_reopens_a_collection(string how)
    {
        var period = await Start(1);
        if (how == "expiry")
        {
            Clock.Pass(TimeSpan.FromHours(1));
            Assert.False((bool)(await Offer(_kim))["on"]!);
        }
        else
        {
            await Ask(how, how == "stop" ? HttpMethod.Post : HttpMethod.Delete);
        }

        Clock.PutBack = TimeSpan.FromMinutes(5);
        await Restart();
        Assert.False((bool)(await Offer(Admin))["on"]!);
        Assert.False((bool)(await Offer(_kim))["on"]!);
        Assert.Equal(HttpStatusCode.NotFound, (await Send(period, 1, "late")).Status);
    }

    [Fact]
    public async Task An_hour_runs_out_even_if_the_server_clock_loses_time()
    {
        var period = await Start(1);
        Clock.PutBack = TimeSpan.FromHours(1);
        Clock.Pass(TimeSpan.FromMinutes(59));
        Assert.Equal(60000, (long)(await Offer(_kim))["remainingMs"]!);
        Clock.Pass(TimeSpan.FromMinutes(1));
        Assert.Equal(HttpStatusCode.NotFound, (await Send(period, 1, "late")).Status);
    }

    [Fact]
    public async Task A_retry_after_a_restart_counts_once_and_the_end_and_the_week_survive_too()
    {
        var period = await Start(1);
        await Send(period, 1, "head\n");
        await Send(period, 2, "two\n");
        await Restart();
        await Send(period, 2, "twice");
        await Send(period, 3, "three\n");
        Clock.Pass(TimeSpan.FromHours(1));
        Assert.False((bool)(await Offer(_kim))["on"]!);
        Assert.Equal(HttpStatusCode.NotFound, (await Send(period, 4, "late")).Status);
        await Restart();
        Assert.Equal("head\ntwo\nthree\n", await Download());
        Clock.Pass(TimeSpan.FromDays(7));
        Assert.Empty((await Ask("status"))["devices"]!.AsArray());
        Assert.Empty(Directory.EnumerateFiles(_cinema.Jellyfin.At("data"), "debug-*.txt", SearchOption.AllDirectories));
    }

    [Fact]
    public async Task Stop_now_keeps_the_report_but_delete_leaves_nothing()
    {
        var period = await Start(168);
        await Send(period, 1, "first\n");
        await Ask("stop", HttpMethod.Post);
        await Restart();
        Assert.False((bool)(await Offer(_kim))["on"]!);
        Assert.Equal("first\n", await Download());
        var again = await Start();
        Assert.Equal(HttpStatusCode.NotFound, (await Send(period, 2, "late")).Status);
        await Send(again, 1, "second");
        Assert.Equal("first\nsecond", await Download());
        await Ask("reports", HttpMethod.Delete);
        await Restart();
        Assert.Empty((await Ask("status"))["devices"]!.AsArray());
        Assert.Equal(HttpStatusCode.NotFound, (await Send(again, 2, "late")).Status);
    }

    [Fact]
    public async Task A_first_batch_still_arriving_when_everything_is_deleted_leaves_no_file()
    {
        var period = await Start();
        var features = _server.Services.GetRequiredService<Features>();
        var debug = (await features.Find("debug"))!;
        var pipe = new Pipe();
        var context = new DefaultHttpContext
        {
            RequestServices = _server.Services,
            User = new ClaimsPrincipal(new ClaimsIdentity([
                new Claim("Jellyfin-UserId", _kim),
                new Claim("Jellyfin-DeviceId", WebServer.Device),
                new Claim("Jellyfin-Token", _token),
            ])),
        };
        context.Request.ContentType = "application/json";
        context.Request.Body = pipe.Reader.AsStream();
        var receiving = debug.Answer(debug.Find("POST", "1/batch", context)!, context);
        Assert.False(receiving.IsCompleted);

        Assert.Null(await features.DeleteEverything());
        var batch = new { period, stream = _stream, number = 1, text = "too late" };
        await pipe.Writer.WriteAsync(JsonSerializer.SerializeToUtf8Bytes(batch), TestContext.Current.CancellationToken);
        await pipe.Writer.CompleteAsync();
        await receiving;
        Assert.False(Directory.Exists(_cinema.Kept.FolderOf(Guid.Parse(_kim))));
        Assert.Equal(404, context.Response.StatusCode);
    }

    [Fact]
    public async Task The_next_cleanup_tries_again_after_a_note_could_not_be_written()
    {
        var period = await Start();
        await Send(period, 1, "head");
        await Ask("stop", HttpMethod.Post);
        var folder = _cinema.Kept.FolderOf(Guid.Parse(_kim));
        var barrier = Directory.CreateDirectory(System.IO.Path.Combine(folder, "debug.json.new"));
        Clock.Pass(TimeSpan.FromDays(7));
        Assert.Empty((await Ask("status"))["devices"]!.AsArray());
        Assert.True(_server.Log.Warnings > 0);
        barrier.Delete();
        Clock.Pass(TimeSpan.FromMinutes(1));
        Assert.Empty((await Ask("status"))["devices"]!.AsArray());
        Assert.Empty(Directory.EnumerateFiles(folder, "debug-*.txt"));
        await Ask("reports", HttpMethod.Delete);
    }

    [Fact]
    public async Task A_stop_interrupted_before_the_persons_note_still_starts_the_week()
    {
        var period = await Start(168);
        await Send(period, 1, "head");
        var file = System.IO.Path.Combine(_cinema.Kept.FolderOf(Guid.Parse(_kim)), "debug.json");
        var before = File.ReadAllBytes(file);
        await Ask("stop", HttpMethod.Post);
        File.WriteAllBytes(file, before);
        await Restart();
        await Start();
        Clock.Pass(TimeSpan.FromDays(7));
        Assert.Empty((await Ask("status"))["devices"]!.AsArray());
        Assert.Empty(Directory.EnumerateFiles(_cinema.Jellyfin.At("data"), "debug-*.txt", SearchOption.AllDirectories));
    }

    [Fact]
    public async Task Different_devices_have_separate_safe_names_and_an_early_stop_starts_the_week()
    {
        var period = await Start(168);
        var phone = _cinema.Jellyfin.SignIn(Guid.Parse(_kim), "phone", "../../ bad: name");
        await Send(period, 1, "tv");
        var tv = (string)(await Ask("status"))["devices"]![0]!["file"]!;
        var batch = new { period, stream = _stream, number = 1, text = "phone" };
        await _server.AskAs(_kim, Path + "batch", HttpMethod.Post, batch, ["X-Device: phone", $"X-Token: {phone}"]);
        await Ask("stop", HttpMethod.Post);
        var devices = (await Ask("status"))["devices"]!.AsArray();
        Assert.Equal(tv, (string)devices[1]!["file"]!);
        using var answer = await _server.Ask(Path + "download", ["X-Who: administrator"]);
        using var zip = new ZipArchive(await answer.Content.ReadAsStreamAsync(TestContext.Current.CancellationToken));
        Assert.Equal(3, zip.Entries.Count);
        Assert.Equal(2, zip.GetEntry(tv)!.Length);
        Assert.Equal(5, zip.GetEntry((string)devices[0]!["file"]!)!.Length);
        using var list = zip.GetEntry("devices.json")!.Open();
        Assert.True(JsonNode.DeepEquals(devices, JsonNode.Parse(list)));
        await Restart();
        Clock.Pass(TimeSpan.FromDays(7));
        Assert.Empty((await Ask("status"))["devices"]!.AsArray());
    }

    [Fact]
    public void The_server_takes_at_most_a_hundred_megabytes_across_everybody()
    {
        using var storage = new Inside();
        var reports = new Reports(new Kept(storage.Paths));
        var batch = new Batch(Guid.NewGuid(), _stream, 1, new string('a', 200000), false);
        var now = Clock.GetUtcNow();
        for (var device = 0; device < 21; device++)
        {
            var person = new Person(Guid.NewGuid()) { Device = "tv" };
            for (var number = 1; number <= 26; number++)
            {
                var accepted = reports.Add(person, "TV", "1", batch with { Number = number }, now, now.AddHours(1));
                Assert.Equal(device < 20 || number <= 4, accepted);
            }
        }
    }

    [Fact]
    public async Task Only_bytes_with_a_receipt_survive_a_crash()
    {
        var period = await Start();
        await Send(period, 1, "head");
        await Send(period, 2, "before");
        var folder = _cinema.Kept.FolderOf(Guid.Parse(_kim));
        var file = Directory.EnumerateFiles(folder, "debug-*.txt").Single(path => new FileInfo(path).Length == 6);
        var extra = System.IO.Path.Combine(folder, $"debug-{Guid.NewGuid():N}.txt");
        await File.AppendAllTextAsync(file, "unfinished", TestContext.Current.CancellationToken);
        await File.WriteAllTextAsync(extra, "unfinished", TestContext.Current.CancellationToken);
        await Restart();
        await Send(period, 3, "after");
        Assert.Equal("headbeforeafter", await Download());
        Assert.False(File.Exists(extra));
    }

    [Fact]
    public async Task Limits_count_bytes_and_the_head_stays()
    {
        var period = await Start();
        Assert.Equal(HttpStatusCode.BadRequest, (await Send(period, 1, new string('a', 200001))).Status);
        Assert.Equal(HttpStatusCode.BadRequest, (await Send(period, 1, new string('界', 150000))).Status);
        await Send(period, 1, "head\n");
        for (var number = 2; number <= 30; number++)
        {
            Assert.Equal("ok", (string?)(await Send(period, number, $"line {number}\n" + new string('a', 199900))).Says!["state"]);
        }

        var text = await Download();
        Assert.StartsWith("head\n", text, StringComparison.Ordinal);
        Assert.DoesNotContain("line 2\n", text, StringComparison.Ordinal);
        Assert.Contains("line 30\n", text, StringComparison.Ordinal);
        Assert.InRange(text.Length, 4500000, 5 * 1024 * 1024);
    }
}
