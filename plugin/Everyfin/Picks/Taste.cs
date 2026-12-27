namespace Jellyfin.Plugin.Everyfin.Picks;

/// <summary>Which genres somebody watches: how much of what they saw last each of them has.</summary>
internal sealed class Taste
{
    private readonly Dictionary<string, double> _shares;

    /// <param name="seen">The genres of each title.</param>
    public Taste(IReadOnlyCollection<string[]> seen) =>
        _shares = seen.SelectMany(genres => genres.Distinct(StringComparer.OrdinalIgnoreCase))
            .GroupBy(genre => genre, StringComparer.OrdinalIgnoreCase)
            .ToDictionary(genre => genre.Key, genre => (double)genre.Count() / seen.Count, StringComparer.OrdinalIgnoreCase);

    /// <summary>The genre that suits all of them best, and how much whoever watches it least does so. Null when there is none that all watch.</summary>
    public static (string Genre, double Share)? FindShared(IReadOnlyCollection<Taste> people, IEnumerable<string> genres) =>
        genres.Select(genre => (Genre: genre, Share: people.Min(taste => taste._shares.GetValueOrDefault(genre))))
            .Where(shared => shared.Share > 0)
            .OrderByDescending(shared => shared.Share)
            .Select(shared => ((string, double)?)shared)
            .FirstOrDefault();
}
