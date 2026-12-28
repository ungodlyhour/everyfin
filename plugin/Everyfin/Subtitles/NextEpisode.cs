using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Model.Dto;

namespace Jellyfin.Plugin.Everyfin.Subtitles;

/// <summary>
/// Has the subtitles of the next episode taken out while somebody watches the one before it, alone and with subtitles on. Nothing else of ours
/// goes on while somebody watches, so this one reads no more than they do not notice.
/// </summary>
public sealed class NextEpisode(Titles titles, Extraction extraction, Trickle trickle, Shelf shelf, Preparation preparation, Watching watching, TimeProvider clock) : Work
{
    private const long MostBytes = 10_000_000_000;

    /// <summary>Jellyfin gives its ffmpeg 30 minutes. One that stands still most of the time may need more.</summary>
    private static readonly TimeSpan MostTime = TimeSpan.FromMinutes(25);

    /// <summary>What somebody watches while the job is done, and what the job is for.</summary>
    private Guid? _now;
    private Guid _for;
    private MediaSourceInfo? _file;

    /// <summary>What nobody may delete to make room for it: that itself, and what they watch.</summary>
    private IReadOnlySet<string> _wanted = new HashSet<string>();

    /// <summary>What somebody watches and nothing is left to do for.</summary>
    private Guid? _done;

    public override string Name => "next-episode";

    public override bool IsWaiting => preparation.IsOn && Trickle.IsPossible && watching.SinceBegan >= Head && FindViewer() is { } viewer && viewer.Title != _done;

    /// <summary>Until then their film loads, and some have seen enough of it.</summary>
    internal TimeSpan Head { get; set; } = TimeSpan.FromMinutes(2);

    /// <summary>It ends when they go on with the next episode, and also when somebody else begins to watch.</summary>
    public override bool MayWork(Watching watching) => preparation.IsOn && FindViewer() is { } viewer && (_now is null || viewer.Title == _now);

    public override Job? FindNext(Func<Job, bool> isLeftAlone, CancellationToken stop)
    {
        if (FindViewer() is not { } viewer)
        {
            return null;
        }

        // Also when something cannot be read.
        _done = viewer.Title;
        var next = titles.FindNext(viewer);
        _wanted = preparation.Wanted.Concat(next.Select(title => title.Id)).Append($"{viewer.Title:N}").ToHashSet();
        foreach (var title in next)
        {
            if (shelf.FindJob(title) is { } job && !isLeftAlone(job) && titles.FindFile(title) is { Size: <= MostBytes } file && shelf.MakeRoom(_wanted))
            {
                (_for, _file, _done) = (viewer.Title, file, null);
                return job;
            }
        }

        return null;
    }

    public override async Task Do(Job job, CancellationToken stop)
    {
        _now = _for;
        using var late = new CancellationTokenSource(MostTime, clock);
        using var end = CancellationTokenSource.CreateLinkedTokenSource(stop, late.Token);
        try
        {
            await extraction.Take(_file!, job.WasThere, end.Token, trickle);
            shelf.Add(job);
            shelf.MakeRoom(_wanted);
        }
        catch (Exception e) when (!stop.IsCancellationRequested)
        {
            // It is left to quiet moments, or to whoever asks for them.
            _done = _for;
            throw late.IsCancellationRequested ? new TimeoutException($"The disk gives too little of {_file!.Path} beside what somebody watches", e) : e;
        }
        finally
        {
            _now = null;
        }
    }

    public override void CleanUp(Job job) => shelf.Delete(job.Id, job.WasThere);

    private LoneViewer? FindViewer() => watching.FindLone() is { HasSubtitles: true } viewer ? viewer : null;
}
