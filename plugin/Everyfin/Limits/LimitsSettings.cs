namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>What an administrator has set. Whoever is not in there watches as long as they like.</summary>
/// <param name="Zone">Where the day of these people turns, such as Europe/Berlin. The server itself often goes by UTC.</param>
public sealed record LimitsSettings(string? Zone, IReadOnlyDictionary<Guid, Limit>? People);

/// <param name="Minutes">How long somebody may watch on each day.</param>
public sealed record Limit(int? Minutes);

/// <summary>What is noted of somebody: how much they have watched on that day.</summary>
/// <param name="Today">What the clock says when that is an earlier day, because it was put back.</param>
public sealed record LimitsNote(DateOnly Day, double Seconds, DateOnly? Today = null);
