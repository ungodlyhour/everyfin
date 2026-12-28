using System.Net;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Data;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Hurry;
using Jellyfin.Plugin.Everyfin.Limits;
using Jellyfin.Plugin.Everyfin.Tests.Subtitles;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Limits;

/// <summary>The one device on which somebody with a limit takes films along, and what it counts by itself.</summary>
public sealed class AwayTests : IAsyncLifetime
{
    private const string Limits = "/everyfin/api/limits/1";
    private const string Administrator = "administrator";
    private const string Tablet = "tablet-1";
    private const string Phone = "phone-1";
    private const string Today = "2026-12-27";
    private const string Tomorrow = "2026-12-28";

    private static readonly int[] InBerlin = [60, 60, 60, 120, 120, 120, 120, 120, 120, 120, 60, 60];

    private readonly Cinema _jellyfin = new();
    private readonly Dictionary<string, string> _tokens = [];
    private readonly WebServer _sut;
    private readonly string _kim;

    public AwayTests()
    {
        _sut = NewServer();
        _kim = $"{AddAccount("Kim"):N}";
        _tokens[Tablet] = _jellyfin.Jellyfin.SignIn(Guid.Parse(_kim), Tablet, "Kim's tablet");
        _tokens[Phone] = _jellyfin.Jellyfin.SignIn(Guid.Parse(_kim), Phone, "Old phone");
    }

    public ValueTask InitializeAsync() => _sut.InitializeAsync();

    public async ValueTask DisposeAsync()
    {
        await _sut.DisposeAsync();
        _jellyfin.Dispose();
    }

    // The app has the same examples in its tests.
    [Fact]
    public async Task The_one_device_hears_by_what_it_counts()
    {
        await SetLimit(new { minutes = 120, days = new { sat = 180 }, rev = "", offsets = InBerlin });
        await Report(Tablet);
        await Name(Tablet);
        await WatchAtHome(72);

        var (status, says) = await Report(Tablet, Read("away-report"));

        Assert.Equal(HttpStatusCode.OK, status);
        Assert.Equal(Read("away").ToJsonString(), says!.ToJsonString());
        Assert.Equal(Read("away-elsewhere").ToJsonString(), (await Report(Phone)).Says!.ToJsonString());
    }

    [Fact]
    public async Task An_app_of_0_5_0_asks_only_for_its_minutes_and_sees_the_same_time()
    {
        await GiveATablet();
        await Tell((Today, 4320));
        var about = (await _sut.AskAs(_kim, "/everyfin/api/about")).Says!["features"]!["limits"]!;
        Assert.Equal((120, 1), ((int)about["minutes"]!, (int)about["v"]![0]!));
        var answer = await _sut.AskAs(_kim, $"{Limits}/me");
        Assert.Equal(Read("me").ToJsonString(), answer.Says!.ToJsonString());
    }

    [Fact]
    public async Task Without_a_limit_there_is_nothing_to_count()
    {
        var (status, says) = await Report(Tablet, Read("away-report"));

        Assert.Equal((HttpStatusCode.OK, """{"state":"off","minutes":null,"left":null,"next":null,"away":null}"""), (status, says!.ToJsonString()));
    }

    [Fact]
    public async Task What_could_not_be_written_down_is_not_acknowledged()
    {
        await GiveATablet();
        var path = _jellyfin.Jellyfin.At($"data/everyfin/people/{_kim}/limits.json");
        Directory.CreateDirectory(path);
        var report = Stretches(Watch(Today, 600));

        Assert.Equal(HttpStatusCode.FailedDependency, (await Report(Tablet, report)).Status);
        Directory.Delete(path);
        Assert.Equal(6600, (int)(await Report(Tablet, report)).Says!["left"]!);
        Assert.True(File.Exists(path));
    }

    [Fact]
    public async Task A_lost_answer_can_be_retried_after_the_limit_returns()
    {
        await GiveATablet();
        await Tell((Today, 600));
        await SetLimit(new { rev = "120@tablet-1" });
        await Report(Tablet, Stretches(Watch(Today, 1800)));
        await SetLimit(new { minutes = 120, rev = "" });
        Assert.Equal(6600, await Tell((Today, 600)));
    }

