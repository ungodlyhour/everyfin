using System.Net;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Picks;
using Jellyfin.Plugin.Everyfin.Tests.Picks.Limited;
using MediaBrowser.Controller.Entities;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Picks;

public sealed class PicksFeatureTests : IAsyncLifetime
{
    private const string Picks = "/everyfin/api/picks/1";
    private const string Gone = """{"state":"gone"}""";
    private const string NotForYou = """{"state":"not_for_you"}""";

    private readonly Household _jellyfin = new();
    private readonly WebServer _sut;
    private readonly string _anna;
    private readonly string _ben;
    private readonly string _kim;

    public PicksFeatureTests()
    {
        _sut = new([typeof(PicksFeature), typeof(LimitedFeature)], jellyfin: _jellyfin);
        (_anna, _ben, _kim) = (_sut.AddAccount("anna"), _sut.AddAccount("ben"), _sut.AddAccount("kim"));
    }

    public async ValueTask InitializeAsync() => await _sut.InitializeAsync();

    public async ValueTask DisposeAsync()
    {
        await _sut.DisposeAsync();
        _jellyfin.Dispose();
    }

    [Fact]
    public async Task Everybody_who_is_signed_in_has_it()
    {
        Assert.Equal("""{"on":true,"v":[1]}""", (await _sut.AskAs(_anna, "/everyfin/api/about")).Says!["features"]!["picks"]!.ToJsonString());
        Assert.Equal(HttpStatusCode.Unauthorized, (await _sut.Ask(Picks, method: HttpMethod.Post)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await _sut.AskAs("key", Picks, HttpMethod.Post)).Status);
    }

    [Fact]
    public async Task Only_what_all_of_them_may_see_and_nobody_has_begun_is_proposed()
    {
        _jellyfin.AddFilm("for all");
        _jellyfin.Hide(_jellyfin.AddFilm("not for Kim"), _kim);
        _jellyfin.Hide(_jellyfin.AddFilm("not for Anna"), _anna);
        _jellyfin.Watch(_ben, _jellyfin.AddFilm("seen by Ben"));
        _jellyfin.Watch(_kim, _jellyfin.AddFilm("begun by Kim"), isSeen: false);
        _jellyfin.AddFilm("without a picture").ImageInfos = [];

        Assert.Equal(["for all"], await Choose(await Open(_anna, _ben, _kim)));
        Assert.Equal(["begun by Kim", "for all", "not for Kim"], (await Choose(await Open(_anna, _ben))).Order());
    }

    [Fact]
    public async Task What_one_of_them_may_not_see_or_has_begun_is_not_even_looked_at()
    {
        string[] shared = [Write(_jellyfin.AddFilm("for all")), Write(_jellyfin.AddFilm("for all, too"))];
        _jellyfin.Hide(_jellyfin.AddFilm("not for Kim"), _kim);
        _jellyfin.Watch(_anna, _jellyfin.AddFilm("seen by Anna"));
        await Choose(await Open(_anna, _kim));
        Assert.Equal(shared.Order(), Assert.Single(_jellyfin.Asked, asked => asked.ItemIds.Length > 0).ItemIds.Select(id => $"{id:N}").Order());

        _jellyfin.Read.Clear();
        _jellyfin.Watch(_kim, _jellyfin.AddEpisode(_jellyfin.AddSeries("begun by Kim"), 1, 1));
        await Choose(await Open(_anna, _kim), "kind=series");
        Assert.Empty(_jellyfin.Read);
    }

    [Fact]
    public async Task Each_comes_in_with_their_own_sign_in_and_can_leave_again()
    {
        var film = _jellyfin.AddFilm("seen by Ben");
        _jellyfin.Watch(_ben, film);
        var round = await Open(_anna);

        Assert.Equal($$"""{"state":"ready","id":"{{round}}","people":2}""", await Say(_ben, $"/{round}/people", HttpMethod.Post));
        Assert.Equal($$"""{"state":"ready","id":"{{round}}","people":2}""", await Say(_ben, $"/{round}/people", HttpMethod.Post));
        Assert.Empty(await Choose(round));

        Assert.Equal($$"""{"state":"ready","id":"{{round}}","people":1}""", await Say(_ben, $"/{round}/people", HttpMethod.Delete));
        Assert.Equal(["seen by Ben"], await Choose(round));
        Assert.Equal(Gone, await Say(_ben, $"/{round}/titles?kind=film"));
        Assert.Equal(Gone, await Say(_ben, $"/{round}/play", HttpMethod.Post, new { title = film.Id }));
    }

