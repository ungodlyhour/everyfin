using System.Net;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Downloads;
using Jellyfin.Plugin.Everyfin.Frame;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Downloads;

/// <summary>What apps and the page hear, over HTTP as they ask for it. Every answer is as in plugin/examples/downloads.</summary>
public sealed class DownloadsFeatureTests : IAsyncLifetime
{
    private const string Api = "/everyfin/api/downloads/1";

    private static readonly string Examples = Path.Combine(AppContext.BaseDirectory, "examples");

    private readonly Studio _jellyfin = new();
    private readonly WebServer _sut;
    private readonly Person _kim;
    private readonly PretendedFilm _film;

    public DownloadsFeatureTests()
    {
        _sut = new([typeof(Hurry.HurryFeature), typeof(HurryNights.HurryNightsFeature), typeof(DownloadsFeature)], jellyfin: _jellyfin);
        _kim = _jellyfin.AddPerson();
        _film = _jellyfin.AddFilm();
    }

    public ValueTask InitializeAsync() => _sut.InitializeAsync();

    public async ValueTask DisposeAsync()
    {
        await _sut.DisposeAsync();
        _jellyfin.Dispose();
    }

    [Fact]
    public async Task It_is_off_until_an_administrator_says_how_much_room_there_is()
    {
        Assert.Equal("""{"on":false,"state":"off","v":[1]}""", await About(_kim));
        Assert.Equal("Say how much room they may take, in GB.", await Save(room: null));
        Assert.Equal("""{"on":false,"state":"off","v":[1]}""", await About(_kim));

        Assert.Null(await Save(from: "01:00", to: "07:00", zone: "Europe/Berlin"));

        Assert.Equal(Read("about", "with-downloads")["features"]!["downloads"]!.ToJsonString(), await About(_kim));
    }

    [Theory]
    [InlineData(PermissionKind.EnableContentDownloading, false, false)]
    [InlineData(PermissionKind.EnableVideoPlaybackTranscoding, true, true)]
    public async Task Whoever_has_not_every_right_is_told_so(PermissionKind right, bool isAdministrator, bool expected)
    {
        var ben = _jellyfin.AddPerson(right);
        _jellyfin.Allow(ben, isAdministrator, PermissionKind.IsAdministrator);
        await Save();

        var about = JsonNode.Parse(await About(ben))!;

        Assert.Equal((expected, "not_for_you"), ((bool)about["on"]!, (string?)about["state"]));
    }

    [Theory]
    [InlineData(0, "01:00", "07:00", "Etc/UTC", "Say how much room they may take, in GB.")]
    [InlineData(-5, "01:00", "07:00", "Etc/UTC", "Say how much room they may take, in GB.")]
    [InlineData(50, "", "07:00", "Etc/UTC", "Say from when to when, such as 01:00 and 07:00.")]
    [InlineData(50, "01:00", "25:00", "Etc/UTC", "Say from when to when, such as 01:00 and 07:00.")]
    [InlineData(50, "01:00", "07:00", "Mars/Base", "This server does not know the time zone Mars/Base.")]
    [InlineData(50, "01:00", "07:00", null, "This server does not know the time zone .")]
    public async Task What_is_wrong_with_the_settings_is_on_the_page(int room, string from, string to, string? zone, string expected) =>
        Assert.Equal(expected, await Save(room: room, from: from, to: to, zone: zone));

    [Fact]
    public async Task What_was_set_is_there_after_a_restart()
    {
        await Save(room: 20, from: "23:00", to: "05:30", zone: "Europe/Berlin");
        await using var again = new WebServer([typeof(DownloadsFeature)], jellyfin: _jellyfin);
        await again.InitializeAsync();

        var (_, says) = await again.AskAs("administrator", "/everyfin/api/settings");

        Assert.Equal("""{"isOn":true,"room":20,"from":"23:00","to":"05:30","zone":"Europe/Berlin"}""", says!["features"]!["downloads"]!["settings"]!.ToJsonString());
    }

    // Somebody may have edited the file.
    [Fact]
    public async Task Settings_that_make_no_sense_turn_it_off()
    {
        _jellyfin.Kept.SetSettings("downloads", new DownloadsSettings(true, 20, "now", "later", "Etc/UTC"));
        await using var again = new WebServer([typeof(DownloadsFeature)], jellyfin: _jellyfin);
        await again.InitializeAsync();

        var (_, says) = await again.AskAs("administrator", "/everyfin/api/settings");

        Assert.Equal("Its settings cannot be used. Say from when to when, such as 01:00 and 07:00.", (string?)says!["features"]!["downloads"]!["problem"]);
    }

