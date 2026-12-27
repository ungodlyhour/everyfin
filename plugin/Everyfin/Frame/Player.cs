namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>An app that somebody watches with, and what it plays as far as it says so.</summary>
/// <param name="Id">By which Jellyfin sends it something.</param>
/// <param name="Title">The film. Null while it plays none.</param>
/// <param name="LastSign">When it last told of it, or was sent some of it.</param>
/// <param name="Rest">How much of an episode is left. Null for everything else.</param>
/// <param name="IsSilent">Whether a film goes to it of which it says nothing.</param>
/// <param name="IsTheirs">Whether they are signed in there. Otherwise they watch with somebody who is.</param>
internal sealed record Player(string Id, string? Device, Guid? Title, bool IsPaused, DateTimeOffset LastSign, TimeSpan? Rest, bool IsSilent, bool IsTheirs);
