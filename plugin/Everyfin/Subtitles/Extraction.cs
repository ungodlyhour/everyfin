using System.Diagnostics;
using Jellyfin.Plugin.Everyfin.Frame;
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

    /// <summary>How often something is put in the place of an empty track, when others who ask for it have it deleted.</summary>
    private const int MostTurns = 3;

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
    private readonly Report _report;
    private readonly bool _stopsWhenTold;
    private readonly bool _wantsNotes;

    public Extraction(ISubtitleEncoder subtitles, IAttachmentExtractor fonts, IPathManager places, Shelf shelf, Kept kept, IApplicationHost jellyfin)
    {
        (_subtitles, _fonts, _places, _shelf) = (subtitles, fonts, places, shelf);
        _report = new(Path.Combine(kept.Cache, "ffmpeg.log"));
        _stopsWhenTold = StopsWhenTold(jellyfin.ApplicationVersion, OperatingSystem.IsLinux());
        _wantsNotes = jellyfin.ApplicationVersion.Major >= 12;
    }

    /// <summary>Where Linux lists what runs.</summary>
    internal string Processes { get; init; } = "/proc";

    internal TimeProvider Clock { get; init; } = TimeProvider.System;

    /// <summary>The subtitles inside of a file that Jellyfin can take out.</summary>
    public static MediaStream[] GetTracks(MediaSourceInfo file) => [.. file.MediaStreams.Where(track =>
        track is { Type: MediaStreamType.Subtitle, IsExtractableSubtitleStream: true, SupportsExternalStream: true }
        && (!track.IsExternal || track.Path.EndsWith(".mks", StringComparison.OrdinalIgnoreCase)))];

    /// <summary>Takes out everything that is not there yet. When it is told to stop, it leaves nothing that is half done.</summary>
    /// <param name="trickle">Has it read only a little at a time.</param>
    public async Task Take(MediaSourceInfo file, IReadOnlyList<string> wasThere, CancellationToken stop, Trickle? trickle = null)
    {
        var tracks = GetTracks(file);
        try
        {
            await Take(file, tracks, wasThere, trickle, stop);
        }
        finally
        {
            Offer(tracks, tracks);
            _report.Delete();
        }
    }

    /// <summary>Jellyfin 12 ends its ffmpeg when it is told to, and deletes what is half done. Before that, it has to be found, as Linux allows.</summary>
    internal static bool StopsWhenTold(Version jellyfin, bool isLinux) =>
        jellyfin.Major >= 12 || (isLinux ? false : throw new PlatformNotSupportedException("Needs Jellyfin 12."));

    private static bool IsThere(string place) => new FileInfo(place) is { Exists: true, Length: > 0 };

    private async Task Take(MediaSourceInfo file, MediaStream[] tracks, IReadOnlyList<string> wasThere, Trickle? trickle, CancellationToken stop)
    {
        var film = new Film(file, tracks, await FindPlaces(file, tracks), wasThere, trickle);

        // Jellyfin goes from the film to each file of subtitles beside it, but no further than to the first in which a track is empty.
        var sources = tracks.GroupBy(track => track.Path).Select(source => source.ToArray()).ToArray();
        foreach (var source in sources)
        {
            await TakeTracks(film, source, stop);
        }

        if (film.FindEmpty(tracks).Length == tracks.Length)
        {
            throw new InvalidDataException($"Jellyfin has got no subtitles out of {file.Path}");
        }

        foreach (var source in sources)
        {
            await StandIn(film, source, stop);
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
    private async Task StandIn(Film film, MediaStream[] source, CancellationToken stop)
    {
        // Once may have been chance.
        await TakeTracks(film, film.FindEmpty(source), stop);
        var empty = film.FindEmpty(source);
        if (empty.Length == 0)
        {
            return;
        }

        // Jellyfin 12 notes what the others are taken from, but not while one of them fails. Earlier ones have nothing to do here.
        var others = source.Except(empty).ToArray();
        await TakeTracks(film, others, stop);
        var note = others.Select(track => $"{film.FindPlace(track)}.meta").FirstOrDefault(File.Exists);
        if (_wantsNotes && note is null)
        {
            // It would take none of it for what there is, and delete it.
            return;
        }

        var standIns = empty.Where(track => Nothing.ContainsKey(Path.GetExtension(film.FindPlace(track)))).ToArray();
        for (var turn = 0; turn < MostTurns && film.FindEmpty(standIns) is { Length: > 0 } missing; turn++)
        {
            foreach (var place in missing.Select(film.FindPlace))
            {
                await File.WriteAllBytesAsync(place, Nothing[Path.GetExtension(place)], CancellationToken.None);
                if (note is not null)
                {
                    File.Copy(note, $"{place}.meta", overwrite: true);
                }
            }

            // Whoever has asked for them meanwhile may have seen that they are missing. Jellyfin tries those again then, and deletes what is
            // there when nothing comes. This asks as well, and so waits until they are through. It reads nothing when all is there, and else
            // what was read for them just now. So nothing is held back, as that would be theirs.
            await Ask(film with { Trickle = null }, standIns, [], stop);
        }
    }

    /// <summary>Where Jellyfin has each track by its number, once it is taken out.</summary>
    private async Task<Dictionary<int, string>> FindPlaces(MediaSourceInfo file, MediaStream[] tracks)
    {
        var places = new Dictionary<int, string>();
        Offer(tracks, []);
        for (var at = 0; at < tracks.Length; at++)
        {
            places[tracks[at].Index] = await _subtitles.GetSubtitleFilePath(tracks[at], file, CancellationToken.None);
        }

        return places;
    }

    /// <summary>Has Jellyfin take out some of the tracks that lie in one file, all of them in one reading.</summary>
    private async Task TakeTracks(Film film, MediaStream[] these, CancellationToken stop)
    {
        if (these.Length == 0)
        {
            return;
        }

        var empty = film.FindEmpty(these);

        // The first 10.11 takes one without anything in it for what there is.
        Array.ForEach([.. empty.Select(film.FindPlace).Where(File.Exists)], File.Delete);
        await Ask(film, these, empty, stop);
    }

    /// <summary>Asks Jellyfin for some of the tracks. When somebody else has asked for the same before, it has their turn first.</summary>
    /// <param name="missing">Those that count only when the ffmpeg has said that it has read everything.</param>
    private async Task Ask(Film film, MediaStream[] these, MediaStream[] missing, CancellationToken stop)
    {
        var times = film.WasThere.Select(File.GetLastWriteTimeUtc).ToArray();
        var places = these.Select(film.FindPlace).ToArray();
        var theirs = film.Trickle is null ? null : FindWriter(places)?.Id;
        Offer(film.Tracks, these);
        using var end = CancellationTokenSource.CreateLinkedTokenSource(stop);
        var taking = _report.Follow(() => _subtitles.ExtractAllExtractableSubtitles(film.File, end.Token));
        var letGo = () => { };
        try
        {
            if (film.Trickle is { } trickle)
            {
                letGo = await trickle.Follow(taking, () => FindWriter(places)?.Id is { } id && id != theirs ? id : null, stop);
            }

            await Task.WhenAny(taking, Task.Delay(Timeout.Infinite, stop));
        }
        finally
        {
            // Also when nothing holds it back any more, because then somebody watches.
            await end.CancelAsync();
            await (_stopsWhenTold ? Task.WhenAny(taking) : End(taking, [.. places.Except(film.WasThere)]));

            // Ours has ended by now. What still runs is for somebody else.
            letGo();
        }

        await taking;

        // By now somebody else who has waited for them may have half of them there.
        stop.ThrowIfCancellationRequested();
        if (!(_report.IsWhole() ?? missing.Length == 0))
        {
            // Jellyfin takes what it has got until then for all that there is. What has no note, Jellyfin 12 makes anew, whoever made it before.
            _shelf.Delete(film.File.Id, [.. film.WasThere.Where((there, at) => File.GetLastWriteTimeUtc(there) == times[at])]);
            throw new InvalidDataException($"{these[0].Path ?? film.File.Path} was not read to its end");
        }
    }

    /// <summary>
    /// Ends what Jellyfin 10.11 has begun, as that goes on to the end of the film otherwise. It keeps every file that is there when its ffmpeg
    /// has ended, and hands it out for good, half or not. So they go first, and then ffmpeg. Whoever waits for them has Jellyfin begin anew.
    /// </summary>
    private async Task End(Task taking, string[] places)
    {
        var began = Clock.GetTimestamp();

        // The first glance is for those who only wait for the turn of somebody else: that ends by itself, and the other ffmpeg is not ours.
        while (await Task.WhenAny(taking, Task.Delay(Glance, Clock)) != taking)
        {
            // What it has not opened yet it would still make after the others are deleted.
            if (FindWriter(places) is { } writer && (writer.Files.All(File.Exists) || Clock.GetElapsedTime(began) > TimeToOpen))
            {
                try
                {
                    Array.ForEach(writer.Files, File.Delete);
                }
                finally
                {
                    End(writer.Id);
                    await Task.WhenAny(taking);
                }

                return;
            }
        }
    }

    /// <summary>
    /// The ffmpeg that writes to one of these places, and to which. Only Linux says what a process was started with. Nobody but this Jellyfin
    /// starts one for them, and never two at a time. Whoever only reads what is there has other parents, or has it elsewhere in the line.
    /// </summary>
    private (int Id, string[] Files)? FindWriter(string[] places)
    {
        try
        {
            foreach (var process in Directory.GetDirectories(Processes))
            {
                if (int.TryParse(Path.GetFileName(process), out var id) && FindFiles(process, places) is { Length: > 0 } files)
                {
                    return (id, files);
                }
            }
        }
        catch (IOException)
        {
            // As when the server has too many files open. Whoever looks for it looks again.
        }

        return null;
    }

    private static string[] FindFiles(string process, string[] places)
    {
        try
        {
            if (!File.ReadLines(Path.Combine(process, "status")).Contains($"PPid:\t{Environment.ProcessId}"))
            {
                return [];
            }

            var words = File.ReadAllText(Path.Combine(process, "cmdline")).TrimEnd('\0').Split('\0');
            return places.Contains(words[^1]) ? [.. places.Intersect(words)] : [];
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            // It has ended, or is somebody else's.
            return [];
        }
    }

    /// <summary>Some servers have a script around their ffmpeg, so whatever it has started ends as well.</summary>
    private static void End(int id)
    {
        try
        {
            using var process = Process.GetProcessById(id);
            process.Kill(entireProcessTree: true);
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

    /// <param name="File">As Jellyfin knows it.</param>
    /// <param name="Tracks">All of its subtitles that can be taken out.</param>
    /// <param name="Places">Where each of them goes, by its number.</param>
    /// <param name="WasThere">What was there before.</param>
    /// <param name="Trickle">Has it read only a little at a time. Null when nobody could mind.</param>
    private sealed record Film(
        MediaSourceInfo File, MediaStream[] Tracks, IReadOnlyDictionary<int, string> Places, IReadOnlyList<string> WasThere, Trickle? Trickle)
    {
        public string FindPlace(MediaStream track) => Places[track.Index];

        public MediaStream[] FindEmpty(MediaStream[] tracks) => [.. tracks.Where(track => !IsThere(FindPlace(track)))];
    }
}
