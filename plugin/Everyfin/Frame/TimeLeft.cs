namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>How long a title may be that somebody begins now. Limits for children say it here, and whatever proposes a title goes by it.</summary>
public sealed class TimeLeft
{
    /// <summary>Null for whoever has no limit, which is everybody until something is set here.</summary>
    public Func<Guid, TimeSpan?> Of { get; set; } = _ => null;
}
