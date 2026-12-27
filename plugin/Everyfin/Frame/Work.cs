namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// Something of a feature that takes long. The feature hands it to <see cref="Workshop"/>, which has it done in quiet moments, one job at a
/// time, and has it stopped as soon as the moment is over.
/// </summary>
public abstract class Work
{
    /// <summary>What it is called in the notes and in the log.</summary>
    public abstract string Name { get; }

    /// <summary>Whether there may be something to do. That is asked every five seconds, so it has to be quick.</summary>
    public abstract bool IsWaiting { get; }

    /// <summary>What is waiting with a smaller number goes first.</summary>
    public virtual int Order => 0;

    /// <summary>What it needs beside a quiet server, for as long as it takes. Whatever only fits into some hours says so here.</summary>
    public virtual bool MayWork(Watching watching) => !watching.IsSomebody;

    /// <summary>Finds what is to be done next. What has failed too often is left alone until the file is another one.</summary>
    public abstract Job? FindNext(Func<Job, bool> isLeftAlone, CancellationToken stop);

    /// <summary>Does it. When it is told to stop, it ends within a moment, leaves nothing half done and throws as everything does that was stopped.</summary>
    public abstract Task Do(Job job, CancellationToken stop);

    /// <summary>
    /// Deletes what is half done, because the job has failed or the server was ended in the middle of it. It is called again until it works,
    /// and before that the job does not come again.
    /// </summary>
    public abstract void CleanUp(Job job);
}

/// <param name="Id">What it is about.</param>
/// <param name="Of">What it is made of, such as the size and the date of the file. With others it is another job.</param>
/// <param name="WasThere">What was there before it began, for <see cref="Work.CleanUp"/>.</param>
public sealed record Job(string Id, string Of, IReadOnlyList<string> WasThere);