    // Questions wait for each other, and that may take seconds.
    [Fact(Timeout = 20_000)]
    public async Task Whoever_leaves_while_their_question_waits_does_not_hear_what_suits_the_others()
    {
        _jellyfin.Hide(_jellyfin.AddFilm("not for Kim"), _kim);
        var (busy, round) = (await Open(_ben), await Open(_anna, _kim));
        Task<string>? waits = null;

        await Interrupt(
            () => Say(_ben, $"/{busy}/titles?kind=film"),
            async () =>
            {
                var found = LimitedFeature.Rounds!.Find(round)!;
                var before = found.LastUsed;
                Pass(TimeSpan.FromSeconds(1));
                waits = Say(_kim, $"/{round}/titles?kind=film");
                while (found.LastUsed == before)
                {
                    await Task.Delay(1, TestContext.Current.CancellationToken);
                }

                await Say(_kim, $"/{round}/people", HttpMethod.Delete);
            },
            TestContext.Current.CancellationToken);

        Assert.Equal(Gone, await waits!);
        Assert.Equal(["not for Kim"], await Choose(round));
    }

    [Fact]
    public async Task Nobody_hears_more_of_a_round_that_is_not_theirs_than_of_none()
    {
        var film = _jellyfin.AddFilm("any");
        var round = await Open(_anna);

        Assert.Equal(Gone, await Say(_ben, $"/{round}/titles?kind=film"));
        Assert.Equal(Gone, await Say(_ben, $"/{round}/play", HttpMethod.Post, new { title = film.Id }));
        Assert.Equal(Gone, await Say(_anna, "/00/titles?kind=film"));
        Assert.Equal(Gone, await Say(_anna, "/00/people", HttpMethod.Post));
        Assert.Equal(Gone, await Say(_anna, "/00/play", HttpMethod.Post, new { title = film.Id }));
    }

    [Fact]
    public async Task A_round_ends_half_an_hour_after_it_was_used_last()
    {
        var round = await Open(_anna);
        Pass(TimeSpan.FromMinutes(29));
        Assert.Empty(await Choose(round));
        Pass(TimeSpan.FromMinutes(29));
        Assert.Empty(await Choose(round));

        Pass(TimeSpan.FromMinutes(30));

        Assert.Equal(Gone, await Say(_anna, $"/{round}/titles?kind=film"));
    }

    [Fact]
    public async Task There_are_twenty_rounds_at_most()
    {
        var first = await Open(_anna);
        for (var at = 1; at < 20; at++)
        {
            Pass(TimeSpan.FromSeconds(1));
            await Open(_ben);
        }

        Assert.Empty(await Choose(first));
        Pass(TimeSpan.FromSeconds(1));
        await Open(_ben);
        Assert.Empty(await Choose(first));

        for (var at = 0; at < 20; at++)
        {
            Pass(TimeSpan.FromSeconds(1));
            await Open(_ben);
        }

        Assert.Equal(Gone, await Say(_anna, $"/{first}/titles?kind=film"));
    }

    [Fact(Timeout = 20_000)]
    public async Task What_is_over_does_not_stay_in_memory()
    {
        await Open(_anna);
        Assert.Equal(1, LimitedFeature.Rounds!.Count);

        while (!_jellyfin.Jellyfin.Clock.IsWaitingFor(Rounds.Patience))
        {
            await Task.Delay(1, TestContext.Current.CancellationToken);
        }

        Pass(Rounds.Patience);
        while (LimitedFeature.Rounds.Count > 0)
        {
            await Task.Delay(1, TestContext.Current.CancellationToken);
        }

        Assert.InRange(_jellyfin.Jellyfin.Clock.GetTimestamp(), TimeSpan.FromMinutes(30).TotalSeconds * _jellyfin.Jellyfin.Clock.TimestampFrequency, double.MaxValue);
    }

    [Fact]
    public async Task A_round_with_somebody_whose_account_is_gone_is_over()
    {
        var round = await Open(_anna, _ben);
        _sut.Accounts.Remove(Guid.Parse(_ben));

        Assert.Equal(Gone, await Say(_anna, $"/{round}/titles?kind=film"));
    }

    [Theory]
    [InlineData("kind=music")]
    [InlineData("minutes=90")]
    [InlineData("kind=film&minutes=0")]
    [InlineData("kind=film&minutes=long")]
    [InlineData("kind=film&from=-1")]
    public async Task A_question_that_makes_no_sense_is_none(string question)
    {
        var round = await Open(_anna);

        Assert.Equal(HttpStatusCode.BadRequest, (await _sut.AskAs(_anna, $"{Picks}/{round}/titles?{question}")).Status);
    }

