using System.Collections.Concurrent;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Devices;

namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>
/// The devices on which somebody could take films along: those whose app has said that it counts by itself, and on which they are still signed
/// in. An app from before that, and one for another kind of device, says nothing of the sort.
/// </summary>
internal sealed class AwayDevices(Kept kept, IDeviceManager devices)
{
    private const string Name = "limits-devices";

    private readonly ConcurrentDictionary<Guid, IReadOnlyList<string>> _known = new();

    /// <summary>Their app counts by itself on this device.</summary>
    public void Note(Guid person, string device)
    {
        var known = Load(person);
        if (device.Length == 0 || known.Contains(device))
        {
            return;
        }

        _known[person] = known = [.. known, device];
        kept.SetNote(Name, new DevicesNote(known), new(person));
    }

    /// <summary>The one that was used last goes first.</summary>
    public IReadOnlyList<SeenDevice> GetAll(Guid person) =>
        [.. Load(person).Select(device => Find(person, device)).OfType<SeenDevice>().OrderByDescending(device => device.Seen)];

    /// <summary>Null when they are not signed in there any more.</summary>
    public SeenDevice? Find(Guid person, string device) =>
        Load(person).Contains(device) && devices.GetDevices(new() { UserId = person, DeviceId = device }).Items.MaxBy(one => one.DateLastActivity) is { } found
            // An administrator can give it another name in the dashboard.
            ? new(device, devices.GetDeviceOptions(device)?.CustomName is { Length: > 0 } own ? own : found.DeviceName, DateTime.SpecifyKind(found.DateLastActivity, DateTimeKind.Utc))
            : null;

    private IReadOnlyList<string> Load(Guid person) => _known.GetOrAdd(person, _ => kept.GetNote<DevicesNote>(Name, new(person))?.Devices ?? []);

    private sealed record DevicesNote(IReadOnlyList<string> Devices);
}

/// <param name="Seen">When it last asked the server for anything.</param>
public sealed record SeenDevice(string Id, string Name, DateTime Seen);
