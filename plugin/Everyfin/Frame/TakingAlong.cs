using System.Security.Claims;
using MediaBrowser.Controller.Devices;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// Where somebody may take films along. What is on a device plays without the server, so whoever has a limit of time may do that only where the
/// app counts by itself. The limits say here which one that is, and whatever hands out files goes by it.
/// </summary>
public sealed class TakingAlong(IDeviceManager devices)
{
    /// <summary>
    /// The one device of somebody, or "" when they have none. Null for whoever may do it on each, which is everybody until something is set here.
    /// </summary>
    internal Func<Guid, string?> OnlyOn { get; set; } = _ => null;

    public bool IsAllowed(Guid person, string? device) => OnlyOn(person) is not { } only || (only.Length > 0 && only == device);

    /// <summary>
    /// The device that somebody asks from. Every app says that of itself, and could name another one. So for whoever may take films along on one
    /// alone it has to be that of their sign-in, or it is "".
    /// </summary>
    internal string FindDevice(ClaimsPrincipal who)
    {
        var named = who.FindFirstValue("Jellyfin-DeviceId") ?? "";
        return Person.Find(who) is not { } person || OnlyOn(person.Id) is null || IsSignedIn(person.Id, named, who.FindFirstValue("Jellyfin-Token")) ? named : "";
    }

    private bool IsSignedIn(Guid person, string device, string? token) =>
        device.Length > 0 && !string.IsNullOrEmpty(token) && devices.GetDevices(new() { UserId = person, DeviceId = device, AccessToken = token }).TotalRecordCount > 0;
}
