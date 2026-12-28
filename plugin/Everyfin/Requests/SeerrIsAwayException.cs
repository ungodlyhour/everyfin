namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>Seerr cannot be asked. The message is a sentence for the page of settings.</summary>
internal sealed class SeerrIsAwayException(string message, Exception? why = null) : Exception(message, why)
{
    /// <summary>Only a lost connection, a timeout or a server error allows saving a previously tested connection.</summary>
    public bool IsOutage { get; init; }
}
