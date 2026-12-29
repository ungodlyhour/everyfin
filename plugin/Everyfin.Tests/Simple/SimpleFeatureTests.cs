using System.Net;
using System.Text.Json.Nodes;
using Jellyfin.Data;
using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Care;
using Jellyfin.Plugin.Everyfin.ContinueWatching;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Simple;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.LiveTv;
using MediaBrowser.Controller.Session;
using MediaBrowser.Controller.TV;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.Querying;
using MediaBrowser.Model.Session;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;
using SavedPage = Jellyfin.Plugin.Everyfin.Simple.Page;

namespace Jellyfin.Plugin.Everyfin.Tests.Simple;

public sealed class SimpleFeatureTests : IAsyncLifetime
{
    private const string Api = "/everyfin/api/simple/1/";
    private const string FilmId = "dced0000000000000000000000000001";
    private readonly Film _film = new() { Id = Guid.Parse(FilmId) };
    private readonly Film _last = new() { Id = Guid.Parse("dced0000000000000000000000000002") };
    private readonly Dictionary<Guid, BaseItem> _library = [];
    private readonly List<BaseItem> _next = [];
    private readonly List<BaseItem> _first = [];
    private readonly List<SessionInfo> _screens = [];
    private readonly List<(string Screen, GeneralCommand What)> _messages = [];
    private readonly List<BaseItem> _recent = [];
    private readonly Folder _folder = new() { Id = Guid.NewGuid() };
    private readonly Folder _excluded = new() { Id = Guid.NewGuid() };
    private readonly ISessionManager _sessions;
    private readonly WebServer _sut;
    private readonly string _rose;
    private readonly string _anna;
    private readonly string _other;
    private readonly string _admin;
    private readonly TaskCompletionSource<string> _question = new(TaskCreationOptions.RunContinuationsAsynchronously);

    public SimpleFeatureTests()
    {
        _recent.AddRange([_film, _last]);
        _library[_film.Id] = _film;
        _library[_last.Id] = _last;
        _sessions = JellyfinStub.Create<ISessionManager>(
            ("get_Sessions", _ => _screens),
            ("SendGeneralCommand", given => Tell((string)given[1]!, (GeneralCommand)given[2]!)));
        _sut = new([typeof(CareFeature), typeof(SimpleFeature)], configure: services => services
            .AddSingleton(_sessions)
            .AddSingleton(JellyfinStub.Create<IMediaSourceManager>(("GetStaticMediaSources", _ =>
                new[] { new MediaSourceInfo { Id = FilmId }, new MediaSourceInfo { Id = _last.Id.ToString("N") } })))
            .AddSingleton(JellyfinStub.Create<ILibraryManager>(
                ("RetrieveItem", given => _library.GetValueOrDefault((Guid)given[0]!)),
                ("GetItemById", given => _library.GetValueOrDefault((Guid)given[0]!)),
                ("GetUserRootFolder", _ => new Root(_folder, _excluded)),
                ("GetItemList", given => List((InternalItemsQuery)given[0]!))))
            .AddSingleton(JellyfinStub.Create<ITVSeriesManager>(("GetNextUp", _ => new QueryResult<BaseItem>(_next))))
            .AddSingleton(JellyfinStub.Create<IUserDataManager>(("GetUserData", given => new UserItemData
            {
                Key = "film",
                Played = given[1] == _film,
                PlaybackPositionTicks = given[1] == _last ? 1800000000 : 200000000,
                LastPlayedDate = given[1] == _last ? DateTime.UnixEpoch.AddDays(1) : DateTime.UnixEpoch,
            }))));
        _rose = _sut.AddAccount("Rose");
        _anna = _sut.AddAccount("Anna");
        _other = _sut.AddAccount("Sam");
        _admin = _sut.AddAccount("Jo", user => user.SetPermission(PermissionKind.IsAdministrator, true));
    }

    private string Page => Api + _rose;

    public async ValueTask InitializeAsync()
    {
        await _sut.InitializeAsync();
        await Name([_anna], "");
    }

    public ValueTask DisposeAsync() => _sut.DisposeAsync();

