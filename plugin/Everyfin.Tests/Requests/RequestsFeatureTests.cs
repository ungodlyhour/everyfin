using System.Net;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Data;
using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Requests;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Requests;

public sealed class RequestsFeatureTests : IAsyncLifetime
{
    private const string Requests = "/everyfin/api/requests/1";
    private const string Film = """{"id":19,"title":"Metropolis"}""";

    private readonly WebServer _sut;
    private readonly Actions _actions = new();
    private readonly PretendedSeerr _seerr = new();
    private readonly string _anna;

    public RequestsFeatureTests()
    {
        _sut = new([typeof(RequestsFeature)], configure: services => services.Configure<MvcOptions>(options => options.Filters.Add(_actions)));
        _anna = _sut.AddAccount("anna");
        _seerr.People[_anna] = (7, 32);
        _seerr.Answers["GET movie/19"] = (200, Film);
    }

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

    [Fact]
    public async Task It_is_off_until_an_administrator_has_set_it_up()
    {
        Assert.Equal("""{"on":false,"state":"off","v":[1]}""", await Describe(_anna));
        Assert.Equal((HttpStatusCode.OK, "off"), await GetState(_anna));
        Assert.Equal((HttpStatusCode.NotFound, "off"), await AskForState(_anna, "movie/19"));
        Assert.Equal((HttpStatusCode.NotFound, "off"), await GetWord(_anna, "/picture/w342/a.jpg"));

        Assert.Null(await Save());

        Assert.Equal("""{"on":true,"state":"on","v":[1]}""", await Describe(_anna));
        Assert.Equal((HttpStatusCode.OK, "on"), await GetState(_anna));
        Assert.Equal((HttpStatusCode.OK, Film), await Ask(_anna, "movie/19"));
    }

