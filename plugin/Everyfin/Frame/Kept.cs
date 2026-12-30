using System.Text.Json;
using System.Text.Json.Nodes;
using MediaBrowser.Common.Configuration;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// The only place where the plugin keeps anything: what somebody has set in config/everyfin.json, which Jellyfin's backup takes along, what
/// it notes by itself in data/everyfin, and what can be made again in everyfin/ of the cache. A file is written beside the old one and then
/// takes its place, so no restart leaves half of one.
/// </summary>
public sealed class Kept(IApplicationPaths paths)
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web) { WriteIndented = true };

    private readonly Lock _turn = new();
    private readonly string _settingsFile = Path.Combine(paths.ConfigurationDirectoryPath, "everyfin.json");
    private readonly string _notes = Path.Combine(paths.DataPath, "everyfin");
    private JsonObject? _settings;
    private bool _isOver;

    /// <summary>For what is large and can be made again. Whoever puts something there makes the folder, and stops when told to.</summary>
    public string Cache { get; } = Path.Combine(paths.CachePath, "everyfin");

    /// <summary>For files too large for a note, to be forgotten along with that person.</summary>
    internal string FolderOf(Guid person) => Path.Combine(People, person.ToString("N"));

    private string People => Path.Combine(_notes, "people");

    /// <summary>What was set for a feature, or null.</summary>
    /// <exception cref="InvalidDataException">The file is there and cannot be read. It stays as it is.</exception>
    public T? GetSettings<T>(string feature)
        where T : class
    {
        lock (_turn)
        {
            try
            {
                return Load()[feature].Deserialize<T>(Json);
            }
            catch (JsonException e)
            {
                throw new InvalidDataException($"{_settingsFile} cannot be read. Mend it and restart Jellyfin, or delete everything.", e);
            }
        }
    }

    /// <summary>What a newer version of the plugin has added to them stays in the file, except inside of lists.</summary>
    public void SetSettings<T>(string feature, T settings)
        where T : class
    {
        lock (_turn)
        {
            var known = JsonSerializer.SerializeToNode(GetSettings<T>(feature), Json);
            var changed = (JsonObject)Load().DeepClone();
            var added = JsonSerializer.SerializeToNode(settings, Json);
            KeepUnknown(changed[feature], known, added);
            changed[feature] = added;
            Write(_settingsFile, changed);
            _settings = changed;
        }
    }

    /// <summary>What a feature has noted, for one person or for the server. Null when there is nothing, or nothing that can be read.</summary>
    public T? GetNote<T>(string feature, Person? person = null)
        where T : class
    {
        try
        {
            return ReadNote<T>(feature, person);
        }
        catch (Exception e) when (e is FileNotFoundException or DirectoryNotFoundException)
        {
            return null;
        }
    }

    /// <summary>Null for broken JSON. A missing file is reported separately to features that preserve broken notes.</summary>
    internal T? ReadNote<T>(string feature, Person? person)
        where T : class
    {
        lock (_turn)
        {
            try
            {
                using var file = File.OpenRead(GetNoteFile(feature, person));
                return JsonSerializer.Deserialize<T>(file, Json);
            }
            catch (JsonException)
            {
                return null;
            }
        }
    }

    public void SetNote<T>(string feature, T note, Person? person = null)
        where T : class
    {
        lock (_turn)
        {
            Write(GetNoteFile(feature, person), note);
        }
    }

    /// <summary>Keep files together with their note, or neither if Delete Everything has already run.</summary>
    internal T? WhileKeeping<T>(Func<T> write) where T : class
    {
        lock (_turn)
        {
            return _isOver ? null : write();
        }
    }

    internal void KeepBrokenNote(string feature, Person person)
    {
        lock (_turn)
        {
            if (!_isOver)
            {
                var file = GetNoteFile(feature, person);
                File.Move(file, $"{file}.broken-{Guid.NewGuid():N}");
            }
        }
    }

    /// <summary>Who has a note already, even while Jellyfin is still reading the accounts.</summary>
    internal IEnumerable<Person> WithNotes(string feature)
    {
        if (Directory.Exists(People))
        {
            foreach (var folder in Directory.EnumerateDirectories(People))
            {
                if (Guid.TryParseExact(Path.GetFileName(folder), "N", out var id) && File.Exists(Path.Combine(folder, $"{feature}.json")))
                {
                    yield return new(id);
                }
            }
        }
    }

    /// <summary>Forgets what was noted for people who are gone. Returns what could not be deleted.</summary>
    internal IReadOnlyList<string> ForgetAllBut(IReadOnlySet<Guid> people)
    {
        lock (_turn)
        {
            // There is always somebody. An empty list means that Jellyfin has not read it yet.
            if (people.Count == 0 || !Directory.Exists(People))
            {
                return [];
            }

            // What has another name was put there by somebody else.
            return [.. Directory.GetDirectories(People).Where(folder =>
                Guid.TryParseExact(Path.GetFileName(folder), "N", out var id) && !people.Contains(id) && !TryDelete(folder, DeleteFolder))];
        }
    }

    /// <summary>Deletes all of it, and keeps nothing more until Jellyfin starts again. Returns what could not be deleted.</summary>
    internal IReadOnlyList<string> DeleteEverything()
    {
        lock (_turn)
        {
            _isOver = true;
            _settings = [];
            return [
                .. new[] { _settingsFile, GetBeside(_settingsFile) }.Where(file => !TryDelete(file, File.Delete)),
                .. new[] { _notes, Cache }.Where(folder => !TryDelete(folder, DeleteFolder)),
            ];
        }
    }

    private static bool TryDelete(string place, Action<string> delete)
    {
        try
        {
            delete(place);
            return true;
        }
        // What goes wrong more than once in a folder comes as one.
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or AggregateException)
        {
            return false;
        }
    }

    private static void DeleteFolder(string folder)
    {
        if (Directory.Exists(folder))
        {
            Directory.Delete(folder, recursive: true);
        }
    }

    private static void KeepUnknown(JsonNode? before, JsonNode? known, JsonNode? after)
    {
        if ((before, known, after) is not (JsonObject from, JsonObject read, JsonObject to))
        {
            return;
        }

        foreach (var (name, value) in from)
        {
            if (read.ContainsKey(name))
            {
                KeepUnknown(value, read[name], to[name]);
            }
            else
            {
                to[name] = value?.DeepClone();
            }
        }
    }

    private static string GetBeside(string file) => $"{file}.new";

    private string GetNoteFile(string feature, Person? person) =>
        Path.Combine(person is null ? _notes : FolderOf(person.Id), $"{feature}.json");

    private JsonObject Load()
    {
        if (_settings is not null)
        {
            return _settings;
        }

        if (!File.Exists(_settingsFile))
        {
            return _settings = [];
        }

        return _settings = JsonNode.Parse(File.ReadAllText(_settingsFile)) as JsonObject ?? throw new JsonException("No object");
    }

    private void Write(string file, object content)
    {
        if (_isOver)
        {
            return;
        }

        Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        var beside = GetBeside(file);
        var options = new FileStreamOptions { Mode = FileMode.CreateNew, Access = FileAccess.Write };
        if (!OperatingSystem.IsWindows())
        {
            options.UnixCreateMode = UnixFileMode.UserRead | UnixFileMode.UserWrite;
        }

        // What lies there would keep its own rights, and a link leads elsewhere.
        File.Delete(beside);
        try
        {
            using (var stream = new FileStream(beside, options))
            {
                JsonSerializer.Serialize(stream, content, Json);
                stream.Flush(flushToDisk: true);
            }

            File.Move(beside, file, overwrite: true);
        }
        catch
        {
            File.Delete(beside);
            throw;
        }
    }
}
