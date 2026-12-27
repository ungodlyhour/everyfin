using System.Text.Json.Serialization;

namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>What an app orders: a file, and what it is to become. Nothing in there is a part of a command.</summary>
/// <param name="Source">The version of the title, by the ID that Jellyfin has for its file.</param>
/// <param name="Codec">Of the picture, as one of those that the server says it makes.</param>
/// <param name="Bitrate">The most bits a second, of the picture and the sound together.</param>
/// <param name="Width">How wide the picture is at most. Null for as wide as it is.</param>
/// <param name="Height">How high.</param>
/// <param name="Sound">The number of its track. Null for the one that Jellyfin plays by itself.</param>
/// <param name="SoundCodecs">Those that the device plays in an MP4. Sound in any other becomes AAC.</param>
/// <param name="Channels">The most that the device plays.</param>
public sealed record Wish(string? Source, string? Codec, int Bitrate, int? Width, int? Height, int? Sound, string[]? SoundCodecs, int? Channels);

/// <summary>What a file is made into, as the server has worked it out. Whoever wants the same gets the same film.</summary>
/// <param name="Of">The size and the date of the file, as Jellyfin has seen them last.</param>
/// <param name="Bitrate">Of the picture alone.</param>
/// <param name="MaxWidth">Null when the picture stays as large as it is.</param>
public sealed record Recipe(
    Guid Source, string Of, string Codec, int Bitrate, int Width, int Height, int? MaxWidth, int? MaxHeight, Sound? Sound, double Seconds)
{
    [JsonIgnore]
    public int TotalBitrate => Bitrate + (Sound?.Bitrate ?? 0);

    /// <summary>About how many bytes that will be, and seldom more.</summary>
    [JsonIgnore]
    public long Bytes => (long)(TotalBitrate / 8.0 * Seconds);

    /// <summary>How much work it is, in points.</summary>
    public double GetWork(double seconds) => (double)Width * Height * seconds;
}

/// <summary>The sound of one track. It is known by its place, because Jellyfin counts anew when a file is laid beside the film.</summary>
/// <param name="Path">The file that it is in. Null for the film itself.</param>
/// <param name="Place">Its number in there, from 0 on.</param>
/// <param name="IsKept">Whether it stays as it is.</param>
public sealed record Sound(string? Path, int Place, bool IsKept, int Bitrate, int Channels);
