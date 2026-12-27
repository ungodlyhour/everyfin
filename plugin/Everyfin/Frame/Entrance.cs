namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Whether whoever opens the server's own address in a browser gets Everyfin. A feature says it here, and <see cref="FrontDoor"/> goes by it.</summary>
public sealed class Entrance
{
    private volatile bool _isOurs;

    public bool IsOurs
    {
        get => _isOurs;
        set => _isOurs = value;
    }
}
