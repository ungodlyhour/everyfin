using System.Net;
using System.Text.Json.Nodes;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Plugin.Everyfin.ContinueWatching;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Library;
using MediaBrowser.Model.Dto;
using Microsoft.Extensions.Logging.Abstractions;
using MediaBrowser.Model.Querying;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.ContinueWatching;

/// <summary>Jellyfin hands out the very same answer each time, so that a change to it would show for somebody else too.</summary>
public sealed class WatchingFeatureTests : IAsyncLifetime
{
    private const string Resume = "/UserItems/Resume";
    private const string Next = "/Shows/NextUp";
    private const string Remove = "/everyfin/api/watching/1/removed/";
    private const string Settings = "/everyfin/api/settings/watching";

    private readonly Inside _jellyfin = new();
    private readonly Film _film = new() { Id = Guid.NewGuid() };
    private readonly Show _series = new() { Id = Guid.NewGuid() };
    private readonly Part _episode;
    private readonly Part _next;
    private readonly WebServer _sut;
    private readonly string _anna;
    private readonly string _ben;
    private readonly QueryResult<BaseItemDto> _page;
    private readonly Kept _kept;
    private readonly Dictionary<Guid, Guid[]?> _versions = [];
    private readonly List<(int Start, int? Limit)> _asked = [];

    public WatchingFeatureTests()
    {
        _episode = new() { Id = Guid.NewGuid(), SeriesId = _series.Id };
        _next = new() { Id = Guid.NewGuid(), SeriesId = _series.Id };
        _jellyfin.Titles.Add(_film.Id, _film);
        _jellyfin.Titles.Add(_series.Id, _series);
        _jellyfin.Titles.Add(_episode.Id, _episode);
        _page = new(5, 19, [
            new() { Id = _episode.Id, SeriesId = _series.Id, Name = "first" },
            new() { Id = _film.Id, Name = "film" },
            new() { Id = _next.Id, SeriesId = _series.Id, Name = "second" },
        ]);
        _sut = NewServer();
        (_anna, _ben) = (_sut.AddAccount("anna"), _sut.AddAccount("ben"));
        _kept = new(_sut.Paths);
        _kept.SetNote("watching", new[] { _film.Id }, new(WebServer.Kim));
    }

    public async ValueTask InitializeAsync()
    {
        await _sut.InitializeAsync();
        var about = (await _sut.AskAs(_anna, "/everyfin/api/about")).Says!;
        Assert.True(JsonNode.DeepEquals(Example("about", "with-watching")["features"], about["features"]), string.Join('\n', _sut.Log.Lines));
    }

    public async ValueTask DisposeAsync()
    {
        await _sut.DisposeAsync();
        _jellyfin.Dispose();
    }

    [Fact]
    public async Task Each_may_take_out_a_film_or_one_episode_and_put_it_back_only_for_themselves()
    {
        await Change(_anna, _episode.Id, more: $"?userId={_ben}");
        await Change(_anna, _film.Id);

        Assert.Equal(["second"], await Names(_anna, Resume));
        Assert.Equal(["second"], await Names(_anna, Next));
        Assert.Equal(["first", "film", "second"], await Names(_ben, Resume));
        Assert.Equal(["first", "second"], await Names("kim", Resume));

        await Change(_anna, _episode.Id, false);
        Assert.Equal(["first", "second"], await Names(_anna, Resume));
    }

    [Fact]
    public async Task The_list_is_for_whomever_Jellyfin_answers_it_about_also_at_the_old_address()
    {
        await Change(_anna, _series.Id);
        Assert.Equal(["film"], await Names("administrator", $"{Next}?UserId={_anna}"));
        Assert.Equal(["film"], await Names("key", $"/Users/{_anna}/Items/Resume?userId={_ben}"));
        Assert.Equal(["first", "film", "second"], await Names("key", Resume));
        Assert.Equal(["film"], await Names(_anna, $"{Resume}?parentId={Guid.NewGuid()}"));
        Assert.Equal(["film"], await Names(_anna, $"{Next}?seriesId={Guid.Empty}&userId={Guid.Empty}"));
        Assert.Equal(["first", "film", "second"], await Names(_anna, $"{Next}?SeriesId={_series.Id}"));
        Assert.Equal(["first", "film", "second"], await Names(_anna, $"{Resume}?parentId={_series.Id}"));
        Assert.Equal(["first", "film", "second"], await Names(_anna, "/Items"));
    }

