using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Entities.Movies;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Frame;

public sealed class TogetherTests : IDisposable
{
    private const string Tv = WebServer.Device;

    private static readonly Guid Anna = Guid.NewGuid();
    private static readonly Guid Ben = Guid.NewGuid();
    private static readonly Guid Kim = Guid.NewGuid();
    private static readonly Movie Film = NewFilm(100);
    private static readonly Movie Longer = NewFilm(120);
    private static readonly Movie Other = NewFilm(100);
    private static readonly Movie Trailer = NewFilm(5);

    private readonly Inside _jellyfin = new();
    private readonly Together _sut;
    private readonly List<(Guid Title, Guid Version, Guid[] Others)> _seen = [];

    public TogetherTests()
    {
        _sut = new(_jellyfin.SessionManager, _jellyfin.Clock);
        _sut.Seen += (title, version, others) => _seen.Add((title, version, [.. others]));
        _sut.Add("round", Tv, Anna, NewVersions(Film, Longer), [Ben, Kim]);
    }

    public void Dispose() => _jellyfin.Dispose();

    [Fact]
    public void The_others_watch_whichever_file_of_the_film_is_played()
    {
        Assert.Equal([Ben, Kim], Find(Film));
        Assert.Equal([Ben, Kim], Find(Longer));
    }

    [Fact]
    public void Nobody_watches_anything_else_with_them_nor_elsewhere()
    {
        Assert.Empty(Find(Other));
        Assert.Empty(_sut.FindOthers("phone", Anna, Film.Id));
        Assert.Empty(_sut.FindOthers(Tv, Ben, Film.Id));
    }

    [Fact]
    public void Whoever_stops_in_the_middle_goes_on_with_the_same_people()
    {
        _jellyfin.Begin(Anna, Film);
        _jellyfin.End(Anna, Film, isSeen: false);
        Pass(TimeSpan.FromHours(2));
        _jellyfin.Begin(Anna, Film);

        Assert.Equal([Ben, Kim], Find(Film));
    }

    [Fact]
    public void Another_title_ends_it()
    {
        _jellyfin.Begin(Anna, Film);
        _jellyfin.Begin(Anna, Other);
        Pass(TimeSpan.FromSeconds(10));

        Assert.Empty(Find(Film));
    }

    [Fact]
    public void Somebody_else_with_the_same_film_on_that_device_ends_it()
    {
        _jellyfin.Begin(Anna, Film);
        _jellyfin.Begin(Ben, Film);
        Pass(TimeSpan.FromSeconds(10));

        Assert.Empty(Find(Film));
    }

    [Fact]
    public void Another_title_on_another_device_does_not()
    {
        _jellyfin.Begin(Anna, Film);
        _jellyfin.Begin(Anna, Other, "phone");
        Pass(TimeSpan.FromSeconds(10));

        Assert.Equal([Ben, Kim], Find(Film));
    }

    // Jellyfin tells of both at once, each on a thread of its own.
    [Fact]
    public void What_comes_next_may_be_heard_of_before_the_end()
    {
        _jellyfin.Begin(Anna, Film);
        _jellyfin.Begin(Anna, Other);

        Assert.Equal([Ben, Kim], Find(Film));
    }

    [Fact]
    public void A_trailer_before_the_film_does_not_end_it()
    {
        _jellyfin.Begin(Anna, Trailer);
        _jellyfin.End(Anna, Trailer);
        Pass(TimeSpan.FromMinutes(10));

        Assert.Equal([Ben, Kim], Find(Film));
    }

    [Theory]
    [InlineData(6)]
    [InlineData(100)]
    [InlineData(null)]
    public void Another_film_before_it_does(int? minutes)
    {
        _jellyfin.Begin(Anna, NewFilm(minutes));
        Pass(TimeSpan.FromSeconds(10));

        Assert.Empty(Find(Film));
    }

    [Fact]
    public void Somebody_else_with_something_short_ends_it()
    {
        _jellyfin.Begin(Ben, Trailer);
        Pass(TimeSpan.FromSeconds(10));

        Assert.Empty(Find(Film));
    }

    [Fact]
    public void Something_short_after_it_has_begun_ends_it()
    {
        _jellyfin.Begin(Anna, Film);
        _jellyfin.Begin(Anna, Trailer);
        Pass(TimeSpan.FromSeconds(10));

        Assert.Empty(Find(Film));
    }

    [Fact]
    public void A_version_that_is_not_for_all_ends_it_as_another_title_does()
    {
        _jellyfin.Begin(Anna, Film, version: Longer);
        Assert.Equal([Ben, Kim], Find(Film));

        _jellyfin.Begin(Anna, Film, version: Other);
        Pass(TimeSpan.FromSeconds(10));

        Assert.Empty(Find(Film));
    }