    [Fact]
    public async Task The_stretches_expire_even_when_the_limit_does_not_return()
    {
        await GiveATablet();
        await Tell((Today, 600));
        await SetLimit(new { rev = "120@tablet-1" });
        var path = _jellyfin.Jellyfin.At($"data/everyfin/people/{_kim}/limits.json");
        async Task<string?> Kept() => JsonSerializer.Deserialize<LimitsNote>(await File.ReadAllTextAsync(path, TestContext.Current.CancellationToken), JsonSerializerOptions.Web)!.Watched;

        Assert.NotNull(await Kept());
        _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromDays(29));
        await PassADay();
        Assert.Null(await Kept());
    }

    [Fact]
    public async Task The_plan_says_which_moments_were_counted_while_the_tablet_asked()
    {
        await GiveATablet();
        await Tell((Today, 30));
        var answer = (await Report(Tablet, Stretches(Watch(Today, 10)))).Says!;
        var covered = Assert.Single(answer["away"]!["covered"]!.AsArray())!;
        Assert.Equal(("2026-12-27T03:00:10Z", "2026-12-27T03:00:30Z"), ((string)covered["from"]!, (string)covered["to"]!));
    }

    [Fact]
    public async Task What_was_watched_counts_once_however_often_it_is_told()
    {
        await GiveATablet();

        Assert.Equal(6600, await Tell((Today, 600)));
        Assert.Equal(6600, await Tell((Today, 600)));
        Assert.Equal(6000, await Tell((Today, 1200)));

        // It comes late, from before.
        Assert.Equal(6000, await Tell((Today, 600)));
        Assert.Equal(6000, (int)(await FindKim())["today"]!["left"]!);
        Assert.Equal(1200, (int)(await FindKim())["today"]!["used"]!);
    }

    [Fact]
    public async Task A_device_that_begins_anew_counts_beside_what_it_had()
    {
        await GiveATablet();
        await Tell((Today, 600));

        Assert.Equal(6300, (int)(await Report(Tablet, Stretches(Watch(Today, 300, at: 600)))).Says!["left"]!);
    }

    [Fact]
    public async Task What_was_watched_on_a_day_that_is_over_costs_nothing_today()
    {
        await GiveATablet();
        await PassADay();

        Assert.Equal(7200, await Tell((Today, 3600)));
        Assert.Equal(6600, await Tell((Today, 3600), (Tomorrow, 600)));
    }

    // Its clock was put forward, so it had the time of a day that is still to come.
    [Fact]
    public async Task What_was_watched_too_soon_is_missing_on_its_day()
    {
        await GiveATablet();

        var says = (await Report(Tablet, Stretches(Watch(Tomorrow, 3600)))).Says!;
        Assert.Equal((7200, 3600), ((int)says["left"]!, (int)says["away"]!["days"]![1]!["left"]!));

        await PassADay();
        Assert.Equal(3600, (int)(await FindKim())["today"]!["left"]!);
        Assert.Equal(3600, await Tell((Tomorrow, 3600)));
        Assert.Equal(3000, await Tell((Tomorrow, 4200)));
    }

    [Fact]
    public async Task It_is_still_known_after_a_restart()
    {
        await GiveATablet();
        await Tell((Today, 600), (Tomorrow, 900));

        await using var again = NewServer();
        await again.InitializeAsync();
        var says = (await Report(Tablet, Stretches(Watch(Today, 600), Watch(Tomorrow, 900)), again)).Says!;

        Assert.Equal((6600, 6300), ((int)says["left"]!, (int)says["away"]!["days"]![1]!["left"]!));
    }

    [Fact]
    public async Task Overlapping_parts_from_different_devices_cost_their_union()
    {
        await GiveATablet();
        await Tell((Today, 600));
        var more = Stretches(Watch(Today, 600, at: 300));
        Assert.Equal(6300, (int)(await Report(Phone, more)).Says!["left"]!);
    }

    [Fact]
    public async Task A_stretch_ends_on_the_other_side_of_four()
    {
        await GiveATablet();
        var says = (await Report(Tablet, Stretches(Watch(Tomorrow, 10, at: -9)))).Says!;
        Assert.Equal((7191, 7199), ((int)says["left"]!, (int)says["away"]!["days"]![1]!["left"]!));
    }

    [Fact]
    public async Task A_reversed_stretch_is_not_acknowledged()
    {
        await GiveATablet();
        Assert.Equal(HttpStatusCode.BadRequest, (await Report(Tablet, Stretches(Watch(Today, -1)))).Status);
    }

    [Fact]
    public async Task The_old_device_may_play_until_its_last_plan_ends_or_it_checks_in()
    {
        await GiveATablet();
        var until = (string)(await Report(Tablet)).Says!["away"]!["until"]!;
        await Report(Phone);
        await Name(Phone);
        Assert.NotNull((await Report(Phone)).Says!["away"]);
        Assert.Equal(until, (string?)(await FindKim())["previousUntil"]);
        await using var again = NewServer();
        await again.InitializeAsync();
        var settings = (await again.AskAs(Administrator, "/everyfin/api/settings")).Says!;
        Assert.Contains(until, settings.ToJsonString(), StringComparison.Ordinal);
        Assert.Equal(HttpStatusCode.BadRequest, (await Report(Tablet, new { })).Status);
        Assert.Equal(until, (string?)(await FindKim())["previousUntil"]);
        // The first answer never reaches the tablet.
        Assert.Null((await Report(Tablet, new { until })).Says!["away"]);
        Assert.Equal(until, (string?)(await FindKim())["previousUntil"]);
        Assert.Null((await Report(Tablet, new { until = (string?)null })).Says!["away"]);
        Assert.Null((await FindKim())["previousUntil"]);
    }

    [Fact]
    public async Task Only_whoever_counts_by_itself_can_be_chosen()
    {
        await SetLimit(new { minutes = 120, rev = "", offsets = InBerlin });
        Assert.Equal((HttpStatusCode.BadRequest, 0), ((await Name(Tablet)).Status, (await FindKim())["devices"]!.AsArray().Count));

        await Report(Tablet);
        await Report(Phone);
        _jellyfin.Jellyfin.DeviceNames[Phone] = "The blue phone";
        Assert.Equal(["Kim's tablet", "The blue phone"], (await FindKim())["devices"]!.AsArray().Select(device => (string)device!["name"]!).Order());

        Assert.Equal(HttpStatusCode.OK, (await Name(Phone)).Status);
        Assert.Equal("""{"id":"phone-1","name":"The blue phone"}""", (await FindKim())["device"]!.ToJsonString());

        // They were signed out there. It stays chosen, for when they are back.
        _jellyfin.Jellyfin.Devices.RemoveAll(device => device.DeviceId == Phone);
        Assert.Equal((Phone, 1), ((string)(await FindKim())["device"]!["id"]!, (await FindKim())["devices"]!.AsArray().Count));
        Assert.Equal(HttpStatusCode.OK, (await Name(Phone)).Status);
    }

    [Fact]
    public async Task Another_device_takes_the_place_of_the_one_before()
    {
        await GiveATablet();
        await Report(Phone);
        Assert.Equal((true, false), (await IsAway(Tablet), await IsAway(Phone)));
        Open(Tablet, Phone, "tv");

        await Name(Phone);
        Assert.Equal((false, true), (await IsAway(Tablet), await IsAway(Phone)));
        Assert.Equal([(Tablet, "Films can no longer be downloaded on this device."), (Phone, "Films can be downloaded on this device now.")], _jellyfin.Jellyfin.Sent);

        // What was watched there meanwhile counts all the same.
        var said = (await Report(Tablet, Stretches(Watch(Today, 600)))).Says!;
        Assert.Equal((6600, null), ((int)said["left"]!, said["away"]));

        await Name(null);
        Assert.Equal((false, false), (await IsAway(Tablet), await IsAway(Phone)));
        Assert.Null((await FindKim())["device"]);
    }

    [Fact]
    public async Task Two_administrators_do_not_undo_each_other()
    {
        await GiveATablet();

        Assert.Equal(HttpStatusCode.Conflict, (await Ask(HttpMethod.Put, $"/people/{_kim}/device", new { rev = "120" })).Status);
        Assert.Equal(HttpStatusCode.Conflict, (await SetLimit(new { minutes = 60, rev = "120" })).Status);
        Assert.Equal(HttpStatusCode.BadRequest, (await Ask(HttpMethod.Put, $"/people/{_kim}/device", new { device = Tablet })).Status);

        // An app that knows nothing of devices leaves it alone.
        Assert.Equal(HttpStatusCode.OK, (await SetLimit(new { minutes = 60, rev = "120@tablet-1" })).Status);
        Assert.Equal((Tablet, 60), ((string)(await FindKim())["device"]!["id"]!, (int)(await FindKim())["minutes"]!));
    }

    [Fact]
    public async Task Without_a_limit_there_is_none_to_choose()
    {
        await Report(Tablet);

        Assert.Equal(HttpStatusCode.NotFound, (await Name(Tablet)).Status);

        await GiveATablet();
        await SetLimit(new { rev = "120@tablet-1" });
        Assert.Equal((null, ""), ((await FindKim())["device"], (string)(await FindKim())["rev"]!));
        Assert.Equal(HttpStatusCode.NotFound, (await Ask(HttpMethod.Put, $"/people/{Guid.NewGuid():N}/device", new { rev = "" })).Status);
    }

    [Fact]
    public async Task The_page_chooses_it_too()
    {
        await GiveATablet();
        await Report(Phone);

        Assert.Null(await SavePage(new { minutes = 60, rev = "120@tablet-1" }));
        Assert.Equal(Tablet, (string)(await FindKim())["device"]!["id"]!);

        Assert.Null(await SavePage(new { minutes = 60, device = Phone, rev = "60@tablet-1" }));
        Assert.Equal("""{"id":"phone-1","name":"Old phone"}""", (await FindKim())["device"]!.ToJsonString());

        Assert.Equal("Somebody was signed out of the device that was chosen for them. Load this page again.", await SavePage(new { minutes = 60, device = "nowhere", rev = "60@phone-1" }));
        Assert.Null(await SavePage(new { minutes = 60, device = "", rev = "60@phone-1" }));
        Assert.Null((await FindKim())["device"]);
    }

    // Any app can say that it is another device, but not with another sign-in.
    [Fact]
    public async Task An_app_that_pretends_to_be_it_is_not()
    {
        await GiveATablet();
        _tokens[Tablet] = _tokens[Phone];

        var (status, says) = await Report(Tablet);

        Assert.Equal((HttpStatusCode.OK, null), (status, says!["away"]));
    }

    private WebServer NewServer() => new([typeof(LimitsFeature), typeof(HurryFeature)], jellyfin: _jellyfin);

    private static JsonNode Read(string example) => JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, $"examples/limits/{example}.json")))!;

    private Guid AddAccount(string name)
    {
        var person = _jellyfin.AddPerson();
        person.Username = name;
        person.SetPermission(PermissionKind.IsAdministrator, false);
        return person.Id;
    }

    /// <summary>Two hours a day, and their tablet for the way.</summary>
    private async Task GiveATablet()
    {
        await SetLimit(new { minutes = 120, rev = "", offsets = InBerlin });
        await Report(Tablet);
        Assert.Equal(HttpStatusCode.OK, (await Name(Tablet)).Status);
    }

    private void Open(params string[] devices)
    {
        foreach (var device in devices)
        {
            _jellyfin.Jellyfin.Open(Guid.Parse(_kim), device);
        }
    }

    private async Task PassADay()
    {
        _jellyfin.Jellyfin.Clock.PassADay();
        await _sut.AskAs(Administrator, "/everyfin/api/hurry/1/look", HttpMethod.Post, new { });
    }

    private Task<(HttpStatusCode Status, JsonNode? Says)> SetLimit(object limit) => Ask(HttpMethod.Put, $"/people/{_kim}", limit);

    private async Task<(HttpStatusCode Status, JsonNode? Says)> Name(string? device) =>
        await Ask(HttpMethod.Put, $"/people/{_kim}/device", new { device, rev = (string)(await FindKim())["rev"]! });

    private async Task<JsonNode> FindKim() => (await Ask(HttpMethod.Get, "/people")).Says!["people"]!.AsArray().Single(one => (string)one!["id"]! == _kim)!;

    private Task<(HttpStatusCode Status, JsonNode? Says)> Ask(HttpMethod method, string path, object? content = null) => _sut.AskAs(Administrator, Limits + path, method, content);

    private async Task<(HttpStatusCode Status, JsonNode? Says)> Report(string device, object? counted = null, WebServer? server = null) =>
        await (server ?? _sut).AskAs(_kim, $"{Limits}/me/away", HttpMethod.Post, counted ?? Stretches(), [$"X-Device: {device}", $"X-Token: {_tokens[device]}"]);

    /// <summary>What the tablet has counted. Returns how much is left today.</summary>
    private async Task<int> Tell(params (string Day, double Seconds)[] days) =>
        (int)(await Report(Tablet, Stretches([.. days.Select(one => Watch(one.Day, one.Seconds))]))).Says!["left"]!;

    private static object Stretches(params object[] watched) => new { until = (string?)null, watched };

    private static object Watch(string day, double seconds, int at = 0)
    {
        var from = DateTimeOffset.Parse(day + "T03:00:00Z", System.Globalization.CultureInfo.InvariantCulture).AddSeconds(at);
        return new { from, to = from.AddSeconds(seconds) };
    }

    private async Task<bool> IsAway(string device) =>
        (bool)(await _sut.AskAs(_kim, "/everyfin/api/about", headers: [$"X-Device: {device}"])).Says!["features"]!["limits"]!["away"]!;

    private async Task WatchAtHome(int minutes) =>
        await _sut.AskAs(Administrator, "/everyfin/api/hurry/1/left", HttpMethod.Post, new { person = Guid.Parse(_kim), seconds = (120 - minutes) * 60 });

    private async Task<string?> SavePage(object wish) =>
        (string?)(await _sut.AskAs(Administrator, "/everyfin/api/settings/limits", HttpMethod.Post, new { zone = "Europe/Berlin", people = new Dictionary<Guid, object> { [Guid.Parse(_kim)] = wish } })).Says!["problem"];
}
