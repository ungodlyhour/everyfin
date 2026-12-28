using System.Net;
using System.Text.Json.Nodes;
using Jellyfin.Data;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Hurry;
using Jellyfin.Plugin.Everyfin.Limits;
using Jellyfin.Plugin.Everyfin.Tests.Subtitles;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Limits;

/// <summary>What an administrator sees and changes in an app.</summary>
public sealed class PeopleTests : IAsyncLifetime
{
    private const string People = "/everyfin/api/limits/1/people";
    private const string Administrator = "administrator";

    private static readonly int[] InNewYork = [-300, -300, -300, -240, -240, -240, -240, -240, -240, -240, -300, -300];

    private static readonly int[] InBerlin = [60, 60, 60, 120, 120, 120, 120, 120, 120, 120, 60, 60];

    private readonly Cinema _jellyfin = new();
    private readonly WebServer _sut;
    private readonly string _dad;
    private readonly string _kim;
    private readonly string _tom;

    public PeopleTests()
    {
        _sut = new([typeof(LimitsFeature), typeof(HurryFeature)], jellyfin: _jellyfin);
        (_tom, _kim, _dad) = (AddAccount("Tom"), AddAccount("Kim"), AddAccount("Dad", isAdministrator: true));
    }

    public async ValueTask InitializeAsync() => await _sut.InitializeAsync();

    public async ValueTask DisposeAsync()
    {
        await _sut.DisposeAsync();
        _jellyfin.Dispose();
    }

    // The app has the same example in its tests.
    [Fact]
    public async Task Everybody_is_there_as_the_example_says()
    {
        await Set(_kim, new { minutes = 120, days = new { sat = 180, sun = 180, mon = 120 }, rev = "", offsets = InBerlin });
        await Ask(HttpMethod.Post, $"/{_kim}/today", new { more = 15, order = "a" });
        await LeaveWith(_kim, 7380);
        var token = _jellyfin.Jellyfin.SignIn(Guid.Parse(_kim), "tablet-1", "Kim's tablet");
        await _sut.AskAs(_kim, "/everyfin/api/limits/1/me/away", HttpMethod.Post, new { until = (string?)null }, ["X-Device: tablet-1", $"X-Token: {token}"]);
        await Ask(HttpMethod.Put, $"/{_kim}/device", new { device = "tablet-1", rev = "120.sun180.sat180" });

        var said = (await Ask(HttpMethod.Get, "")).Says!;

        var expected = JsonNode.Parse(await File.ReadAllTextAsync(Path.Combine(AppContext.BaseDirectory, "examples/limits/people.json"), TestContext.Current.CancellationToken))!;
        (expected["people"]![0]!["id"], expected["people"]![1]!["id"]) = (_kim, _tom);
        Assert.Equal(expected.ToJsonString(), said.ToJsonString());
    }