    [Fact]
    public async Task It_says_what_it_proposes_a_title_for()
    {
        foreach (var person in new[] { _anna, _ben })
        {
            _jellyfin.Watch(person, _jellyfin.AddFilm("seen", null, 100, "Drama", "Crime"));
        }

        _jellyfin.Watch(_anna, _jellyfin.AddFilm("seen", null, 100, "Western"));
        var film = _jellyfin.AddFilm("good", 8.1f, 100, "Western", "Crime");

        var says = await Ask(_anna, $"/{await Open(_anna, _ben)}/titles?kind=film");

        Assert.Equal(
            $$$"""{"state":"ready","titles":[{"id":"{{{film.Id:N}}}","start":"{{{film.Id:N}}}","versions":["{{{film.Id:N}}}"],"why":{"genre":"Crime","rating":8.1}}],"next":null}""",
            says.ToJsonString());
    }

    [Fact]
    public async Task What_takes_too_long_or_nobody_knows_how_long_is_left_out()
    {
        _jellyfin.AddFilm("90 minutes", minutes: 90);
        _jellyfin.AddFilm("91 minutes", minutes: 91);
        _jellyfin.AddFilm("unknown", minutes: null);
        var round = await Open(_anna);

        Assert.Equal(["90 minutes"], await Choose(round, "kind=film&minutes=90"));
        Assert.Equal(["90 minutes", "91 minutes", "unknown"], (await Choose(round)).Order());
    }

    [Fact]
    public async Task Nothing_is_longer_than_what_somebody_has_left_of_the_day()
    {
        _jellyfin.AddFilm("short", minutes: 45);
        _jellyfin.AddFilm("long", minutes: 90);
        var round = await Open(_anna, _kim);
        Assert.Equal(2, (await Choose(round)).Length);

        LimitedFeature.Left[Guid.Parse(_kim)] = TimeSpan.FromMinutes(50);

        Assert.Equal(["short"], await Choose(round, "kind=film&minutes=120"));
        Assert.Equal(2, (await Choose(await Open(_anna))).Length);
    }

    [Fact]
    public async Task Ten_go_out_at_once_and_the_next_ones_are_others()
    {
        for (var at = 0; at < 25; at++)
        {
            _jellyfin.AddFilm($"{at}");
        }

        var round = await Open(_anna, _ben);
        var first = await Ask(_anna, $"/{round}/titles?kind=film");
        var again = await Ask(_ben, $"/{round}/titles?kind=film&from=0");
        var second = await Ask(_anna, $"/{round}/titles?kind=film&from=10");
        var third = await Ask(_anna, $"/{round}/titles?kind=film&from=20");
        var fourth = await Ask(_anna, $"/{round}/titles?kind=film&from=25");

        Assert.Equal(first.ToJsonString(), again.ToJsonString());
        Assert.Equal([10, 20, null, null], new[] { first, second, third, fourth }.Select(says => (int?)says["next"]));
        Assert.Equal([10, 10, 5, 0], new[] { first, second, third, fourth }.Select(says => Names(says).Length));
        Assert.Equal(25, new[] { first, second, third }.SelectMany(Names).Distinct().Count());
    }

    [Fact]
    public async Task Each_person_is_looked_up_once_in_a_round()
    {
        _jellyfin.AddFilm("any");
        var round = await Open(_anna, _ben);
        await Choose(round);
        await Choose(round, "kind=film&minutes=120");
        await _sut.AskAs(_kim, $"{Picks}/{round}/people", HttpMethod.Post);
        await Choose(round);

        Assert.Equal([_anna, _ben, _kim], _jellyfin.Asked.Where(asked => asked.IsPlayed == false).Select(asked => $"{asked.User!.Id:N}").OrderBy(Order));
    }

    [Fact]
    public async Task In_a_large_library_where_hardly_anything_suits_an_answer_ends_all_the_same()
    {
        for (var at = 0; at < 1000; at++)
        {
            _jellyfin.AddFilm($"{at}", minutes: 180);
        }

        var round = await Open(_anna);

        var first = await Ask(_anna, $"/{round}/titles?kind=film&minutes=90");
        Assert.Equal((0, 0), (Names(first).Length, (int?)first["next"]));
        Assert.Equal(3, _jellyfin.Asked.Count(asked => asked.ItemIds.Length == 300));

        var second = await Ask(_anna, $"/{round}/titles?kind=film&minutes=90&from=0");
        Assert.Equal((0, null), (Names(second).Length, (int?)second["next"]));
    }

    [Fact]
    public async Task Each_title_is_asked_about_again_when_it_goes_out()
    {
        var films = Enumerable.Range(0, 20).Select(at => _jellyfin.AddFilm($"{at}")).ToArray();
        var round = await Open(_anna, _kim);
        var first = await Choose(round);
        var rest = films.Where(film => !first.Contains(film.Name)).ToArray();

        _jellyfin.Hide(rest[0], _kim);
        _jellyfin.Watch(_kim, rest[1]);
        _jellyfin.Watch(_anna, rest[2], isSeen: false);
        _jellyfin.Titles.Remove(rest[3]);

        Assert.Equal(rest[4..].Select(film => film.Name).Order(), (await Choose(round, "kind=film&from=10")).Order());
    }

