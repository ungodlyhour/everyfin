namespace Jellyfin.Plugin.Everyfin.Frame;

public static class Waiting
{
    /// <summary>
    /// Reads what a task of Jellyfin brings: <c>await task.Then(found => found.Items.Count)</c>. A plain await keeps the answer in a hidden field,
    /// and when its type is missing one day, that turns off the whole plugin instead of one feature.
    /// </summary>
    public static async Task<TRead> Then<TBrought, TRead>(this Task<TBrought> task, Func<TBrought, TRead> read) => read(await task);
}
