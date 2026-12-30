using MediaBrowser.Controller.Entities;

namespace Jellyfin.Plugin.Everyfin.ContinueWatching;

internal static class VideoVersions
{
    // Jellyfin 12 keeps progress separately and normally hides alternate versions from /Items.
    private static readonly System.Reflection.PropertyInfo? Owned = typeof(InternalItemsQuery).GetProperty("IncludeOwnedItems");
    private static readonly System.Reflection.PropertyInfo Primary = typeof(Video).GetProperty(nameof(Video.PrimaryVersionId))!;

    internal static bool SeparateProgress => Owned is not null;

    internal static void IncludeCuts(InternalItemsQuery query) => Owned?.SetValue(query, true);

    internal static Guid? Main(Video video) => SeparateProgress ? Primary.GetValue(video) as Guid? : null;
}