    [Fact]
    public async Task Whoever_has_seen_one_version_has_seen_the_film()
    {
        var film = _jellyfin.AddFilm("two versions");
        var other = _jellyfin.AddVersion(film, "the other one");
        var round = "";

        // Which of the two is come across first is chance.
        for (var evening = 0; evening < 10; evening++)
        {
            round = await Open(_anna, _ben);
            var title = Assert.Single((await Ask(_anna, $"/{round}/titles?kind=film"))["titles"]!.AsArray())!;
            Assert.Equal((Write(film), Write(film)), ((string?)title["id"], (string?)title["start"]));
            Assert.Equal([Write(film), Write(other)], title["versions"]!.AsArray().Select(version => (string?)version));
        }

        _jellyfin.Watch(_ben, other);

        Assert.Empty(await Choose(await Open(_anna, _ben)));
        Assert.Empty(await Choose(round));
    }

    [Fact]
    public async Task Only_versions_that_all_may_see_and_that_are_short_enough_are_named()
    {
        var film = _jellyfin.AddFilm("four versions", minutes: 100);
        _jellyfin.Hide(_jellyfin.AddVersion(film, "not for Kim"), _kim);
        _jellyfin.AddVersion(film, "with more in it", minutes: 180);
        var good = _jellyfin.AddVersion(film, "just as long", minutes: 100);
        var round = await Open(_anna, _kim);

        var says = await Ask(_anna, $"/{round}/titles?kind=film&minutes=120");
        Assert.Equal([Write(film), Write(good)], Assert.Single(says["titles"]!.AsArray())!["versions"]!.AsArray().Select(version => (string?)version));

        var played = await Ask(_anna, $"/{round}/play", HttpMethod.Post, new { title = film.Id });
        Assert.Equal([Write(film), Write(good)], played["versions"]!.AsArray().Select(version => (string?)version));
    }

    [Theory]
    [InlineData(true, true)]
    [InlineData(true, false)]
    [InlineData(false, true)]
    [InlineData(false, false)]
    public async Task A_film_that_takes_too_long_begins_in_the_version_that_does_not(bool listsVersions, bool isBeside)
    {
        _jellyfin.ListsVersions = listsVersions;
        var film = _jellyfin.AddFilm("with everything in it", minutes: 150);
        _jellyfin.AddVersion(film, "with even more", minutes: 180, isBeside);
        var shorter = _jellyfin.AddVersion(film, "as in the cinema", minutes: 100, isBeside);
        _jellyfin.AddVersion(_jellyfin.AddFilm("too long in any version", minutes: 150), "too long", minutes: 121, isBeside);
        var round = await Open(_anna);

        var title = Assert.Single((await Ask(_anna, $"/{round}/titles?kind=film&minutes=120"))["titles"]!.AsArray())!;

        Assert.Equal((Write(film), Write(shorter)), ((string?)title["id"], (string?)title["start"]));
        Assert.Equal(Write(shorter), (string?)Assert.Single(title["versions"]!.AsArray()));
        Assert.Equal(Write(film), (string?)(await Ask(_anna, $"/{round}/titles?kind=film"))["titles"]!.AsArray().Single(one => (string?)one!["id"] == Write(film))!["start"]);
    }

    [Fact]
    public async Task A_film_whose_first_version_is_not_for_all_is_the_one_that_is()
    {
        var film = _jellyfin.AddFilm("not for Kim");
        var other = _jellyfin.AddVersion(film, "for all");
        _jellyfin.Hide(film, _kim);

        var says = await Ask(_anna, $"/{await Open(_anna, _kim)}/titles?kind=film");

        var title = Assert.Single(says["titles"]!.AsArray())!;
        Assert.Equal((Write(other), Write(other)), ((string?)title["id"], (string?)Assert.Single(title["versions"]!.AsArray())));
    }