    [Theory]
    [InlineData(Resume)]
    [InlineData(Next)]
    [InlineData("/Items?filters=IsResumable&sortBy=DatePlayed&sortOrder=Descending")]
    public async Task The_first_page_is_full_and_the_second_carries_on_where_it_left_off(string path)
    {
        await Change(_anna, _episode.Id);
        var address = path + (path.Contains('?') ? "&" : "?") + "Limit=1&StartIndex=";
        Assert.Equal(["film"], await Names(_anna, address + "0"));
        var page = (await _sut.AskAs(_anna, address + "1")).Says!;
        Assert.Equal("second", (string?)page["items"]![0]!["name"]);
        Assert.Equal(1, (int)page["startIndex"]!);
        Assert.Equal(18, (int)page["totalRecordCount"]!);
        Assert.Empty(await Names(_anna, address + "2"));
        Assert.Equal(["film"], await Names(_ben, address + "1"));
        Assert.Equal([(0, 2), (0, 3), (0, 4), (1, 1)], _asked);
    }

    [Fact]
    public async Task Even_when_the_first_two_are_out_the_first_page_starts_with_what_follows()
    {
        await Change(_anna, _episode.Id);
        await Change(_anna, _film.Id);
        Assert.Equal(["second"], await Names(_anna, Resume + "?limit=1"));
        Assert.Equal((0, 3), Assert.Single(_asked));
    }

    [Fact]
    public async Task An_unrelated_removal_changes_neither_the_page_nor_its_count()
    {
        var another = new Film { Id = Guid.NewGuid() };
        _jellyfin.Titles.Add(another.Id, another);
        await Change(_anna, another.Id);
        var page = (await _sut.AskAs(_anna, Resume + "?limit=1&startIndex=1")).Says!;
        Assert.Equal("film", (string?)Assert.Single(page["items"]!.AsArray())!["name"]);
        Assert.Equal(19, (int)page["totalRecordCount"]!);
        Assert.Equal(1, (int)page["startIndex"]!);
        Assert.Equal(["first", "film", "second"], await Names(_anna, Next));
    }

    [Fact]
    public async Task When_a_page_does_not_make_sense_Jellyfin_gets_the_question_as_it_was()
    {
        await Change(_anna, _film.Id);
        await Names(_anna, Resume + "?startIndex=-1&limit=2");
        await Names(_anna, Resume + "?startIndex=1&limit=-2");
        Assert.Equal([(-1, 2), (1, -2)], _asked);
    }

    [Fact]
    public async Task The_extra_titles_are_bounded_and_a_request_without_an_end_gets_the_rest()
    {
        await Change(_anna, _episode.Id);
        Assert.Equal(["second"], await Names(_anna, Resume + "?startIndex=1"));
        Assert.Equal(["film", "second"], await Names(_anna, Resume + "?limit=1000"));
        Assert.Empty(await Names(_anna, Resume + "?startIndex=2147483647&limit=20"));
        Assert.Equal([(0, null), (0, 1000), (2147483647, 20)], _asked);
    }

