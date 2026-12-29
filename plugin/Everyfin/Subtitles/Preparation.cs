using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Library;
using MediaBrowser.Model.Dto;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.Subtitles;

/// <summary>Has the subtitles of what people are likely to watch soon taken out of their files.</summary>
public sealed class Preparation : Work
{
    private readonly Titles _titles;
    private readonly Extraction _extraction;
    private readonly Shelf _shelf;
    private readonly TimeProvider _clock;
    private readonly ILogger<Preparation> _logger;
    private readonly Queue<Title> _next = [];
    private readonly HashSet<string> _leftOut = [];

    /// <summary>That of the job.</summary>
    private MediaSourceInfo? _file;
    private long? _looked;
    private int _news;

    public Preparation(
        Titles titles, Extraction extraction, Shelf shelf, ILibraryManager library, IUserDataManager data, TimeProvider clock, ILogger<Preparation> logger)
    {
        (_titles, _extraction, _shelf, _clock, _logger) = (titles, extraction, shelf, clock, logger);
        library.ItemAdded += (_, _) => Interlocked.Increment(ref _news);
        library.ItemUpdated += (_, changed) => HandleChange(changed.Item);
        data.UserDataSaved += (_, _) => Interlocked.Increment(ref _news);
    }

    /// <summary>Which changes to the library the last look took into account.</summary>
    internal int Seen { get; private set; } = -1;

    public override string Name => SubtitlesFeature.Name;

    /// <summary>Whether somebody wants it at all.</summary>
    public bool IsOn { get; set; }

    /// <summary>What people are likely to watch soon, so it stays where it is.</summary>
    public IReadOnlySet<string> Wanted { get; private set; } = new HashSet<string>();

    public override bool IsWaiting => IsOn && (_next.Count > 0 || IsLookDue);

    /// <summary>A library that changes all the time is looked through only so often.</summary>
    internal TimeSpan BetweenLooks { get; set; } = TimeSpan.FromMinutes(10);

    private bool IsLookDue => Volatile.Read(ref _news) != Seen && (_looked is not { } last || _clock.GetElapsedTime(last) >= BetweenLooks);

    public override bool MayWork(Watching watching) => IsOn && base.MayWork(watching);

    public override Job? FindNext(Func<Job, bool> isLeftAlone, CancellationToken stop)
    {
        if (IsLookDue)
        {
            Look(stop);
        }

        while (_next.TryPeek(out var title))
        {
            if (FindJob(title, isLeftAlone) is { } job)
            {
                if (_shelf.MakeRoom(Wanted))
                {
                    return job;
                }

                // Only something new to watch changes that.
                _next.Clear();
                return null;
            }

            _next.Dequeue();
        }

        return null;
    }

    public override async Task Do(Job job, CancellationToken stop)
    {
        try
        {
            await _extraction.Take(_file!, job.WasThere, stop);
            _shelf.Add(job);

            // Nobody knows before how much there is of it, and there may be no other job for weeks.
            _shelf.MakeRoom(Wanted);
        }
        finally
        {
            // What was stopped is still the next one. What has failed has its second try when there is news, and not at once.
            if (!stop.IsCancellationRequested)
            {
                _next.Dequeue();
            }
        }
    }

    public override void CleanUp(Job job) => _shelf.Delete(job.Id, job.WasThere);

    /// <summary>What is wrong from now on cannot wait for a quiet moment. It is called for everything that changes, so it has to be quick.</summary>
    private void HandleChange(BaseItem item)
    {
        Interlocked.Increment(ref _news);
        if (!_shelf.Knows(item.Id.ToString("N")))
        {
            return;
        }

        foreach (var title in _titles.GetTitles(item))
        {
            _shelf.DeleteOld(title);
        }
    }

    /// <summary>Returns null when there is nothing to do for a title, or when that cannot be found out. Then it comes again when there is news.</summary>
    private Job? FindJob(Title title, Func<Job, bool> isLeftAlone)
    {
        try
        {
            var job = _shelf.FindJob(title);
            _file = job is null || isLeftAlone(job) ? null : _titles.FindFile(title);
            return _file is null ? null : job;
        }
        catch (Exception e)
        {
            if (_leftOut.Add(title.Id))
            {
                _logger.LogWarning(e, "Everyfin has to leave out the subtitles of {Title}", title.Id);
            }

            return null;
        }
    }

    private void Look(CancellationToken stop)
    {
        // What arrives while Jellyfin looks through the library may already be missing from its answer.
        var news = Volatile.Read(ref _news);
        var titles = _titles.FindWanted(stop);
        _shelf.ForgetWhatIsGone();
        Wanted = titles.Select(title => title.Id).ToHashSet();
        _next.Clear();
        foreach (var title in titles)
        {
            _next.Enqueue(title);
        }

        (_looked, Seen) = (_clock.GetTimestamp(), news);
    }
}
