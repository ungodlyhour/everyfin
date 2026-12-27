namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>What an administrator has set. Without a key the feature is off.</summary>
public sealed record RequestsSettings(string? Address, string? Key)
{
    /// <summary>Who does not get it.</summary>
    public IReadOnlyList<Guid> Without { get; init; } = [];
}