    [Theory]
    [InlineData("GET", "")]
    [InlineData("PUT", "/{0}")]
    [InlineData("PUT", "/{0}/device")]
    [InlineData("POST", "/{0}/today")]
    public async Task Nobody_else_gets_there(string method, string path)
    {
        var address = People + path.Replace("{0}", _kim, StringComparison.Ordinal);
        object? content = method == "GET" ? null : new { minutes = 60, rev = "60", more = 15, order = "a" };
        await Set(_kim, new { minutes = 60, rev = "" });

        Assert.Equal(HttpStatusCode.Forbidden, (await _sut.AskAs(_kim, address, new(method), content)).Status);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _sut.Ask(address, method: new(method), content: content)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs(Administrator, address, new(method), content)).Status);
    }

    [Fact]
    public async Task What_somebody_else_has_changed_meanwhile_is_not_overwritten()
    {
        var first = (await Set(_kim, new { minutes = 120, rev = "" })).Says!;
        Assert.Equal((120, "120"), ((int)first["minutes"]!, (string)first["rev"]!));
        Assert.Equal(HttpStatusCode.OK, (await Set(_kim, new { minutes = 90, rev = "120" })).Status);

        Assert.Equal(HttpStatusCode.Conflict, (await Set(_kim, new { minutes = 60, rev = "120" })).Status);
        Assert.Equal(90, (int)(await Find(_kim))["minutes"]!);

        // The limits of others are nothing to do with it.
        Assert.Equal(HttpStatusCode.OK, (await Set(_tom, new { minutes = 60, rev = "" })).Status);
        Assert.Equal(90, (int)(await Find(_kim))["minutes"]!);
    }

    [Fact]
    public async Task The_page_does_not_overwrite_it_either()
    {
        await Set(_kim, new { minutes = 120, rev = "" });
        await Set(_tom, new { minutes = 60, rev = "" });

        Task<string> Save(string rev, int? minutes) => SavePage(new Dictionary<Guid, object> { [Guid.Parse(_kim)] = new { minutes, rev }, [Guid.Parse(_tom)] = new { rev = "60" } });

        Assert.Equal("""{"problem":"Somebody else has changed the time of Kim meanwhile. Load this page again."}""", await Save("90", 30));
        Assert.Equal((120, 60), ((int)(await Find(_kim))["minutes"]!, (int)(await Find(_tom))["minutes"]!));

        Assert.Equal("""{"problem":null}""", await Save("120", 30));
        Assert.Equal((30, "off"), ((int)(await Find(_kim))["minutes"]!, (string)(await Find(_tom))["today"]!["state"]!));
    }

    // Kim got an account and a limit while this page was open. Dad could have one when it was loaded.
    [Fact]
    public async Task The_page_leaves_alone_whom_it_does_not_name()
    {
        await Set(_kim, new { minutes = 120, rev = "" });

        Assert.Equal("""{"problem":null}""", await SavePage(new Dictionary<Guid, object> { [Guid.Parse(_tom)] = new { minutes = 60, rev = "" }, [Guid.Parse(_dad)] = new { minutes = 60, rev = "" } }));
        Assert.Equal((120, 60), ((int)(await Find(_kim))["minutes"]!, (int)(await Find(_tom))["minutes"]!));

        // It still needs to know where they live.
        Assert.Equal("""{"problem":"This is no time zone. One looks like this: Europe/Berlin"}""", await SavePage(new Dictionary<Guid, object> { [Guid.Parse(_tom)] = new { rev = "60" } }, zone: ""));
        Assert.Equal((120, 60), ((int)(await Find(_kim))["minutes"]!, (int)(await Find(_tom))["minutes"]!));
    }

    [Fact]
    public async Task The_page_forgets_whoever_is_gone()
    {
        await Set(_kim, new { minutes = 120, rev = "" });
        _jellyfin.People.Remove(Guid.Parse(_kim));

        await SavePage(new Dictionary<Guid, object> { [Guid.Parse(_tom)] = new { minutes = 60, rev = "" } });

        Assert.Equal("""{"on":true,"minutes":null,"people":1,"away":null,"v":[1]}""", await Describe(_dad));
    }

    [Fact]
    public async Task A_limit_is_taken_away_with_nothing_in_it()
    {
        await Set(_kim, new { minutes = 120, days = new { sun = 0 }, rev = "" });
        Assert.Equal("over", (string)(await Find(_kim))["today"]!["state"]!);

        var said = (await Set(_kim, new { rev = "120.sun0" })).Says!;

        Assert.Equal(("", "off"), ((string)said["rev"]!, (string)said["today"]!["state"]!));
        Assert.Equal("""{"on":false,"minutes":null,"people":0,"away":null,"v":[1]}""", await Describe(_dad));
    }

    [Theory]
    [InlineData("""{"minutes": -1, "rev": ""}""")]
    [InlineData("""{"minutes": 60, "days": {"someday": 60}, "rev": ""}""")]
    [InlineData("""{"minutes": 60}""")]
    [InlineData("""{"minutes": "many", "rev": ""}""")]
    public async Task What_makes_no_sense_is_not_set(string content)
    {
        Assert.Equal(HttpStatusCode.BadRequest, (await Set(_kim, JsonNode.Parse(content)!)).Status);
        Assert.Null((await Find(_kim))["minutes"]);
    }

    [Theory]
    [InlineData("""{"more": 0, "order": "a"}""")]
    [InlineData("""{"more": 1441, "order": "a"}""")]
    [InlineData("""{"more": 15}""")]
    [InlineData("""{"more": 15, "order": "a b"}""")]
    public async Task Neither_is_it_given(string content)
    {
        await Set(_kim, new { minutes = 60, rev = "" });

        Assert.Equal(HttpStatusCode.BadRequest, (await Ask(HttpMethod.Post, $"/{_kim}/today", JsonNode.Parse(content))).Status);
        Assert.Equal(3600, (int)(await Find(_kim))["today"]!["left"]!);
    }

    [Fact]
    public async Task Administrators_and_whoever_is_not_there_have_none()
    {
        foreach (var who in new[] { _dad, $"{Guid.NewGuid():N}" })
        {
            Assert.Equal(HttpStatusCode.NotFound, (await Set(who, new { minutes = 60, rev = "" })).Status);
            Assert.Equal(HttpStatusCode.NotFound, (await Ask(HttpMethod.Post, $"/{who}/today", new { more = 15, order = "a" })).Status);
        }
    }

    [Fact]
    public async Task More_time_is_given_once_for_each_order_and_can_be_taken_back()
    {
        await Set(_kim, new { minutes = 60, rev = "" });
        await LeaveWith(_kim, 0);
        Assert.Equal("over", (string)(await Find(_kim))["today"]!["state"]!);

        Assert.Equal((900, "on"), await Give(15, "a"));
        Assert.Equal((900, "on"), await Give(15, "a"));
        Assert.Equal((1800, "on"), await Give(15, "b"));
        Assert.Equal((900, "on"), await Give(-15, "c"));
        Assert.Equal((0, "over"), await Give(-60, "d"));
        Assert.Equal((0, ""), ((int)(await Find(_kim))["today"]!["extra"]!, (string)(await Find(_tom))["rev"]!));

        async Task<(int Left, string State)> Give(int more, string order)
        {
            var today = (await Ask(HttpMethod.Post, $"/{_kim}/today", new { more, order })).Says!["today"]!;
            return ((int)today["left"]!, (string)today["state"]!);
        }
    }

    [Fact]
    public async Task Whoever_has_no_limit_is_given_nothing()
    {
        var (status, says) = await Ask(HttpMethod.Post, $"/{_kim}/today", new { more = 15, order = "a" });

        Assert.Equal((HttpStatusCode.OK, "off"), (status, (string)says!["today"]!["state"]!));
    }

    [Fact]
    public async Task The_first_limit_brings_the_time_zone_of_whoever_sets_it()
    {
        await Set(_kim, new { minutes = 60, rev = "", offsets = InNewYork });
        await Set(_tom, new { minutes = 60, rev = "", offsets = new int[12] });

        Assert.Equal("2026-12-28T09:00:00Z", (string)(await Find(_kim))["today"]!["next"]!);
        Assert.Equal("America/New_York", (string)(await _sut.AskAs(Administrator, "/everyfin/api/settings")).Says!["features"]!["limits"]!["settings"]!["zone"]!);
    }

    private string AddAccount(string name, bool isAdministrator = false)
    {
        var person = _jellyfin.AddPerson();
        person.Username = name;
        person.SetPermission(PermissionKind.IsAdministrator, isAdministrator);
        return $"{person.Id:N}";
    }

    private async Task<string> SavePage(object people, string zone = "Europe/Berlin") =>
        (await _sut.AskAs(Administrator, "/everyfin/api/settings/limits", HttpMethod.Post, new { zone, people })).Says!.ToJsonString();

    private async Task<string> Describe(string who) => (await _sut.AskAs(who, "/everyfin/api/about")).Says!["features"]!["limits"]!.ToJsonString();

    private async Task LeaveWith(string person, int seconds) => await _sut.AskAs(Administrator, "/everyfin/api/hurry/1/left", HttpMethod.Post, new { person = Guid.Parse(person), seconds });

    private async Task<JsonNode> Find(string person) => (await Ask(HttpMethod.Get, "")).Says!["people"]!.AsArray().Single(one => (string)one!["id"]! == person)!;

    private Task<(HttpStatusCode Status, JsonNode? Says)> Set(string person, object limit) => Ask(HttpMethod.Put, $"/{person}", limit);

    private Task<(HttpStatusCode Status, JsonNode? Says)> Ask(HttpMethod method, string path, object? content = null) => _sut.AskAs(Administrator, People + path, method, content);
}