    [Fact]
    public async Task An_order_becomes_a_film()
    {
        await Save(from: "01:00", to: "07:00", zone: "Europe/Berlin");
        var order = await Same("ordered", HttpMethod.Post, "orders", Studio.NewOrderOf(_film));
        await Same("waiting", HttpMethod.Get, "orders");
        var id = (string)order["id"]!;
        Assert.Equal((HttpStatusCode.Conflict, """{"state":"waiting"}"""), await Ask(HttpMethod.Get, $"orders/{id}/file"));

        _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromHours(13));
        await UntilMade(id);

        await Same("made", HttpMethod.Get, "orders");
        var (status, headers, content) = await Load(id);
        Assert.Equal((HttpStatusCode.OK, "video/mp4", 16), (status, headers["Content-Type"], content.Length));
        Assert.Equal((HttpStatusCode.OK, """{"orders":[]}"""), await Ask(HttpMethod.Delete, $"orders/{id}"));
        Assert.Equal((HttpStatusCode.NotFound, """{"state":"unknown"}"""), await Ask(HttpMethod.Get, $"orders/{id}/file"));
        Assert.Empty(_jellyfin.Files);
    }

    [Fact]
    public async Task What_would_come_is_said_without_an_order()
    {
        await Save(from: "01:00", to: "07:00", zone: "Europe/Berlin");

        await Same("forecast", HttpMethod.Post, "forecast", Studio.NewOrderOf(_film));

        Assert.Equal((HttpStatusCode.OK, """{"orders":[]}"""), await Ask(HttpMethod.Get, "orders"));
    }

    [Fact]
    public async Task A_load_that_was_broken_off_goes_on()
    {
        await Save();
        var id = await Order();
        await UntilMade(id);
        var (_, first, whole) = await Load(id);

        var (status, headers, rest) = await Load(id, "Range: bytes=10-", $"If-Range: {first["ETag"]}");

        Assert.Equal((HttpStatusCode.PartialContent, "bytes 10-15/16", first["ETag"]), (status, headers["Content-Range"], headers["ETag"]));
        Assert.Equal(whole[10..], rest);
        Assert.Equal(HttpStatusCode.RequestedRangeNotSatisfiable, (await Load(id, "Range: bytes=16-")).Status);
        // Made anew, it is another file, so all of it comes.
        Assert.Equal((HttpStatusCode.OK, 16), await Load(id, "Range: bytes=10-", "If-Range: \"another\"") is var (code, _, content) ? (code, content.Length) : default);
    }

    [Fact]
    public async Task A_film_that_was_made_anew_is_told_from_the_one_before()
    {
        await Save();
        var id = await Order();
        await UntilMade(id);
        var first = await EditionOf(id);
        Assert.Equal(HttpStatusCode.OK, (await Ask(HttpMethod.Get, $"orders/{id}/file?edition={first}")).Status);

        // Jellyfin tidies up its cache by itself.
        Directory.Delete(_jellyfin.Jellyfin.At("cache/everyfin"), recursive: true);
        Assert.Null(await EditionOf(id));
        _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromHours(1));
        await UntilMade(id);

        var second = await EditionOf(id);
        Assert.NotEqual(first, second);
        Assert.Equal((HttpStatusCode.Conflict, """{"state":"made"}"""), await Ask(HttpMethod.Get, $"orders/{id}/file?edition={first}"));
        Assert.Equal(HttpStatusCode.OK, (await Ask(HttpMethod.Get, $"orders/{id}/file?edition={second}")).Status);
    }

    [Theory]
    [InlineData("off")]
    [InlineData("not_for_you")]
    [InlineData("gone")]
    [InlineData("changed")]
    [InlineData("impossible")]
    [InlineData("too_many")]
    [InlineData("unknown")]
    [InlineData("no_room")]
    [InlineData("failed")]
    public async Task Every_refusal_is_as_in_the_examples(string state)
    {
        await Save(from: "13:00", to: "14:00");
        var id = await Order();
        var body = Studio.NewOrderOf(_film);
        switch (state)
        {
            case "off":
                await Save(isOn: false);
                break;
            case "not_for_you":
                _jellyfin.Allow(_kim, false, PermissionKind.EnablePlaybackRemuxing);
                break;
            case "gone":
                _film.HiddenFrom.Add(_kim.Id);
                break;
            case "changed":
                _film.Replace();
                _film.Scan();
                break;
            case "impossible":
                body["codec"] = "vp9";
                break;
            case "too_many":
                for (var at = 1; at < Orders.Most; at++)
                {
                    Assert.Equal(HttpStatusCode.OK, (await AskAs($"{at}", HttpMethod.Post, "orders", body)).Status);
                }

                break;
            case "unknown":
                await Ask(HttpMethod.Delete, $"orders/{id}");
                break;
            case "no_room":
                await Save(room: 1, from: "13:00", to: "14:00");
                _film.File.RunTimeTicks *= 1000;
                id = await Order(4_000_001);
                body["bitrate"] = 4_000_001;
                break;
            default:
                _jellyfin.Tell("exit", "1");
                await Save();
                await UntilFailed(id);
                break;
        }

        foreach (var (asked, expected) in Read("downloads", "states")[state]!.AsObject())
        {
            var (method, path) = asked.Split(' ') is [var name, var address] ? (new HttpMethod(name), address.Replace("{order}", id, StringComparison.Ordinal)) : throw new ArgumentException(asked);
            var device = state == "too_many" ? "one more" : "phone";

            var (status, says) = await AskAs(device, method, path, method == HttpMethod.Post ? body : null);

            Assert.Equal((asked, (int)expected!), (asked, (int)status));
            var said = JsonNode.Parse(says)!;
            Assert.Equal(state, (string?)(path == "orders" && method == HttpMethod.Get && state != "off" ? said["orders"]!.AsArray()[^1]! : said)["state"]);
        }
    }

    [Theory]
    [InlineData("""{"source":5}""")]
    [InlineData("[]")]
    [InlineData("null")]
    public async Task What_is_no_order_is_a_bad_request(string body) =>
        Assert.Equal(HttpStatusCode.BadRequest, (await Ask(HttpMethod.Post, "orders", JsonNode.Parse(body), hasContent: true)).Status);

    [Fact]
    public async Task Turned_off_it_leaves_nothing()
    {
        await Save();
        await UntilMade(await Order());

        Assert.Null(await Save(isOn: false));

        Assert.Empty(_jellyfin.Files);
        await Save();
        Assert.Equal((HttpStatusCode.OK, """{"orders":[]}"""), await Ask(HttpMethod.Get, "orders"));
    }

    // The server may end, or a disk be full, before all orders are forgotten.
    [Fact]
    public async Task Turned_off_it_hands_out_nothing_and_forgets_later_what_it_could_not_at_once()
    {
        await Save();
        var id = await Order();
        await UntilMade(id);
        var notes = _jellyfin.Jellyfin.At($"data/everyfin/people/{_kim.Id:N}");
        File.SetUnixFileMode(notes, UnixFileMode.UserRead | UnixFileMode.UserExecute);
        try
        {
            Assert.Null(await Save(isOn: false));
            Assert.Equal((HttpStatusCode.NotFound, """{"state":"off"}"""), await Ask(HttpMethod.Get, $"orders/{id}/file"));
        }
        finally
        {
            File.SetUnixFileMode(notes, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        }

        Assert.Equal(["film"], _jellyfin.Files);
        await using var again = new WebServer([typeof(DownloadsFeature)], jellyfin: _jellyfin);
        await again.InitializeAsync();

        await Until(() => Task.FromResult(_jellyfin.Files.Length == 0));
        Assert.Empty(_jellyfin.NewOrders().GetOf(_kim, "phone"));
    }

    [Fact]
    public async Task The_page_says_how_it_stands()
    {
        Assert.Null(await GetState());
        await Save();
        await UntilMade(await Order());
        Assert.Equal("0 waiting, 1 ready. 0 GB used.", await GetState());

        _jellyfin.Tell("exit", "1");
        await UntilFailed(await Order(3_000_000));
        Assert.Equal("0 waiting, 1 ready. 0 GB used. 1 could not be made. The log says why.", await GetState());

        await Save(room: 1, from: "13:00", to: "14:00");
        _film.File.RunTimeTicks *= 1000;
        await Order(2_000_000);
        Assert.Equal("1 waiting, 1 ready. 0 GB used. 1 could not be made. The log says why. There is no room for all of them.", await GetState());

        Directory.CreateSymbolicLink(_jellyfin.Jellyfin.At("data/attachments"), "/proc");
        Assert.EndsWith(" It goes on once 5 GB are free.", await GetState(), StringComparison.Ordinal);
    }

    // It looks after it by itself, also when nobody orders anything any more.
    [Fact]
    public async Task What_nobody_has_fetched_is_gone_after_two_weeks()
    {
        await Save();
        await UntilMade(await Order());

        _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromDays(14) + TimeSpan.FromHours(1));

        await Until(() => Task.FromResult(_jellyfin.Files.Length == 0));
        Assert.Equal("""{"orders":[]}""", (await Ask(HttpMethod.Get, "orders")).Says);
    }

    private static JsonNode Read(string folder, string name) => JsonNode.Parse(File.ReadAllText(Path.Combine(Examples, folder, $"{name}.json")))!;

    private static async Task Until(Func<Task<bool>> isSo)
    {
        for (var left = 500; !await isSo(); left--)
        {
            Assert.True(left > 0, "Waited too long");
            await Task.Delay(20, TestContext.Current.CancellationToken);
        }
    }

    /// <summary>What an app gets for this is as in the example, but for the numbers that are other ones each time.</summary>
    private async Task<JsonNode> Same(string example, HttpMethod method, string path, JsonNode? body = null)
    {
        var expected = Read("downloads", example);
        Assert.Equal((string?)expected["asked"], $"{method} /{path}");
        if (body is not null)
        {
            Assert.Equal(Hide(expected["with"]!), Hide(body));
        }

        var (status, says) = await Ask(method, path, body);

        Assert.Equal((int)expected["status"]!, (int)status);
        Assert.Equal(Hide(expected["says"]!), Hide(JsonNode.Parse(says)!));
        return JsonNode.Parse(says)!;
    }

    private static string Hide(JsonNode content)
    {
        var copy = content.DeepClone();
        foreach (var part in copy["orders"]?.AsArray().OfType<JsonObject>() ?? [copy.AsObject()])
        {
            part.Remove("id");
            part.Remove("source");
            if (part.ContainsKey("edition"))
            {
                part["edition"] = "";
            }
        }

        return copy.ToJsonString();
    }

    private Task<(HttpStatusCode Status, string Says)> Ask(HttpMethod method, string path, JsonNode? body = null, bool hasContent = false) => AskAs("phone", method, path, body, hasContent);

    private async Task<(HttpStatusCode Status, string Says)> AskAs(string device, HttpMethod method, string path, JsonNode? body = null, bool hasContent = false)
    {
        using var answer = await _sut.Ask($"{Api}/{path}", [$"X-Who: {_kim.Id:N}", $"X-Device: {device}"], method, hasContent && body is null ? JsonDocument.Parse("null").RootElement : body);
        return (answer.StatusCode, await answer.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
    }

    private async Task<(HttpStatusCode Status, Dictionary<string, string> Headers, byte[] Content)> Load(string order, params string[] headers)
    {
        using var answer = await _sut.Ask($"{Api}/orders/{order}/file", [$"X-Who: {_kim.Id:N}", "X-Device: phone", .. headers]);
        var all = answer.Headers.Concat(answer.Content.Headers).ToDictionary(header => header.Key, header => string.Join(", ", header.Value));
        return (answer.StatusCode, all, await answer.Content.ReadAsByteArrayAsync(TestContext.Current.CancellationToken));
    }

    private async Task<string> Order(int bitrate = 4_000_000)
    {
        var order = Studio.NewOrderOf(_film);
        order["bitrate"] = bitrate;
        return (string)JsonNode.Parse((await Ask(HttpMethod.Post, "orders", order)).Says)!["id"]!;
    }

    private async Task<string?> StateOf(string order) => (string?)(await Find(order))["state"];

    private async Task<string?> EditionOf(string order) => (string?)(await Find(order))["edition"];

    private async Task<JsonNode> Find(string order) =>
        JsonNode.Parse((await Ask(HttpMethod.Get, "orders")).Says)!["orders"]!.AsArray().Single(one => (string?)one!["id"] == order)!;

    private Task UntilMade(string order) => Until(async () => await StateOf(order) == "made");

    private Task UntilFailed(string order) => Until(async () =>
    {
        // It is not tried again at once.
        _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromSeconds(1));
        return await StateOf(order) == "failed";
    });

    private async Task<string> About(Person person) => (await _sut.AskAs($"{person.Id:N}", "/everyfin/api/about")).Says!["features"]!["downloads"]!.ToJsonString();

    private async Task<string?> GetState() => (string?)(await _sut.AskAs("administrator", "/everyfin/api/settings")).Says!["features"]!["downloads"]!["state"];

    private async Task<string?> Save(bool isOn = true, int? room = 50, string from = "00:00", string to = "00:00", string? zone = "Etc/UTC") =>
        (string?)(await _sut.AskAs("administrator", "/everyfin/api/settings/downloads", HttpMethod.Post, new { isOn, room, from, to, zone })).Says!["problem"];
}