    private async Task Name(string[] helpers, string rev) =>
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs("administrator", "/everyfin/api/care/1/people/" + _rose, HttpMethod.Put, new { helpers, rev })).Status);

    private static JsonNode Example(string name) =>
        JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "examples", "simple", name + ".json")))!;

    private static void Check(string name, JsonNode? actual) =>
        Assert.True(JsonNode.DeepEquals(Example(name), actual), actual?.ToJsonString());

    private Task Tell(string screen, GeneralCommand message)
    {
        _messages.Add((screen, message));
        if (message.Arguments.TryGetValue("Request", out var request))
        {
            _question.TrySetResult(request);
        }

        return Task.CompletedTask;
    }

    private List<BaseItem> List(InternalItemsQuery query)
    {
        if (query.IsResumable == true)
        {
            return _recent.Where(item => query.AncestorIds.Length == 0 || query.AncestorIds.Contains(item.ParentId))
                .Skip(query.StartIndex ?? 0).Take(query.Limit ?? int.MaxValue).ToList();
        }

        return query.ChannelIds.Count > 0 && !query.IncludeItemTypes.Contains(BaseItemKind.LiveTvProgram) ? [] : _first;
    }

    private sealed class Root(params Folder[] folders) : UserRootFolder
    {
        public override IReadOnlyList<BaseItem> GetChildren(User user, bool includeLinkedChildren, InternalItemsQuery query) => folders;
    }

    private SessionInfo Screen(string who, string client = "Everyfin")
    {
        var session = new SessionInfo(_sessions, NullLogger.Instance)
        {
            Id = who,
            UserId = Guid.Parse(who),
            DeviceId = WebServer.Device,
            Client = client,
        };
        _screens.Add(session);
        return session;
    }

    [Fact]
    public async Task An_unreadable_page_cannot_be_overwritten_and_comes_back_when_it_can_be_read()
    {
        var kept = new Kept(_sut.Paths);
        var owner = Guid.Parse(_rose);
        var place = new Place(_film.Id, Guid.Parse(_anna), "Anna", DateTime.UnixEpoch, "For you", 3, false);
        kept.SetNote("simple", SavedPage.Empty.With(2, place) with { Rev = 3, On = true }, new(owner));
        using (File.Open(_sut.At($"data/everyfin/people/{_rose}/simple.json"), FileMode.Open, FileAccess.Read, FileShare.None))
        {
            var about = (await _sut.AskAs(_rose, "/everyfin/api/about")).Says;
            Assert.False(about!["features"]!["simple"]!["enabled"]!.GetValue<bool>());
            Assert.Equal(HttpStatusCode.Locked, (await _sut.AskAs(_rose, Page)).Status);
            Assert.Equal(HttpStatusCode.Locked, (await _sut.AskAs(_anna, Page, HttpMethod.Put, new { rev = 0, on = true })).Status);
            Assert.Equal(HttpStatusCode.Locked, (await _sut.AskAs(_rose, Page + "/opened", HttpMethod.Post, new { number = 2, stamp = 3 })).Status);
            Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs(_anna, Api + _anna)).Status);
        }

        var (status, recovered) = await _sut.AskAs(_anna, Page, HttpMethod.Put, new { rev = 0, on = true });
        Assert.Equal(HttpStatusCode.Conflict, status);
        Assert.Equal(3, recovered!["rev"]!.GetValue<int>());
        Assert.Equal("For you", recovered["places"]![1]!["words"]!.GetValue<string>());
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs(_rose, Page, HttpMethod.Put, new { rev = 3, on = false })).Status);
    }

    [Fact]
    public void Two_places_cannot_have_the_stamp_of_one_change()
    {
        var kept = new Kept(_sut.Paths);
        var owner = Guid.Parse(_rose);
        var place = new Place(null, owner, "Rose", DateTime.UnixEpoch, null, 1, true);
        var page = SavedPage.Empty.With(1, place).With(2, place) with { On = true, Rev = 2 };
        kept.SetNote("simple", page, new(owner));
        var pages = ActivatorUtilities.CreateInstance<Pages>(_sut.Services, kept);
        Assert.Equal(SavedPage.Empty, pages.Read(owner));
    }

    [Theory]
    [InlineData("""{"on":true,"subtitles":"off","rev":0,"places":[null,null,null,null,null,null]}""")]
    [InlineData("""{"on":true,"subtitles":"off","rev":9223372036854775807,"places":[null,null,null,null,null,null]}""")]
    [InlineData("null")]
    [InlineData("{")]
    [InlineData("""{"on":true,"subtitles":"off","rev":1,"places":null}""")]
    [InlineData("""{"on":true,"subtitles":"off","rev":1,"places":[null]}""")]
    [InlineData("""{"on":true,"subtitles":"small","rev":1,"places":[null,null,null,null,null,null]}""")]
    [InlineData("""{"on":true,"subtitles":"off","rev":-1,"places":[null,null,null,null,null,null]}""")]
    [InlineData("""{"on":true,"subtitles":"off","rev":1,"places":[{"name":"Rose","stamp":0},null,null,null,null,null]}""")]
    [InlineData("""{"on":true,"subtitles":"off","rev":1,"places":[null,null,null,null,null,{"name":"Rose","stamp":2}]}""")]
    public void A_broken_note_is_kept_beside_the_page_and_only_its_owner_starts_afresh(string broken)
    {
        var kept = new Kept(_sut.Paths);
        var owner = Guid.Parse(_rose);
        var other = Guid.Parse(_anna);
        kept.SetNote("simple", SavedPage.Empty with { On = true, Rev = 2 }, new(other));
        kept.SetNote("simple", SavedPage.Empty, new(owner));
        var folder = _sut.At($"data/everyfin/people/{_rose}");
        var file = Path.Combine(folder, "simple.json");
        File.WriteAllText(file, broken);
        var warnings = _sut.Log.Warnings;

        var pages = ActivatorUtilities.CreateInstance<Pages>(_sut.Services, kept);
        Assert.Equal(SavedPage.Empty, pages.Read(owner));
        Assert.True(pages.Read(other)!.On);
        Assert.Equal(warnings + 1, _sut.Log.Warnings);
        Assert.DoesNotContain(_sut.Log.Lines, line => line.Contains("Rose", StringComparison.Ordinal));
        Assert.False(File.Exists(file));
        var saved = Assert.Single(Directory.GetFiles(folder, "simple.json.*"));
        pages.Change(owner, before => before with { On = true, Rev = 1 });
        Assert.True(ActivatorUtilities.CreateInstance<Pages>(_sut.Services, kept).Read(owner)!.On);
        Assert.Equal(broken, File.ReadAllText(saved));
    }

    [Fact]
    public async Task Only_Rose_hears_what_she_can_carry_on_with_and_who_left_the_words()
    {
        Check("empty", (await _sut.AskAs(_rose, Page)).Says);
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs(_anna, Page, HttpMethod.Put, Example("put"))).Status);
        Check("owner", (await _sut.AskAs(_rose, Page, HttpMethod.Put, new { rev = 1, number = 2, title = "carry" })).Says);
        Check("helper", (await _sut.AskAs(_admin, Page)).Says);
        Check("helper", (await _sut.AskAs(_anna, Page)).Says);
        var opened = new { number = 1, stamp = 1 };
        foreach (var who in new[] { _anna, _admin, _other })
        {
            Assert.Equal(HttpStatusCode.NotFound, (await _sut.AskAs(who, Page + "/opened", HttpMethod.Post, opened)).Status);
        }

        Screen(_rose).DeviceId = "other";
        Screen(_anna);
        for (var i = 0; i < 2; i++)
        {
            var after = (await _sut.AskAs(_rose, Page + "/opened", HttpMethod.Post, opened)).Says!;
            Assert.True((bool)after["places"]![0]!["opened"]!);
            Check("helper", (await _sut.AskAs(_anna, Page)).Says);
        }

        Assert.Equal(_rose, Assert.Single(_messages).Screen);
        var saved = new Pages(new Kept(_sut.Paths), NullLogger<Pages>.Instance).Read(Guid.Parse(_rose));
        Assert.True(saved!.Places[0]!.Opened);
        Assert.Equal(Guid.Parse(_anna), saved.Places[0]!.By);
        var (status, newer) = await _sut.AskAs(_anna, Page, HttpMethod.Put, Example("put"));
        Assert.Equal(HttpStatusCode.Conflict, status);
        Check("helper", newer);
    }

    [Fact]
    public async Task Only_the_owner_can_see_the_picture_while_the_words_are_new()
    {
        var path = _sut.At("picture.jpg");
        await File.WriteAllTextAsync(path, "picture", TestContext.Current.CancellationToken);
        _sut.Accounts[Guid.Parse(_anna)].ProfileImage = new(path);
        await _sut.AskAs(_anna, Page, HttpMethod.Put, Example("put"));
        var picture = Page + "/picture/1/1";
        using var answer = await _sut.Ask(picture, [$"X-Who: {_rose}"]);
        Assert.Equal("picture", await answer.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        Assert.Equal(HttpStatusCode.NotFound, (await _sut.AskAs(_anna, picture)).Status);
        Assert.Equal(HttpStatusCode.NotFound, (await _sut.AskAs(_rose, picture + "2")).Status);
        await _sut.AskAs(_rose, Page + "/opened", HttpMethod.Post, new { number = 1, stamp = 1 });
        Assert.Equal(HttpStatusCode.NotFound, (await _sut.AskAs(_rose, picture)).Status);
    }

    [Fact]
    public async Task A_switch_tells_only_her_own_app_and_her_next_about_knows_it()
    {
        Screen(_anna);
        Screen(_rose, "Elsewhere");
        Screen(_rose);
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs(_admin, Page, HttpMethod.Put, new { rev = 0, on = true })).Status);
        var first = (await _sut.AskAs(_rose, Page)).Says!["places"]![0]!;
        Assert.Equal("carry", (string?)first["title"]);
        Assert.Null(first["from"]);
        var (screen, message) = Assert.Single(_messages);
        Assert.Equal(_rose, screen);
        Assert.Equal("simple-switch", message.Arguments["Everyfin"]);
        var about = (await _sut.AskAs(_rose, "/everyfin/api/about")).Says!;
        Assert.True(JsonNode.DeepEquals(Example("../about/simple")["features"], about["features"]));
        Assert.False((bool)(await _sut.AskAs(_anna, "/everyfin/api/about")).Says!["features"]!["simple"]!["enabled"]!);
        var answer = (await _sut.AskAs(_anna, Page, HttpMethod.Put, new { rev = 1, subtitles = "large" })).Says!;
        Assert.Equal("large", (string?)answer["subtitles"]);
        Assert.Equal("simple", _messages.Last().What.Arguments["Everyfin"]);
    }

    [Fact]
    public async Task Only_one_app_of_the_person_gets_the_title_even_when_two_tabs_share_a_device()
    {
        Screen(_rose);
        Screen(_anna);
        var play = _sut.AskAs(_anna, Page + "/play", HttpMethod.Post, new { title = _last.Id });
        var answer = Api + "ready/" + await _question.Task.WaitAsync(TimeSpan.FromSeconds(5), TestContext.Current.CancellationToken);
        Assert.Equal("simple-ready", Assert.Single(_messages).What.Arguments["Everyfin"]);
        Assert.Equal(HttpStatusCode.NotFound, (await _sut.AskAs(_anna, answer, HttpMethod.Post)).Status);
        Assert.Equal(HttpStatusCode.NotFound, (await _sut.AskAs(_rose, answer, HttpMethod.Post, headers: ["X-Device: other"])).Status);
        var claims = await Task.WhenAll(_sut.AskAs(_rose, answer, HttpMethod.Post), _sut.AskAs(_rose, answer, HttpMethod.Post));
        Check("ready", Assert.Single(claims, one => one.Status == HttpStatusCode.OK).Says);
        Assert.Single(claims, one => one.Status == HttpStatusCode.NotFound);
        Check("sent", (await play).Says);
        Assert.Equal(HttpStatusCode.NotFound, (await _sut.AskAs(_rose, answer, HttpMethod.Post)).Status);
    }

    [Fact]
    public async Task Someone_who_cannot_play_a_film_can_still_open_books_and_photos()
    {
        _sut.Accounts[Guid.Parse(_rose)].SetPermission(PermissionKind.EnableMediaPlayback, false);
        Check("not_visible", (await _sut.AskAs(_anna, Page + "/play", HttpMethod.Post, new { title = FilmId })).Says);
        foreach (var item in new BaseItem[] { new Reading(), new Pictures() })
        {
            item.Id = Guid.NewGuid();
            _library[item.Id] = item;
            Check("away", (await _sut.AskAs(_anna, Page + "/play", HttpMethod.Post, new { title = item.Id })).Says);
        }
    }

    private sealed class Reading : Book
    {
        public override bool IsVisibleStandalone(User user) => true;
    }

    private sealed class Pictures : PhotoAlbum
    {
        public override bool IsVisibleStandalone(User user) => true;
    }

    [Fact]
    public async Task A_stranger_or_a_former_helper_cannot_even_tell_whether_the_person_exists()
    {
        await Name([], "1");
        foreach (var who in new[] { _anna, _other })
        {
            foreach (var address in new[] { Page, Api + "unknown", Api + Guid.NewGuid() })
            {
                Assert.Equal((HttpStatusCode.NotFound, null), await _sut.AskAs(who, address));
                Assert.Equal((HttpStatusCode.NotFound, null), await _sut.AskAs(who, address, HttpMethod.Put, Example("put")));
                Assert.Equal((HttpStatusCode.NotFound, null), await _sut.AskAs(who, address + "/play", HttpMethod.Post, new { title = FilmId }));
            }
        }

        Assert.Equal(HttpStatusCode.NotFound, (await _sut.AskAs(_rose, Page + "/play", HttpMethod.Post, new { title = FilmId })).Status);
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs(_rose, Page, HttpMethod.Put, Example("put"))).Status);
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs("administrator", "/everyfin/api/settings", HttpMethod.Delete)).Status);
        Assert.False(File.Exists(_sut.At($"data/everyfin/people/{_rose}/simple.json")));
        Assert.Equal(HttpStatusCode.NotFound, (await _sut.AskAs(_rose, Page)).Status);
    }

    [Fact]
    public async Task One_change_needs_the_revision_and_either_one_setting_or_one_of_the_six_places()
    {
        foreach (var change in new object[]
        {
            new { on = true }, new { rev = -1, on = true }, new { rev = 0 }, new { rev = 0, subtitles = "tiny" },
            new { rev = 0, on = false, subtitles = "off" }, new { rev = 0, number = 1, title = FilmId, on = true },
            new { rev = 0, number = 0, title = FilmId }, new { rev = 0, number = 7, title = FilmId },
            new { rev = 0, number = 6, title = "unknown" }, new { rev = 0, number = 1, title = "empty", words = "Hello" },
            new { rev = 0, number = 1, title = "carry", words = new string('a', 201) },
            new { rev = 0, number = 1, title = FilmId, words = "a\0b" },
        })
        {
            Assert.Equal(HttpStatusCode.BadRequest, (await _sut.AskAs(_anna, Page, HttpMethod.Put, change)).Status);
        }

        Assert.Equal(HttpStatusCode.BadRequest, (await _sut.AskAs(_admin, Page + "/play", HttpMethod.Post, new { title = "carry" })).Status);
        Assert.Equal(HttpStatusCode.BadRequest, (await _sut.AskAs(_rose, Page + "/opened", HttpMethod.Post, new { number = 9 })).Status);
        Check("empty", (await _sut.AskAs(_rose, Page)).Says);
        var words = string.Concat(Enumerable.Repeat("🌹", 200));
        var saved = await _sut.AskAs(_anna, Page, HttpMethod.Put, new { rev = 0, number = 6, title = "carry", words });
        Assert.Equal(words, (string?)saved.Says!["places"]![5]!["words"]);
        var cleared = await _sut.AskAs(_rose, Page, HttpMethod.Put, new { rev = 1, number = 6, title = "empty" });
        Assert.Null(cleared.Says!["places"]![5]);
    }

    [Fact]
    public async Task Two_at_once_see_the_same_result_and_opening_an_old_place_keeps_the_replacement_new()
    {
        var both = await Task.WhenAll(
            _sut.AskAs(_anna, Page, HttpMethod.Put, Example("put")),
            _sut.AskAs(_admin, Page, HttpMethod.Put, new { rev = 0, number = 1, title = "carry" }));
        Assert.Single(both, result => result.Status == HttpStatusCode.Conflict);
        Assert.Single(both, result => result.Status == HttpStatusCode.OK);
        Assert.True(JsonNode.DeepEquals(both[0].Says, both[1].Says));
        await _sut.AskAs(_anna, Page, HttpMethod.Put, new { rev = 1, number = 1, title = FilmId });
        var (status, page) = await _sut.AskAs(_rose, Page + "/opened", HttpMethod.Post, new { number = 1, stamp = 1 });
        Assert.Equal(HttpStatusCode.Conflict, status);
        Assert.False((bool)page!["places"]![0]!["opened"]!);
    }

    [Fact]
    public async Task Nobody_learns_more_from_a_missing_title_than_from_one_either_person_cannot_see()
    {
        _film.Hidden = Guid.Parse(_rose);
        foreach (var title in new[] { Guid.Empty, Guid.NewGuid(), _film.Id })
        {
            Check("not_visible", (await _sut.AskAs(_anna, Page, HttpMethod.Put, new { rev = 0, number = 1, title })).Says);
            Check("not_visible", (await _sut.AskAs(_anna, Page + "/play", HttpMethod.Post, new { title })).Says);
        }

        _film.Hidden = Guid.Parse(_anna);
        Check("not_visible", (await _sut.AskAs(_anna, Page, HttpMethod.Put, Example("put"))).Says);
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs(_rose, Page, HttpMethod.Put, Example("put"))).Status);
        Assert.Null((await _sut.AskAs(_anna, Page)).Says!["places"]![0]);
        _film.Hidden = Guid.Parse(_rose);
        Assert.Null((await _sut.AskAs(_rose, Page)).Says!["places"]![0]);
        _library.Remove(_film.Id);
        Assert.Null((await _sut.AskAs(_admin, Page)).Says!["places"]![0]);
        Assert.Empty(_messages);
    }

    [Fact]
    public async Task Only_Rose_gets_her_next_episode_and_a_series_with_none_has_no_start()
    {
        var show = new Show { Id = Guid.NewGuid(), PresentationUniqueKey = "series" };
        var next = new Part { Id = Guid.NewGuid() };
        _library[show.Id] = show;
        _next.Add(next);
        var saved = await _sut.AskAs(_anna, Page, HttpMethod.Put, new { rev = 0, number = 2, title = show.Id });
        Assert.False(saved.Says!["places"]![1]!.AsObject().ContainsKey("start"));
        Assert.Equal(next.Id.ToString("N"), (string?)(await _sut.AskAs(_rose, Page)).Says!["places"]![1]!["start"]);
        var resolved = await _sut.AskAs(_rose, Api + "start/" + show.Id);
        Assert.Equal(next.Id.ToString("N"), (string?)resolved.Says!["start"]);
        _next.Clear();
        _first.Add(next);
        Assert.Equal(next.Id.ToString("N"), (string?)(await _sut.AskAs(_rose, Page)).Says!["places"]![1]!["start"]);
        _first.Clear();
        Assert.Null((await _sut.AskAs(_rose, Page)).Says!["places"]![1]!["start"]);
    }

    [Fact]
    public async Task A_missing_or_background_screen_is_away()
    {
        var request = new { title = FilmId };
        Check("away", (await _sut.AskAs(_admin, Page + "/play", HttpMethod.Post, request)).Says);
        Screen(_rose);
        var playing = _sut.AskAs(_admin, Page + "/play", HttpMethod.Post, request);
        await _question.Task.WaitAsync(TimeSpan.FromSeconds(5), TestContext.Current.CancellationToken);
        _sut.Clock.Pass(TimeSpan.FromSeconds(4));
        Check("away", (await playing).Says);
    }

    [Theory]
    [InlineData("permission")]
    [InlineData("title")]
    [InlineData("helper")]
    public async Task Only_a_still_permitted_choice_reaches_the_answering_screen(string gone)
    {
        Screen(_rose);
        var playing = _sut.AskAs(_anna, Page + "/play", HttpMethod.Post, new { title = FilmId });
        var answer = Api + "ready/" + await _question.Task.WaitAsync(TimeSpan.FromSeconds(5), TestContext.Current.CancellationToken);
        switch (gone)
        {
            case "permission":
                _sut.Accounts[Guid.Parse(_rose)].SetPermission(PermissionKind.EnableMediaPlayback, false);
                break;
            case "title":
                _film.Hidden = Guid.Parse(_rose);
                break;
            case "helper":
                await Name([], "1");
                break;
        }

        Assert.Equal(HttpStatusCode.NotFound, (await _sut.AskAs(_rose, answer, HttpMethod.Post)).Status);
        if (gone == "helper")
        {
            Assert.Equal(HttpStatusCode.NotFound, (await playing).Status);
        }
        else
        {
            Check("not_visible", (await playing).Says);
        }
    }

    [Fact]
    public async Task Carry_on_passes_over_whole_libraries_and_stops_when_none_are_left()
    {
        var rose = _sut.Accounts[Guid.Parse(_rose)];
        _last.ParentId = _folder.Id;
        _recent.Insert(0, new Film { Id = Guid.NewGuid(), ParentId = _excluded.Id });
        rose.SetPreference(PreferenceKind.LatestItemExcludes, new[] { _excluded.Id });
        var change = new { rev = 0, number = 1, title = "carry" };
        var page = await _sut.AskAs(_rose, Page, HttpMethod.Put, change);
        Assert.Equal(_last.Id.ToString("N"), (string?)page.Says!["places"]![0]!["start"]);
        rose.SetPreference(PreferenceKind.LatestItemExcludes, new[] { _excluded.Id, _folder.Id });
        Assert.Null((await _sut.AskAs(_rose, Page)).Says!["places"]![0]!["start"]);
    }

    [Fact]
    public void Carry_on_looks_past_several_pages_of_a_series_left_out()
    {
        var show = Guid.NewGuid();
        var kept = new Kept(_sut.Paths);
        kept.SetNote("watching", new[] { show }, new(Guid.Parse(_rose)));
        _recent.InsertRange(0, Enumerable.Range(0, 70).Select(_ => new Part { Id = Guid.NewGuid(), SeriesId = show }));
        Assert.Equal(_last.Id.ToString("N"), WithRemovals(kept).CarryOn(_sut.Accounts[Guid.Parse(_rose)])?.Start);
    }

    [Fact]
    public void Leaving_something_out_of_Continue_watching_also_leaves_it_out_of_Carry_on()
    {
        var kept = new Kept(_sut.Paths);
        kept.SetNote("watching", new[] { _last.Id }, new(Guid.Parse(_rose)));
        var titles = WithRemovals(kept);
        var rose = _sut.Accounts[Guid.Parse(_rose)];
        Assert.Null(titles.CarryOn(rose));
        kept.SetSettings("watching", new WatchingFeature.Settings(false));
        Assert.Equal(_last.Id.ToString("N"), titles.CarryOn(rose)?.Start);
    }

    [Fact]
    public void The_last_version_has_its_own_position_and_a_hidden_one_cannot_be_chosen()
    {
        var rose = _sut.Accounts[Guid.Parse(_rose)];
        var titles = WithRemovals(new Kept(_sut.Paths));
        _last.RunTimeTicks = 18000000000;
        var start = titles.Latest(rose, _film);
        Assert.Equal(new Beginning(FilmId, new(_last.Id.ToString("N"), 1800000000, false, _last.RunTimeTicks)), start);
        _last.Hidden = rose.Id;
        Assert.Equal(new Beginning(FilmId), titles.Latest(rose, _film));
    }

    private Titles WithRemovals(Kept kept)
    {
        var library = _sut.Services.GetRequiredService<ILibraryManager>();
        var sources = _sut.Services.GetRequiredService<IMediaSourceManager>();
        var removed = new Removals(kept, NullLogger<Removals>.Instance, library, sources);
        return new(library, _sut.Services.GetRequiredService<ITVSeriesManager>(), _sut.Services.GetRequiredService<IUserDataManager>(), removed, _sut.Clock, sources);
    }

    [Fact]
    public async Task A_channel_needs_live_TV_and_only_a_programme_still_on_can_show()
    {
        var channel = new Station { Id = Guid.NewGuid() };
        _library[channel.Id] = channel;
        var rose = _sut.Accounts[Guid.Parse(_rose)];
        rose.SetPermission(PermissionKind.EnableLiveTvAccess, false);
        var change = new { rev = 0, number = 4, title = channel.Id };
        Check("not_visible", (await _sut.AskAs(_rose, Page, HttpMethod.Put, change)).Says);
        rose.SetPermission(PermissionKind.EnableLiveTvAccess, true);
        var now = _sut.Clock.GetUtcNow().UtcDateTime;
        _first.Add(new Film { Id = Guid.NewGuid(), EndDate = now });
        _first.Add(new Film { Id = Guid.NewGuid(), EndDate = now.AddHours(1) });
        var page = (await _sut.AskAs(_rose, Page, HttpMethod.Put, change)).Says!;
        Assert.Equal(_first[1].Id.ToString("N"), (string?)page["places"]![3]!["programme"]);
    }

    private sealed class Station : LiveTvChannel
    {
        public override bool IsVisibleStandalone(User user) => true;
    }

    private sealed class Show : Series
    {
        public override bool IsVisibleStandalone(User user) => true;
    }

    private sealed class Part : Episode
    {
        public override bool IsVisibleStandalone(User user) => true;
    }

    private sealed class Film : Movie
    {
        public Guid Hidden { get; set; }

        public override bool IsVisibleStandalone(User user) => user.Id != Hidden;
    }
}
