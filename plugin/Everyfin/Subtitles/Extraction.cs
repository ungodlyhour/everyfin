using System.Diagnostics;
using MediaBrowser.Common;
using MediaBrowser.Controller.IO;
using MediaBrowser.Controller.MediaEncoding;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.Entities;

namespace Jellyfin.Plugin.Everyfin.Subtitles;

/// <summary>
/// Has Jellyfin take the subtitles out of a file, all at once and as if somebody had asked for them. So they lie where it finds them for
/// every app. What this adds is to end that in the middle, and to do without the faults that Jellyfin has there.
/// </summary>
public sealed class Extraction
{
    private static readonly TimeSpan Glance = TimeSpan.FromMilliseconds(50);

    /// <summary>An ffmpeg that has not even opened its files by then waits for the disk of the film.</summary>
    private static readonly TimeSpan TimeToOpen = TimeSpan.FromSeconds(2);

    /// <summary>Fonts are out of a file in less, and a font that is cut short would be handed out like that.</summary>
    private static readonly TimeSpan TimeForFonts = TimeSpan.FromSeconds(2);

    /// <summary>What stands for a track without a single line, by the kind of file.</summary>
    private static readonly Dictionary<string, byte[]> Nothing = new()
    {
        // A line without a word that nobody sees.
        [".srt"] = "1\n00:00:00,000 --> 00:00:00,001\n\n"u8.ToArray(),
        // The end of a picture that never began.
        [".sup"] = [(byte)'P', (byte)'G', 0, 0, 0, 0, 0, 0, 0, 0, 0x80, 0, 0],
    };

    private readonly ISubtitleEncoder _subtitles;
    private readonly IAttachmentExtractor _fonts;
    private readonly IPathManager _places;
    private readonly Shelf _shelf;
    private readonly bool _stopsWhenTold;

    public Extraction(ISubtitleEncoder subtitles, IAttachmentExtractor fonts, IPathManager places, Shelf shelf, IApplicationHost jellyfin)
    {
        (_subtitles, _fonts, _places, _shelf) = (subtitles, fonts, places, shelf);
        _stopsWhenTold = StopsWhenTold(jellyfin.ApplicationVersion, OperatingSystem.IsLinux());
    }

    /// <summary>The subtitles inside of a file that Jellyfin can take out.</summary>
    public static MediaStream[] GetTracks(MediaSourceInfo file) => [.. file.MediaStreams.Where(track =>
        track is { Type: MediaStreamType.Subtitle, IsExtractableSubtitleStream: true, SupportsExternalStream: true }
        && (!track.IsExternal || track.Path.EndsWith(".mks", StringComparison.OrdinalIgnoreCase)))];

    /// <summary>Takes out everything that is not there yet. When it is told to stop, it leaves nothing that is half done.</summary>
    public async Task Take(MediaSourceInfo file, IReadOnlyList<string> wasThere, CancellationToken stop)
    {
        var tracks = GetTracks(file);
        try
        {
            await Take(file, tracks, wasThere, stop);
        }
        finally
        {
            Offer(tracks, tracks);
        }
    }

    /// <summary>Jellyfin 12 ends its ffmpeg when it is told to, and deletes what is half done. Before that, it has to be found, as Linux allows.</summary>
    internal static bool StopsWhenTold(Version jellyfin, bool isLinux) =>
        jellyfin.Major >= 12 || (isLinux ? false : throw new PlatformNotSupportedException("Needs Jellyfin 12."));

    private static bool IsThere(string place) => new FileInfo(place) is { Exists: true, Length: > 0 };

    private async Task Take(MediaSourceInfo file, MediaStream[] tracks, IReadOnlyList<string> wasThere, CancellationToken stop)
    {
        await TakeTracks(file, tracks, tracks, wasThere, stop);
        var places = await FindPlaces(file, tracks);
        var empty = Enumerable.Range(0, tracks.Length).Where(at => !IsThere(places[at])).ToArray();
        if (empty.Length == tracks.Length)
        {
            throw new InvalidDataException($"Jellyfin has got no subtitles out of {file.Path}");
        }

        if (empty.Length > 0)
        {
            await StandIn(file, tracks, places, empty, wasThere, stop);
        }

        if (file.MediaAttachments.Count > 0 && tracks.Any(track => track.Codec is "ass" or "ssa"))
        {
            await TakeFonts(file, wasThere, stop);
        }
    }

    /// <summary>
    /// For as long as one track gives nothing, Jellyfin reads the whole film again whenever somebody asks for any of them. So something is put
    /// in its place that shows nothing.
    /// </summary>
    private async Task StandIn(MediaSourceInfo file, MediaStream[] tracks, string[] places, int[] empty, IReadOnlyList<string> wasThere, CancellationToken stop)
    {
        // Once may have been chance.
        await TakeTracks(file, tracks, [.. empty.Select(at => tracks[at])], wasThere, stop);
        empty = [.. empty.Where(at => !IsThere(places[at]))];
        if (empty.Length == 0)
        {
            return;
        }

        // Jellyfin 12 notes what the others are taken from, but not while one of them fails. Earlier ones have nothing to do here.
        var others = Enumerable.Range(0, tracks.Length).Except(empty).ToArray();
        await TakeTracks(file, tracks, [.. others.Select(at => tracks[at])], wasThere, stop);
        foreach (var at in empty)
        {
            if (!Nothing.TryGetValue(Path.GetExtension(places[at]), out var nothing))
            {
                continue;
            }

            await File.WriteAllBytesAsync(places[at], nothing, CancellationToken.None);
            var note = others.Where(other => tracks[other].Path == tracks[at].Path).Select(other => $"{places[other]}.meta").FirstOrDefault(File.Exists);
            if (note is not null)
            {
                File.Copy(note, $"{places[at]}.meta", overwrite: true);
            }
        }
    }

