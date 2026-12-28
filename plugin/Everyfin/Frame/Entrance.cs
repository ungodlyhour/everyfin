namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Whether whoever opens the server's own address in a browser gets Everyfin. A feature says it here, and <see cref="FrontDoor"/> goes by it.</summary>
public sealed class Entrance
{
    private volatile bool _isOurs;
    private volatile bool _isClosed;

    public bool IsOurs
    {
        get => _isOurs && !_isClosed;
        set => _isOurs = value;
    }

    /// <summary>Leads nobody to Everyfin until Jellyfin starts again, whatever is still being saved meanwhile.</summary>
    public void Close() => _isClosed = true;
}
