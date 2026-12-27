using System.Collections.Immutable;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// Does what takes long, for all features: one job at a time, only while the server is quiet, and stopped at once when it no longer is. Each
/// job is noted before it begins, so what the end of the server has left half done is deleted at the next start.
/// </summary>
public sealed class Workshop : IDisposable
{
    private const string NoteName = "work";

    /// <summary>What was tried so often in vain is left alone. That goes for a job that ended the server, too.</summary>
    private const int MostTries = 2;

    /// <summary>Whatever is wrong with the server or its disk may take a while.</summary>
    private static readonly TimeSpan RestAfterFault = TimeSpan.FromMinutes(10);

    private readonly Quiet _quiet;
    private readonly Watching _watching;
    private readonly Kept _kept;
    private readonly ILogger<Workshop> _logger;
    private readonly WorkNote _note;
    private readonly SemaphoreSlim _turn = new(1);
    private readonly SemaphoreSlim _news = new(0);
    private ImmutableList<Work> _all = [];

    public Workshop(Quiet quiet, Watching watching, Kept kept, ILogger<Workshop> logger)
    {
        (_quiet, _watching, _kept, _logger) = (quiet, watching, kept, logger);
        _note = kept.GetNote<WorkNote>(NoteName) ?? new();
        watching.Began += Wake;
    }

    /// <summary>So often it looks whether something waits, and while it works, whether the server is still quiet.</summary>
    internal TimeSpan Pace { get; set; } = TimeSpan.FromSeconds(5);

    /// <summary>Does this work whenever there is time for it, until it is told to stop.</summary>
    public async Task Run(Work work, CancellationToken stop)
    {
        await CleanUp(work, stop);
        ImmutableInterlocked.Update(ref _all, all => all.Add(work));
        try
        {
            while (true)
            {
                await Task.Delay(await DoWhatWaits(work, stop) ? Pace : RestAfterFault, stop);
            }
        }
        finally
        {
            ImmutableInterlocked.Update(ref _all, all => all.Remove(work));
        }
    }

    public void Dispose()
    {
        _watching.Began -= Wake;
        _turn.Dispose();
        _news.Dispose();
    }

    private static string GetKey(Work work, Job job) => $"{work.Name}/{job.Id}";

    /// <summary>Deletes what the last end of the server has left half done.</summary>
    private async Task CleanUp(Work work, CancellationToken stop)
    {
        await _turn.WaitAsync(stop);
        try
        {
            if (_note.Open is { } open && open.Work == work.Name)
            {
                work.CleanUp(open.Job);
                Close();
            }
        }
        catch (Exception e)
        {
            _logger.LogWarning(e, "Everyfin cannot delete what is half done of {Work}", work.Name);
        }
        finally
        {
            _turn.Release();
        }
    }

    /// <summary>Returns false when something is wrong that is not the fault of one job.</summary>
    private async Task<bool> DoWhatWaits(Work work, CancellationToken stop)
    {
        try
        {
            while (await DoNext(work, stop))
            {
                // Whatever goes before it has its turn in between.
            }

            return true;
        }
        catch (Exception e) when (!stop.IsCancellationRequested)
        {
            _logger.LogWarning(e, "Everyfin goes on with {Work} in {Minutes} minutes", work.Name, RestAfterFault.TotalMinutes);
            return false;
        }
    }

    /// <summary>Returns whether to go on with the next one at once.</summary>
    private async Task<bool> DoNext(Work work, CancellationToken stop)
    {
        if (!work.IsWaiting || !await _turn.WaitAsync(0, stop))
        {
            return false;
        }

        try
        {
            var isFirst = !_all.Any(other => other.Order < work.Order && other.IsWaiting && other.MayWork(_watching));
            return isFirst && await MayWork(work) && await DoWhileQuiet(work, stop);
        }
        finally
        {
            _turn.Release();
        }
    }

    private async Task<bool> MayWork(Work work) => work.MayWork(_watching) && await _quiet.IsSo();

    private async Task<bool> DoWhileQuiet(Work work, CancellationToken stop)
    {
        using var moment = CancellationTokenSource.CreateLinkedTokenSource(stop);
        var job = Task.Run(() => FindAndDo(work, moment.Token), CancellationToken.None);
        _ = job.ContinueWith(_ => Wake(), TaskScheduler.Default);
        try
        {
            while (!job.IsCompleted)
            {
                await _news.WaitAsync(Pace, CancellationToken.None);
                if (!job.IsCompleted && !await MayWork(work))
                {
                    break;
                }
            }
        }
        finally
        {
            await moment.CancelAsync();
            await Task.WhenAny(job);
        }

        return await job;
    }

    /// <summary>Returns whether there was something to do, and time for it.</summary>
    private async Task<bool> FindAndDo(Work work, CancellationToken stop)
    {
        try
        {
            if (work.FindNext(job => IsLeftAlone(work, job), stop) is not { } job)
            {
                return false;
            }

            await Do(work, job, stop);
            return true;
        }
        catch (OperationCanceledException) when (stop.IsCancellationRequested)
        {
            return false;
        }
    }

    private async Task Do(Work work, Job job, CancellationToken stop)
    {
        var (key, before) = (GetKey(work, job), GetTries(work, job));
        _note.Failed[key] = new(job.Of, before + 1);
        _note.Open = new(work.Name, job);
        Save();
        try
        {
            await work.Do(job, stop);
            _note.Failed.Remove(key);
        }
        catch (OperationCanceledException) when (stop.IsCancellationRequested)
        {
            // It is no fault of the job that somebody wants to watch.
            _note.Failed[key] = new(job.Of, before);
            throw;
        }
        catch (Exception e)
        {
            _logger.LogWarning(e, "{Work} of Everyfin has failed for {Job}, {Times} of {Most} times", work.Name, job.Id, before + 1, MostTries);
        }
        finally
        {
            Close();
        }
    }

    private int GetTries(Work work, Job job) => _note.Failed.TryGetValue(GetKey(work, job), out var failed) && failed.Of == job.Of ? failed.Times : 0;

    private bool IsLeftAlone(Work work, Job job) => GetTries(work, job) >= MostTries;

    private void Close()
    {
        _note.Open = null;
        Save();
    }

    private void Save() => _kept.SetNote(NoteName, _note);

    private void Wake()
    {
        if (_news.CurrentCount == 0)
        {
            _news.Release();
        }
    }

    /// <summary>What is being done, and what has failed, by the name of the work and the ID of the job.</summary>
    private sealed class WorkNote
    {
        public OpenJob? Open { get; set; }

        public Dictionary<string, Failure> Failed { get; init; } = [];
    }

    private sealed record OpenJob(string Work, Job Job);

    private sealed record Failure(string Of, int Times);
}