    [Fact]
    public async Task A_series_is_proposed_with_its_first_episode_unless_somebody_has_begun_it()
    {
        foreach (var name in new[] { "new", "begun by Ben", "tried by Kim" })
        {
            var series = _jellyfin.AddSeries(name);
            _jellyfin.AddEpisode(series, 2, 1);
            _jellyfin.AddEpisode(series, 1, 2);
            _jellyfin.AddEpisode(series, 1, null);
            _jellyfin.AddEpisode(series, 0, 1);
            _jellyfin.AddEpisode(series, 1, 1);
        }

        _jellyfin.Watch(_ben, Find("begun by Ben 1x2"));
        _jellyfin.Watch(_kim, Find("tried by Kim 2x1"), isSeen: false);

        var says = await Ask(_anna, $"/{await Open(_anna, _ben, _kim)}/titles?kind=series");

        var title = Assert.Single(says["titles"]!.AsArray())!;
        Assert.Equal((Write(Find("new")), Write(Find("new 1x1"))), ((string?)title["id"], (string?)title["start"]));
        Assert.Equal([Write(Find("new 1x1"))], title["versions"]!.AsArray().Select(version => (string?)version));
        Assert.Equal(["new", "tried by Kim"], (await Choose(await Open(_anna, _ben), "kind=series")).Order());
    }

    [Fact]
    public async Task An_episode_in_two_versions_begins_as_the_first_of_them()
    {
        var episode = _jellyfin.AddEpisode(_jellyfin.AddSeries("new"), 1, 1);
        var other = _jellyfin.AddVersion(episode, "the other one");

        for (var evening = 0; evening < 10; evening++)
        {
            var title = Assert.Single((await Ask(_anna, $"/{await Open(_anna)}/titles?kind=series"))["titles"]!.AsArray())!;
            Assert.Equal(Write(episode), (string?)title["start"]);
            Assert.Equal([Write(episode), Write(other)], title["versions"]!.AsArray().Select(version => (string?)version));
        }
    }

    [Fact]
    public async Task A_series_of_which_not_all_may_see_the_first_episode_is_left_out()
    {
        _jellyfin.Hide(_jellyfin.AddEpisode(_jellyfin.AddSeries("not for Kim"), 1, 1), _kim);
        _jellyfin.AddEpisode(Find("not for Kim"), 1, 2);
        var hidden = _jellyfin.AddEpisode(_jellyfin.AddSeries("whose first version is not for Kim"), 1, 1);
        _jellyfin.AddVersion(hidden, "for all");
        _jellyfin.Hide(hidden, _kim);
        _jellyfin.AddSeries("without an episode");
        _jellyfin.AddEpisode(_jellyfin.AddSeries("with only a special"), 0, 1);
        _jellyfin.AddEpisode(_jellyfin.AddSeries("with a long first episode"), 1, 1, minutes: 90);

        Assert.Equal(["with a long first episode"], await Choose(await Open(_anna, _kim), "kind=series"));
        Assert.Equal(["with a long first episode"], await Choose(await Open(_anna, _kim), "kind=series&minutes=90"));
        Assert.Empty(await Choose(await Open(_anna, _kim), "kind=series&minutes=89"));
    }

    [Fact]
    public async Task What_they_like_in_series_comes_from_series()
    {
        foreach (var person in new[] { _anna, _ben })
        {
            _jellyfin.Watch(person, _jellyfin.AddEpisode(_jellyfin.AddSeries($"seen {person}", null, "Crime"), 1, 1));
            _jellyfin.Watch(person, _jellyfin.AddFilm("seen", null, 100, "Drama"));
        }

        _jellyfin.AddEpisode(_jellyfin.AddSeries("new", 7, "Drama", "Crime"), 1, 1);

        var says = await Ask(_anna, $"/{await Open(_anna, _ben)}/titles?kind=series");

        Assert.Equal("""{"genre":"Crime","rating":7}""", Assert.Single(says["titles"]!.AsArray())!["why"]!.ToJsonString());
    }

    [Fact]
    public async Task A_series_that_somebody_begins_meanwhile_is_not_proposed_any_more()
    {
        _jellyfin.AddEpisode(_jellyfin.AddSeries("new"), 1, 1);
        var second = _jellyfin.AddEpisode(Find("new"), 1, 2);
        var round = await Open(_anna, _ben);
        Assert.Equal(["new"], await Choose(round, "kind=series"));

        _jellyfin.Watch(_ben, second);

        Assert.Empty(await Choose(round, "kind=series"));
        Assert.Equal(NotForYou, await Say(_anna, $"/{round}/play", HttpMethod.Post, new { title = Find("new").Id }));
    }

