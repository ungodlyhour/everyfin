namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>What an administrator has set. Whoever is not in there watches as long as they like.</summary>
/// <param name="Zone">Where the day of these people turns, such as Europe/Berlin. The server itself often goes by UTC.</param>
public sealed record LimitsSettings(string? Zone, IReadOnlyDictionary<Guid, Limit>? People);

/// <summary>How long somebody may watch in a day, in minutes. All of a day is as good as no limit.</summary>
/// <param name="Minutes">On each day that has no time of its own. Null is for as long as they like.</param>
/// <param name="Days">The time of some days of the week, by their names: "mon" to "sun".</param>
/// <param name="Device">The one on which they may take films along. Null for none.</param>
public sealed record Limit(int? Minutes, IReadOnlyDictionary<string, int>? Days = null, AwayDevice? Device = null)
{
    internal const int WholeDay = 24 * 60;

    // In the order of DayOfWeek.
    private static readonly string[] Names = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"];

    /// <summary>Changes with everything that is set here, so that whoever changes something can tell which limit they saw.</summary>
    internal string Rev => string.Join('.', [$"{Minutes}", .. Names.Where(Has).Select(day => $"{day}{Days![day]}")]) + (Device is null ? "" : $"@{Device.Id}");

    internal bool MakesSense => Minutes is null or (>= 0 and <= WholeDay) && (Days ?? new Dictionary<string, int>()).All(one => Names.Contains(one.Key) && one.Value is >= 0 and <= WholeDay);

    internal TimeSpan On(DateOnly day) => TimeSpan.FromMinutes(Days is not null && Days.TryGetValue(Names[(int)day.DayOfWeek], out var own) ? own : Minutes ?? WholeDay);

    /// <summary>The same without what says nothing. Null when nothing is left.</summary>
    internal Limit? Tidy()
    {
        var minutes = Minutes < WholeDay ? Minutes : null;
        var days = Names.Where(Has).Where(day => Days![day] != (minutes ?? WholeDay)).ToDictionary(day => day, day => Days![day]);
        return minutes is null && days.Count == 0 ? null : new(minutes, days.Count == 0 ? null : days, Device);
    }

    private bool Has(string day) => Days?.ContainsKey(day) ?? false;
}

/// <param name="Name">As it was called when it was chosen, for when nobody is signed in there any more.</param>
public sealed record AwayDevice(string Id, string Name);

/// <summary>What is noted of somebody: how much they have watched on that day.</summary>
/// <param name="Today">What the clock says when that is an earlier day, because it was put back.</param>
/// <param name="Gifts">What an administrator has given them for that day alone, as <see cref="Limits.Gifts"/> writes it.</param>
/// <param name="Orders">The names of all that was given and taken back on that day, so that nothing counts twice.</param>
/// <param name="OldOrders">The same of the day before.</param>
/// <param name="Watched">Which moments those seconds include, and those of other days still in reach.</param>
/// <param name="Through">End of the server's own viewing stretches, in case its clock is set back.</param>
/// <param name="Until">End of the last plan on the clock that runs on the device.</param>
/// <param name="Ahead">How far that clock is ahead after the server clock went back.</param>
public sealed record LimitsNote(DateOnly Day, double Seconds, DateOnly? Today = null, string? Gifts = null, string? Orders = null, string? OldOrders = null, string? Watched = null, DateTimeOffset? Through = null, DateTimeOffset? Until = null, TimeSpan Ahead = default);