    [Fact]
    public async Task Testing_the_fields_says_what_would_work_without_connecting_anybody()
    {
        Assert.Equal("Not connected.", await GetLine());
        _seerr.Answers["GET user"] = (200, """{"pageInfo":{"results":12},"results":[{"email":"private"}]}""");

        var tested = await Test(_seerr.Address + "/settings/main");

        var example = File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "examples", "settings", "test-requests.json"));
        Assert.True(JsonNode.DeepEquals(JsonNode.Parse(example), tested));
        Assert.Contains(_seerr.All, one => one.What == "GET user?take=1" && one.Key == PretendedSeerr.Key);
        Assert.False(File.Exists(_sut.At("config/everyfin.json")));
        Assert.Equal("Not connected.", await GetLine());
        Assert.Equal("off", (await GetState(_anna)).State);
        Assert.Empty(_sut.Log.Lines);
    }

    [Fact]
    public async Task Testing_the_saved_address_asks_afresh_but_does_not_change_what_the_server_knows()
    {
        await Save();
        var before = await GetPage();
        const string works = "It works. This is Seerr 3.5.2, and it knows 1 person.";
        Assert.Equal(works, (string?)(await Test(key: ""))["answer"]);
        Assert.Equal(works + " Press Save to use it.", (string?)(await Test(key: "", without: [_anna]))["answer"]);
        _seerr.Answers["GET settings/public"] = (502, "");
        Assert.Equal($"Nobody answers at {_seerr.Address}.", (string?)(await Test(key: ""))["problem"]);
        Assert.True(JsonNode.DeepEquals(before, await GetPage()));
        _seerr.Answers.Clear();
        Assert.Equal("on", (await GetState(_anna)).State);
        Assert.Empty(_sut.Log.Lines);
    }

    [Theory]
    [InlineData("file:///etc/passwd", "another")]
    [InlineData(null, "another")]
    [InlineData(null, "two words")]
    [InlineData(null, "")]
    public async Task A_refusal_is_the_same_both_ways_and_only_saving_warns(string? address, string key)
    {
        var tested = await Test(address, key);
        Assert.Empty(_sut.Log.Lines);

        var problem = await Save(address, key);
        Assert.NotNull(problem);
        Assert.Equal(problem, (string?)tested["problem"]);
        Assert.Null(tested["answer"]);
        Assert.Equal(1, _sut.Log.Warnings);
        Assert.Equal("Everyfin did not save the Seerr connection: ", Assert.Single(_sut.Log.Lines));
    }

    [Theory]
    [InlineData(200, "{}")]
    [InlineData(502, "")]
    public async Task Missing_numbers_do_not_turn_a_working_connection_into_a_refusal(int status, string says)
    {
        _seerr.Answers["GET user"] = (status, says);

        var tested = await Test();

        Assert.Null(tested["problem"]);
        Assert.Equal("It works. Seerr did not give its version and the number of people it knows. Press Save to use it.", (string?)tested["answer"]);
    }

    [Fact]
    public async Task A_version_that_repeats_the_key_never_reaches_the_page()
    {
        _seerr.Answers["GET status"] = (200, $$"""{"version":"build-{{PretendedSeerr.Key}}"}""");

        Assert.Null((await Test())["problem"]);
        Assert.Empty(_sut.Log.Lines);
    }

    [Fact]
    public async Task A_test_never_sends_the_saved_key_elsewhere_even_on_a_redirect()
    {
        await Save();
        await using var other = new PretendedSeerr();
        await other.InitializeAsync();
        Assert.Equal("It needs the key of the Seerr at this address.", (string?)(await Test(other.Address, ""))["problem"]);
        _seerr.Answers["GET settings/jellyfin"] = (307, other.Address + "/api/v1/settings/jellyfin?secret=" + PretendedSeerr.Key);
        Assert.Contains("leads on", (string?)(await Test(key: ""))["problem"]);
        Assert.Empty(other.All);
    }

    [Fact]
    public async Task What_was_set_is_there_after_a_restart()
    {
        await Save(without: [_anna]);

        await using var next = new WebServer([typeof(RequestsFeature)]);
        Directory.CreateDirectory(next.At("config"));
        File.Copy(_sut.At("config/everyfin.json"), next.At("config/everyfin.json"));
        await next.InitializeAsync();

        var (_, says) = await next.AskAs("administrator", "/everyfin/api/settings");
        var settings = says!["features"]!["requests"]!["settings"]!;
        Assert.Equal((_seerr.Address, true, $"[\"{Guid.Parse(_anna)}\"]"), ((string?)settings["address"], (bool)settings["hasKey"]!, settings["without"]!.ToJsonString()));
    }

    [Theory]
    [InlineData("")]
    [InlineData("nonsense nonsense")]
    [InlineData("file:///etc/passwd")]
    [InlineData("http://somebody:password@127.0.0.1:5055")]
    public async Task What_is_no_address_is_not_asked(string address)
    {
        Assert.Equal("This is no address. One looks like this: http://10.0.0.20:5055", await Save(address));
        Assert.False(File.Exists(_sut.At("config/everyfin.json")));
    }

    [Fact]
    public async Task The_page_says_what_is_wrong_with_the_other_side()
    {
        var address = _seerr.Address;
        Assert.Equal("Nobody answers at http://127.0.0.1:1.", await Save("http://127.0.0.1:1"));
        Assert.Equal("Seerr does not take this key.", await Save(key: "another"));
        Assert.Equal("This is no key.", await Save(key: "two words"));
        var secure = address.Replace("http:", "https:", StringComparison.Ordinal);
        Assert.Equal($"There is no secure connection to {secure}. Its certificate may not be trusted.", await Save(secure));

        async Task<string?> SaveWhen(Action change)
        {
            change();
            return await Save();
        }

        Assert.Equal("This Seerr belongs to another Jellyfin.", await SaveWhen(() => _seerr.Jellyfin = "0f0e0d0c0b0a09080706050403020100"));
        Assert.Equal("This Seerr is for a Plex or an Emby, and not for a Jellyfin.", await SaveWhen(() => _seerr.Facts["mediaServerType"] = 1));
        Assert.Equal("This Seerr is not set up yet.", await SaveWhen(() => _seerr.Facts["initialized"] = false));
        Assert.Equal($"There is no Seerr at {address}.", await SaveWhen(() => _seerr.Facts.Remove("mediaServerType")));
        Assert.Equal($"There is no Seerr at {address}.", await SaveWhen(() => _seerr.Answers["GET settings/public"] = (200, "<html>")));
        Assert.Equal($"Nobody answers at {address}.", await SaveWhen(() => _seerr.Answers["GET settings/public"] = (502, "")));
        Assert.Equal(
            $"{address} leads on to https://seerr.example.org/. Enter the address that is meant.",
            await SaveWhen(() => _seerr.Answers["GET settings/public"] = (301, "https://seerr.example.org/")));
        Assert.False(File.Exists(_sut.At("config/everyfin.json")));
    }

    [Fact]
    public async Task A_Seerr_that_cannot_say_who_somebody_is_is_too_old()
    {
        _seerr.IsOld = true;

        Assert.Equal("This Seerr is too old. It has to be 3.3 or newer.", await Save());
    }

    [Fact]
    public async Task The_key_goes_only_to_a_Seerr()
    {
        _seerr.Answers["GET settings/public"] = (200, "{}");
        await Save();
        Assert.All(_seerr.All, asked => Assert.Null(asked.Key));

        _seerr.Answers.Clear();
        Assert.Null(await Save());
        await using var other = new PretendedSeerr();
        await other.InitializeAsync();

        Assert.Equal("It needs the key of the Seerr at this address.", await Save(other.Address, key: ""));
        Assert.Empty(other.All);
    }

    [Theory]
    [InlineData("/login")]
    [InlineData("/settings/main?tab=1#top")]
    [InlineData("/")]
    public async Task An_address_may_be_copied_from_one_of_its_pages(string page)
    {
        Assert.Null(await Save(_seerr.Address + page));
        Assert.Equal(_seerr.Address, (string?)(await GetSettings())["address"]);
    }

    [Fact]
    public async Task The_page_never_shows_the_key_and_keeps_it_for_the_same_address()
    {
        await Save();

        var (_, says) = await _sut.AskAs("administrator", "/everyfin/api/settings");

        Assert.DoesNotContain(PretendedSeerr.Key, says!.ToJsonString(), StringComparison.Ordinal);
        Assert.Equal("Connected.", (string?)says["features"]!["requests"]!["state"]);
        Assert.Null(await Save(key: ""));
        Assert.Equal((HttpStatusCode.OK, Film), await Ask(_anna, "movie/19"));
    }

    [Fact]
    public async Task Who_does_not_get_it_can_be_set_while_Seerr_is_away()
    {
        await Save();
        await _seerr.Stop();

        Assert.Null(await Save(key: "", without: [_anna, "0f0e0d0c0b0a09080706050403020100"]));

        Assert.Equal($"[\"{Guid.Parse(_anna)}\"]", (await GetSettings())["without"]!.ToJsonString());
        Assert.Equal("not_for_you", (await GetState(_anna)).State);
        var (_, says) = await _sut.AskAs("administrator", "/everyfin/api/settings");
        Assert.Equal($"Nobody answers at {_seerr.Address}.", (string?)says!["features"]!["requests"]!["state"]);
    }

    [Fact]
    public async Task Without_an_address_it_is_off_and_the_key_is_gone()
    {
        await Save(without: [_anna]);

        Assert.Null(await Save("", "", without: [_anna]));

        Assert.Equal("off", (await GetState(_anna)).State);
        Assert.Equal("Not connected.", await GetLine());
        Assert.DoesNotContain(PretendedSeerr.Key, await File.ReadAllTextAsync(_sut.At("config/everyfin.json"), TestContext.Current.CancellationToken), StringComparison.Ordinal);
        Assert.Equal($"[\"{Guid.Parse(_anna)}\"]", (await GetSettings())["without"]!.ToJsonString());
    }

    [Fact]
    public async Task What_was_saved_last_counts_also_when_Seerr_is_slow()
    {
        await Save();
        var slow = new TaskCompletionSource();
        _seerr.Forget();
        _seerr.Wait = _ => slow.Task;
        var first = Save(key: "");
        await Wait(() => _seerr.All.Length > 0);

        var started = _actions.Next();
        var last = Save("", "");
        try
        {
            await started.WaitAsync(TimeSpan.FromSeconds(10), TestContext.Current.CancellationToken);
            Assert.False(last.IsCompleted);
        }
        finally
        {
            slow.SetResult();
        }

        Assert.Equal([null, null], await Task.WhenAll(first, last));
        Assert.Equal("off", (await GetState(_anna)).State);
        Assert.Null((string?)(await GetSettings())["address"]);
    }

    [Fact]
    public async Task The_page_names_everybody()
    {
        var junior = _sut.AddAccount("Junior", user => user.MaxParentalRatingScore = 6);

        Assert.Equal(
            $$"""[{"id":"{{Guid.Parse(_anna)}}","name":"anna","hasAgeLimit":false},{"id":"{{Guid.Parse(junior)}}","name":"Junior","hasAgeLimit":true}]""",
            (await GetSettings())["people"]!.ToJsonString());
    }

    [Fact]
    public async Task An_age_limit_counts_and_tags_do_not()
    {
        await Save();
        var rated = AddKnown("rated", user => user.MaxParentalRatingScore = 0);
        var unrated = AddKnown("unrated", user => user.SetPreference(PreferenceKind.BlockUnratedItems, new[] { UnratedItem.Movie }));
        var tagged = AddKnown("tagged", user =>
        {
            user.SetPreference(PreferenceKind.BlockedTags, [user.Username]);
            user.SetPreference(PreferenceKind.AllowedTags, [user.Username]);
        });
        _seerr.Forget();

        foreach (var child in new[] { rated, unrated })
        {
            Assert.Equal("""{"on":false,"state":"not_for_you","v":[1]}""", await Describe(child));
            Assert.Equal((HttpStatusCode.OK, "not_for_you"), await GetState(child));
            Assert.Equal((HttpStatusCode.Forbidden, "not_for_you"), await AskForState(child, "movie/19"));
            Assert.Equal((HttpStatusCode.Forbidden, "not_for_you"), await GetWord(child, "/picture/w342/a.jpg"));
            Assert.Equal((HttpStatusCode.Forbidden, "not_for_you"), await GetWord(child, "/api/v1/request", HttpMethod.Post, new { mediaType = "movie", mediaId = 19 }));
        }

        Assert.Empty(_seerr.All);
        Assert.Equal((HttpStatusCode.OK, Film), await Ask(tagged, "movie/19"));
    }

    [Fact]
    public async Task An_administrator_hears_that_it_is_on_also_when_it_is_not_for_them()
    {
        var keeper = AddKnown("keeper", user => user.SetPermission(PermissionKind.IsAdministrator, true));
        await Save(without: [keeper, _anna]);

        Assert.Equal("""{"on":true,"state":"not_for_you","v":[1]}""", await Describe(keeper));
        Assert.Equal("""{"on":false,"state":"not_for_you","v":[1]}""", await Describe(_anna));
        Assert.Equal((HttpStatusCode.Forbidden, "not_for_you"), await AskForState(keeper, "movie/19"));

        await Save("", "");
        Assert.Equal("""{"on":false,"state":"off","v":[1]}""", await Describe(keeper));
    }

    // Its web page needs all of these, and they would tell everybody who else is there.
    [Theory]
    [InlineData("GET", "user")]
    [InlineData("GET", "user/7")]
    [InlineData("GET", "settings/main")]
    [InlineData("GET", "settings/jellyfin/users")]
    [InlineData("GET", "status")]
    [InlineData("GET", "movie")]
    [InlineData("GET", "movie/")]
    [InlineData("GET", "movie/19/")]
    [InlineData("GET", "movie/x")]
    [InlineData("GET", "movie/19%0A")]
    [InlineData("GET", "movie/%D9%A1")]
    [InlineData("GET", "movie/12345678901")]
    [InlineData("GET", "movie/../user")]
    [InlineData("GET", "movie/19%2F..%2F..%2Fuser")]
    [InlineData("GET", "movie/19%3Ftake=1")]
    [InlineData("GET", "Movie/19")]
    [InlineData("GET", "issue")]
    [InlineData("GET", "")]
    [InlineData("POST", "user/import-from-jellyfin")]
    [InlineData("POST", "movie/19")]
    [InlineData("POST", "request/5/delete")]
    [InlineData("POST", "auth/logout")]
    [InlineData("DELETE", "movie/19")]
    [InlineData("DELETE", "user/7")]
    [InlineData("PATCH", "request/5")]
    public async Task Nothing_else_is_asked(string method, string path)
    {
        await Save();
        _seerr.Forget();

        var (status, _) = await _sut.AskAs(_anna, $"{Requests}/api/v1/{path}", new(method), method is "GET" or "DELETE" ? null : new { });

        Assert.Equal(HttpStatusCode.NotFound, status);
        Assert.Empty(_seerr.All);
    }

    [Theory]
    [InlineData("search?query=a%20b%2Ac&page=2&language=de", "search?query=a%20b%2Ac&page=2&language=de")]
    [InlineData("discover/movies/genre/27?page=1&apiKey=x", "discover/movies/genre/27?page=1")]
    [InlineData("discover/tv?watchRegion=GB&watchProviders=8%7C337", "discover/tv?watchRegion=GB&watchProviders=8%7C337")]
    [InlineData("user/7/requests?take=20&skip=0&&=", "user/7/requests?take=20&skip=0")]
    [InlineData("request?requestedBy=1&filter=all&sort=added", "request?filter=all&sort=added")]
    [InlineData("person/3/combined_credits", "person/3/combined_credits")]
    public async Task What_is_on_the_list_is_asked_with_the_parameters_that_are_known(string question, string expected)
    {
        await Save();
        _seerr.Forget();

        await Ask(_anna, question);

        Assert.Equal([$"GET {expected}"], _seerr.Questions.Select(asked => asked.What));
    }

    [Fact]
    public async Task Everybody_asks_as_who_they_are_whatever_their_app_says()
    {
        var ben = AddKnown("ben");
        await Save();
        _seerr.Forget();

        foreach (var who in new[] { _anna, ben })
        {
            using var answer = await _sut.Ask(
                $"{Requests}/api/v1/movie/19?X-API-User=1", [$"X-Who: {who}", "X-API-User: 1", "X-API-Key: another", "Cookie: connect.sid=stolen"]);
        }

        Assert.Equal(
            [("GET movie/19", PretendedSeerr.Key, "7", null), ("GET movie/19", PretendedSeerr.Key, $"{_seerr.People[ben].Number}", null)],
            _seerr.Questions.Select(asked => (asked.What, asked.Key, asked.As, asked.Cookie)));
    }

    // Without a number, or with an empty one, the key is the administrator.
    [Theory]
    [InlineData("""{"id":0,"jellyfinUserId":"[anna]"}""")]
    [InlineData("""{"id":-1,"jellyfinUserId":"[anna]"}""")]
    [InlineData("""{"id":1.5,"jellyfinUserId":"[anna]"}""")]
    [InlineData("""{"id":"7","jellyfinUserId":"[anna]"}""")]
    [InlineData("""{"id":null,"jellyfinUserId":"[anna]"}""")]
    [InlineData("""{"jellyfinUserId":"[anna]"}""")]
    [InlineData("""{"id":1,"jellyfinUserId":"0f0e0d0c0b0a09080706050403020100"}""")]
    [InlineData("""{"id":1}""")]
    [InlineData("[]")]
    [InlineData("")]
    public async Task Only_a_whole_number_of_their_own_makes_somebody_ask(string found)
    {
        await Save();
        _seerr.Forget();
        _seerr.Answers[$"GET user/jellyfin/{_anna}"] = (200, found.Replace("[anna]", _anna, StringComparison.Ordinal));

        Assert.Equal((HttpStatusCode.FailedDependency, "unreachable"), await AskForState(_anna, "movie/19"));
        Assert.Equal((HttpStatusCode.FailedDependency, "unreachable"), await GetWord(_anna, "/api/v1/request/5", HttpMethod.Delete));
        Assert.Empty(_seerr.Questions);
    }

    [Fact]
    public void Nobody_has_a_number_below_1() => Assert.Throws<ArgumentOutOfRangeException>(() => new SeerrPerson(0, 0));

    [Theory]
    [InlineData(0, false)]
    [InlineData(32, false)]
    [InlineData(8 + 32 + 4096, false)]
    [InlineData(2, true)]
    [InlineData(16 + 32, true)]
    [InlineData(16384 + 32, true)]
    public void Who_asked_for_something_is_for_whoever_may_see_that_in_Seerr(int rights, bool expected) =>
        Assert.Equal(expected, new SeerrPerson(7, rights).SeesOthers);

    [Fact]
    public async Task Of_what_Sonarr_knows_only_what_somebody_chooses_by_is_handed_on()
    {
        await Save();
        _seerr.Answers["GET service/sonarr/lookup/5"] = (200, """[{"tvdbId":1,"title":"Heidi","year":1974,"overview":"","path":"/tv/heidi","monitored":true}]""");

        Assert.Equal((HttpStatusCode.OK, """[{"tvdbId":1,"title":"Heidi","year":1974,"overview":""}]"""), await Ask(_anna, "service/sonarr/lookup/5"));
    }

    [Fact]
    public async Task What_was_answered_to_an_earlier_number_reaches_nobody()
    {
        await Save();
        await Ask(_anna, "movie/19");
        _seerr.Forget();
        _seerr.People[_anna] = (8, 32);

        await Ask(_anna, "auth/me");

        Assert.Equal([("GET auth/me", "7"), ("GET auth/me", "8")], _seerr.Questions.Select(asked => (asked.What, asked.As)).Order());
        Assert.Contains("\"id\":8", (await Ask(_anna, "auth/me")).Says, StringComparison.Ordinal);
    }

    [Fact]
    public async Task Whoever_is_no_longer_known_there_hears_nothing_more()
    {
        await Save();
        await Ask(_anna, "movie/19");
        _seerr.People.Remove(_anna);
        _seerr.Facts["newPlexLogin"] = false;

        Assert.Equal((HttpStatusCode.Forbidden, "unknown_there"), await AskForState(_anna, "movie/19"));
        Assert.Equal((HttpStatusCode.OK, "unknown_there"), await GetState(_anna));
    }

    [Fact]
    public async Task Before_a_change_it_is_asked_who_somebody_is()
    {
        await Save();
        await Ask(_anna, "movie/19");
        _seerr.Forget();
        _seerr.People[_anna] = (8, 32);
        _seerr.Answers["POST request"] = (201, """{"id":5}""");

        Assert.Equal((HttpStatusCode.Created, """{"id":5}"""), await GetText(_anna, "/api/v1/request", HttpMethod.Post, new { mediaType = "movie", mediaId = 19 }));

        Assert.Equal([$"GET user/jellyfin/{_anna}", "POST request"], _seerr.All.Select(asked => asked.What));
        Assert.Equal("8", _seerr.Questions.Single().As);

        _seerr.People.Remove(_anna);
        _seerr.Facts["mediaServerLogin"] = false;
        _seerr.Forget();
        Assert.Equal((HttpStatusCode.Forbidden, "unknown_there"), await GetWord(_anna, "/api/v1/request/5", HttpMethod.Delete));
        Assert.DoesNotContain(_seerr.All, asked => asked.What.StartsWith("DELETE", StringComparison.Ordinal));
    }

    [Theory]
    [InlineData("POST", "request", """{"mediaType":"tv","mediaId":1396,"is4k":false,"seasons":[1,2],"tvdbId":81189,"userId":1,"rootFolder":"/","serverId":0}""", """{"mediaType":"tv","mediaId":1396,"is4k":false,"seasons":[1,2],"tvdbId":81189}""")]
    [InlineData("POST", "request", """{"mediaType":"movie","mediaId":19}""", """{"mediaType":"movie","mediaId":19}""")]
    [InlineData("PUT", "request/5", """{"mediaType":"tv","seasons":[3],"userId":1}""", """{"mediaType":"tv","seasons":[3]}""")]
    [InlineData("POST", "request/5/approve", null, "")]
    [InlineData("POST", "request/5/decline", null, "")]
    [InlineData("POST", "request/5/retry", null, "")]
    [InlineData("DELETE", "request/5", null, "")]
    public async Task A_change_has_only_what_an_app_may_say(string method, string path, string? content, string expected)
    {
        await Save();
        _seerr.Forget();
        _seerr.Answers[$"{method} {path}"] = (204, "");

        Assert.Equal((HttpStatusCode.NoContent, ""), await GetText(_anna, $"/api/v1/{path}", new(method), content is null ? null : JsonNode.Parse(content)));

        var asked = _seerr.Questions.Single();
        Assert.Equal(($"{method} {path}", "7", expected), (asked.What, asked.As, asked.Content));
    }

    [Theory]
    [InlineData("POST", "request", "[]")]
    [InlineData("POST", "request", """{"mediaId":"one"}""")]
    [InlineData("PUT", "request/five", "{}")]
    public async Task A_change_that_makes_no_sense_is_refused_here(string method, string path, string content)
    {
        await Save();
        _seerr.Forget();

        Assert.Equal(HttpStatusCode.BadRequest, (await GetText(_anna, $"/api/v1/{path}", new(method), JsonNode.Parse(content))).Status);
        Assert.Empty(_seerr.All);
    }

    [Fact]
    public async Task Somebody_new_is_added_once_however_much_they_ask()
    {
        var nora = _sut.AddAccount("nora");
        await Save();
        _seerr.Forget();

        var answers = await Task.WhenAll(Enumerable.Range(0, 8).Select(_ => Ask(nora, "movie/19")));

        Assert.All(answers, answer => Assert.Equal((HttpStatusCode.OK, Film), answer));
        Assert.Single(_seerr.All, asked => asked.What.StartsWith("POST user/import", StringComparison.Ordinal));
        Assert.Equal((HttpStatusCode.OK, "on"), await GetState(nora));
    }

    [Theory]
    [InlineData("mediaServerLogin")]
    [InlineData("newPlexLogin")]
    public async Task Somebody_new_is_not_added_where_they_could_not_sign_in_themselves(string closed)
    {
        var nora = _sut.AddAccount("nora");
        await Save();
        _seerr.Facts[closed] = false;
        _seerr.Forget();

        Assert.Equal((HttpStatusCode.Forbidden, "unknown_there"), await AskForState(nora, "movie/19"));
        Assert.Equal((HttpStatusCode.OK, "unknown_there"), await GetState(nora));
        Assert.Equal((HttpStatusCode.OK, Film), await Ask(_anna, "movie/19"));

        Assert.DoesNotContain(_seerr.All, asked => asked.What.StartsWith("POST", StringComparison.Ordinal));
        // Whether it lets people in is not asked each time.
        Assert.Single(_seerr.All, asked => asked.What == "GET settings/public");
        _seerr.Facts[closed] = true;
        _sut.Clock.Pass(TimeSpan.FromSeconds(15));
        Assert.Equal((HttpStatusCode.OK, "on"), await GetState(nora));
    }

    [Fact]
    public async Task Nobody_is_added_to_a_Seerr_that_belongs_to_another_Jellyfin_by_now()
    {
        var nora = _sut.AddAccount("nora");
        await Save();
        _seerr.Jellyfin = "0f0e0d0c0b0a09080706050403020100";

        Assert.Equal((HttpStatusCode.OK, "unreachable"), await GetState(nora));
        Assert.DoesNotContain(nora, _seerr.People);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Nobody_is_added_once_it_is_turned_off_or_the_server_ends(bool isTurnedOff)
    {
        var nora = _sut.AddAccount("nora");
        await Save();
        _seerr.Forget();
        var slow = new TaskCompletionSource();
        _seerr.Wait = what => what == "GET settings/public" ? slow.Task : Task.CompletedTask;
        var asked = GetState(nora);
        await Wait(() => _seerr.All.Any(one => one.What == "GET settings/public"));

        try
        {
            Assert.True(_sut.Clock.IsWaitingFor(Seerr.Patience));
            await (isTurnedOff ? Save("", "") : _sut.Stop());
        }
        finally
        {
            slow.SetResult();
        }

        await asked;
        // The server can end the request while Seerr still answers the shared lookup.
        await Wait(() => !_sut.Clock.IsWaitingFor(Seerr.Patience));

        Assert.DoesNotContain(_seerr.All, one => one.What.StartsWith("POST", StringComparison.Ordinal));
        Assert.DoesNotContain(nora, _seerr.People);
    }

    [Fact]
    public async Task Somebody_new_is_added_once_also_when_something_is_saved_meanwhile()
    {
        var nora = _sut.AddAccount("nora");
        await Save();
        _seerr.Forget();
        var slow = new TaskCompletionSource();
        _seerr.Wait = what => what.StartsWith("POST user/import", StringComparison.Ordinal) ? slow.Task : Task.CompletedTask;
        var before = Ask(nora, "movie/19");
        await Wait(() => _seerr.All.Any(one => one.What.StartsWith("POST user/import", StringComparison.Ordinal)));

        Assert.Null(await Save(key: "", without: [_anna]));
        int Lookups() => _seerr.All.Count(one => one.What == $"GET user/jellyfin/{nora}");
        var earlier = Lookups();
        var after = Ask(nora, "movie/19");
        try
        {
            // The lookup drops its timer once it has read the answer. The import has a longer timer.
            await Wait(() => Lookups() > earlier && !_sut.Clock.IsWaitingFor(Seerr.Patience));
            Assert.False(after.IsCompleted);
        }
        finally
        {
            slow.SetResult();
        }

        Assert.All(await Task.WhenAll(before, after), answer => Assert.Equal((HttpStatusCode.OK, Film), answer));
        Assert.Single(_seerr.All, one => one.What.StartsWith("POST user/import", StringComparison.Ordinal));
    }

    // It says so when it cannot reach Jellyfin, or when somebody of that name is there already.
    [Fact]
    public async Task Whom_Seerr_fails_to_add_is_not_turned_away()
    {
        var nora = _sut.AddAccount("nora");
        await Save();
        _seerr.Forget();
        _seerr.Answers["POST user/import-from-jellyfin"] = (500, """{"message":"INVALID_AUTH_TOKEN"}""");

        Assert.Equal((HttpStatusCode.OK, "unreachable"), await GetState(nora));
        Assert.Equal((HttpStatusCode.FailedDependency, "unreachable"), await AskForState(nora, "movie/19"));

        // It is not tried each time, and says nothing about the others.
        Assert.Single(_seerr.All, asked => asked.What.StartsWith("POST", StringComparison.Ordinal));
        Assert.Equal((HttpStatusCode.OK, Film), await Ask(_anna, "movie/19"));
        Assert.Equal("Seerr could not add somebody who is new there. Its log says why.", await GetLine());

        _seerr.Answers.Remove("POST user/import-from-jellyfin");
        _sut.Clock.Pass(TimeSpan.FromSeconds(15));
        Assert.Equal((HttpStatusCode.OK, "on"), await GetState(nora));
        Assert.Equal("Connected.", await GetLine());
    }

    [Fact]
    public async Task Whoever_is_there_by_now_was_added_whatever_Seerr_said()
    {
        var nora = _sut.AddAccount("nora");
        await Save();
        _seerr.Answers["POST user/import-from-jellyfin"] = (500, "{}");
        _seerr.Wait = what =>
        {
            if (what.StartsWith("POST", StringComparison.Ordinal))
            {
                _seerr.People[nora] = (9, 32);
            }

            return Task.CompletedTask;
        };

        Assert.Equal((HttpStatusCode.OK, "on"), await GetState(nora));
        Assert.Equal("Connected.", await GetLine());
    }

    [Fact]
    public async Task Saving_asks_Seerr_anew()
    {
        var nora = _sut.AddAccount("nora");
        await Save();
        _seerr.Answers["POST user/import-from-jellyfin"] = (500, "{}");
        await GetState(nora);
        _seerr.Answers["GET settings/public"] = (503, "");
        Assert.Null(await Save(key: ""));
        Assert.Equal($"Nobody answers at {_seerr.Address}.", await GetLine());
        _seerr.Answers.Clear();

        Assert.Null(await Save(key: ""));

        Assert.Equal("Connected.", await GetLine());
        Assert.Equal((HttpStatusCode.OK, "on"), await GetState(nora));
    }

    [Fact]
    public async Task While_Seerr_is_away_everybody_hears_that_at_once()
    {
        await Save();
        await Ask(_anna, "movie/19");
        // Both are asked at once, and one that answers after the other has failed would say that it is there.
        (_seerr.Answers[$"GET user/jellyfin/{_anna}"], _seerr.Answers["GET movie/19"]) = ((503, ""), (503, ""));

        Assert.Equal((HttpStatusCode.FailedDependency, "unreachable"), await AskForState(_anna, "movie/19"));
        _seerr.Answers.Remove($"GET user/jellyfin/{_anna}");
        _seerr.Answers["GET movie/19"] = (200, Film);
        _seerr.Forget();
        Assert.Equal((HttpStatusCode.FailedDependency, "unreachable"), await AskForState(_anna, "movie/19"));
        Assert.Equal((HttpStatusCode.OK, "unreachable"), await GetState(_anna));
        Assert.Empty(_seerr.All);

        _sut.Clock.Pass(TimeSpan.FromSeconds(15));
        Assert.Equal((HttpStatusCode.OK, Film), await Ask(_anna, "movie/19"));
        Assert.Equal((HttpStatusCode.OK, "on"), await GetState(_anna));
    }

    [Fact]
    public async Task A_Seerr_that_hangs_is_away_after_a_while()
    {
        await Save();
        var never = new TaskCompletionSource();
        _seerr.Wait = _ => never.Task;

        var asked = GetState(_anna);
        await Wait(() => _seerr.All.Any(one => one.What.EndsWith(_anna, StringComparison.Ordinal)));
        _sut.Clock.Pass(TimeSpan.FromSeconds(8));

        Assert.Equal((HttpStatusCode.OK, "unreachable"), await asked);
        never.SetResult();
    }

    [Fact]
    public async Task An_answer_that_takes_too_long_says_nothing_about_the_others()
    {
        await Save();
        await Ask(_anna, "movie/19");
        var never = new TaskCompletionSource();
        _seerr.Wait = what => what.StartsWith("GET tv/", StringComparison.Ordinal) ? never.Task : Task.CompletedTask;

        var asked = AskForState(_anna, "tv/1396");
        await Wait(() => _seerr.All.Any(one => one.What == "GET tv/1396"));
        await Ask(_anna, "movie/19");
        _sut.Clock.Pass(TimeSpan.FromSeconds(35));

        Assert.Equal((HttpStatusCode.FailedDependency, "unreachable"), await asked);
        Assert.Equal((HttpStatusCode.OK, Film), await Ask(_anna, "movie/19"));
        never.SetResult();
    }

    [Fact]
    public async Task A_key_that_no_longer_counts_is_on_the_page()
    {
        await Save();
        _seerr.Answers[$"GET user/jellyfin/{_anna}"] = (403, """{"status":403,"error":"You do not have permission to access this endpoint"}""");

        Assert.Equal((HttpStatusCode.OK, "unreachable"), await GetState(_anna));

        var (_, says) = await _sut.AskAs("administrator", "/everyfin/api/settings");
        Assert.Equal("Seerr does not take this key.", (string?)says!["features"]!["requests"]!["state"]);
    }

    [Fact]
    public async Task It_brings_the_proof_that_a_careful_Seerr_wants()
    {
        await Save();
        _seerr.WantsProof = true;
        _seerr.Answers["DELETE request/5"] = (204, "");

        Assert.Equal((HttpStatusCode.NoContent, ""), await GetText(_anna, "/api/v1/request/5", HttpMethod.Delete));
        Assert.All(_seerr.All.Where(asked => asked.What.StartsWith("GET", StringComparison.Ordinal)), asked => Assert.Null(asked.Cookie));
    }

    [Theory]
    [InlineData(202, """{"message":"No seasons available to request"}""", HttpStatusCode.Accepted)]
    [InlineData(401, """{"message":"You do not have permission to delete this request."}""", HttpStatusCode.Forbidden)]
    [InlineData(403, """{"message":"Movie Quota exceeded."}""", HttpStatusCode.Forbidden)]
    [InlineData(404, """{"message":"Request not found."}""", HttpStatusCode.NotFound)]
    [InlineData(409, """{"message":"Request for this media already exists."}""", HttpStatusCode.Conflict)]
    public async Task Why_Seerr_refuses_something_is_handed_on(int status, string says, HttpStatusCode expected)
    {
        await Save();
        var more = JsonNode.Parse(says)!;
        more["email"] = "somebody@example.org";
        _seerr.Answers["POST request/5/retry"] = (status, more.ToJsonString());

        Assert.Equal((expected, says), await GetText(_anna, "/api/v1/request/5/retry", HttpMethod.Post));
    }

    // An app takes what is above 500 for a server that is away.
    [Fact]
    public async Task A_fault_of_Seerr_is_none_of_Jellyfin()
    {
        await Save();
        _seerr.Answers["GET movie/19"] = (500, """{"message":"Unable to retrieve movie."}""");

        Assert.Equal((HttpStatusCode.FailedDependency, "failed"), await AskForState(_anna, "movie/19"));
        Assert.Equal((HttpStatusCode.OK, "on"), await GetState(_anna));
    }

    [Fact]
    public async Task Another_Seerr_is_asked_from_then_on()
    {
        await Save();
        await Ask(_anna, "movie/19");
        await using var next = new PretendedSeerr();
        await next.InitializeAsync();
        next.People[_anna] = (70, 32);
        next.Answers["GET movie/19"] = (200, """{"id":19}""");

        Assert.Null(await Save(next.Address));
        _seerr.Forget();

        Assert.Equal((HttpStatusCode.OK, """{"id":19}"""), await Ask(_anna, "movie/19"));
        Assert.Equal(["70"], next.Questions.Where(asked => asked.As is not null).Select(asked => asked.As));
        Assert.Empty(_seerr.All);
    }

    [Fact]
    public async Task Nobody_waits_for_it_when_the_server_ends()
    {
        await Save();
        var never = new TaskCompletionSource();
        _seerr.Wait = _ => never.Task;
        var asked = AskForState(_anna, "movie/19");
        await Wait(() => _seerr.All.Any(one => one.What.EndsWith(_anna, StringComparison.Ordinal)));

        await _sut.Stop().WaitAsync(TimeSpan.FromSeconds(10), TestContext.Current.CancellationToken);

        Assert.Equal((HttpStatusCode.FailedDependency, "failed"), await asked);
        never.SetResult();
    }

    [Fact]
    public async Task A_picture_comes_from_TMDB_and_is_kept()
    {
        await Save();
        _sut.Internet.Answer = () => new(HttpStatusCode.OK) { Content = new ByteArrayContent([1, 2, 3]) { Headers = { ContentType = new("image/jpeg") } } };
        _seerr.Forget();

        using var picture = await _sut.Ask($"{Requests}/picture/w342/aB-9_c.jpg", [$"X-Who: {_anna}"]);

        Assert.Equal(["https://image.tmdb.org/t/p/w342/aB-9_c.jpg"], _sut.Internet.Asked);
        Assert.Equal((HttpStatusCode.OK, "image/jpeg"), (picture.StatusCode, picture.Content.Headers.ContentType?.MediaType));
        Assert.Equal([1, 2, 3], await picture.Content.ReadAsByteArrayAsync(TestContext.Current.CancellationToken));
        Assert.Equal((false, TimeSpan.FromDays(365)), (picture.Headers.CacheControl!.NoStore, picture.Headers.CacheControl.MaxAge));
        Assert.Empty(picture.Headers.Pragma);
        Assert.Empty(_seerr.All);
    }

    [Theory]
    [InlineData("original/a.jpg")]
    [InlineData("w9999/a.jpg")]
    [InlineData("w342/a.svg")]
    [InlineData("w342/a")]
    [InlineData("w342/..%2Fa.jpg")]
    [InlineData("w342/a.jpg%0A")]
    [InlineData("w342/a.jpg%3Fx=.jpg")]
    [InlineData("w342/%40example.org.jpg")]
    public async Task What_is_no_picture_there_is_not_asked_for(string path)
    {
        await Save();

        Assert.Equal(HttpStatusCode.NotFound, (await GetText(_anna, $"/picture/{path}")).Status);
        Assert.Empty(_sut.Internet.Asked);
    }

    [Theory]
    [InlineData(HttpStatusCode.OK, "text/html", HttpStatusCode.FailedDependency)]
    [InlineData(HttpStatusCode.OK, "image/svg+xml", HttpStatusCode.FailedDependency)]
    [InlineData(HttpStatusCode.ServiceUnavailable, "text/html", HttpStatusCode.FailedDependency)]
    [InlineData(HttpStatusCode.NotFound, "text/html", HttpStatusCode.NotFound)]
    public async Task Anything_but_a_picture_stays_here(HttpStatusCode status, string kind, HttpStatusCode expected)
    {
        await Save();
        _sut.Internet.Answer = () => new(status) { Content = new StringContent("<script>") { Headers = { ContentType = new(kind) } } };

        var (found, says) = await GetText(_anna, "/picture/w342/a.jpg");

        Assert.Equal(expected, found);
        Assert.DoesNotContain("<script>", says, StringComparison.Ordinal);
    }

    [Fact]
    public async Task A_picture_that_leads_elsewhere_is_not_followed()
    {
        await Save();
        _sut.Internet.Answer = () => new(HttpStatusCode.Found) { Headers = { Location = new("https://elsewhere.example.org/a.jpg") } };

        Assert.Equal((HttpStatusCode.FailedDependency, "unreachable"), await GetWord(_anna, "/picture/w342/a.jpg"));
        Assert.Equal(["https://image.tmdb.org/t/p/w342/a.jpg"], _sut.Internet.Asked);
    }

    [Fact]
    public async Task Without_internet_there_are_no_pictures_and_all_else_is_there()
    {
        await Save();

        Assert.Equal((HttpStatusCode.FailedDependency, "unreachable"), await GetWord(_anna, "/picture/w342/a.jpg"));
        Assert.Equal((HttpStatusCode.OK, Film), await Ask(_anna, "movie/19"));
    }

    private static async Task Wait(Func<bool> isSo)
    {
        for (var i = 0; i < 500 && !isSo(); i++)
        {
            await Task.Delay(10, TestContext.Current.CancellationToken);
        }

        Assert.True(isSo());
    }

    // Once the action has returned its task, the save has joined the queue.
    private sealed class Actions : IAsyncActionFilter
    {
        private TaskCompletionSource? _next;

        public Task Next()
        {
            _next = new(TaskCreationOptions.RunContinuationsAsynchronously);
            return _next.Task;
        }

        public Task OnActionExecutionAsync(ActionExecutingContext context, ActionExecutionDelegate next)
        {
            var started = Interlocked.Exchange(ref _next, null);
            var answer = next();
            started?.SetResult();
            return answer;
        }
    }

    private string AddKnown(string name, Action<User>? change = null)
    {
        var id = _sut.AddAccount(name, change);
        _seerr.People[id] = (_seerr.People.Count + 10, 32);
        return id;
    }

    private Task<JsonNode> Test(string? address = null, string? key = null, string[]? without = null) =>
        SendSettings("/test", address, key, without);

    private async Task<string?> Save(string? address = null, string? key = null, string[]? without = null) =>
        (string?)(await SendSettings("", address, key, without))["problem"];

    private async Task<JsonNode> SendSettings(string path, string? address, string? key, string[]? without)
    {
        var settings = new { address = address ?? _seerr.Address, key = key ?? PretendedSeerr.Key, without = (without ?? []).Select(Guid.Parse) };
        var (status, says) = await _sut.AskAs("administrator", "/everyfin/api/settings/requests" + path, HttpMethod.Post, settings);
        Assert.Equal(HttpStatusCode.OK, status);
        Assert.DoesNotContain(PretendedSeerr.Key, says!.ToJsonString(), StringComparison.Ordinal);
        return says;
    }

    private async Task<JsonNode> GetSettings() => (await GetPage())["settings"]!;

    /// <summary>What the page says about how it stands.</summary>
    private async Task<string?> GetLine() => (string?)(await GetPage())["state"];

    private async Task<JsonNode> GetPage() => (await _sut.AskAs("administrator", "/everyfin/api/settings")).Says!["features"]!["requests"]!;

    private async Task<string> Describe(string who) => (await _sut.AskAs(who, "/everyfin/api/about")).Says!["features"]!["requests"]!.ToJsonString();

    private Task<(HttpStatusCode Status, string? State)> GetState(string who) => GetWord(who, "");

    private Task<(HttpStatusCode Status, string? State)> AskForState(string who, string question) => GetWord(who, $"/api/v1/{question}");

    private async Task<(HttpStatusCode Status, string? State)> GetWord(string who, string path, HttpMethod? method = null, object? content = null)
    {
        var (status, says) = await _sut.AskAs(who, Requests + path, method, content);
        return (status, (string?)says?["state"]);
    }

    private Task<(HttpStatusCode Status, string Says)> Ask(string who, string question) => GetText(who, $"/api/v1/{question}");

    private async Task<(HttpStatusCode Status, string Says)> GetText(string who, string path, HttpMethod? method = null, object? content = null)
    {
        using var answer = await _sut.Ask(Requests + path, [$"X-Who: {who}"], method, content);
        return (answer.StatusCode, await answer.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
    }
}
