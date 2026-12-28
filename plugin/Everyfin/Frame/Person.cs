using System.Security.Claims;
using Microsoft.AspNetCore.Http;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Who asks, as Jellyfin has made sure. An answer to an address can have it as a parameter.</summary>
public sealed record Person(Guid Id)
{
    /// <summary>What they ask from, as the app says. <see cref="TakingAlong"/> knows whether that is so.</summary>
    public string? Device { get; init; }

    /// <summary>Null for an API key, which is nobody.</summary>
    public static Person? Find(ClaimsPrincipal signedIn) =>
        Guid.TryParse(signedIn.FindFirstValue("Jellyfin-UserId"), out var id) && id != Guid.Empty ? new(id) { Device = signedIn.FindFirstValue("Jellyfin-DeviceId") } : null;

    public static ValueTask<Person?> BindAsync(HttpContext context) => new(Find(context.User));
}
