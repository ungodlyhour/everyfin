namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>What an app may say when it requests something. Seerr would take more, such as for whom it is.</summary>
public sealed record Wish(string? MediaType, int? MediaId, bool? Is4k, IReadOnlyList<int>? Seasons, int? TvdbId);