    [Fact]
    public async Task A_library_resume_row_in_either_app_leaves_it_out_but_a_series_page_or_another_sort_keeps_it()
    {
        await Change(_anna, _series.Id);
        const string row = "Filters=IsResumable&SortBy=DatePlayed&SortOrder=Descending";
        Assert.Equal(["film"], await Names(_anna, $"/Items?{row}&parentId={Guid.NewGuid()}&includeItemTypes=Episode&limit=50"));
        Assert.Equal(["film"], await Names("key", $"/Users/{_anna}/Items?{row}&userId={_ben}"));
        Assert.Equal(["film"], await Names(_anna, "/Items?filters=isresumable&sortBy=dateplayed,SortName&sortOrder=descending,Ascending"));
        foreach (var query in new[]
        {
            $"{row}&parentId={_series.Id}", $"{row}&seriesId={_series.Id}",
            "filters=IsResumable&sortBy=SortName,DatePlayed&sortOrder=Descending",
            "filters=IsResumable&sortBy=DatePlayed&sortOrder=Ascending",
            "filters=IsResumable,IsFavorite&sortBy=DatePlayed&sortOrder=Descending",
            "filters=IsResumable&sortBy=DatePlayed", "sortBy=DatePlayed&sortOrder=Descending",
        })
        {
            Assert.Equal(["first"], await Names(_anna, $"/Items?{query}&limit=1"));
            Assert.Equal((0, 1), _asked.Last());
        }
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Playing_either_of_the_other_versions_brings_back_the_one_left_out(bool primary)
    {
        var main = new Film { Id = Guid.NewGuid() };
        var other = new Film { Id = Guid.NewGuid() };
        _jellyfin.Titles.Add(main.Id, main);
        _versions.Add(main.Id, [main.Id, _film.Id, other.Id]);
        await Change(_anna, _film.Id);
        await Change(_anna, _episode.Id);
        _jellyfin.Begin(Guid.Parse(_anna), main, version: primary ? main : other);
        Assert.Equal(["film", "second"], await Names(_anna, Resume));
    }

    [Fact]
    public async Task When_the_versions_cannot_be_read_the_film_playing_still_returns_and_the_log_says_so_once()
    {
        _versions.Add(_film.Id, null);
        await Change(_anna, _episode.Id);
        for (var i = 0; i < 2; i++)
        {
            await Change(_anna, _film.Id);
            _jellyfin.Begin(Guid.Parse(_anna), _film);
            Assert.Equal(["film", "second"], await Names(_anna, Resume));
        }

        Assert.Single(_sut.Log.Lines, line => line.Contains("other versions", StringComparison.Ordinal));
    }

    [Fact]
    public async Task A_later_removal_stands_even_while_the_writer_has_yet_to_hear_of_playback()
    {
        using var inside = new Inside();
        var kept = new Kept(inside.Paths);
        var notes = new Removals(kept, NullLogger<Removals>.Instance, inside.Library,
            JellyfinStub.Create<IMediaSourceManager>(("GetStaticMediaSources", _ => Array.Empty<MediaSourceInfo>())));
        var person = Guid.Parse(_anna);
        notes.Change(person, _series.Id, true);
        notes.Change(person, _film.Id, true);
        using var stop = new CancellationTokenSource();
        var oneAtATime = new ConcurrentExclusiveSchedulerPair().ExclusiveScheduler;
        var (writer, during) = await Task.Factory.StartNew(() =>
        {
            var work = notes.Run(inside.SessionManager, stop.Token);
            inside.Begin(person, _episode);
            var afterPlay = notes.For(person);
            notes.Change(person, _series.Id, true);
            notes.Change(person, _film.Id, false);
            return (work, afterPlay);
        }, TestContext.Current.CancellationToken, TaskCreationOptions.None, oneAtATime);
        await stop.CancelAsync();
        await writer;

        Assert.Equal([_film.Id], during);
        Assert.Equal([_series.Id], notes.For(person));
        Assert.Equal([_series.Id], kept.GetNote<Guid[]>("watching", new(person))!);
    }

    [Fact]
    public async Task Only_the_first_removal_and_the_first_restore_say_that_something_changed()
    {
        foreach (var method in new[] { HttpMethod.Put, HttpMethod.Delete })
        {
            foreach (var expected in new[] { true, false })
            {
                var answer = (await _sut.AskAs(_anna, Remove + _film.Id, method)).Says!;
                Assert.Equal(expected, (bool?)answer["changed"]);
            }
        }
    }

    [Fact]
    public async Task Nobody_with_a_removal_means_that_even_an_unknown_answer_is_left_alone()
    {
        await using var server = NewServer();
        new Kept(server.Paths).SetNote("watching", Array.Empty<Guid>(), new(WebServer.Kim));
        await server.InitializeAsync();
        await server.AskAs("kim", "/everyfin/api/about");
        Assert.Equal("unknown", (string?)(await server.AskAs("kim", $"{Resume}?other&userId=unknown")).Says!["page"]);
        Assert.Empty(server.Log.Lines);
    }

    [Fact]
    public async Task A_note_that_cannot_be_read_is_reported_once_and_other_people_keep_theirs()
    {
        await using var server = NewServer();
        var kept = new Kept(server.Paths);
        var person = server.AddAccount("alex");
        kept.SetNote("watching", "unknown", new(Guid.Parse(person)));
        kept.SetNote("watching", new[] { _film.Id }, new(WebServer.Kim));
        await server.InitializeAsync();
        await server.AskAs(person, "/everyfin/api/about");
        Assert.Equal(3, (await server.AskAs(person, Resume)).Says!["items"]!.AsArray().Count);
        Assert.Equal(3, (await server.AskAs(person, Next)).Says!["items"]!.AsArray().Count);
        Assert.Equal(2, (await server.AskAs("kim", Resume)).Says!["items"]!.AsArray().Count);
        Assert.Single(server.Log.Lines);
    }

    [Theory]
    [InlineData(19, 17)]
    [InlineData(0, 0)]
    public async Task Two_left_out_of_this_page_do_not_move_its_start_or_make_a_count_negative(int before, int after)
    {
        _page.TotalRecordCount = before;
        await Change(_anna, _series.Id);
        var page = (await _sut.AskAs(_anna, Resume)).Says!;
        Assert.Equal(5, (int)page["startIndex"]!);
        Assert.Equal(after, (int)page["totalRecordCount"]!);
        Assert.Single(page["items"]!.AsArray());
    }

    [Fact]
    public async Task Only_playing_it_again_counts_and_another_episode_brings_back_the_series_but_not_a_removed_episode()
    {
        await Change(_anna, _episode.Id);
        await Change(_anna, _series.Id);
        await Change(_anna, _film.Id);
        await Change(_ben, _film.Id);

        _jellyfin.Play();
        _jellyfin.Begin(Guid.Parse(_anna), _next);
        Assert.Equal(["second"], await Names(_anna, Next));
        _jellyfin.Begin(Guid.Parse(_anna), _episode);
        Assert.Equal(["first", "second"], await Names(_anna, Next));
        var main = new Film { Id = Guid.NewGuid() };
        var together = new Together(_jellyfin.SessionManager, _jellyfin.Clock);
        together.Add("round", WebServer.Device, Guid.Parse(_anna), new Dictionary<Guid, TimeSpan?> { [main.Id] = null, [_film.Id] = null }, [Guid.Parse(_ben)]);
        _jellyfin.Begin(Guid.Parse(_anna), main, version: _film);
        Assert.Equal([Guid.Parse(_ben)], together.FindOthers(WebServer.Device, Guid.Parse(_anna), main.Id));
        Assert.Equal(["first", "film", "second"], await Names(_anna, Next));
        Assert.Equal(["first", "second"], await Names(_ben, Next));
    }

    [Fact]
    public async Task A_title_that_goes_takes_everybodys_note_about_it_along()
    {
        await Change(_anna, _film.Id);
        await Change(_anna, _series.Id);
        _jellyfin.Delete(_film);
        Assert.Equal(["first", "film", "second"], await Names("kim", Next));
        Assert.Equal(["film"], await Names(_anna, Next));
        await _sut.Stop();
        Assert.Equal([_series.Id], _kept.GetNote<Guid[]>("watching", new(Guid.Parse(_anna)))!);
        Assert.Empty(_kept.GetNote<Guid[]>("watching", new(WebServer.Kim))!);
    }

    [Fact]
    public async Task A_key_is_nobody_and_what_somebody_may_not_see_is_like_what_is_missing()
    {
        Assert.Equal(HttpStatusCode.Unauthorized, (await _sut.Ask(Remove + _film.Id, method: HttpMethod.Put)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await _sut.AskAs("key", Remove + _film.Id, HttpMethod.Delete)).Status);
        var season = new Season { Id = Guid.NewGuid() };
        _jellyfin.Titles.Add(season.Id, season);
        _film.Hidden = Guid.Parse(_anna);
        foreach (var title in new[] { Guid.Empty, Guid.NewGuid(), season.Id, _film.Id })
        {
            Assert.Equal(HttpStatusCode.Forbidden, (await _sut.AskAs(_anna, Remove + title, HttpMethod.Put)).Status);
        }

        Assert.Null(_kept.GetNote<Guid[]>("watching", new(Guid.Parse(_anna))));
    }

    [Fact]
    public async Task Only_an_administrator_may_switch_it_off_and_the_notes_survive()
    {
        Assert.Equal(HttpStatusCode.Forbidden, (await _sut.AskAs(_ben, Settings, HttpMethod.Post, new { isOn = false })).Status);
        await Change(_anna, _film.Id);
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs("administrator", Settings, HttpMethod.Post, new { isOn = false })).Status);
        Assert.False((bool)(await _sut.AskAs(_anna, "/everyfin/api/about")).Says!["features"]!["watching"]!["on"]!);
        Assert.Equal(HttpStatusCode.NotFound, (await _sut.AskAs(_anna, Remove + _film.Id, HttpMethod.Delete)).Status);
        Assert.Equal(["first", "film", "second"], await Names(_anna, Next));
        Assert.Equal(HttpStatusCode.OK, (await _sut.AskAs("administrator", Settings, HttpMethod.Post, new { isOn = true })).Status);
        Assert.Equal(["first", "second"], await Names(_anna, Next));
    }

    [Fact]
    public async Task A_failure_leaves_the_original_answer_alone_and_is_said_only_once()
    {
        await Change(_anna, _series.Id);
        for (var i = 0; i < 2; i++)
        {
            Assert.Equal(["first", "film", "second"], await Names(_anna, $"{Next}?userId=unknown"));
            Assert.Equal("unknown", (string?)(await _sut.AskAs(_anna, $"{Resume}?other")).Says!["page"]);
        }

        Assert.Equal(2, _sut.Log.Lines.Count(line => line.StartsWith("watching of Everyfin has failed", StringComparison.Ordinal)));
        Assert.Equal(["film"], await Names(_anna, Resume));
    }

    private WebServer NewServer() => new([typeof(WatchingFeature)], configure: services =>
        services.AddSingleton(_jellyfin.SessionManager).AddSingleton(_jellyfin.Library)
            .AddSingleton(JellyfinStub.Create<IMediaSourceManager>(("GetStaticMediaSources", given =>
                Sources(((BaseItem)given[0]!).Id))))
            .AddSingleton(new Lists(_page, _asked)));

    private MediaSourceInfo[] Sources(Guid item) =>
        _versions.GetValueOrDefault(item, [])?.Select(id => new MediaSourceInfo { Id = $"{id:N}" }).ToArray() ?? throw new IOException();

    private static JsonNode Example(string folder, string name) =>
        JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "examples", folder, $"{name}.json")))!;

    private async Task Change(string who, Guid title, bool remove = true, string more = "")
    {
        var (status, answer) = await _sut.AskAs(who, Remove + title + more, remove ? HttpMethod.Put : HttpMethod.Delete);
        Assert.Equal(HttpStatusCode.OK, status);
        Assert.True(JsonNode.DeepEquals(Example("watching", remove ? "removed" : "restored"), answer));
    }

    private async Task<string[]> Names(string who, string address) =>
        [.. (await _sut.AskAs(who, address)).Says!["items"]!.AsArray().Select(item => (string)item!["name"]!)];

    private sealed class Film : Movie
    {
        public Guid Hidden { get; set; }

        public override bool IsVisibleStandalone(User user) => user.Id != Hidden;
    }

    private sealed class Show : Series
    {
        public override bool IsVisibleStandalone(User user) => true;
    }

    private sealed class Part : Episode
    {
        public override bool IsVisibleStandalone(User user) => true;
    }
}

