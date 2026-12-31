using System.Net;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Data;
using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Requests;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Library;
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
    private readonly List<BaseItem> _titles = [];
    private readonly PretendedSeerr _seerr = new();
    private readonly string _anna;
    private int _reads;
    private Action? _duringRead;
    private EventHandler<ItemChangeEventArgs>? _added;
    private EventHandler<ItemChangeEventArgs>? _updated;
    private EventHandler<ItemChangeEventArgs>? _removed;

    public RequestsFeatureTests()
    {
        _sut = new([typeof(RequestsFeature)], configure: services =>
        {
            services.Configure<MvcOptions>(options => options.Filters.Add(_actions));
            services.AddSingleton(JellyfinStub.Create<ILibraryManager>(
                ("GetItemList", _ => ReadLibrary()),
                ("add_ItemAdded", given => _added += (EventHandler<ItemChangeEventArgs>)given[0]!),
                ("add_ItemUpdated", given => _updated += (EventHandler<ItemChangeEventArgs>)given[0]!),
                ("add_ItemRemoved", given => _removed += (EventHandler<ItemChangeEventArgs>)given[0]!),
                ("remove_ItemAdded", given => _added -= (EventHandler<ItemChangeEventArgs>)given[0]!),
                ("remove_ItemUpdated", given => _updated -= (EventHandler<ItemChangeEventArgs>)given[0]!),
                ("remove_ItemRemoved", given => _removed -= (EventHandler<ItemChangeEventArgs>)given[0]!)));
        });
        _anna = _sut.AddAccount("anna");
        _seerr.People[_anna] = (7, 32);
        _seerr.Answers["GET movie/19"] = (200, Film);
    }

    private List<BaseItem> ReadLibrary()
    {
        Interlocked.Increment(ref _reads);
        var found = _titles.ToList();
        _duringRead?.Invoke();
        return found;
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
        Assert.Equal(works + " Save changes to use it.", (string?)(await Test(key: "", without: [_anna]))["answer"]);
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
        Assert.Equal("It works. Seerr did not give its version and the number of people it knows. Save changes to use it.", (string?)tested["answer"]);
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
        Assert.Equal("This Seerr is not set up yet.", await SaveWhen(() => _seerr.Facts["mediaServerType"] = 4));
        Assert.Equal("This Seerr is not set up yet.", await SaveWhen(() => _seerr.Facts["initialized"] = false));
        Assert.Equal($"There is no Seerr at {address}.", await SaveWhen(() => _seerr.Facts.Remove("mediaServerType")));
        Assert.Equal($"There is no Seerr at {address}.", await SaveWhen(() => _seerr.Answers["GET settings/public"] = (200, "<html>")));
        Assert.Equal($"Nobody answers at {address}.", await SaveWhen(() => _seerr.Answers["GET settings/public"] = (502, "")));
        Assert.Equal(
            $"{address} leads on to https://seerr.example.org/. Enter the address that is meant.",
            await SaveWhen(() => _seerr.Answers["GET settings/public"] = (301, "https://seerr.example.org/")));
        Assert.False(File.Exists(_sut.At("config/everyfin.json")));
    }

    [Theory]
    [InlineData(1, "Plex")]
    [InlineData(3, "Emby")]
    public async Task Only_an_administrator_can_see_the_choices_including_whoever_is_on_the_last_page(int kind, string name)
    {
        _seerr.Facts["mediaServerType"] = kind;
        for (var i = 1; i <= 201; i++)
        {
            _seerr.Add(i, $"reader{i}");
        }

        var test = await Test();
        Assert.Null(test["problem"]);
        Assert.Contains(name, (string?)test["answer"]);
        var users = test["details"]!["users"]!.AsArray();
        Assert.Equal(201, users.Count);
        Assert.Equal("reader201@example.org", (string?)users.Last()!["email"]);
        Assert.DoesNotContain("private", users.ToJsonString(), StringComparison.Ordinal);
        Assert.Equal("off", (await GetState(_anna)).State);
        Assert.Equal("Seerr does not take this key.", await Save(key: "bad"));
        Assert.Null(await Save());
        Assert.Contains(name, await GetLine());
        Assert.Equal("on", (string?)JsonNode.Parse(await Describe(_anna))!["state"]);
        Assert.Equal(HttpStatusCode.Forbidden, (await _sut.AskAs(_anna, "/everyfin/api/settings/requests/test", HttpMethod.Post, new { })).Status);
        _seerr.Forget();
        Assert.Equal((HttpStatusCode.OK, "unknown_there"), await GetState(_anna));
        Assert.Equal((HttpStatusCode.Forbidden, "unknown_there"), await AskForState(_anna, "auth/me"));
        Assert.Empty(_seerr.All);
    }

    [Fact]
    public async Task Only_the_choices_in_the_example_are_saved_and_Nobody_stays_Nobody()
    {
        _seerr.Facts["mediaServerType"] = 1;
        _seerr.Add(8, "someone");
        var other = _sut.AddAccount("someone");
        JsonNode Example(string name) => JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "examples", "settings", name + ".json"))
            .Replace("http://seerr.example.org", _seerr.Address, StringComparison.Ordinal)
            .Replace("7a1d3c52-6f0e-4b7b-9d5e-0c1f2a3b4c5d", Guid.Parse(_anna).ToString(), StringComparison.Ordinal)
            .Replace("9d751fae-4776-4dc9-8722-23a17efa97ff", Guid.Parse(other).ToString(), StringComparison.Ordinal))!;

        Assert.True(JsonNode.DeepEquals(Example("test-plex"), await Test()));
        Assert.Null(await Save());
        var sent = Example("save-plex");
        var (_, result) = await _sut.AskAs("administrator", "/everyfin/api/settings/requests", HttpMethod.Post, sent);
        Assert.Null(result!["problem"]);
        Assert.True(JsonNode.DeepEquals(sent["matching"], (await GetSettings())["matching"]));
        Assert.Equal("on", (await GetState(_anna)).State);
        Assert.Equal("unknown_there", (await GetState(other)).State);
    }

    [Theory]
    [InlineData("""{"pageInfo":{"results":1},"results":[]}""")]
    [InlineData("""{"pageInfo":{"results":1},"results":[{"id":0,"createdAt":"2026-01-10T12:00:00.000Z"}]}""")]
    [InlineData("""{"pageInfo":{"results":1},"results":[{"id":1,"createdAt":"yesterday"}]}""")]
    [InlineData("""{"pageInfo":{"results":2},"results":[{"id":1,"createdAt":"2026-01-10T12:00:00.000Z"}]}""")]
    public async Task Nobody_chooses_from_an_incomplete_or_uncertain_list(string list)
    {
        _seerr.Facts["mediaServerType"] = 3;
        _seerr.Answers["GET user"] = (200, list);
        var tested = await Test();
        Assert.Null(tested["details"]);
        Assert.NotNull(tested["problem"]);
        Assert.Equal((string?)tested["problem"], await Save());
        Assert.Equal("off", (await GetState(_anna)).State);
    }

    [Fact]
    public async Task Settings_from_before_matching_work_without_asking_anything_more()
    {
        await using var older = new WebServer([typeof(RequestsFeature)]);
        var person = older.AddAccount("anna");
        _seerr.People[person] = (7, 32);
        Directory.CreateDirectory(older.At("config"));
        var before = new { requests = new { address = _seerr.Address, key = PretendedSeerr.Key, without = Array.Empty<Guid>() } };
        File.WriteAllText(older.At("config/everyfin.json"), JsonSerializer.Serialize(before));
        await older.InitializeAsync();

        var (_, answer) = await older.AskAs(person, Requests + "/api/v1/movie/19");
        Assert.Equal(Film, answer!.ToJsonString());
        Assert.Equal([$"GET user/jellyfin/{person}", "GET movie/19"], _seerr.All.Select(one => one.What));
    }

    private object Match(params string[] readers) => new
    {
        address = _seerr.Address,
        kind = 1,
        choices = readers.ToDictionary(Guid.Parse, _ => new { id = 8, createdAt = "2026-01-10T12:00:00.000Z" }),
    };

    private async Task MatchAnna(int rights = 32)
    {
        _seerr.Facts["mediaServerType"] = 1;
        _seerr.Add(8, "someone", rights);
        Assert.Null((await SendSettings("", null, null, null, Match(_anna)))["problem"]);
    }

    [Fact]
    public async Task Two_people_can_share_an_account_and_its_rights_but_an_age_limit_and_Not_for_come_first()
    {
        var ben = _sut.AddAccount("ben");
        var junior = _sut.AddAccount("junior", user => user.MaxParentalRatingScore = 6);
        var nora = _sut.AddAccount("nora");
        _seerr.Facts["mediaServerType"] = 1;
        var user = _seerr.Add(8, "someone");
        await SendSettings("", null, null, [nora], Match(_anna, ben, junior, nora));
        _seerr.Forget();

        Assert.Equal((HttpStatusCode.OK, "not_for_you"), await GetState(junior));
        Assert.Equal((HttpStatusCode.Forbidden, "not_for_you"), await AskForState(nora, "auth/me"));
        Assert.Empty(_seerr.All);
        Assert.Equal((HttpStatusCode.OK, """{"id":8,"permissions":32}"""), await Ask(_anna, "auth/me"));
        user["permissions"] = 2;
        Assert.Equal((HttpStatusCode.OK, """{"id":8,"permissions":2}"""), await Ask(ben, "auth/me"));
        Assert.All(_seerr.All.Where(one => one.What == "GET auth/me"), one => Assert.Equal("8", one.As));
        Assert.DoesNotContain("someone", File.ReadAllText(_sut.At("config/everyfin.json")), StringComparison.Ordinal);
    }

    [Theory]
    [InlineData(404, "{}")]
    [InlineData(200, """{"id":8,"createdAt":"2026-01-10T12:00:01.000Z","permissions":2}""")]
    [InlineData(200, """{"id":9,"createdAt":"2026-01-10T12:00:00.000Z","permissions":2}""")]
    [InlineData(200, """{"id":8,"permissions":2}""")]
    public async Task A_missing_or_reused_number_never_gets_even_a_question_as_that_person(int status, string says)
    {
        await MatchAnna();
        Assert.Equal("on", (await GetState(_anna)).State);
        _seerr.Forget();
        _seerr.Answers["GET user/8"] = (status, says);

        Assert.Equal("unknown_there", (await GetState(_anna)).State);
        Assert.Equal((HttpStatusCode.Forbidden, "unknown_there"), await AskForState(_anna, "movie/19"));
        Assert.Equal((HttpStatusCode.Forbidden, "unknown_there"), await GetWord(_anna, "/api/v1/request/1", HttpMethod.Delete));
        Assert.All(_seerr.All, asked => Assert.True(asked.As is null && asked.What is "GET user/8" or "GET settings/public"));
    }

    [Fact]
    public async Task Nobody_gets_an_administrators_answer_when_Seerr_answers_for_the_wrong_person()
    {
        await MatchAnna();
        _seerr.Answers["GET auth/me"] = (200, """{"id":1,"permissions":2,"displayName":"private"}""");

        Assert.Equal((HttpStatusCode.Forbidden, "unknown_there"), await AskForState(_anna, "auth/me?language=en"));
    }

    [Fact]
    public async Task No_rights_go_to_the_person_who_has_somebody_elses_number_by_the_time_Seerr_answers()
    {
        await MatchAnna();
        _seerr.Answers["GET auth/me"] = (200, """{"id":8,"createdAt":"2026-01-10T12:00:01Z","permissions":2}""");

        Assert.Equal((HttpStatusCode.Forbidden, "unknown_there"), await AskForState(_anna, "auth/me"));
    }

    [Theory]
    [InlineData("kind")]
    [InlineData("account")]
    [InlineData("same")]
    public async Task Only_the_same_account_on_the_same_Seerr_can_repeat_a_change_after_a_refused_token(string changed)
    {
        await MatchAnna();
        _seerr.Forget();
        _seerr.Answers["DELETE request/1"] = (204, "");
        _seerr.Wait = what =>
        {
            if (what == "DELETE request/1")
            {
                _seerr.WantsProof = true;
                if (changed == "kind")
                {
                    _seerr.Facts["mediaServerType"] = 3;
                }
                else if (changed == "account")
                {
                    _seerr.Users[8]["createdAt"] = "2026-01-10T12:00:01Z";
                }
            }

            return Task.CompletedTask;
        };

        var answer = await GetWord(_anna, "/api/v1/request/1", HttpMethod.Delete);
        if (changed == "same")
        {
            Assert.Equal(HttpStatusCode.NoContent, answer.Status);
        }
        else
        {
            Assert.Equal((HttpStatusCode.Forbidden, "unknown_there"), answer);
        }

        Assert.Equal(changed == "same" ? 2 : 1, _seerr.All.Count(one => one.As is not null));
        Assert.Equal(2, _seerr.All.Count(one => one.What == "GET user/8"));
        Assert.Equal(2, _seerr.All.Count(one => one.What == "GET settings/public"));
    }

    [Fact]
    public async Task Checking_the_account_does_not_wait_for_the_kind_but_the_question_waits_for_both()
    {
        await MatchAnna();
        _seerr.Forget();
        var slow = new TaskCompletionSource();
        _seerr.Wait = what => what == "GET settings/public" ? slow.Task : Task.CompletedTask;
        var asked = Ask(_anna, "auth/me");
        try
        {
            await Wait(() => _seerr.All.Length >= 2);
            Assert.Equal(["GET settings/public", "GET user/8"], _seerr.All.Select(one => one.What).Order());
        }
        finally
        {
            slow.SetResult();
        }

        Assert.Equal(HttpStatusCode.OK, (await asked).Status);
    }

    [Fact]
    public async Task A_slow_account_answer_does_not_cancel_the_pause_after_public_settings_failed()
    {
        await MatchAnna();
        var matching = (await GetSettings())["matching"]!.Deserialize<Matching>(JsonSerializerOptions.Web);
        using var http = new HttpClient();
        var connection = new Seerr(http, _seerr.Address, PretendedSeerr.Key, WebServer.Id, _sut.Clock);
        var slow = new TaskCompletionSource();
        _seerr.Wait = what => what == "GET user/8" ? slow.Task : Task.CompletedTask;
        _seerr.Answers["GET settings/public"] = (502, "");
        var asked = connection.Find(Guid.Parse(_anna), matching, TestContext.Current.CancellationToken);
        try
        {
            await Wait(() => connection.GetState(null) is not null);
        }
        finally
        {
            slow.SetResult();
        }

        await Assert.ThrowsAsync<SeerrIsAwayException>(() => asked);
        _seerr.Forget();
        await Assert.ThrowsAsync<SeerrIsAwayException>(() => connection.Find(Guid.Parse(_anna), matching, TestContext.Current.CancellationToken));
        Assert.Empty(_seerr.All);
    }

    [Theory]
    [InlineData(401, "Seerr does not take this key.")]
    [InlineData(403, "Seerr does not take this key.")]
    [InlineData(2, "This Seerr now uses another kind of server. Test the connection again before saving the accounts.")]
    [InlineData(3, "This Seerr now uses another kind of server. Test the connection again before saving the accounts.")]
    public async Task A_tested_replacement_that_now_refuses_Save_does_not_replace_the_working_connection(int refusal, string why)
    {
        await MatchAnna();
        var before = await GetSettings();
        await using var other = new PretendedSeerr();
        await other.InitializeAsync();
        other.Facts["mediaServerType"] = 1;
        other.Add(4, "newcomer");
        var draft = (await Test(other.Address))["details"]!["matching"]!;
        if (refusal >= 400)
        {
            other.Answers["GET user"] = (refusal, "{}");
        }
        else
        {
            other.Facts["mediaServerType"] = refusal;
            other.Jellyfin = Guid.NewGuid().ToString();
            other.Answers["GET user"] = (503, "");
        }

        var answer = await SendSettings("", other.Address, null, [_anna], draft);
        Assert.Equal(why, (string?)answer["problem"]);
        Assert.True(JsonNode.DeepEquals(before, await GetSettings()));
        Assert.Equal("on", (await GetState(_anna)).State);
    }

    [Fact]
    public async Task A_Seerr_that_now_names_another_Jellyfin_refuses_a_save_at_the_saved_address()
    {
        Assert.Null(await Save());
        var before = await GetSettings();
        _seerr.Jellyfin = Guid.NewGuid().ToString();
        Assert.Equal("This Seerr belongs to another Jellyfin.", await Save(key: "", without: [_anna]));
        Assert.True(JsonNode.DeepEquals(before, await GetSettings()));
    }

    [Theory]
    [InlineData(403, "Forbidden", "Seerr does not take this key.")]
    [InlineData(200, "{}", "Seerr could not give the list of people.")]
    public async Task A_refusal_at_the_saved_address_cannot_change_even_who_is_left_out(int status, string answer, string why)
    {
        await MatchAnna();
        var before = await GetSettings();
        _seerr.Answers["GET user"] = (status, answer);
        Assert.Equal(why, await Save(key: "", without: [_anna]));
        Assert.True(JsonNode.DeepEquals(before, await GetSettings()));
    }

    [Fact]
    public async Task A_timeout_keeps_the_choices_for_the_connection_that_was_tested()
    {
        _seerr.Facts["mediaServerType"] = 1;
        _seerr.Add(8, "someone");
        Assert.Null((await Test())["problem"]);
        _seerr.Forget();
        var slow = new TaskCompletionSource();
        _seerr.Wait = _ => slow.Task;
        try
        {
            var saving = SendSettings("", null, null, null, Match(_anna));
            await Wait(() => _seerr.All.Length > 0);
            _sut.Clock.Pass(Seerr.Patience);
            Assert.Null((await saving)["problem"]);
            Assert.Equal(8, (int)(await GetSettings())["matching"]!["choices"]![Guid.Parse(_anna).ToString()]!["id"]!);
        }
        finally
        {
            slow.SetResult();
        }
    }

    [Theory]
    [InlineData(0, 1, 502)]
    [InlineData(2, 1, 500)]
    [InlineData(1, 3, 503)]
    public async Task What_was_chosen_after_a_test_is_kept_even_if_Seerr_goes_away_before_Save(int before, int after, int status)
    {
        _seerr.Add(8, "someone");
        if (before > 0)
        {
            _seerr.Facts["mediaServerType"] = before;
            Assert.Null(await Save());
        }

        _seerr.Facts["mediaServerType"] = after;
        var tested = (await Test())["details"]!;
        var choices = tested["matching"]!;
        choices["choices"]![Guid.Parse(_anna).ToString()] = tested["users"]![0]!["account"]!.DeepClone();
        _seerr.Answers[status == 500 ? "GET user" : "GET settings/public"] = (status, "Server error");

        Assert.Null((await SendSettings("", null, null, null, choices))["problem"]);
        Assert.True(JsonNode.DeepEquals(choices, (await GetSettings())["matching"]));
        _seerr.Answers.Clear();
        _seerr.Forget();
        Assert.Equal("unreachable", (await GetState(_anna)).State);
        Assert.Empty(_seerr.All);
        _sut.Clock.Pass(Seerr.Pause);
        Assert.Equal("on", (await GetState(_anna)).State);
        Assert.Contains(_seerr.All, one => one.What == "GET user/8");
    }

    [Fact]
    public async Task Choosing_Nobody_while_Seerr_is_away_stops_a_change_still_waiting_for_the_old_account()
    {
        await MatchAnna();
        var matching = (await GetSettings())["matching"]!;
        matching["choices"]![Guid.Parse(_anna).ToString()] = null;
        var slow = new TaskCompletionSource();
        _seerr.Wait = what => what == "GET user/8" ? slow.Task : Task.CompletedTask;
        var asked = GetWord(_anna, "/api/v1/request/1", HttpMethod.Delete);
        try
        {
            await Wait(() => _seerr.All.Any(one => one.What == "GET user/8"));
            _seerr.Answers["GET settings/public"] = (502, "");
            Assert.Null((await SendSettings("", null, "", null, matching))["problem"]);
        }
        finally
        {
            slow.SetResult();
        }

        await asked;
        Assert.DoesNotContain(_seerr.All, one => one.As is not null);
        Assert.Contains("Nobody answers", await GetLine());
    }

    [Fact]
    public async Task An_old_answer_is_withheld_as_soon_as_Save_begins_even_while_the_new_connection_is_being_checked()
    {
        await MatchAnna();
        _seerr.Forget();
        var read = new TaskCompletionSource();
        var saving = new TaskCompletionSource();
        _seerr.Wait = what => what == "GET auth/me" ? read.Task : Task.CompletedTask;
        var answer = Ask(_anna, "auth/me");
        await Wait(() => _seerr.All.Any(one => one.What == "GET auth/me"));
        _seerr.Wait = what => what == "GET settings/public" ? saving.Task : Task.CompletedTask;
        var saved = SendSettings("", null, "", null, Match());
        try
        {
            await Wait(() => _seerr.All.Count(one => one.What == "GET settings/public") == 2);
            read.SetResult();
            Assert.Equal(HttpStatusCode.FailedDependency, (await answer).Status);
        }
        finally
        {
            read.TrySetResult();
            saving.SetResult();
        }

        Assert.Null((await saved)["problem"]);
        Assert.Equal("unknown_there", (await GetState(_anna)).State);
    }

    [Fact]
    public async Task No_new_person_is_added_when_Seerr_changes_to_Plex_before_the_next_save()
    {
        await Save();
        _seerr.Facts["mediaServerType"] = 1;
        _seerr.Forget();

        Assert.Equal("unknown_there", (await GetState(_sut.AddAccount("newcomer"))).State);
        Assert.DoesNotContain(_seerr.All, asked => asked.What == "POST user/import-from-jellyfin");
    }

    [Fact]
    public async Task Choosing_Nobody_counts_also_while_the_saved_Seerr_is_away()
    {
        await MatchAnna();
        var matching = (await GetSettings())["matching"]!;
        matching["choices"]![Guid.Parse(_anna).ToString()] = null;
        _seerr.Answers["GET settings/public"] = (502, "");

        Assert.Null((await SendSettings("", null, "", null, matching))["problem"]);
        _seerr.Answers.Clear();
        _sut.Clock.Pass(Seerr.Pause);
        _seerr.Forget();
        Assert.Equal("unknown_there", (await GetState(_anna)).State);
        Assert.Empty(_seerr.All);
    }

    [Fact]
    public async Task The_numbers_belong_to_one_address_and_one_kind_of_server_only()
    {
        await MatchAnna();
        var before = Match(_anna);
        _seerr.Facts["mediaServerType"] = 3;
        Assert.Equal("unknown_there", (await GetState(_anna)).State);
        Assert.NotNull((await SendSettings("", null, "", null, before))["problem"]);
        Assert.Equal("unknown_there", (await GetState(_anna)).State);
        await using var other = new PretendedSeerr();
        await other.InitializeAsync();
        other.Facts["mediaServerType"] = 1;
        other.Add(8, "someone");
        Assert.NotNull((await SendSettings("", other.Address, null, null, before))["problem"]);
        Assert.Equal("unknown_there", (await GetState(_anna)).State);
        Assert.DoesNotContain(other.All, asked => asked.As is not null);
    }

    [Fact]
    public async Task An_app_connects_as_before_and_uses_the_item_here_even_when_Seerr_has_no_record_of_it()
    {
        await MatchAnna();
        Assert.Equal(2, (int)(await _sut.AskAs(_anna, Requests + "/api/v1/settings/public")).Says!["mediaServerType"]!);
        var film = new Movie { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "19" } };
        _titles.Add(film);
        _titles.Add(new Series { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "19" } });
        _titles.Add(Part(_titles[1], 1, 1));
        _seerr.Answers["GET search"] = (200, """{"results":[{"mediaType":"movie","id":19},{"mediaType":"tv","id":19}]}""");

        var media = (await _sut.AskAs(_anna, Requests + "/api/v1/movie/19")).Says!["mediaInfo"]!;
        Assert.Equal(film.Id.ToString("N"), (string?)media["jellyfinMediaId"]);
        Assert.Equal(5, (int)media["status"]!);
        var cards = (await _sut.AskAs(_anna, Requests + "/api/v1/search")).Says!["results"]!;
        Assert.Equal(film.Id.ToString("N"), (string?)cards[0]!["mediaInfo"]!["jellyfinMediaId"]);
        Assert.Equal(_titles[1].Id.ToString("N"), (string?)cards[1]!["mediaInfo"]!["jellyfinMediaId"]);
    }

    [Fact]
    public async Task A_series_can_be_found_by_its_TVDB_number_and_the_other_servers_seasons_and_IDs_do_not_count()
    {
        await MatchAnna();
        _seerr.Answers["GET tv/12"] = (200, """
            {"id":12,"externalIds":{"tvdbId":43},"mediaInfo":{"mediaType":"tv","tmdbId":12,"status":4,"status4k":5,
             "jellyfinMediaId":"elsewhere","jellyfinMediaId4k":"elsewhere","seasons":[{"seasonNumber":2,"status":5,"status4k":4}],
             "requests":[{"type":"tv","id":1,"status":5,"seasons":[{"seasonNumber":2,"status":5}],"requestedBy":{"id":8,"displayName":"private"}}]}}
            """);
        var path = Requests + "/api/v1/tv/12";
        var media = (await _sut.AskAs(_anna, path)).Says!["mediaInfo"]!;
        Assert.DoesNotContain("elsewhere", media.ToJsonString(), StringComparison.Ordinal);
        Assert.DoesNotContain("private", media.ToJsonString(), StringComparison.Ordinal);
        Assert.Equal(1, (int)media["status"]!);
        Assert.Equal(1, (int)media["status4k"]!);
        Assert.Equal(1, (int)media["seasons"]![0]!["status"]!);
        Assert.Equal(2, (int)media["requests"]![0]!["seasons"]![0]!["status"]!);

        var series = new Series { Id = Guid.NewGuid(), ProviderIds = { ["Tvdb"] = "43" } };
        _titles.AddRange([series, Part(series, 2, 1)]);
        _added!.Invoke(this, new() { Item = series });
        _sut.Clock.Pass(TimeSpan.FromMinutes(1));
        var found = await AfterRefresh("tv/12", item => item?["jellyfinMediaId"] is not null);
        Assert.Equal(series.Id.ToString("N"), (string?)found["jellyfinMediaId"]);
    }

    private static Episode Part(BaseItem series, int season, int number, int width = 1920) => new()
    {
        Id = Guid.NewGuid(),
        SeriesId = series.Id,
        ParentIndexNumber = season,
        IndexNumber = number,
        Width = width,
    };

    private async Task<JsonNode> Media(string path)
    {
        var (status, says) = await _sut.AskAs(_anna, Requests + "/api/v1/" + path);
        Assert.Equal(HttpStatusCode.OK, status);
        return says!["mediaInfo"]!;
    }

    [Theory]
    [InlineData("movie")]
    [InlineData("tv")]
    public async Task With_Plex_the_download_changes_between_two_reads_of_the_library(string kind)
    {
        await MatchAnna();
        var path = kind + "/19";
        var episode = kind == "tv" ? new { seasonNumber = 1, episodeNumber = 2 } : null;
        foreach (var left in new[] { 100, 77, 40, 0 })
        {
            var file = new { downloadId = "a", status = "downloading", size = 100, sizeLeft = left, timeLeft = "00:02:00", episode };
            var mediaInfo = new { status = 3, downloadStatus = new[] { file } };
            _seerr.Answers["GET " + path] = (200, JsonSerializer.Serialize(new { id = 19, mediaInfo }));
            var media = await Media(path);
            Assert.True(JsonNode.DeepEquals(JsonSerializer.SerializeToNode(file), media["downloadStatus"]![0]));
            Assert.Null(media["jellyfinMediaId"]);
            Assert.Equal(1, _reads);
            _sut.Clock.Pass(TimeSpan.FromSeconds(15));
        }
    }

    [Fact]
    public async Task A_film_request_keeps_Seerrs_own_status_for_each_quality_alongside_the_local_one()
    {
        const string media = """{"mediaType":"movie","tmdbId":19,"status":2,"status4k":5}""";
        _seerr.Answers["GET request"] = (200, $$"""{"results":[{"type":"movie","status":1,"media":{{media}}}]}""");
        _seerr.Answers["GET movie/19"] = (200, $$"""{"id":19,"mediaInfo":{{media}}}""");
        async Task<JsonNode> Listed() => (await _sut.AskAs(_anna, Requests + "/api/v1/request")).Says!["results"]![0]!["media"]!;
        await Save();
        Assert.True(JsonNode.DeepEquals(JsonNode.Parse(media), await Listed()));

        await MatchAnna();
        _seerr.Facts["movie4kEnabled"] = true;
        _titles.Add(new Movie { Id = Guid.NewGuid(), Width = 1920, ProviderIds = { ["Tmdb"] = "19" } });
        foreach (var answer in new[] { await Listed(), await Media("movie/19") })
        {
            Assert.Equal((5, 1), ((int)answer["status"]!, (int)answer["status4k"]!));
            Assert.Equal((2, 5), ((int?)answer["seerrStatus"], (int?)answer["seerrStatus4k"]));
        }
    }

    [Theory]
    [InlineData("movie")]
    [InlineData("tv")]
    public async Task A_blocked_title_stays_blocked_in_both_qualities_even_when_playable_here(string kind)
    {
        await MatchAnna();
        _seerr.Facts["movie4kEnabled"] = true;
        _seerr.Facts["series4kEnabled"] = true;
        var series = new Series { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "19" } };
        _titles.AddRange([series, Part(series, 1, 1), Part(series, 1, 1, 3840),
            new Movie { Id = Guid.NewGuid(), Width = 1920, ProviderIds = { ["Tmdb"] = "19" } },
            new Movie { Id = Guid.NewGuid(), Width = 3840, ProviderIds = { ["Tmdb"] = "19" } }]);
        _seerr.Answers[$"GET {kind}/19"] = (200, """
            {"id":19,"seasons":[{"seasonNumber":1,"episodeCount":2}],"mediaInfo":{"status":6,"status4k":6}}
            """);
        var media = await Media($"{kind}/19");
        Assert.Equal((6, 6), ((int)media["status"]!, (int)media["status4k"]!));
    }

    [Fact]
    public async Task Each_copy_of_a_film_opens_at_its_own_quality_if_Seerr_has_a_separate_4K_server_for_films()
    {
        await MatchAnna();
        var wide = new Movie { Id = Guid.NewGuid(), Width = 2001, ProviderIds = { ["Tmdb"] = "19" } };
        _titles.Add(wide);
        _seerr.Answers["GET movie/19"] = (200, """
            {"id":19,"mediaInfo":{"status":5,"status4k":5,"requests":[{"type":"movie","is4k":true,"status":5},{"type":"movie","status":5}]}}
            """);
        _seerr.Facts["series4kEnabled"] = true;
        var together = await Media("movie/19");
        Assert.Equal(wide.Id.ToString("N"), (string?)together["jellyfinMediaId"]);
        Assert.Null(together["jellyfinMediaId4k"]);
        _seerr.Facts["movie4kEnabled"] = true;
        var apart = await Media("movie/19");
        Assert.Null(apart["jellyfinMediaId"]);
        Assert.Equal(wide.Id.ToString("N"), (string?)apart["jellyfinMediaId4k"]);
        Assert.Equal(1, (int)apart["status"]!);
        Assert.Equal(5, (int)apart["status4k"]!);
        Assert.Equal(5, (int)apart["requests"]![0]!["status"]!);
        Assert.Equal(2, (int)apart["requests"]![1]!["status"]!);
        var other = new Movie { Id = Guid.NewGuid(), Width = 2000, PrimaryVersionId = wide.Id.ToString("N") };
        _titles.Add(other);
        _added!.Invoke(this, new() { Item = other });
        _sut.Clock.Pass(TimeSpan.FromMinutes(1));
        var both = await AfterRefresh("movie/19", media => media?["jellyfinMediaId"] is not null);
        Assert.Equal(other.Id.ToString("N"), (string?)both["jellyfinMediaId"]);
        Assert.Equal(wide.Id.ToString("N"), (string?)both["jellyfinMediaId4k"]);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task A_disc_placeholder_or_a_virtual_film_never_completes_a_request(bool disc)
    {
        await MatchAnna();
        _titles.Add(new Movie { Id = Guid.NewGuid(), IsPlaceHolder = disc, IsVirtualItem = !disc, ProviderIds = { ["Tmdb"] = "19" } });
        _seerr.Answers["GET movie/19"] = (200, """{"id":19,"mediaInfo":{"status":5,"requests":[{"type":"movie","status":5}]}}""");
        var media = await Media("movie/19");
        Assert.Null(media["jellyfinMediaId"]);
        Assert.Equal(1, (int)media["status"]!);
        Assert.Equal(2, (int)media["requests"]![0]!["status"]!);
    }

    [Fact]
    public async Task Only_playable_episodes_count_towards_a_season_and_only_regular_seasons_towards_a_series()
    {
        await MatchAnna();
        var series = new Series { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "12" } };
        var placeholder = Part(series, 2, 1);
        placeholder.IsPlaceHolder = true;
        var missing = Part(series, 2, 2);
        missing.IsVirtualItem = true;
        _titles.AddRange([series, placeholder, missing]);
        _seerr.Answers["GET tv/12"] = (200, """
            {"id":12,"seasons":[{"seasonNumber":0,"episodeCount":4},{"seasonNumber":1,"episodeCount":2},{"seasonNumber":2,"episodeCount":2}],
             "mediaInfo":{"status":5,"status4k":5,"seasons":[{"seasonNumber":2,"status":5}],
             "requests":[{"type":"tv","status":5,"seasons":[{"seasonNumber":1,"status":5},{"seasonNumber":2,"status":5}]}]}}
            """);
        var empty = await Media("tv/12");
        Assert.Null(empty["jellyfinMediaId"]);
        Assert.Equal(1, (int)empty["status"]!);
        var first = Part(series, 1, 1);
        first.IndexNumberEnd = 2;
        _titles.Add(first);
        _added!.Invoke(this, new() { Item = first });
        _sut.Clock.Pass(TimeSpan.FromMinutes(1));
        var some = await AfterRefresh("tv/12", media => (int?)media?["status"] == 4);
        Assert.Equal(4, (int)some["status"]!);
        Assert.Equal(5, (int)some["seasons"]!.AsArray().Single(season => (int)season!["seasonNumber"]! == 1)!["status"]!);
        Assert.Equal(2, (int)some["requests"]![0]!["status"]!);
        Assert.Equal(5, (int)some["requests"]![0]!["seasons"]![0]!["status"]!);
        Assert.Equal(2, (int)some["requests"]![0]!["seasons"]![1]!["status"]!);
        _titles.AddRange([Part(series, 2, 1), Part(series, 2, 1)]);
        _added.Invoke(this, new() { Item = _titles[^1] });
        _sut.Clock.Pass(TimeSpan.FromMinutes(1));
        var partial = await AfterRefresh("tv/12", media => (int?)media?["requests"]![0]!["status"] == 5);
        Assert.Equal(4, (int)partial["seasons"]![0]!["status"]!);
        Assert.Equal(5, (int)partial["requests"]![0]!["status"]!);
        _titles.Add(Part(series, 2, 2));
        _added.Invoke(this, new() { Item = _titles[^1] });
        _sut.Clock.Pass(TimeSpan.FromMinutes(1));
        await AfterRefresh("tv/12", media => (int?)media?["status"] == 5);
    }

    [Fact]
    public async Task Without_episode_counts_only_seasons_available_in_Seerr_and_playable_here_are_complete_at_each_quality()
    {
        await MatchAnna();
        var example = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "examples", "requests", "plex-series.json")))!;
        var expected = example["says"]!["results"]![0]!;
        var first = new Series { Id = Guid.Parse((string)expected["media"]!["jellyfinMediaId"]!), ProviderIds = { ["Tmdb"] = "12" } };
        var other = new Series { Id = Guid.Parse((string)expected["media"]!["jellyfinMediaId4k"]!), ProviderIds = { ["Tmdb"] = "12" } };
        _titles.AddRange([first, other, Part(first, 1, 1), Part(other, 2, 1, 3840)]);
        _seerr.Answers["GET request"] = (200, """
            {"results":[{"type":"tv","is4k":true,"status":5,"seasons":[{"seasonNumber":2,"status":5}],
             "media":{"mediaType":"tv","tmdbId":12,"seasons":[{"seasonNumber":1,"status":5,"status4k":5},{"seasonNumber":2,"status":5,"status4k":1}]}}]}
            """);
        async Task<JsonNode> Listed() => (await _sut.AskAs(_anna, Requests + "/api/v1/request")).Says!["results"]![0]!;
        _seerr.Facts["movie4kEnabled"] = true;
        Assert.Equal(5, (int)(await Listed())["media"]!["status"]!);
        _seerr.Facts["series4kEnabled"] = true;
        var request = await Listed();
        Assert.True(JsonNode.DeepEquals(expected, request), request.ToJsonString());
    }

    private async Task<JsonNode> AfterRefresh(string path, Func<JsonNode?, bool> ready)
    {
        for (var i = 0; i < 100; i++)
        {
            var media = await Media(path);
            if (ready(media))
            {
                return media;
            }
        }

        throw new InvalidOperationException("The new library never appeared.");
    }

    [Fact]
    public async Task Removing_a_whole_season_takes_its_episodes_and_the_finished_request_with_it()
    {
        await MatchAnna();
        var series = new Series { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "12" } };
        var season = new Season { Id = Guid.NewGuid(), SeriesId = series.Id, IndexNumber = 1 };
        var episode = Part(series, 1, 1);
        episode.SeasonId = season.Id;
        _titles.AddRange([series, episode, Part(series, 2, 1)]);
        _seerr.Answers["GET tv/12"] = (200, """
            {"id":12,"seasons":[{"seasonNumber":1,"episodeCount":1},{"seasonNumber":2,"episodeCount":1}],
             "mediaInfo":{"seasons":[{"seasonNumber":1,"status":5}],
             "requests":[{"type":"tv","status":5,"seasons":[{"seasonNumber":1,"status":5}]}]}}
            """);
        Assert.Equal(5, (int)(await Media("tv/12"))["status"]!);
        _titles.Remove(episode);
        _removed!.Invoke(this, new() { Item = season });
        _sut.Clock.Pass(TimeSpan.FromMinutes(1));

        Assert.Equal(5, (int)(await Media("tv/12"))["status"]!);
        var here = await AfterRefresh("tv/12", media => (int?)media?["status"] == 4);
        Assert.Equal(1, (int)here["seasons"]![0]!["status"]!);
        Assert.Equal(2, (int)here["requests"]![0]!["status"]!);
        Assert.Equal(2, _reads);
    }

    [Fact]
    public async Task An_accepted_request_stays_accepted_even_if_Jellyfin_cannot_read_the_library()
    {
        await MatchAnna();
        _duringRead = () => throw new IOException("Cannot read today");
        _seerr.Answers["POST request"] = (201, """
            {"id":7,"type":"movie","status":5,"media":{"mediaType":"movie","tmdbId":19,"status":5,"jellyfinMediaId":"elsewhere"}}
            """);

        var (status, made) = await _sut.AskAs(_anna, Requests + "/api/v1/request", HttpMethod.Post, new { mediaType = "movie", mediaId = 19 });

        Assert.Equal(HttpStatusCode.Created, status);
        Assert.Equal(7, (int)made!["id"]!);
        Assert.Equal(2, (int)made["status"]!);
        Assert.Equal(1, (int)made["media"]!["status"]!);
        Assert.Null(made["media"]!["jellyfinMediaId"]);
        Assert.Null(await Media("movie/19"));
        Assert.Equal(1, _reads);
        Assert.Contains("Cannot read today", Assert.Single(_sut.Log.Lines));
    }

    [Fact]
    public async Task A_film_added_during_a_failed_read_and_since_removed_never_comes_back_on_retry()
    {
        await MatchAnna();
        var gone = new Movie { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "19" } };
        _duringRead = () =>
        {
            _added!.Invoke(this, new() { Item = gone });
            throw new IOException("Interrupted");
        };

        await Ask(_anna, "movie/19");
        _duringRead = null;
        _titles.Add(new Movie { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "20" } });
        _seerr.Answers["GET movie/20"] = (200, """{"id":20}""");
        _sut.Clock.Pass(TimeSpan.FromMinutes(1));
        await AfterRefresh("movie/20", media => media is not null);
        Assert.Null(await Media("movie/19"));
        Assert.Equal(2, _reads);
    }

    [Fact]
    public async Task A_scan_during_a_read_leaves_that_whole_answer_alone_and_calls_for_one_more_read_a_minute_later()
    {
        await MatchAnna();
        var old = new Movie { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "19" } };
        var current = new Movie { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "19" } };
        _titles.Add(old);
        _duringRead = () =>
        {
            _titles[0] = current;
            _added!.Invoke(this, new() { Item = current });
            _removed!.Invoke(this, new() { Item = old });
            _sut.Clock.Pass(TimeSpan.FromMinutes(2));
        };

        Assert.Equal(old.Id.ToString("N"), (string?)(await Media("movie/19"))["jellyfinMediaId"]);
        _duringRead = null;
        _sut.Clock.Pass(TimeSpan.FromSeconds(59));
        Assert.Equal(old.Id.ToString("N"), (string?)(await Media("movie/19"))["jellyfinMediaId"]);
        Assert.Equal(1, _reads);
        _sut.Clock.Pass(TimeSpan.FromSeconds(1));
        await AfterRefresh("movie/19", media => (string?)media?["jellyfinMediaId"] == current.Id.ToString("N"));
        Assert.Equal(2, _reads);
    }

    [Fact]
    public async Task Whoever_was_unmatched_while_the_library_was_read_never_gets_the_old_accounts_requests()
    {
        await MatchAnna();
        _seerr.Answers["GET request"] = (200, """{"results":[{"id":7,"media":{"mediaType":"movie","tmdbId":19}}]}""");
        using var release = new ManualResetEventSlim();
        var reading = BlockRead(release);
        var asked = AskForState(_anna, "request");
        try
        {
            await reading;
            Assert.Null((await SendSettings("", null, "", null, Match()))["problem"]);
        }
        finally
        {
            release.Set();
        }

        Assert.Equal((HttpStatusCode.FailedDependency, "unreachable"), await asked);
    }

    private Task BlockRead(ManualResetEventSlim release)
    {
        var started = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        _duringRead = () =>
        {
            started.TrySetResult();
            release.Wait(TimeSpan.FromSeconds(20), CancellationToken.None);
        };
        return started.Task.WaitAsync(TimeSpan.FromSeconds(10), TestContext.Current.CancellationToken);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task Disconnecting_or_stopping_the_server_stops_listening_without_waiting_for_the_library(bool stopping)
    {
        await MatchAnna();
        using var release = new ManualResetEventSlim();
        var reading = BlockRead(release);
        var asked = AskForState(_anna, "movie/19");
        try
        {
            await reading;
            if (stopping)
            {
                await _sut.Stop().WaitAsync(TimeSpan.FromSeconds(5), TestContext.Current.CancellationToken);
            }
            else
            {
                Assert.Null(await Save("", "").WaitAsync(TimeSpan.FromSeconds(5), TestContext.Current.CancellationToken));
            }

            Assert.Null(_added);
            Assert.Null(_updated);
            Assert.Null(_removed);
        }
        finally
        {
            release.Set();
        }

        Assert.Equal(HttpStatusCode.FailedDependency, (await asked).Status);
        if (!stopping)
        {
            Assert.Equal("off", (await GetState(_anna)).State);
        }
    }

    [Fact]
    public async Task A_second_library_can_supply_the_4K_copy_by_TVDB_but_never_a_different_series()
    {
        await MatchAnna();
        _seerr.Facts["series4kEnabled"] = true;
        var ordinary = new Series { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "12", ["Tvdb"] = "43" } };
        var wide = new Series { Id = Guid.NewGuid(), ProviderIds = { ["Tvdb"] = "43" } };
        var wrong = new Series { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "13", ["Tvdb"] = "43" } };
        _titles.AddRange([ordinary, wide, wrong, Part(ordinary, 1, 1), Part(wide, 1, 1, 3840), Part(wrong, 1, 2, 3840)]);
        _seerr.Answers["GET tv/12"] = (200, """
            {"id":12,"externalIds":{"tvdbId":43},"seasons":[{"seasonNumber":1,"episodeCount":2}],
             "mediaInfo":{"requests":[{"type":"tv","status":5,"is4k":true,"seasons":[{"seasonNumber":1,"status":5}]}]}}
            """);

        var media = await Media("tv/12");
        Assert.Equal(ordinary.Id.ToString("N"), (string?)media["jellyfinMediaId"]);
        Assert.Equal(wide.Id.ToString("N"), (string?)media["jellyfinMediaId4k"]);
        Assert.Equal(4, (int)media["status"]!);
        Assert.Equal(4, (int)media["status4k"]!);
        Assert.Equal(5, (int)media["requests"]![0]!["status"]!);
    }

    [Fact]
    public async Task The_library_is_read_beside_the_first_question_of_an_app_and_the_first_page_waits_for_it()
    {
        await MatchAnna();
        _titles.Add(new Movie { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "19" } });
        using var release = new ManualResetEventSlim();
        var reading = BlockRead(release);
        Assert.Equal("on", (await GetState(_anna)).State);
        await reading;
        Assert.Equal("on", (await GetState(_anna)).State);
        var page = Media("movie/19");
        release.Set();
        Assert.NotNull((await page)["jellyfinMediaId"]);
        Assert.Equal(1, _reads);
    }

    [Fact]
    public async Task Concurrent_pages_share_one_read_and_do_not_wait_for_a_refresh_even_during_a_scan()
    {
        await Save();
        _seerr.Answers["GET search"] = (200, JsonSerializer.Serialize(new { results = Enumerable.Range(1, 60).Select(id => new { id, mediaType = "movie" }) }));
        await Ask(_anna, "search");
        Assert.Equal(0, _reads);
        Assert.Null(_added);
        await MatchAnna();
        var film = new Movie { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "19" } };
        _titles.Add(film);
        await Task.WhenAll(Enumerable.Range(0, 4).Select(_ => Ask(_anna, "search")));
        Assert.Equal(1, _reads);
        film.ProviderIds["Tmdb"] = "20";
        for (var i = 0; i < 1000; i++)
        {
            _updated!.Invoke(this, new() { Item = film });
        }

        Assert.NotNull(await Media("movie/19"));
        Assert.Equal(1, _reads);
        _sut.Clock.Pass(TimeSpan.FromMinutes(1));
        using var release = new ManualResetEventSlim();
        var reading = BlockRead(release);
        try
        {
            Assert.Equal("on", (await GetState(_anna)).State);
            await reading;
            _sut.Clock.Pass(TimeSpan.FromMinutes(2));
            var pages = Task.WhenAll(Enumerable.Range(0, 4).Select(_ => Media("movie/19")));
            Assert.All(await pages.WaitAsync(TimeSpan.FromSeconds(5), TestContext.Current.CancellationToken), Assert.NotNull);
            Assert.Equal(2, _reads);
        }
        finally
        {
            release.Set();
        }

        await AfterRefresh("movie/19", media => media is null);
        _seerr.Answers["GET movie/20"] = (200, """{"id":20}""");
        Assert.NotNull(await Media("movie/20"));
        _seerr.Facts["mediaServerType"] = 2;
        Assert.Null(await Save());
        Assert.Null(_added);
        Assert.Null(_updated);
        Assert.Null(_removed);
    }

    [Fact]
    public async Task A_failed_refresh_keeps_the_last_whole_library_and_retries_after_a_minute_without_another_event()
    {
        await MatchAnna();
        var film = new Movie { Id = Guid.NewGuid(), ProviderIds = { ["Tmdb"] = "19" } };
        _titles.Add(film);
        Assert.NotNull(await Media("movie/19"));
        _titles.Clear();
        _removed!.Invoke(this, new() { Item = film });
        _duringRead = () => throw new IOException("Not today");
        _sut.Clock.Pass(TimeSpan.FromMinutes(1));
        Assert.NotNull(await AfterRefresh("movie/19", _ => _sut.Log.Lines.Length != 0));
        _duringRead = null;
        _sut.Clock.Pass(TimeSpan.FromSeconds(59));
        Assert.NotNull(await Media("movie/19"));
        Assert.Equal(2, _reads);
        _sut.Clock.Pass(TimeSpan.FromSeconds(1));
        await AfterRefresh("movie/19", media => media is null);
        Assert.Equal(3, _reads);
        Assert.Single(_sut.Log.Lines);
    }

    [Fact]
    public async Task A_request_that_only_arrived_in_Plex_is_approved_in_the_list_and_after_a_change()
    {
        await MatchAnna();
        const string made = """
            {"id":4,"type":"movie","status":5,"media":{"mediaType":"movie","tmdbId":19,"status":5,"ratingKey":"private"},
             "requestedBy":{"id":8,"displayName":"private","email":"private@example.org"}}
            """;
        _seerr.Answers["POST request"] = (201, made);
        _seerr.Answers["GET user/8/requests"] = (200, $$"""{"results":[{{made}}]}""");

        var (status, request) = await _sut.AskAs(_anna, Requests + "/api/v1/request", HttpMethod.Post, new { mediaType = "movie", mediaId = 19 });
        Assert.Equal(HttpStatusCode.Created, status);
        Assert.Equal("8", Assert.Single(_seerr.All, asked => asked.What == "POST request").As);
        Assert.Equal(2, (int)request!["status"]!);
        Assert.Equal(1, (int)request["media"]!["status"]!);
        Assert.DoesNotContain("private", request.ToJsonString(), StringComparison.Ordinal);
        Assert.True(JsonNode.DeepEquals(request, (await _sut.AskAs(_anna, Requests + "/api/v1/user/8/requests")).Says!["results"]![0]));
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

    [Theory]
    [InlineData(2, """{"id":9,"displayName":"moviefan","email":"ben@example.org"}""")]
    [InlineData(16 + 32, """{"id":9,"displayName":"moviefan","email":"ben@example.org"}""")]
    [InlineData(16384 + 32, """{"id":9,"displayName":"moviefan"}""")]
    [InlineData(32, null)]
    public async Task Whoever_decides_sees_which_account_of_Plex_asked(int rights, string? asker)
    {
        await MatchAnna(rights);
        const string made = """
            {"id":4,"type":"movie","status":1,"media":{"mediaType":"movie","tmdbId":19,"status":2},
             "requestedBy":{"id":9,"displayName":"moviefan","email":"ben@example.org","plexToken":"private","avatar":"private"}}
            """;
        _seerr.Answers["GET request"] = (200, $$"""{"results":[{{made}}]}""");
        _seerr.Answers["GET movie/19"] = (200, $$$"""{"id":19,"mediaInfo":{"mediaType":"movie","tmdbId":19,"status":2,"requests":[{{{made}}}]}}""");

        var inList = (await _sut.AskAs(_anna, Requests + "/api/v1/request?filter=pending")).Says!["results"]![0]!["requestedBy"];
        var onPage = (await _sut.AskAs(_anna, Requests + "/api/v1/movie/19")).Says!["mediaInfo"]!["requests"]![0]!["requestedBy"];

        Assert.Equal((asker, asker), (inList?.ToJsonString(), onPage?.ToJsonString()));
    }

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

    private async Task<JsonNode> SendSettings(string path, string? address, string? key, string[]? without, object? matching = null)
    {
        var settings = new { matching, address = address ?? _seerr.Address, key = key ?? PretendedSeerr.Key, without = (without ?? []).Select(Guid.Parse) };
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
