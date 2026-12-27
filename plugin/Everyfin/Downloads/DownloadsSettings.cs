using System.Globalization;

namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>What an administrator has set.</summary>
/// <param name="Room">How much the films may take, in GB.</param>
/// <param name="From">From when on films are converted, such as "01:00".</param>
/// <param name="Zone">Whose clock that is. The one of a container is often another one than that of whoever sets it.</param>
public sealed record DownloadsSettings(bool IsOn, int? Room, string? From, string? To, string? Zone)
{
    private const string Clock = "HH:mm";

    public static DownloadsSettings AtFirst => new(false, null, "01:00", "07:00", TimeZoneInfo.Local.Id);

    /// <summary>What is wrong with them, for whoever has entered them. Null when nothing is.</summary>
    public string? FindProblem() => this switch
    {
        { IsOn: true, Room: not > 0 } => "Say how much room they may take, in GB.",
        _ when Read(From) is null || Read(To) is null => "Say from when to when, such as 01:00 and 07:00.",
        _ when !TimeZoneInfo.TryFindSystemTimeZoneById(Zone ?? "", out _) => $"This server does not know the time zone {Zone}.",
        _ => null,
    };

    /// <summary>Only of those that have no problem.</summary>
    public Hours GetHours() => new(Read(From)!.Value, Read(To)!.Value, TimeZoneInfo.FindSystemTimeZoneById(Zone!));

    private static TimeOnly? Read(string? time) => TimeOnly.TryParseExact(time, Clock, CultureInfo.InvariantCulture, DateTimeStyles.None, out var read) ? read : null;
}
