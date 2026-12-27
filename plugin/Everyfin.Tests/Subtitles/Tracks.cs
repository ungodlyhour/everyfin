using MediaBrowser.Model.Entities;

namespace Jellyfin.Plugin.Everyfin.Tests.Subtitles;

/// <summary>Tracks as a film has them.</summary>
public static class Tracks
{
    public static MediaStream Words() => Track("subrip");

    public static MediaStream Styled() => Track("ass");

    public static MediaStream Pictures() => Track("PGSSUB");

    /// <summary>Words in a file of their own, which lies beside the film.</summary>
    public static MediaStream Beside(string path)
    {
        var track = Words();
        (track.IsExternal, track.Path) = (true, path);
        return track;
    }

    public static MediaStream Track(string codec) => new() { Type = MediaStreamType.Subtitle, Codec = codec, SupportsExternalStream = true };
}
