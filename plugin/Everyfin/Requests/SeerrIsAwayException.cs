namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>Seerr cannot be asked. The message is a sentence for the page of settings.</summary>
internal sealed class SeerrIsAwayException(string message, Exception? why = null) : Exception(message, why);
