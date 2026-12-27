namespace Jellyfin.Plugin.Everyfin.Subtitles;

/// <summary>A file with subtitles inside.</summary>
/// <param name="Item">The film or the episode. It may have more than one file.</param>
/// <param name="Id">The file, by the name that Jellyfin keeps its subtitles under.</param>
/// <param name="Of">
/// Its size and its date, as Jellyfin has seen them last, so no disk has to wake up for that. And the numbers of its tracks: Jellyfin keeps
/// what it takes out by those, and gives all of them another one when a file with subtitles is laid beside the film.
/// </param>
public sealed record Title(Guid Item, string Id, string Of);
