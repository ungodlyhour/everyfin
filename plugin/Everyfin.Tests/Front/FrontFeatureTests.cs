using System.Net;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Front;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Front;

public sealed class FrontFeatureTests : IAsyncLifetime
{
    private const string Chrome = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36";
    private const string Firefox = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:146.0) Gecko/20100101 Firefox/146.0";
    private const string Iphone = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)";
    private const string Android = "Mozilla/5.0 (Linux; Android 16; Pixel 9";

    private readonly WebServer _jellyfin = new();

    public ValueTask InitializeAsync() => _jellyfin.InitializeAsync();

    public ValueTask DisposeAsync() => _jellyfin.DisposeAsync();

    [Fact]
    public async Task Jellyfin_leads_to_its_own_page_until_an_administrator_wants_it_otherwise_and_again_afterwards()
    {
        Assert.Equal(("web/", null), await Open("/"));

        await TurnOn();
        Assert.Equal(("everyfin/", "no-store"), await Open("/"));

        await Save(false);
        Assert.Equal(("web/", null), await Open("/"));
    }

    [Theory]
    [InlineData("", "/", "everyfin/")]
    [InlineData("", "/?from=here", "everyfin/")]
    [InlineData("/films", "/", "films/everyfin/")]
    [InlineData("/films", "/films", "films/everyfin/")]
    [InlineData("/films", "/Films", "films/everyfin/")]
    [InlineData("/films", "/films/", "everyfin/")]
    [InlineData("/our/films", "/our/films", "films/everyfin/")]
    [InlineData("/our films", "/our%20films", "our%20films/everyfin/")]
    public async Task The_bare_address_leads_to_Everyfin_in_whichever_folder(string folder, string address, string expected)
    {
        await TurnOn();
        _jellyfin.Base = folder;

        Assert.Equal((expected, "no-store"), await Open(address));
    }

    [Theory]
    [InlineData("/web/", "../films/web/")]
    [InlineData("/web/index.html", "../films/web/")]
    [InlineData("/elsewhere", "films/web/")]
    [InlineData("/our/films", "../films/web/")]
    public async Task Everything_else_goes_where_Jellyfin_leads_it(string address, string expected)
    {
        await TurnOn();
        _jellyfin.Base = "/films";

        Assert.Equal((expected, null), await Open(address));
    }

    [Fact]
    public async Task What_Jellyfin_answers_itself_is_not_touched()
    {
        await TurnOn();

        using var answer = await _jellyfin.Ask("/jellyfin", [$"User-Agent: {Chrome}"]);

        Assert.Equal((HttpStatusCode.OK, "Jellyfin"), (answer.StatusCode, await answer.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)));
    }

    [Theory]
    [InlineData(Chrome, true)]
    [InlineData(Firefox, true)]
    [InlineData(Chrome + " Edg/143.0.0.0", true)]
    [InlineData("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.1 Safari/605.1.15", true)]
    [InlineData(Iphone + " Version/26.1 Mobile/15E148 Safari/604.1", true)]
    [InlineData(Android + ") AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Mobile Safari/537.36", true)]
    // Jellyfin's own apps, which show the page that they find here: on Android, an iPhone, an Xbox and a computer.
    [InlineData(Android + "; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/143.0.0.0 Mobile Safari/537.36", false)]
    [InlineData(Iphone + " Mobile/15E148", false)]
    [InlineData(Chrome + " Edg/143.0.0.0 WebView2 Xbox", false)]
    [InlineData("JellyfinDesktop/2.1.0 (Linux; x86_64) Chrome/140.0.0.0", false)]
    [InlineData(Chrome + " JellyfinSomething/1.0", false)]
    [InlineData("curl/8.17.0", false)]
    [InlineData(null, false)]
    public async Task Only_browsers_are_led_to_Everyfin(string? name, bool isLed)
    {
        await TurnOn();

        Assert.Equal(isLed ? "everyfin/" : "web/", (await Open("/", name)).Target);
    }

    // The app for computers looks this way for the folder that the server is in, and knows only that of Jellyfin's page.
    [Theory]
    [InlineData("HEAD")]
    [InlineData("POST")]
    public async Task Whoever_does_not_open_the_page_is_led_as_always(string method)
    {
        await TurnOn();

        Assert.Equal("web/", (await Open("/", method: method)).Target);
    }

    [Fact]
    public async Task A_server_that_runs_without_Jellyfins_page_leads_to_Everyfin_as_well()
    {
        await TurnOn();
        _jellyfin.OwnPage = "api-docs/swagger";

        Assert.Equal("everyfin/", (await Open("/")).Target);
    }

    // Should Jellyfin ever call it something else.
    [Fact]
    public async Task Nobody_is_led_astray_when_Jellyfin_does_not_say_where_it_leads()
    {
        await TurnOn();
        _jellyfin.OwnPage = "";
        _jellyfin.Base = "/films";

        Assert.Equal(("films/", null), await Open("/films"));
    }

    [Fact]
    public async Task An_answer_that_is_on_its_way_goes_as_it_is()
    {
        await TurnOn();

        Assert.Equal(("web/", null), await Open("/?early"));
    }

    [Fact]
    public async Task Jellyfins_page_is_back_as_soon_as_everything_is_deleted()
    {
        await TurnOn();

        await _jellyfin.AskAs("administrator", "/everyfin/api/settings", HttpMethod.Delete);

        Assert.Equal(("web/", null), await Open("/"));
    }

    // Another administrator may press Save at that moment. It is on its way for as long as the disk takes to write.
    [Fact]
    public async Task What_is_still_being_saved_when_everything_is_deleted_does_not_turn_it_on_again()
    {
        var entrance = new Entrance();
        var sut = new FrontFeature(new Kept(_jellyfin.Paths), entrance);
        using var stop = new CancellationTokenSource();
        await sut.Run(stop.Token);

        await stop.CancelAsync();
        await sut.SaveSettings(JsonSerializer.SerializeToElement(new FrontSettings(true)));

        Assert.False(entrance.IsOurs);
    }

    [Fact]
    public async Task It_stays_as_it_was_set()
    {
        Assert.Equal("""{"on":false,"v":[1]}""", await Describe());

        await TurnOn();

        var (kept, entrance) = (new Kept(_jellyfin.Paths), new Entrance());
        Assert.Equal(new FrontSettings(true), new FrontFeature(kept, entrance).GetSettings());
        Assert.True(entrance.IsOurs);
    }

    [Fact]
    public async Task What_an_app_hears_is_as_in_the_example()
    {
        await TurnOn();

        var example = JsonNode.Parse(await File.ReadAllTextAsync(Path.Combine(AppContext.BaseDirectory, "examples/about/with-front.json"), TestContext.Current.CancellationToken));

        Assert.Equal(example!["features"]!["front"]!.ToJsonString(), await Describe());
    }

    private async Task<string> Describe() =>
        (await _jellyfin.AskAs("kim", "/everyfin/api/about")).Says!["features"]!["front"]!.ToJsonString();

    private async Task TurnOn() => await Save(true);

    private async Task Save(bool isOn)
    {
        var (status, says) = await _jellyfin.AskAs("administrator", "/everyfin/api/settings/front", HttpMethod.Post, new JsonObject { ["isOn"] = isOn });
        Assert.Equal((HttpStatusCode.OK, """{"problem":null}"""), (status, says!.ToJsonString()));
    }

    private async Task<(string? Target, string? Cached)> Open(string address, string? name = Chrome, string method = "GET")
    {
        using var answer = await _jellyfin.Ask(address, name is null ? [] : [$"User-Agent: {name}"], new HttpMethod(method));
        Assert.Equal(HttpStatusCode.Found, answer.StatusCode);
        return (answer.Headers.Location?.OriginalString, answer.Headers.CacheControl?.ToString());
    }
}
