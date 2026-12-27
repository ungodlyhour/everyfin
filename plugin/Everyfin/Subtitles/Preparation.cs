using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Library;
using MediaBrowser.Model.Dto;

namespace Jellyfin.Plugin.Everyfin.Subtitles;

/// <summary>Has the subtitles of what people are likely to watch soon taken out of their files.</summary>
public sealed class Preparation : Work
{
    private readonly Titles _titles;
    private readonly Extraction _extraction;
    private readonly Shelf _shelf;
    private readonly TimeProvider _clock;
    private readonly Queue<Title> _next = [];
    private HashSet<string> _wanted = [];

    /// <summary>That of the job.</summary>
    private MediaSourceInfo? _file;
    private long? _looked;
    private volatile bool _hasNews = true;

    public Preparation(Titles titles, Extraction extraction, Shelf shelf, ILibraryManager library, IUserDataManager data, TimeProvider clock)
    {
        (_titles, _extraction, _shelf, _clock) = (titles, extraction, shelf, clock);
        library.ItemAdded += (_, _) => _hasNews = true;
        library.ItemUpdated += (_, changed) => HandleChange(changed.Item);
        data.UserDataSaved += (_, _) => _hasNews = true;
    }

    public override string Name => SubtitlesFeature.Name;

    /// <summary>Whether somebody wants it at all.</summary>
    public bool IsOn { get; set; }

    public override bool IsWaiting => IsOn && (_next.Count > 0 || IsLookDue);

    /// <summary>A library that changes all the time is looked through only so often.</summary>
    internal TimeSpan BetweenLooks { get; set; } = TimeSpan.FromMinutes(10);

    private bool IsLookDue => _hasNews && (_looked is not { } last || _clock.GetElapsedTime(last) >= BetweenLooks);

    public override bool MayWork(Watching watching) => IsOn && base.MayWork(watching);

    public override Job? FindNext(Func<Job, bool> isLeftAlone, CancellationToken stop)
    {
        if (IsLookDue)
        {
            Look(stop);
        }

        while (_next.TryPeek(out var title))
        {
            _shelf.DeleteOld(title);
            var job = new Job(title.Id, title.Of, _shelf.List(title.Id));
            if (!_shelf.Has(title) && !isLeftAlone(job) && _titles.FindFile(title) is { } file)
            {
                if (_shelf.MakeRoom(_wanted))
                {
                    _file = file;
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
            _shelf.MakeRoom(_wanted);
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
        _hasNews = true;
        if (!_shelf.Knows(item.Id.ToString("N")))
        {
            return;
        }

        foreach (var title in _titles.GetTitles(item))
        {
            _shelf.DeleteOld(title);
        }
    }

    private void Look(CancellationToken stop)
    {
        var titles = _titles.FindWanted(stop);
        (_looked, _hasNews) = (_clock.GetTimestamp(), false);
        _shelf.ForgetWhatIsGone();
        _wanted = [.. titles.Select(title => title.Id)];
        _next.Clear();
        foreach (var title in titles)
        {
            _next.Enqueue(title);
        }
    }
}
