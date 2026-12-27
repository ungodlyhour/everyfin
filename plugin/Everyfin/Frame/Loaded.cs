namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>A part of a film that went out without a word of a player.</summary>
/// <param name="Later">How much of it was loaded for later.</param>
/// <param name="Watched">When the rest can have been watched.</param>
internal sealed record Loaded(TimeSpan Later, Times Watched)
{
    public TimeSpan Length => Later + Watched.Length;
}
