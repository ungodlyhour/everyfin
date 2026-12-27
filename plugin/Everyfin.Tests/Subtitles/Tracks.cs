using MediaBrowser.Model.Entities;

namespace Jellyfin.Plugin.Everyfin.Tests.Subtitles;

/// <summary>Tracks as a film has them.</summary>
public static class Tracks
{
    public static MediaStream Words() => Track("subrip");

    public static MediaStream Styled() => Track("ass");

    public static MediaStream Pictures() => Track("PGSSUB");

    public static MediaStream Track(string codec) => new() { Type = MediaStreamType.Subtitle, Codec = codec, SupportsExternalStream = true };
}
