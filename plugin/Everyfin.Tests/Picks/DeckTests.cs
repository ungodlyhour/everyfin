using System.Globalization;
using Jellyfin.Plugin.Everyfin.Picks;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Picks;

/// <summary>The rules by which titles are proposed, without Jellyfin.</summary>
public sealed class DeckTests
{
    private static readonly Guid[] Two = [Guid.NewGuid(), Guid.NewGuid()];

    private static readonly Taste CrimeAndDrama = new([["Crime"], ["Crime", "Drama"], ["Drama"], ["Crime"]]);
    private static readonly Taste DramaAndCartoons = new([["Animation"], ["Drama"], ["Animation"], ["animation", "Animation"]]);
    private static readonly Taste Nothing = new([]);

    private readonly Dictionary<Guid, Candidate> _library = [];

    [Fact]
    public void The_genre_that_all_of_them_watch_counts_as_much_as_whoever_watches_it_least_does()
    {
        Assert.Equal(("Drama", 0.25), Taste.FindShared([CrimeAndDrama, DramaAndCartoons], ["Crime", "Animation", "Drama", "Western"]));
        Assert.Equal(("CRIME", 0.75), Taste.FindShared([CrimeAndDrama], ["Drama", "CRIME"]));
        Assert.Equal(("Animation", 0.75), Taste.FindShared([DramaAndCartoons], ["Animation"]));
        Assert.Null(Taste.FindShared([CrimeAndDrama, DramaAndCartoons], ["Crime", "Animation"]));
        Assert.Null(Taste.FindShared([CrimeAndDrama, DramaAndCartoons], []));
    }

    [Fact]
    public void Nobody_shares_a_taste_with_somebody_who_has_seen_nothing() => Assert.Null(Taste.FindShared([CrimeAndDrama, Nothing], ["Crime"]));

    [Fact]
    public void What_is_rated_better_or_watched_by_all_comes_first()
    {
        Add("poor", 2);
        Add("good", 9);
        Add("unrated", null);
        Add("fair crime", 6, "Western", "Crime");

        var picks = Look(NewDeck([CrimeAndDrama]));

        Assert.Equal(["fair crime", "good", "unrated", "poor"], picks.Select(pick => Name(pick.Id)));
        Assert.Equal(("Crime", 6f), (picks[0].Genre, picks[0].Rating));
        Assert.Equal((null, 9f), (picks[1].Genre, picks[1].Rating));
        Assert.Null(picks[2].Rating);
    }

    [Fact]
    public void Two_that_are_nearly_alike_do_not_come_in_the_same_order_every_evening()
    {
        Add("good", 7.5f);
        Add("as good", 7.4f);

        var first = Enumerable.Range(0, 100).Select(seed => Name(Look(NewDeck([Nothing], seed))[0].Id)).ToArray();

        Assert.InRange(first.Count(name => name == "good"), 40, 70);
    }

    [Fact]
    public void A_large_library_is_looked_at_in_parts_and_what_was_shown_keeps_its_place()
    {
        for (var at = 0; at < 700; at++)
        {
            Add($"{at}", at % 10);
        }

        var sut = NewDeck([Nothing]);
        List<int> parts = [];
        while (!sut.IsDone)
        {
            var before = sut.Picks.ToArray();
            sut.Look(part =>
            {
                parts.Add(part.Length);
                return part.Select(id => _library[id]);
            });
            Assert.Equal(before, sut.Picks.Take(before.Length));
        }

        Assert.Equal([300, 300, 100], parts);
        Assert.Equal(700, sut.Picks.Select(pick => pick.Id).Distinct().Count());
        Assert.InRange(sut.Picks[0].Rating!.Value, 7, 9);
        Assert.Contains(sut.Picks.Take(300), pick => int.Parse(Name(pick.Id), CultureInfo.InvariantCulture) >= 300);
    }

    [Fact]
    public void Only_what_suits_has_a_place()
    {
        Add("good", 7);
        Add("too long", 9);

        var sut = NewDeck([Nothing]);
        sut.Look(part => part.Select(id => _library[id]).Where(title => title.Key != "too long"));

        Assert.Equal(["good"], sut.Picks.Select(pick => Name(pick.Id)));
        Assert.True(sut.IsDone);
    }

    [Fact]
    public void A_film_in_several_versions_comes_once_and_as_the_first_of_them()
    {
        List<Guid> first = [];
        for (var at = 0; at < 200; at++)
        {
            var id = Guid.NewGuid();
            first.Add(id);
            Guid[] versions = [Guid.NewGuid(), id, Guid.NewGuid()];
            foreach (var version in versions)
            {
                _library.Add(version, new(version, $"{id:N}", [], 7));
            }
        }

        var sut = NewDeck([Nothing]);
        Look(sut);
        Look(sut);

        Assert.True(sut.IsDone);
        Assert.Equal(first.Order(), sut.Picks.Select(pick => pick.Id).Order());
    }

    [Fact]
    public void Without_the_first_one_it_comes_as_one_of_the_others()
    {
        foreach (var version in new[] { Guid.NewGuid(), Guid.NewGuid() })
        {
            _library.Add(version, new(version, $"{Two[0]:N}", [], 7));
        }

        Assert.Single(Look(NewDeck([Nothing])));
    }

    [Fact]
    public void An_empty_library_is_done_at_once() => Assert.True(NewDeck([Nothing]).IsDone);

    [Fact]
    public void It_is_for_one_question_of_the_same_people()
    {
        var sut = new Deck(Kind.Film, 90, Two, [], [], new());

        Assert.True(sut.IsFor(Kind.Film, 90, [.. Two]));
        Assert.False(sut.IsFor(Kind.Series, 90, Two));
        Assert.False(sut.IsFor(Kind.Film, null, Two));
        Assert.False(sut.IsFor(Kind.Film, 90, [Two[0]]));
    }

    private void Add(string name, float? rating, params string[] genres)
    {
        var id = Guid.NewGuid();
        _library.Add(id, new(id, name, genres, rating));
    }

    private string Name(Guid id) => _library[id].Key;

    private Deck NewDeck(Taste[] tastes, int seed = 1) => new(Kind.Film, null, Two, [.. _library.Keys], tastes, new(seed));

    private IReadOnlyList<Pick> Look(Deck deck)
    {
        deck.Look(part => part.Select(id => _library[id]));
        return deck.Picks;
    }
}
