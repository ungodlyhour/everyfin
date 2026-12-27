namespace Jellyfin.Plugin.Everyfin.Picks;

/// <summary>What people choose between.</summary>
internal enum Kind
{
    Film,
    Series,
}

/// <summary>What is known of a title before anybody sees it. All versions of a film have the same key, which is the ID of the first one.</summary>
internal sealed record Candidate(Guid Id, string Key, string[] Genres, float? Rating);

/// <summary>A title in its place, with what it is proposed for.</summary>
internal sealed record Pick(Guid Id, string? Genre, float? Rating);

/// <summary>
/// Everything that people can choose from, shuffled. It is looked at in parts, because there may be tens of thousands of titles, and the best of
/// each part comes first. The order stays, so an app can ask for the same place twice.
/// </summary>
internal sealed class Deck
{
    /// <summary>So many are looked at together.</summary>
    internal const int PartSize = 300;

    /// <summary>What a title counts that nobody has rated, out of ten.</summary>
    private const float Unrated = 6;

    /// <summary>How much of it is chance, beside one for the rating and one for the genre. Otherwise the same film came first every evening.</summary>
    private const double Chance = 0.3;

    private readonly (Kind Kind, int? Minutes, Guid[] People) _for;
    private readonly Guid[] _titles;
    private readonly IReadOnlyCollection<Taste> _tastes;
    private readonly Random _random;
    private readonly List<Pick> _picks = [];
    private readonly HashSet<string> _keys = [];
    private int _looked;

    public Deck(Kind kind, int? minutes, Guid[] people, Guid[] titles, IReadOnlyCollection<Taste> tastes, Random random)
    {
        (_for, _titles, _tastes, _random) = ((kind, minutes, people), titles, tastes, random);
        random.Shuffle(titles);
    }

    public IReadOnlyList<Pick> Picks => _picks;

    /// <summary>Whether everything was looked at.</summary>
    public bool IsDone => _looked == _titles.Length;

    public bool IsFor(Kind kind, int? minutes, Guid[] people) => _for.Kind == kind && _for.Minutes == minutes && _for.People.SequenceEqual(people);

    /// <summary>Puts the next part behind what there is, as far as something suits.</summary>
    public void Look(Func<Guid[], IEnumerable<Candidate>> find)
    {
        var part = _titles[_looked..Math.Min(_looked + PartSize, _titles.Length)];
        var found = find(part).Where(title => !HasBetterVersion(title) && _keys.Add(title.Key)).Select(title =>
        {
            var shared = Taste.FindShared(_tastes, title.Genres);
            var worth = ((title.Rating ?? Unrated) / 10) + (shared?.Share ?? 0) + (_random.NextDouble() * Chance);
            return (Pick: new Pick(title.Id, shared?.Genre, title.Rating), Worth: worth);
        });
        _picks.AddRange(found.OrderByDescending(one => one.Worth).Select(one => one.Pick));
        _looked += part.Length;
    }

    // Jellyfin 10.11 lists every version as a film. The first is the one that people know, unless one of them may not see it.
    private bool HasBetterVersion(Candidate title) => Guid.TryParse(title.Key, out var first) && first != title.Id && _titles.Contains(first);
}