public sealed class Lists(QueryResult<BaseItemDto> page, List<(int Start, int? Limit)> asked)
{
    public QueryResult<BaseItemDto> Read(int start, int? limit)
    {
        asked.Add((start, limit));
        return start == 0 && limit == null ? page : new(start, page.TotalRecordCount, [.. page.Items.Skip(start).Take(limit ?? int.MaxValue)]);
    }
}

public sealed class ItemsController(Lists lists) : ControllerBase
{
    [HttpGet("UserItems/Resume")]
    public IActionResult GetResumeItems(int startIndex, int? limit) =>
        Request.Query.ContainsKey("other") ? Ok(new { page = "unknown" }) : Ok(lists.Read(startIndex, limit));

    [HttpGet("Users/{userId}/Items/Resume")]
    public ActionResult<QueryResult<BaseItemDto>> GetResumeItemsLegacy(int startIndex, int? limit) => lists.Read(startIndex, limit);

    [HttpGet("Items")]
    public ActionResult<QueryResult<BaseItemDto>> GetItems(int startIndex, int? limit) => lists.Read(startIndex, limit);

    [HttpGet("Users/{userId}/Items")]
    public ActionResult<QueryResult<BaseItemDto>> GetItemsByUserIdLegacy(int startIndex, int? limit) => lists.Read(startIndex, limit);
}

public sealed class TvShowsController(Lists lists) : ControllerBase
{
    [HttpGet("Shows/NextUp")]
    public ActionResult<QueryResult<BaseItemDto>> GetNextUp(int startIndex, int? limit) => lists.Read(startIndex, limit);
}
