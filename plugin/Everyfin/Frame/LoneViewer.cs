namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Somebody who watches an episode while nobody else watches anything.</summary>
/// <param name="Next">What their player goes on with, when it says so.</param>
/// <param name="HasSubtitles">Whether they have subtitles on.</param>
internal sealed record LoneViewer(Guid Person, Guid Title, Guid? Next, bool HasSubtitles);