    [Fact]
    public async Task What_was_seen_to_its_end_counts_for_all_of_them()
    {
        var film = _jellyfin.AddFilm("chosen");
        await Play(film, _anna, _ben, _kim);
        _jellyfin.Jellyfin.Begin(Guid.Parse(_anna), film);
        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film, isSeen: false);
        Assert.Equal((0, 0), (_jellyfin.CountSeen(_ben, film), _jellyfin.CountSeen(_kim, film)));

        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film);
        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film);

        // Jellyfin itself notes it for the one who has played it.
        Assert.Equal((0, 1, 1), (_jellyfin.CountSeen(_anna, film), _jellyfin.CountSeen(_ben, film), _jellyfin.CountSeen(_kim, film)));
    }

    [Fact]
    public async Task Another_version_and_the_first_episode_count_as_well()
    {
        var film = _jellyfin.AddFilm("chosen");
        var other = _jellyfin.AddVersion(film, "other");
        await Play(film, _anna, _ben);
        _jellyfin.Jellyfin.End(Guid.Parse(_anna), other);
        Assert.Equal(1, _jellyfin.CountSeen(_ben, other));

        var episode = _jellyfin.AddEpisode(_jellyfin.AddSeries("series"), 1, 1);
        await Play(Find("series"), _ben, _kim);
        _jellyfin.Jellyfin.End(Guid.Parse(_ben), episode);
        Assert.Equal((0, 1), (_jellyfin.CountSeen(_anna, episode), _jellyfin.CountSeen(_kim, episode)));
    }

    [Fact]
    public async Task Nothing_else_counts_for_the_others()
    {
        var (film, next) = (_jellyfin.AddFilm("chosen"), _jellyfin.AddFilm("next"));
        _jellyfin.Watch(_ben, next, isSeen: false);
        await Play(film, _anna, _ben);
        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film, device: "phone");
        _jellyfin.Jellyfin.End(Guid.Parse(_kim), film);
        _jellyfin.Jellyfin.Begin(Guid.Parse(_anna), film);
        _jellyfin.Jellyfin.Begin(Guid.Parse(_anna), next);
        _jellyfin.Jellyfin.End(Guid.Parse(_anna), next);
        Pass(TimeSpan.FromSeconds(10));
        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film);

        Assert.Equal((0, 0), (_jellyfin.CountSeen(_ben, film), _jellyfin.CountSeen(_ben, next)));
    }

    [Fact]
    public async Task Whoever_takes_another_film_instead_and_goes_back_to_it_later_is_alone()
    {
        var (film, other) = (_jellyfin.AddFilm("chosen"), _jellyfin.AddFilm("other"));
        await Play(film, _anna, _ben);
        _jellyfin.Jellyfin.Begin(Guid.Parse(_anna), other);
        _jellyfin.Jellyfin.End(Guid.Parse(_anna), other);
        Pass(TimeSpan.FromHours(2));
        _jellyfin.Jellyfin.Begin(Guid.Parse(_anna), film);
        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film);

        Assert.Equal(0, _jellyfin.CountSeen(_ben, film));
    }

    // Players name the film and beside it the version, and both are the same as long as nobody has chosen another one.
    [Fact]
    public async Task A_version_that_was_not_for_all_of_them_counts_for_nobody_else()
    {
        var film = _jellyfin.AddFilm("chosen", minutes: 100);
        var hidden = _jellyfin.AddVersion(film, "not for Ben");
        var longer = _jellyfin.AddVersion(film, "too long", minutes: 180);
        var good = _jellyfin.AddVersion(film, "good");
        _jellyfin.Hide(hidden, _ben);

        foreach (var version in new[] { hidden, longer })
        {
            await PlayAs("kind=film&minutes=120", film, _anna, _ben);
            _jellyfin.Jellyfin.End(Guid.Parse(_anna), film, version: version);
            Assert.Equal(0, _jellyfin.CountSeen(_ben, film));
        }

        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film, version: good);
        Assert.Equal(1, _jellyfin.CountSeen(_ben, film));
    }

    [Fact]
    public async Task A_version_that_somebody_may_not_see_any_more_does_not_count_for_them()
    {
        var film = _jellyfin.AddFilm("chosen");
        var other = _jellyfin.AddVersion(film, "other");
        var dan = _sut.AddAccount("dan");
        await Play(film, _anna, _ben, _kim, dan);
        _jellyfin.Hide(other, _ben);
        _jellyfin.Hide(film, _kim);

        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film, version: other);

        Assert.Equal([0, 0, 1], new[] { _ben, _kim, dan }.Select(person => _jellyfin.CountSeen(person, film)));
    }

    // Jellyfin says of all of these but the last two that they were seen to their end.
    [Theory]
    [InlineData(4, 2.0, true, 0)]
    [InlineData(4, 3.7, true, 1)]
    [InlineData(100, null, true, 0)]
    [InlineData(null, 50.0, true, 0)]
    [InlineData(100, 90.0, true, 1)]
    [InlineData(100, 89.0, false, 0)]
    [InlineData(100, 95.0, false, 1)]
    public async Task Only_what_was_certainly_seen_to_its_end_counts_for_the_others(int? minutes, double? place, bool isSeen, int count)
    {
        var film = _jellyfin.AddFilm("chosen", minutes: minutes);
        await Play(film, _anna, _ben);

        _jellyfin.Jellyfin.EndAt(place is { } known ? TimeSpan.FromMinutes(known).Ticks : null, Guid.Parse(_anna), film, isSeen);

        Assert.Equal(count, _jellyfin.CountSeen(_ben, film));
    }

    [Theory]
    [InlineData(80, 80, 1)]
    [InlineData(80, 79, 0)]
    [InlineData(100, 99, 0)]
    [InlineData(100, 100, 1)]
    public async Task Where_the_end_begins_is_what_Jellyfin_is_set_to(int percent, int place, int count)
    {
        _jellyfin.Settings.MaxResumePct = percent;
        var film = _jellyfin.AddFilm("chosen", minutes: 100);
        await Play(film, _anna, _ben);

        _jellyfin.Jellyfin.EndAt((TimeSpan.FromMinutes(place) - TimeSpan.FromSeconds(percent == 100 ? 1 : 0)).Ticks, Guid.Parse(_anna), film);

        Assert.Equal(count, _jellyfin.CountSeen(_ben, film));
    }

    [Fact]
    public async Task Whoever_leaves_has_no_part_in_what_is_playing()
    {
        var film = _jellyfin.AddFilm("chosen");
        var round = await Play(film, _anna, _ben, _kim);
        _jellyfin.Jellyfin.Begin(Guid.Parse(_anna), film);

        await Say(_ben, $"/{round}/people", HttpMethod.Delete);
        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film);

        Assert.Equal((0, 1), (_jellyfin.CountSeen(_ben, film), _jellyfin.CountSeen(_kim, film)));
    }

    [Fact]
    public async Task Nor_when_the_round_is_over_before_the_film()
    {
        var film = _jellyfin.AddFilm("chosen");
        var round = await Play(film, _anna, _ben, _kim);
        Pass(TimeSpan.FromMinutes(40));

        Assert.Equal(Gone, await Say(_ben, $"/{round}/people", HttpMethod.Delete));
        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film);

        Assert.Equal((0, 1), (_jellyfin.CountSeen(_ben, film), _jellyfin.CountSeen(_kim, film)));
    }

    [Fact(Timeout = 20_000)]
    public async Task Nor_when_they_leave_at_the_same_moment_as_somebody_presses_play()
    {
        var film = _jellyfin.AddFilm("chosen");
        var round = await Open(_anna, _ben, _kim);
        await Choose(round);

        await Interrupt(() => Say(_anna, $"/{round}/play", HttpMethod.Post, new { title = film.Id }), () => Say(_ben, $"/{round}/people", HttpMethod.Delete), TestContext.Current.CancellationToken);
        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film);

        Assert.Equal((0, 1), (_jellyfin.CountSeen(_ben, film), _jellyfin.CountSeen(_kim, film)));
    }

    [Fact]
    public async Task Whoever_it_cannot_be_noted_for_holds_up_nobody()
    {
        var film = _jellyfin.AddFilm("chosen");
        var (dan, eve) = (_sut.AddAccount("dan"), _sut.AddAccount("eve"));
        await Play(film, _anna, _ben, _kim, dan, eve);
        _jellyfin.Hide(film, _ben);
        _sut.Accounts.Remove(Guid.Parse(_kim));
        _jellyfin.Marking = user => Assert.NotEqual("dan", user.Username);

        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film);

        Assert.Equal([0, 0, 0, 1], new[] { _ben, _kim, dan, eve }.Select(person => _jellyfin.CountSeen(person, film)));
        Assert.Contains(_sut.Log.Lines, line => line.StartsWith("Everyfin could not note for somebody that they have seen a title", StringComparison.Ordinal));
    }

    [Fact]
    public async Task Whoever_had_seen_it_meanwhile_has_not_seen_it_twice()
    {
        var film = _jellyfin.AddFilm("chosen");
        await Play(film, _anna, _ben);
        _jellyfin.Watch(_ben, film);

        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film);

        Assert.Equal(1, _jellyfin.CountSeen(_ben, film));
    }

    [Fact]
    public async Task Only_what_the_app_was_given_can_be_played_for_all()
    {
        var film = _jellyfin.AddFilm("any");
        var round = await Open(_anna, _ben);
        Assert.Equal(NotForYou, await Say(_anna, $"/{round}/play", HttpMethod.Post, new { title = film.Id }));

        await Choose(round);
        Assert.Equal($$"""{"state":"ready","start":"{{film.Id:N}}","versions":["{{film.Id:N}}"]}""", await Say(_anna, $"/{round}/play", HttpMethod.Post, new { title = Write(film) }));

        _jellyfin.Hide(film, _ben);
        Assert.Equal(NotForYou, await Say(_anna, $"/{round}/play", HttpMethod.Post, new { title = film.Id }));
    }

    [Fact]
    public async Task A_title_that_is_none_cannot_be_played()
    {
        var round = await Open(_anna);

        Assert.Equal(HttpStatusCode.BadRequest, (await _sut.AskAs(_anna, $"{Picks}/{round}/play", HttpMethod.Post, new { })).Status);
        Assert.Equal(HttpStatusCode.BadRequest, (await _sut.AskAs(_anna, $"{Picks}/{round}/play", HttpMethod.Post, new { title = "all" })).Status);
        Assert.Equal(HttpStatusCode.BadRequest, (await _sut.Ask($"{Picks}/{round}/play", [$"X-Who: {_anna}", "X-Device:"], HttpMethod.Post, new { title = round })).StatusCode);
    }

    // The others are who sits there, and whoever has pressed play is noted by Jellyfin.
    [Fact]
    public async Task Others_of_the_plugin_hear_who_watches_together()
    {
        var film = _jellyfin.AddFilm("chosen");
        await Play(film, _anna, _ben, _kim);

        Assert.Equal(new[] { _ben, _kim }.Order(), LimitedFeature.Together!.FindOthers(WebServer.Device, Guid.Parse(_anna), film.Id).Select(id => $"{id:N}").Order());
    }

    [Fact]
    public async Task Once_it_is_off_it_notes_nothing_more()
    {
        var film = _jellyfin.AddFilm("chosen");
        await Play(film, _anna, _ben);
        await _sut.AskAs("administrator", "/everyfin/api/settings", HttpMethod.Delete);

        _jellyfin.Jellyfin.End(Guid.Parse(_anna), film);

        Assert.Equal(0, _jellyfin.CountSeen(_ben, film));
    }

    private static string Write(BaseItem title) => $"{title.Id:N}";

    private int Order(string person) => Array.IndexOf([_anna, _ben, _kim], person);

    private void Pass(TimeSpan time) => _jellyfin.Jellyfin.Clock.Pass(time);

    private BaseItem Find(string name) => _jellyfin.Titles.Single(title => title.Name == name);

    /// <summary>The first opens a round and the others come in.</summary>
    private async Task<string> Open(string first, params string[] others)
    {
        var round = (string)(await Ask(first, "", HttpMethod.Post))["id"]!;
        foreach (var other in others)
        {
            await Ask(other, $"/{round}/people", HttpMethod.Post);
        }

        return round;
    }

    private Task<string> Play(BaseItem title, string first, params string[] others) => PlayAs(title is Folder ? "kind=series" : "kind=film", title, first, others);

    /// <summary>They are proposed a title for what they have asked, and the first of them presses play.</summary>
    private async Task<string> PlayAs(string question, BaseItem title, string first, params string[] others)
    {
        var round = await Open(first, others);
        await Choose(round, question, first);
        Assert.Equal("ready", (string?)(await Ask(first, $"/{round}/play", HttpMethod.Post, new { title = title.Id }))["state"]);
        return round;
    }

    /// <summary>Asks something, and does something else before the server has looked it up.</summary>
    private async Task Interrupt(Func<Task> ask, Func<Task> meanwhile, CancellationToken stop)
    {
        using ManualResetEventSlim goesOn = new();
        TaskCompletionSource looks = new(TaskCreationOptions.RunContinuationsAsynchronously);
        _jellyfin.Asking = () =>
        {
            looks.TrySetResult();
            goesOn.Wait(stop);
        };
        var asked = ask();
        await looks.Task.WaitAsync(stop);
        await meanwhile();
        goesOn.Set();
        await asked;
        _jellyfin.Asking = null;
    }

    private async Task<string[]> Choose(string round, string question = "kind=film", string? who = null) =>
        Names(await Ask(who ?? _anna, $"/{round}/titles?{question}"));

    private string[] Names(JsonNode says)
    {
        Assert.Equal("ready", (string?)says["state"]);
        return [.. says["titles"]!.AsArray().Select(title => _jellyfin.Titles.Single(one => Write(one) == (string?)title!["id"]).Name)];
    }

    private async Task<string> Say(string who, string address, HttpMethod? method = null, object? content = null) =>
        (await Ask(who, address, method, content)).ToJsonString();

    private async Task<JsonNode> Ask(string who, string address, HttpMethod? method = null, object? content = null)
    {
        var (status, says) = await _sut.AskAs(who, Picks + address, method, content);
        Assert.True(status == HttpStatusCode.OK, $"{status}: {string.Join('\n', _sut.Log.Lines)}");
        return says!;
    }
}
