using System.Collections.Immutable;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.IO;

namespace Jellyfin.Plugin.Everyfin.Subtitles;

/// <summary>
/// What is ready. The subtitles and their fonts lie where Jellyfin has them for everybody, and here is only noted which titles are done. What
/// the plugin has made may take 10 GB. Beyond that the oldest goes, but only of titles that had nothing before.
/// </summary>
public sealed class Shelf(Kept kept, IPathManager places, TimeProvider clock)
{
    private const long MostRoom = 10_000_000_000;

    private readonly Lock _turn = new();
    private ImmutableDictionary<string, Ready> _ready =
        kept.GetNote<ShelfNote>(SubtitlesFeature.Name)?.Ready?.ToImmutableDictionary() ?? ImmutableDictionary<string, Ready>.Empty;

    public int Count => _ready.Count;

    /// <summary>The room that they take, whoever made them.</summary>
    public long Bytes => _ready.Values.Sum(title => title.Bytes);

    /// <summary>A test needs less to be full.</summary>
    internal long Most { get; set; } = MostRoom;

    public bool Knows(string id) => _ready.ContainsKey(id);

    public bool Has(Title title) => _ready.TryGetValue(title.Id, out var ready) && ready.Of == title.Of;

    /// <summary>What lies there of a title. An empty file is as good as none.</summary>
    public IReadOnlyList<string> List(string id) => [.. GetFiles(id).Where(file => file.Length > 0).Select(file => file.FullName)];

    /// <summary>Notes that a title is ready.</summary>
    public void Add(Job job)
    {
        lock (_turn)
        {
            Keep(_ready.SetItem(job.Id, new(job.Of, GetFiles(job.Id).Sum(file => file.Length), clock.GetUtcNow(), IsOurs: job.WasThere.Count == 0)));
        }
    }

    /// <summary>Deletes what was made for a title, and leaves what was there before.</summary>
    public void Delete(string id, IReadOnlyList<string> wasThere)
    {
        foreach (var file in GetFiles(id).Where(file => !wasThere.Contains(file.FullName)))
        {
            file.Delete();
        }

        foreach (var folder in GetFolders(id).Where(folder => !Directory.EnumerateFileSystemEntries(folder).Any()))
        {
            Directory.Delete(folder);
        }
    }

    /// <summary>
    /// Deletes what lies there of a file that has been another one since, or of tracks that have other numbers now, no matter who made it.
    /// Jellyfin would hand it out for what is there now.
    /// </summary>
    public void DeleteOld(Title title)
    {
        lock (_turn)
        {
            if (_ready.TryGetValue(title.Id, out var ready) && ready.Of != title.Of)
            {
                Remove(title.Id);
            }
        }
    }

    /// <summary>Forgets what somebody else has deleted, such as Jellyfin with the film.</summary>
    public void ForgetWhatIsGone()
    {
        lock (_turn)
        {
            var gone = _ready.Keys.Where(id => GetFiles(id).Length == 0).ToArray();
            if (gone.Length > 0)
            {
                Keep(_ready.RemoveRange(gone));
            }
        }
    }

    /// <summary>Deletes the oldest until there is room for more, but nothing that is still wanted. Returns whether there is room.</summary>
    public bool MakeRoom(IReadOnlySet<string> wanted)
    {
        lock (_turn)
        {
            var ours = _ready.Where(title => title.Value.IsOurs).ToArray();
            var used = ours.Sum(title => title.Value.Bytes);
            foreach (var (id, title) in ours.Where(title => !wanted.Contains(title.Key)).OrderBy(title => title.Value.At))
            {
                if (used < Most)
                {
                    break;
                }

                Remove(id);
                used -= title.Bytes;
            }

            return used < Most;
        }
    }

    private void Remove(string id)
    {
        Delete(id, []);
        Keep(_ready.Remove(id));
    }

    private void Keep(ImmutableDictionary<string, Ready> ready)
    {
        kept.SetNote(SubtitlesFeature.Name, new ShelfNote(ready));
        _ready = ready;
    }

    private string[] GetFolders(string id) => [.. new[] { places.GetSubtitleFolderPath(id), places.GetAttachmentFolderPath(id) }.Where(Directory.Exists)];

    private FileInfo[] GetFiles(string id) => [.. GetFolders(id).SelectMany(folder => new DirectoryInfo(folder).GetFiles())];

    private sealed record ShelfNote(IReadOnlyDictionary<string, Ready>? Ready);

    /// <param name="Of">What they are of, as in <see cref="Title"/>.</param>
    /// <param name="Bytes">How much room they take.</param>
    /// <param name="At">When they were made ready.</param>
    /// <param name="IsOurs">Whether there was nothing before.</param>
    private sealed record Ready(string Of, long Bytes, DateTimeOffset At, bool IsOurs);
}
