using System.IO.Compression;
using System.Text;
using System.Text.Json;
using Jellyfin.Plugin.Everyfin.Frame;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.Debug;

/// <summary>
/// The note for each person holds just the lengths and receipts. Append to the last file until there is a block
/// to throw away at a time. The first batch, with the head of the report, has a file of its own.
/// </summary>
internal sealed class Reports(Kept kept, ILogger<Reports>? logger = null)
{
    private const string Name = "debug";
    private const int DeviceLimit = 5 * 1024 * 1024;
    private const int TotalLimit = 100 * 1024 * 1024;
    private const int BlockSize = 256 * 1024;
    private readonly Dictionary<Guid, Report[]> _byPerson = kept.WithNotes(Name)
        .ToDictionary(person => person.Id, person => kept.GetNote<Report[]>(Name, person) ?? []);

    // A restart between writing a block, its receipt and the deletion of old blocks can leave an extra file.
    private bool _needsCleanup = true;
    private readonly HashSet<Guid> _unavailable = [];

    private IEnumerable<Report> All => _byPerson.Values.SelectMany(reports => reports);

    private IEnumerable<IGrouping<(Guid Person, string Device), Report>> Devices =>
        All.Where(one => !_unavailable.Contains(one.Person)).GroupBy(one => (one.Person, one.Device)).OrderBy(group => group.Key.Person).ThenBy(group => group.Key.Device, StringComparer.Ordinal);

    private static string FileName(Report report) => $"device-{report.FileId:N}.txt";

    private Guid FileFor(Guid person, string? device)
    {
        var saved = _byPerson.GetValueOrDefault(person)?.FirstOrDefault(one => one.Device == device && one.FileId != Guid.Empty);
        return saved?.FileId ?? Guid.NewGuid();
    }

    public bool Refused(Person person, Guid period) => Find(person, period)?.Off == true;

    private Report? Find(Person person, Guid period) => _byPerson.GetValueOrDefault(person.Id)?
        .FirstOrDefault(one => one.Period == period && one.Device == person.Device);

    public object List(Guid? active, Func<Guid, string?> name) => Devices.Select(group =>
    {
        var last = group.Last();
        return new
        {
            file = FileName(last),
            person = name(last.Person),
            device = last.Name,
            version = last.Version,
            last = last.Last,
            size = group.Sum(one => one.Size),
            off = last.Off && (active == null || active == last.Period),
        };
    }).ToArray();

    public bool Add(Person person, string name, string version, Batch batch, DateTimeOffset now, DateTimeOffset until)
    {
        var before = Find(person, batch.Period);
        if (before != null && !batch.Off && before.Receipts.GetValueOrDefault(batch.Stream) >= batch.Number)
        {
            return true;
        }

        var file = FileFor(person.Id, person.Device);
        var next = new Report(person.Id, person.Device!, file, name, version, now, until, batch.Period, batch.Off,
            before?.Receipts.ToDictionary() ?? [], before?.Blocks.ToList() ?? []);
        var others = (_byPerson.GetValueOrDefault(person.Id) ?? []).Where(one => one != before).ToList();
        if (!batch.Off)
        {
            var data = Encoding.UTF8.GetBytes(batch.Text!);
            var size = next.Size + data.Length;
            // A later collection does not give older files another week, or another 5 MB.
            var previous = others.Where(one => one.Device == next.Device).ToArray();
            size += previous.Sum(old => old.Size);
            foreach (var old in previous)
            {
                if (size <= DeviceLimit)
                {
                    break;
                }

                others.Remove(old);
                size -= old.Size;
            }

            while (size > DeviceLimit)
            {
                size -= next.Blocks[1].Length;
                next.Blocks.RemoveAt(1);
            }

            if (All.Where(one => one.Person != person.Id).Sum(one => one.Size) + others.Sum(one => one.Size) + next.Size + data.Length > TotalLimit
                || next.Receipts.Count >= 1024 && !next.Receipts.ContainsKey(batch.Stream))
            {
                return false;
            }

            next.Receipts[batch.Stream] = batch.Number;
            if (!_byPerson.ContainsKey(person.Id))
            {
                // Even a first batch without a receipt must be found after a restart.
                Save(person.Id, []);
            }

            try
            {
                Append(next, data);
            }
            catch
            {
                _needsCleanup = true;
                throw;
            }
        }

        Save(person.Id, [.. others, next]);
        return true;
    }

