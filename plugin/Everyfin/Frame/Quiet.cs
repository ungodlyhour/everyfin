using MediaBrowser.Common.Configuration;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.LiveTv;
using MediaBrowser.Model.LiveTv;
using MediaBrowser.Model.Tasks;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Whether the server has time and room for work of ours. Whether somebody watches is asked of <see cref="Watching"/>.</summary>
public sealed class Quiet(IApplicationPaths paths, ILibraryManager library, ITaskManager tasks, ILiveTvManager tv, TimeProvider clock)
{
    /// <summary>With less than 2 GB, Jellyfin does not start.</summary>
    public const int LeastRoomInGigabytes = 5;

    internal const long LeastRoom = LeastRoomInGigabytes * 1_000_000_000L;

    private static readonly TimeSpan TimeToAnswer = TimeSpan.FromSeconds(30);

    private readonly long _start = clock.GetTimestamp();

    // Each may be a disk of its own. Jellyfin puts subtitles and their fonts into the first two.
    private readonly string[] _places = [Path.Combine(paths.DataPath, "subtitles"), Path.Combine(paths.DataPath, "attachments"), paths.CachePath];

    /// <summary>Whether there is room on every disk that work of ours writes to.</summary>
    public bool HasRoom => _places.All(place => GetFree(place) >= LeastRoom);

    /// <summary>So long after the start of the server nothing begins. A test may not want to wait.</summary>
    internal TimeSpan Head { get; set; } = TimeSpan.FromMinutes(5);

    public async Task<bool> IsSo(CancellationToken stop) =>
        clock.GetElapsedTime(_start) >= Head
        && !library.IsScanRunning
        && tasks.ScheduledTasks.All(task => task.State == TaskState.Idle)
        && HasRoom
        && !await IsRecording(stop);

    /// <summary>Jellyfin asks each of its services for TV, which may be far away. One that does not answer may be recording.</summary>
    private async Task<bool> IsRecording(CancellationToken stop)
    {
        using var enough = CancellationTokenSource.CreateLinkedTokenSource(stop);
        try
        {
            var recordings = tv.GetTimers(new TimerQuery { IsActive = true }, enough.Token).Then(found => found.Items.Count);
            return await recordings.WaitAsync(TimeToAnswer, clock, stop) > 0;
        }
        catch (TimeoutException)
        {
            return true;
        }
        finally
        {
            await enough.CancelAsync();
        }
    }

    internal static long GetFree(string place)
    {
        // Jellyfin makes some of them only when it needs them.
        while (!Directory.Exists(place))
        {
            place = Path.GetDirectoryName(place) ?? throw new DirectoryNotFoundException(place);
        }

        return new DriveInfo(place).AvailableFreeSpace;
    }
}
