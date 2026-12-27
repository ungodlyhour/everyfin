using System.Text.RegularExpressions;

namespace Jellyfin.Plugin.Everyfin.Subtitles;

/// <summary>
/// What an ffmpeg of Jellyfin's says about itself. Jellyfin only looks whether it has made something, and ffmpeg ends as if all was well when a
/// disk does not give it the rest of a film. It writes a report where its environment says, and that it has from Jellyfin.
/// </summary>
internal sealed partial class Report(string file)
{
    private const string Variable = "FFREPORT";

    /// <summary>The environment is one for the whole server.</summary>
    internal static Lock Turn { get; } = new();

    /// <summary>Has Jellyfin start one. It does so before it gives the call back, and what it starts after that knows nothing of this.</summary>
    public Task Follow(Func<Task> start)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        Delete();
        lock (Turn)
        {
            var before = Environment.GetEnvironmentVariable(Variable);

            // At a lower level it does not say how much it has read.
            Environment.SetEnvironmentVariable(Variable, $"file={Special().Replace(file, @"\$0").Replace("%", "%%", StringComparison.Ordinal)}:level=40");
            try
            {
                return start();
            }
            finally
            {
                Environment.SetEnvironmentVariable(Variable, before);
            }
        }
    }

    /// <summary>Whether it has read everything and written what it found there. Null when there was none.</summary>
    public bool? IsWhole()
    {
        if (!File.Exists(file))
        {
            return null;
        }

        var (hasEnded, hasFailed) = (false, false);
        foreach (var line in File.ReadLines(file))
        {
            // Whoever ends it from outside keeps it from saying the first.
            hasEnded |= line.EndsWith(" demuxed", StringComparison.Ordinal);
            hasFailed |= line.Contains("Error during demuxing", StringComparison.Ordinal) || line.Contains("Conversion failed!", StringComparison.Ordinal);
        }

        return hasEnded && !hasFailed;
    }

    public void Delete()
    {
        if (File.Exists(file))
        {
            File.Delete(file);
        }
    }

    [GeneratedRegex(@"[\\:']")]
    private static partial Regex Special();
}