    [Fact]
    public void Whoever_wants_to_know_hears_what_was_seen_by_whom()
    {
        _jellyfin.End(Anna, Film, isSeen: false);
        _jellyfin.End(Anna, Other, version: Film);
        _jellyfin.End(Anna, Film, version: Other);
        _jellyfin.End(Ben, Film);
        Assert.Empty(_seen);

        _jellyfin.End(Anna, Film, version: Longer);
        _jellyfin.End(Anna, Film);

        Assert.Equal([(Film.Id, Longer.Id), (Film.Id, Film.Id)], _seen.Select(one => (one.Title, one.Version)));
        Assert.All(_seen, one => Assert.Equal([Ben, Kim], one.Others));
    }

    [Fact]
    public void Nobody_has_seen_what_was_over_before()
    {
        _jellyfin.Begin(Anna, Film);
        _jellyfin.Begin(Anna, Other);
        Pass(TimeSpan.FromSeconds(10));
        _jellyfin.End(Anna, Film);

        Assert.Empty(_seen);
    }

    [Fact]
    public void Whoever_leaves_does_not_watch_it_any_more()
    {
        _sut.Add("round", "phone", Kim, NewVersions(Other), [Anna, Ben]);
        _sut.Add("another round", "computer", Kim, NewVersions(Other), [Ben]);

        _sut.Leave("round", Ben);

        Assert.Equal([Kim], Find(Film));
        Assert.Equal([Anna], _sut.FindOthers("phone", Kim, Other.Id));
        Assert.Equal([Ben], _sut.FindOthers("computer", Kim, Other.Id));
    }

    [Fact]
    public void Without_the_one_who_plays_it_nobody_watches_it_together()
    {
        _sut.Leave("round", Anna);

        Assert.Empty(Find(Film));
    }

    // A source of some kinds has a name that is no ID, and then the title has only this one.
    [Fact]
    public void A_player_that_names_no_version_plays_the_title_itself()
    {
        _jellyfin.EndAt(Film.RunTimeTicks, Anna, Film, source: "live");

        Assert.Equal(Film.Id, Assert.Single(_seen).Version);
    }

    [Fact]
    public void What_is_short_leads_up_to_the_film_only_right_before_it()
    {
        Pass(TimeSpan.FromMinutes(10));
        _jellyfin.Begin(Anna, Trailer);
        Pass(TimeSpan.FromSeconds(10));

        Assert.Empty(Find(Film));
    }

    [Fact]
    public void It_is_over_once_the_film_was_seen()
    {
        _jellyfin.Begin(Anna, Film);
        _jellyfin.End(Anna, Film);
        Assert.Equal([Ben, Kim], Find(Film));

        Pass(TimeSpan.FromSeconds(10));
        Assert.Empty(Find(Film));
    }

    [Fact]
    public void Nobody_is_still_there_the_next_day()
    {
        Pass(TimeSpan.FromHours(12) - TimeSpan.FromSeconds(1));
        Assert.Equal([Ben, Kim], Find(Film));

        Pass(TimeSpan.FromSeconds(1));
        Assert.Empty(Find(Film));
    }

    [Fact]
    public void What_is_chosen_next_takes_its_place()
    {
        _sut.Add("round", Tv, Anna, NewVersions(Other), [Ben]);
        _sut.Add("round", "phone", Kim, NewVersions(Film), [Ben]);

        Assert.Equal([], Find(Film));
        Assert.Equal([Ben], Find(Other));
        Assert.Equal([Ben], _sut.FindOthers("phone", Kim, Film.Id));
    }

    [Fact]
    public void What_is_played_without_a_device_or_a_title_is_nobodys()
    {
        _jellyfin.Begin(Anna, Film);
        _jellyfin.Play();
        _jellyfin.Stop(Film.Id, Tv);
        Pass(TimeSpan.FromSeconds(10));

        Assert.Equal([Ben, Kim], Find(Film));
    }

    private static Movie NewFilm(int? minutes) => new() { Id = Guid.NewGuid(), RunTimeTicks = minutes * TimeSpan.TicksPerMinute };

    /// <summary>They count as seen from the last ten minutes on.</summary>
    private static Dictionary<Guid, TimeSpan?> NewVersions(params Movie[] films) =>
        films.ToDictionary(film => film.Id, film => (TimeSpan?)TimeSpan.FromTicks(film.RunTimeTicks!.Value - (10 * TimeSpan.TicksPerMinute)));

    private IReadOnlyCollection<Guid> Find(Movie film) => _sut.FindOthers(Tv, Anna, film.Id);

    private void Pass(TimeSpan time) => _jellyfin.Clock.Pass(time);
}
