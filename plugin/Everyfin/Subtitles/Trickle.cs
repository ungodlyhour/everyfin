using System.ComponentModel;
using System.Globalization;
using System.Runtime.InteropServices;
using Jellyfin.Plugin.Everyfin.Frame;

namespace Jellyfin.Plugin.Everyfin.Subtitles;

/// <summary>
/// Has an ffmpeg read only a little at a time, because somebody watches a film from the same disk. It stands still for most of each second, and
/// for as long as their film needs the disk: when it waits for the server, and while the server converts it.
/// </summary>
public sealed class Trickle(Watching watching, TimeProvider clock)
{
    // Linux has these numbers on every processor that .NET knows.
    private const int Continue = 18;
    private const int Stop = 19;
    private const int HasEnded = 3;

    /// <summary>When a film waits for a larger share of the time, nothing is left of the disk.</summary>
    private const double MostWaiting = 0.6;

    private static readonly TimeSpan Glance = TimeSpan.FromMilliseconds(100);
    private static readonly TimeSpan Reading = TimeSpan.FromMilliseconds(200);
    private static readonly TimeSpan Resting = TimeSpan.FromMilliseconds(800);

    /// <summary>No other system lets us find the ffmpeg of Jellyfin.</summary>
    public static bool IsPossible => OperatingSystem.IsLinux();

    /// <summary>Where Linux lists what runs.</summary>
    internal string Processes { get; init; } = "/proc";

    /// <summary>Returns once it has ended, or as soon as it is told to stop. Then the ffmpeg may stand still.</summary>
    /// <param name="reading">Is over when the ffmpeg has ended.</param>
    /// <param name="findReader">The process that Jellyfin has started for it. Null when there is none yet.</param>
    /// <returns>Has whatever stands still go on. It is for when the ffmpeg should have been ended, and is there because it is somebody else's.</returns>
    internal async Task<Action> Follow(Task reading, Func<int?> findReader, CancellationToken stop)
    {
        Runner? reader = null;
        var known = new Dictionary<int, Runner>();
        IReadOnlyList<Runner> standing = [];
        try
        {
            while (!IsOver())
            {
                reader ??= findReader() is { } id ? Find(id) : null;
                if (reader is null)
                {
                    await Wait(Glance);
                    continue;
                }

                var (runners, others) = Look(reader, known);
                standing = runners;
                Tell(standing, Stop);
                var (read, waited) = (others.Sum(CountRead), watching.Waited);
                await Wait(Resting);
                (runners, others) = Look(reader, known);
                if (!IsOver() && others.Sum(CountRead) == read && watching.Waited - waited <= Resting * MostWaiting)
                {
                    Tell(runners, Continue);
                    await Wait(Reading);
                }
            }

            return LetGo;
        }
        catch (Exception)
        {
            LetGo();
            throw;
        }

        // It may be that nothing can be read about them any more. If one has ended since, whoever has its number now does not notice this.
        void LetGo()
        {
            foreach (var runner in standing)
            {
                _ = Kill(runner.Id, Continue);
            }
        }

        bool IsOver() => reading.IsCompleted || stop.IsCancellationRequested;

        Task Wait(TimeSpan time) => Task.WhenAny(reading, Task.Delay(time, clock, stop));
    }

    /// <summary>
    /// The reader with all that it has started, as there may be a script around ffmpeg. And everything else that this server has started, such as
    /// what converts a film.
    /// </summary>
    /// <param name="known">Those from the last time. There can be thousands, so only new ones are looked at.</param>
    private (IReadOnlyList<Runner> Runners, IReadOnlyList<Runner> Others) Look(Runner reader, Dictionary<int, Runner> known)
    {
        var ids = Directory.EnumerateDirectories(Processes).Select(place => int.TryParse(Path.GetFileName(place), out var id) ? id : 0).Where(id => id > 0).ToHashSet();
        foreach (var gone in known.Keys.Except(ids).ToArray())
        {
            known.Remove(gone);
        }

        foreach (var runner in ids.Except(known.Keys).ToArray().Select(Find).OfType<Runner>())
        {
            known.Add(runner.Id, runner);
        }

        var all = known.Values.ToLookup(runner => runner.Parent);
        var children = all[Environment.ProcessId].ToLookup(child => child == reader);
        return ([.. children[true].SelectMany(FindTree)], [.. children[false].SelectMany(FindTree)]);

        IEnumerable<Runner> FindTree(Runner first) => all[first.Id].SelectMany(FindTree).Prepend(first);
    }

    private Runner? Find(int id)
    {
        try
        {
            // Its name comes before these, and may have anything in it.
            var said = File.ReadAllText(Path.Combine(Processes, $"{id}", "stat"));
            var facts = said[(said.LastIndexOf(')') + 2)..].Split(' ');
            return new(id, int.Parse(facts[1], CultureInfo.InvariantCulture), facts[19]);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            // It has ended, or is somebody else's.
            return null;
        }
    }

    private long CountRead(Runner runner)
    {
        try
        {
            return long.Parse(File.ReadLines(Path.Combine(Processes, $"{runner.Id}", "io")).First().Split(' ')[1], CultureInfo.InvariantCulture);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            // It has ended, or is about to.
            return 0;
        }
    }

    private void Tell(IReadOnlyList<Runner> runners, int signal)
    {
        // Its number may be that of something else by now.
        foreach (var runner in runners.Where(runner => Find(runner.Id)?.Began == runner.Began))
        {
            if (Kill(runner.Id, signal) != 0 && Marshal.GetLastPInvokeError() != HasEnded)
            {
                throw new Win32Exception();
            }
        }
    }

    [DllImport("libc", EntryPoint = "kill", SetLastError = true)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.SafeDirectories)]
    private static extern int Kill(int id, int signal);

    /// <param name="Id">Its number, which somebody else gets once it has ended.</param>
    /// <param name="Parent">Which one has started it.</param>
    /// <param name="Began">When it began, since the start of the system.</param>
    private sealed record Runner(int Id, int Parent, string Began);
}
