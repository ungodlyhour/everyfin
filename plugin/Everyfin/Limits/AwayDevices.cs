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

    private readonly ConcurrentDictionary<Guid, DevicesNote> _known = new();

    /// <summary>Their app counts by itself on this device.</summary>
    public void Note(Guid person, string device, DateTime? until, DateTimeOffset now)
    {
        var known = Load(person);
        var plans = known.Plans ?? new Dictionary<string, DateTime>();
        if (device.Length == 0 || (known.Devices.Contains(device) && (plans.TryGetValue(device, out var end) ? end : (DateTime?)null) == until))
        {
            return;
        }

        var active = plans.Where(one => one.Value > now && one.Key != device).ToDictionary();
        if (until is { } last)
        {
            active[device] = last;
        }

        var next = new DevicesNote([.. known.Devices.Union([device])], active);
        kept.SetNote(Name, next, new(person));
        _known[person] = next;
    }

    /// <summary>When the last plan on any other device runs out, unless it has already heard of the change.</summary>
    public DateTime? PreviousUntil(Guid person, string? chosen, DateTimeOffset now) =>
        Load(person).Plans?.Where(one => one.Key != chosen && one.Value > now).Max(one => (DateTime?)one.Value);

    /// <summary>The one that was used last goes first.</summary>
    public IReadOnlyList<SeenDevice> GetAll(Guid person) =>
        [.. Load(person).Devices.Select(device => Find(person, device)).OfType<SeenDevice>().OrderByDescending(device => device.Seen)];

    /// <summary>Null when they are not signed in there any more.</summary>
    public SeenDevice? Find(Guid person, string device) =>
        Load(person).Devices.Contains(device) && devices.GetDevices(new() { UserId = person, DeviceId = device }).Items.MaxBy(one => one.DateLastActivity) is { } found
            // An administrator can give it another name in the dashboard.
            ? new(device, devices.GetDeviceOptions(device)?.CustomName is { Length: > 0 } own ? own : found.DeviceName, DateTime.SpecifyKind(found.DateLastActivity, DateTimeKind.Utc))
            : null;

    private DevicesNote Load(Guid person) => _known.GetOrAdd(person, _ => kept.GetNote<DevicesNote>(Name, new(person)) ?? new([], null));

    private sealed record DevicesNote(IReadOnlyList<string> Devices, IReadOnlyDictionary<string, DateTime>? Plans);
}

/// <param name="Seen">When it last asked the server for anything.</param>
public sealed record SeenDevice(string Id, string Name, DateTime Seen);