    /// <summary>Where Jellyfin has each track, once it is taken out.</summary>
    private async Task<string[]> FindPlaces(MediaSourceInfo file, MediaStream[] tracks)
    {
        var places = new string[tracks.Length];
        Offer(tracks, []);
        for (var at = 0; at < tracks.Length; at++)
        {
            places[at] = await _subtitles.GetSubtitleFilePath(tracks[at], file, CancellationToken.None);
        }

        return places;
    }

    /// <summary>Has Jellyfin take out some of the tracks, all of them in one reading.</summary>
    private async Task TakeTracks(MediaSourceInfo file, MediaStream[] all, MediaStream[] these, IReadOnlyList<string> wasThere, CancellationToken stop)
    {
        Offer(all, these);
        var taking = _subtitles.ExtractAllExtractableSubtitles(file, stop);
        if (!_stopsWhenTold)
        {
            await Task.WhenAny(taking, Task.Delay(Timeout.Infinite, stop));
            await End(taking, file.Id, wasThere);
        }

        await taking;

        // By now somebody else who has waited for them may have half of them there.
        stop.ThrowIfCancellationRequested();
        if (!File.Exists(file.Path))
        {
            // Its disk has gone in the middle of it. Jellyfin takes what it has got until then for all that there is.
            _shelf.Delete(file.Id, wasThere);
            throw new FileNotFoundException($"{file.Path} went away while it was read");
        }
    }

    /// <summary>
    /// Ends what Jellyfin 10.11 has begun, as that goes on to the end of the film otherwise. It keeps every file that is there when its ffmpeg
    /// has ended, and hands it out for good, half or not. So they go first, and then ffmpeg. Whoever waits for them has Jellyfin begin anew.
    /// </summary>
    private async Task End(Task taking, string id, IReadOnlyList<string> wasThere)
    {
        var folder = _places.GetSubtitleFolderPath(id) + Path.DirectorySeparatorChar;
        var clock = Stopwatch.StartNew();

        // The first glance is for those who only wait for the turn of somebody else: that ends by itself, and the other ffmpeg is not ours.
        while (await Task.WhenAny(taking, Task.Delay(Glance)) != taking)
        {
            var writers = FindWriters(folder);

            // What it has not opened yet it would still make after the others are deleted.
            if (writers.Count > 0 && (writers.All(writer => writer.Files.All(File.Exists)) || clock.Elapsed > TimeToOpen))
            {
                _shelf.Delete(id, wasThere);
                foreach (var (writer, _) in writers)
                {
                    Kill(writer);
                }

                return;
            }
        }
    }

    /// <summary>The processes that write into a folder, and which files there. Only Linux says what a process was started with.</summary>
    private static List<(int Id, string[] Files)> FindWriters(string folder)
    {
        List<(int, string[])> found = [];
        foreach (var process in Directory.GetDirectories("/proc"))
        {
            if (int.TryParse(Path.GetFileName(process), out var id) && FindFiles(process, folder) is { Length: > 0 } files)
            {
                found.Add((id, files));
            }
        }

        return found;
    }

    private static string[] FindFiles(string process, string folder)
    {
        try
        {
            return [.. File.ReadAllText(Path.Combine(process, "cmdline")).Split('\0').Where(word => word.StartsWith(folder, StringComparison.Ordinal))];
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            // It has ended, or is somebody else's.
            return [];
        }
    }

    private static void Kill(int id)
    {
        try
        {
            using var process = Process.GetProcessById(id);
            process.Kill();
        }
        catch (Exception e) when (e is ArgumentException or InvalidOperationException)
        {
            // It has ended by itself.
        }
    }

    /// <summary>Styled subtitles need them. Without them, an app has Jellyfin take them out later, as it does today.</summary>
    private async Task TakeFonts(MediaSourceInfo file, IReadOnlyList<string> wasThere, CancellationToken stop)
    {
        using var end = new CancellationTokenSource();
        await using var _ = stop.Register(() => end.CancelAfter(TimeForFonts));
        try
        {
            await _fonts.ExtractAllAttachments(file.Path, file, end.Token);
        }
        catch (Exception)
        {
            // Jellyfin has written into its log what went wrong. The subtitles are fine.
            var folder = _places.GetAttachmentFolderPath(file.Id);
            _shelf.Delete(file.Id, [.. wasThere, .. _shelf.List(file.Id).Where(there => Path.GetDirectoryName(there) != folder)]);
        }
    }

    /// <summary>Jellyfin takes out what can be had by itself, so that is said of these alone.</summary>
    private static void Offer(MediaStream[] tracks, MediaStream[] these)
    {
        foreach (var track in tracks)
        {
            track.SupportsExternalStream = these.Contains(track);
        }
    }
}
