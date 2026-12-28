namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>What an administrator has set. Without a key the feature is off.</summary>
public sealed record RequestsSettings(string? Address, string? Key)
{
    /// <summary>Who does not get it.</summary>
    public IReadOnlyList<Guid> Without { get; init; } = [];

    /// <summary>Only for Plex and Emby. Older settings all belong to this Jellyfin.</summary>
    public Matching? Matching { get; init; }
}

/// <summary>A null choice means that somebody chose Nobody. Only people without a choice get suggestions.</summary>
public sealed record Matching(string Address, int Kind, IReadOnlyDictionary<Guid, SeerrAccount?> Choices)
{
    internal string Explain() => $"This Seerr uses {(Kind == 1 ? "Plex" : "Emby")}, so match each person here with their account there.";
}

/// <summary>A number alone can belong to somebody else by now.</summary>
public sealed record SeerrAccount(int Id, DateTimeOffset CreatedAt);

/// <summary>Only for the page in the dashboard. These names never go into the settings.</summary>
internal sealed record SeerrUser(SeerrAccount Account, string? Name, string? Email, string? Username, string? PlexUsername);