    // The server note is written first. Finish an interrupted stop or deletion before replacing it.
    public bool Clean(DateTimeOffset now, Guid? ended, DateTimeOffset? until)
    {
        var sweep = _needsCleanup;
        _needsCleanup = false;
        _unavailable.Clear();
        foreach (var (person, reports) in _byPerson.ToArray())
        {
            try
            {
                var folder = kept.FolderOf(person);
                try
                {
                    _ = File.GetAttributes(folder);
                }
                catch (Exception error) when (error is DirectoryNotFoundException or FileNotFoundException)
                {
                    _byPerson.Remove(person);
                    continue;
                }

                if (sweep)
                {
                    var known = Blocks(reports).ToHashSet();
                    foreach (var file in Directory.EnumerateFiles(folder, "debug-*.txt"))
                    {
                        if (Guid.TryParseExact(Path.GetFileNameWithoutExtension(file).AsSpan(6), "N", out var id) && !known.Contains(id))
                        {
                            File.Delete(file);
                        }
                    }
                }

                Report[] next = ended == Guid.Empty ? [] : reports
                    .Select(one => one.Period == ended && until is { } end && end < one.Until ? one with { Until = end } : one)
                    .Where(one => one.Until.AddDays(7) > now).ToArray();
                // Notes from before files had permanent names.
                if (next.Any(one => one.FileId == Guid.Empty))
                {
                    var files = next.Select(one => one.Device).Distinct().ToDictionary(device => device, device => FileFor(person, device));
                    next = [.. next.Select(one => one with { FileId = files[one.Device] })];
                }

                if (!next.SequenceEqual(reports))
                {
                    Save(person, next);
                }
            }
            catch (Exception error) when (error is IOException or UnauthorizedAccessException)
            {
                _needsCleanup = true;
                _unavailable.Add(person);
                logger?.LogWarning(error, "Everyfin will try again to remove old debug information");
            }
        }

        return _unavailable.Count == 0;
    }

    public MemoryStream Zip(Guid? active, Func<Guid, string?> name)
    {
        var result = new MemoryStream();
        using (var zip = new ZipArchive(result, ZipArchiveMode.Create, leaveOpen: true))
        {
            using (var list = zip.CreateEntry("devices.json").Open())
            {
                JsonSerializer.Serialize(list, List(active, name), JsonSerializerOptions.Web);
            }

            foreach (var group in Devices)
            {
                // No name supplied by a person or their device is part of a path.
                using var file = zip.CreateEntry(FileName(group.Last()), CompressionLevel.Fastest).Open();
                foreach (var report in group)
                {
                    foreach (var block in report.Blocks)
                    {
                        using var input = File.OpenRead(PathOf(report.Person, block.Id));
                        var bytes = new byte[block.Length];
                        input.ReadExactly(bytes);
                        file.Write(bytes);
                    }
                }
            }
        }

        result.Position = 0;
        return result;
    }

    private string PathOf(Guid person, Guid block) => Path.Combine(kept.FolderOf(person), $"debug-{block:N}.txt");

    private void Append(Report report, byte[] data)
    {
        Directory.CreateDirectory(kept.FolderOf(report.Person));
        var blocks = report.Blocks;
        if (blocks.Count < 2 || blocks[^1].Length >= BlockSize)
        {
            blocks.Add(new(Guid.NewGuid(), 0));
        }

        var last = blocks[^1];
        var options = new FileStreamOptions { Mode = last.Length == 0 ? FileMode.CreateNew : FileMode.Open, Access = FileAccess.Write };
        if (last.Length == 0 && !OperatingSystem.IsWindows())
        {
            options.UnixCreateMode = UnixFileMode.UserRead | UnixFileMode.UserWrite;
        }

        using var file = new FileStream(PathOf(report.Person, last.Id), options);
        // A restart between the append and its receipt leaves the old length in the note.
        file.Position = last.Length;
        file.Write(data);
        file.SetLength(file.Position);
        blocks[^1] = last with { Length = last.Length + data.Length };
    }

    private void Save(Guid person, Report[] next)
    {
        try
        {
            kept.SetNote(Name, next, new(person));
            var before = _byPerson.GetValueOrDefault(person) ?? [];
            _byPerson[person] = next;
            foreach (var block in Blocks(before).Except(Blocks(next)))
            {
                File.Delete(PathOf(person, block));
            }
        }
        catch
        {
            _needsCleanup = true;
            throw;
        }
    }

    private static IEnumerable<Guid> Blocks(Report[] reports) => reports.SelectMany(one => one.Blocks).Select(block => block.Id);

    private sealed record Block(Guid Id, int Length);

    private sealed record Report(Guid Person, string Device, Guid FileId, string Name, string Version, DateTimeOffset Last, DateTimeOffset Until,
        Guid Period, bool Off, Dictionary<Guid, long> Receipts, List<Block> Blocks)
    {
        public int Size => Blocks.Sum(block => block.Length);
    }
}
