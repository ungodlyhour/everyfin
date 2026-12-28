using System.Collections.Concurrent;
using System.Collections.Immutable;
using System.Globalization;
using Jellyfin.Data.Enums;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Session;
using MediaBrowser.Model.Session;
using Microsoft.Extensions.Logging;
using BaseItem = MediaBrowser.Controller.Entities.BaseItem;

namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>
/// Looks every second at those who have a limit: counts what they watch, tells them when little is left, and ends it when nothing is. A player
/// is told to stop. One that does not is refused whatever it loads next, and then cut off from what it still loads.
/// </summary>
internal sealed class Keeper
{
    /// <summary>Under which the settings and what was watched are kept, too.</summary>
    public const string Name = "limits";

    private const string DayForm = "yyyy-MM-dd";

    /// <summary>So many different ones are in the log until the next start.</summary>
    private const int MostFaults = 50;

    private static readonly TimeSpan Pace = TimeSpan.FromSeconds(1);

    /// <summary>How much is lost at most when the server is killed. Who has a limit is looked up as often.</summary>
    private static readonly TimeSpan BetweenNotes = TimeSpan.FromMinutes(1);

    /// <summary>A player that goes on is told again, and nobody waits longer for one that does not answer.</summary>
    private static readonly TimeSpan BetweenOrders = TimeSpan.FromSeconds(10);

    /// <summary>Apps ask how to play a title also when somebody only looks at it, so its refusal says why only now and then.</summary>
    private static readonly TimeSpan BetweenReasons = TimeSpan.FromMinutes(10);

    /// <summary>
    /// For so many days a device counts by itself that has not heard of the server: a long holiday, and not a year with a limit that nobody
    /// remembers.
    /// </summary>
    private const int DaysAway = 30;

    /// <summary>After a pause of the whole computer nobody has watched for all of it.</summary>
    private static readonly TimeSpan LongestTick = TimeSpan.FromSeconds(30);

    private readonly Kept _kept;
    private readonly Watching _watching;
    private readonly Children _children;
    private readonly ISessionManager _sessions;
    private readonly ILibraryManager _library;
    private readonly TakingAlong _taking;
    private readonly TimeProvider _clock;
    private readonly ILogger<Keeper> _logger;

    private readonly Lock _turn = new();
    private readonly ConcurrentDictionary<string, long> _told = new();
    private readonly ConcurrentDictionary<string, long> _ordered = new();
    private readonly ConcurrentDictionary<Guid, LimitsNote> _noted = new();
    private readonly ConcurrentDictionary<string, bool> _faults = new();
    private volatile ImmutableDictionary<Guid, Allowance> _allowances = ImmutableDictionary<Guid, Allowance>.Empty;
    private Days _days = new(TimeZoneInfo.Local);
    private TimeSpan _lastLook;
    private TimeSpan _lastNote;

    public Keeper(
        Kept kept,
        Watching watching,
        Children children,
        ISessionManager sessions,
        ILibraryManager library,
        TimeLeft time,
        TakingAlong taking,
        TimeProvider clock,
        ILogger<Keeper> logger)
    {
        (_kept, _watching, _children, _sessions, _library, _taking, _clock, _logger) = (kept, watching, children, sessions, library, taking, clock, logger);
        _lastLook = _lastNote = clock.GetElapsedTime(0);
        Settings = kept.GetSettings<LimitsSettings>(Name) ?? new(null, null);
        watching.MayHave = MayHave;
        time.Of = person => Find(person)?.Left;
        taking.OnlyOn = person => Find(person) is { } allowance ? allowance.Rule.Device?.Id ?? "" : null;
        Guard(Refresh);
    }

    public LimitsSettings Settings { get; private set; }

    /// <summary>Whether anybody has a limit. Without one nothing here does anything.</summary>
    public bool IsNeeded => !_allowances.IsEmpty;

    /// <summary>Why what was watched cannot be noted. It is counted all the same.</summary>
    public string? Problem { get; private set; }

    public IEnumerable<KeyValuePair<Guid, Allowance>> All => _allowances;

    public Allowance? Find(Guid person) => _allowances.GetValueOrDefault(person);

    /// <summary>When there is more: at the beginning of the next day with any time. Null when there is no such day.</summary>
    public DateTimeOffset? FindNext(Allowance allowance) => Days.FindNext(allowance.LastDay, allowance.Rule) is { } day ? _days.GetStart(day) : null;

    /// <summary>
    /// Changes what is set, which nobody else does meanwhile. Whoever has a limit or time now and did not have it before hears of that, and so
    /// does whoever has it no more.
    /// </summary>
    /// <param name="change">Is given what is set now, and returns null when nothing is to change after all.</param>
    /// <returns>Whether anything has changed.</returns>
    public bool Change(Func<LimitsSettings, LimitsSettings?> change)
    {
        Dictionary<Guid, (TimeSpan? Left, string? Device)> before;
        lock (_turn)
        {
            if (change(Settings) is not { } settings)
            {
                return false;
            }

            before = _allowances.ToDictionary(one => one.Key, one => ((TimeSpan?)one.Value.Left, one.Value.Rule.Device?.Id));
            _kept.SetSettings(Name, settings);
            Settings = settings;
            Refresh();
        }

        foreach (var person in before.Keys.Union(_allowances.Keys))
        {
            var allowance = Find(person);
            var ((had, old), has, device) = (before.GetValueOrDefault(person), allowance?.Left, allowance?.Rule.Device?.Id);
            if (had.HasValue != has.HasValue || had > TimeSpan.Zero != has > TimeSpan.Zero)
            {
                TellAll(person, allowance);
            }

            // Without a limit it is like every other, and has just heard of that.
            if (old != device && has.HasValue)
            {
                TellOne(person, old, "Films can no longer be downloaded on this device.");
                TellOne(person, device, "Films can be downloaded on this device now.");
            }
        }

        return true;
    }

    /// <summary>Gives somebody with a limit more time for today, or takes some of that back, and tells them.</summary>
    public void Give(Guid person, int minutes, string order)
    {
        if (Find(person) is not { } allowance)
        {
            return;
        }

        var before = allowance.Left;
        allowance.Give(TimeSpan.FromMinutes(minutes), order);
        Note(person, allowance);
        if (allowance.Left != before)
        {
            TellAll(person, allowance, minutes > 0 ? minutes == 1 ? "1 more minute today." : string.Create(CultureInfo.InvariantCulture, $"{minutes} more minutes today.") : null);
        }
    }

    /// <summary>Takes what a device has counted without the server, by the days in it. What makes no sense is left out, so that the rest still counts.</summary>
    /// <param name="name">Of what it counts. Another one begins at nothing.</param>
    public void Report(Guid person, string name, IReadOnlyDictionary<string, double> days)
    {
        if (Find(person) is not { } allowance)
        {
            return;
        }

        foreach (var (text, seconds) in days)
        {
            if (DateOnly.TryParseExact(text, DayForm, CultureInfo.InvariantCulture, DateTimeStyles.None, out var day) && day <= allowance.LastDay.AddDays(DaysAway) && seconds > 0)
            {
                allowance.Report(name, day, TimeSpan.FromSeconds(Math.Min(seconds, TimeSpan.SecondsPerDay)));
            }
        }

        // The device forgets it once it has the answer.
        Note(person, allowance);
    }

    /// <summary>What somebody's device needs to count by itself: the days that it may do that for, with what is left of each.</summary>
    /// <param name="name">Of what it counts.</param>
    public AwayPlan Plan(Allowance allowance, string name)
    {
        var days = allowance.Plan(name, DaysAway);
        return new(
            _clock.GetUtcNow().UtcDateTime,
            _days.GetEnd(days[^1].Day).UtcDateTime,
            [
                .. days.Select(one => new AwayPlan.PlannedDay(
                    one.Day.ToString(DayForm, CultureInfo.InvariantCulture), _days.GetStart(one.Day).UtcDateTime, (int)one.Whole.TotalMinutes, (int)one.Left.TotalSeconds, one.Counted.TotalSeconds)),
            ]);
    }

    public async Task Run(CancellationToken stop)
    {
        using var timer = new PeriodicTimer(Pace, _clock);
        try
        {
            while (await timer.WaitForNextTickAsync(stop))
            {
                Look();
            }
        }
        finally
        {
            NoteAll();
            // Nobody looks at the clock any more, so nobody may be kept from anything.
            (_allowances, _watching.Counted) = (ImmutableDictionary<Guid, Allowance>.Empty, ImmutableHashSet<Guid>.Empty);
        }
    }

    /// <summary>Counts what has passed since the last time, and does what follows from that.</summary>
    internal void Look()
    {
        var now = _clock.GetElapsedTime(0);
        var passed = now - _lastLook;
        _lastLook = now;
        var today = _days.Find(_clock.GetUtcNow());
        foreach (var (person, allowance) in _allowances)
        {
            // What goes wrong with one of them is the same for nobody else, and may go well in a second.
            Guard(() => Look(person, allowance, today, now, passed < LongestTick ? passed : Pace));
        }

        if (IsNeeded)
        {
            Guard(_watching.CutWhatIsOver);
        }

        if (now - _lastNote >= BetweenNotes)
        {
            _lastNote = now;
            NoteAll();
            Guard(Refresh);
        }
    }

    /// <summary>Whether somebody may begin to watch a title. When not, they are told why.</summary>
    public bool MayBegin(Person person, Guid title, string? device)
    {
        if (Find(person.Id) is not { } allowance || allowance.MayHave(title, device) || IsSound(title))
        {
            return true;
        }

        Tell(_watching.FindPlayers(person.Id).Where(player => player.Device == device && !WasLately(_told, player.Id, BetweenReasons)), Word.Over, allowance);
        return false;
    }

    private static string Describe(Word word, Allowance allowance) => word switch
    {
        Word.FewMinutes => DescribeLeft(allowance),
        Word.LastMinute => "1 minute left today.",
        Word.MayFinish => "That's it for today. This episode may finish.",
        _ => string.Join(' ', "That's it for today.", DescribeNext(allowance)).TrimEnd(),
    };

    private static string DescribeLeft(Allowance? allowance) =>
        allowance is null || allowance.Whole >= TimeSpan.FromMinutes(Limit.WholeDay) ? "There is no limit today." : $"{Count((int)Math.Ceiling(allowance.Left.TotalMinutes))} left today.";

    private static string DescribeNext(Allowance allowance) => Days.FindNext(allowance.LastDay, allowance.Rule) switch
    {
        null => "",
        { } day when day == allowance.LastDay.AddDays(1) => "You can go on tomorrow.",
        { } day => $"You can go on again on {day.DayOfWeek}.",
    };

    private static string Count(int minutes) => minutes == 1 ? "1 minute" : string.Create(CultureInfo.InvariantCulture, $"{minutes} minutes");

    /// <summary>What is not known counts as a film. Jellyfin fails when it is asked about no title at all.</summary>
    private bool IsSound(Guid title) => title != Guid.Empty && _library.GetItemById<BaseItem>(title) is { MediaType: MediaType.Audio };

    private bool MayHave(Guid person, Film film)
    {
        if (Find(person) is not { } allowance)
        {
            return true;
        }

        return film.IsDownload
            ? _taking.IsAllowed(person, _taking.FindDevice(film.SignIn)) || _library.GetItemById<BaseItem>(film.Title) is not { MediaType: MediaType.Video }
            : allowance.MayHave(film.Title, film.NamedDevice) || allowance.MayHave(film.Version, film.NamedDevice);
    }

    /// <summary>Has the limits as they are set now. Who has watched how much today stays.</summary>
    private void Refresh()
    {
        lock (_turn)
        {
            _days = new(TimeZoneInfo.TryFindSystemTimeZoneById(Settings.Zone ?? "", out var zone) ? zone : TimeZoneInfo.Local);
            var before = _allowances;
            var after = ImmutableDictionary.CreateBuilder<Guid, Allowance>();
            foreach (var (id, limit) in Settings.People ?? new Dictionary<Guid, Limit>())
            {
                if (limit.Tidy() is { } rule && !_children.IsAdministrator(id))
                {
                    var allowance = before.GetValueOrDefault(id) ?? NewAllowance(id);
                    allowance.Rule = rule;
                    after.Add(id, allowance);
                }
            }

            foreach (var (id, allowance) in before.Where(one => !after.ContainsKey(one.Key)))
            {
                Note(id, allowance);
            }

            _allowances = after.ToImmutable();
            _watching.Counted = _allowances.Keys.ToHashSet();
        }
    }

    private void Look(Guid person, Allowance allowance, DateOnly today, TimeSpan now, TimeSpan passed)
    {
        var all = _watching.FindPlayers(person);
        var alive = all.Where(_watching.IsAlive).ToArray();
        var word = allowance.Count(today, now, passed, alive, all, _watching.TakeUnreported(person, all));
        // What somebody else plays for them as well goes on, and tells them nothing on that screen.
        var theirs = all.Where(player => player.IsTheirs).ToArray();
        if (word is { } said)
        {
            // Whoever watches without a word is told wherever they are signed in. An administrator who ends their time has them told at once.
            var players = alive.Length > 0 ? theirs.Where(_watching.IsAlive) : theirs;
            Tell(players.Where(player => said != Word.Over || !WasLately(_told, player.Id, BetweenOrders)), said, allowance);
        }

        if (word is Word.Over or Word.MayFinish)
        {
            Note(person, allowance);
        }

        foreach (var player in theirs)
        {
            // One that says nothing is told once. Later it may play music, of which the server hears nothing either.
            var goesOn = player.Title is { } title ? !allowance.MayHave(title, player.Device) && !WasLately(_ordered, player.Id, BetweenOrders) : word == Word.Over && player.IsSilent;
            if (goesOn)
            {
                _ordered[player.Id] = _clock.GetTimestamp();
                _ = Send(stop => _sessions.SendPlaystateCommand(null, player.Id, new() { Command = PlaystateCommand.Stop }, stop));
            }
        }
    }

    private void Tell(IEnumerable<Player> players, Word word, Allowance allowance)
    {
        var text = Describe(word, allowance);
        foreach (var player in players)
        {
            if (word == Word.Over)
            {
                _told[player.Id] = _clock.GetTimestamp();
            }

            Tell(player, text);
        }
    }

    /// <summary>Tells somebody what an administrator has changed, wherever they are signed in, whether or not anything plays there.</summary>
    /// <param name="text">Null for how it stands now.</param>
    private void TellAll(Guid person, Allowance? allowance, string? text = null) => Guard(() =>
    {
        var players = _watching.FindPlayers(person).Where(player => player.IsTheirs);
        if (allowance?.Left == TimeSpan.Zero)
        {
            Tell(players, Word.Over, allowance);
            return;
        }

        foreach (var player in players)
        {
            Tell(player, text ?? DescribeLeft(allowance));
        }
    });

    /// <summary>Tells one device that it may take films along, or may no more.</summary>
    private void TellOne(Guid person, string? device, string text) => Guard(() =>
    {
        foreach (var player in _watching.FindPlayers(person).Where(player => player.IsTheirs && device is not null && player.Device == device))
        {
            Tell(player, text, "away");
        }
    });

    private void Tell(Player player, string text, string about = "time")
    {
        // By the last one, an app with words of its own knows what it is.
        var message = new GeneralCommand(new() { ["Header"] = "Everyfin", ["Text"] = text, ["TimeoutMs"] = "10000", ["Everyfin"] = about }) { Name = GeneralCommandType.DisplayMessage };
        _ = Send(stop => _sessions.SendGeneralCommand(null, player.Id, message, stop));
    }

    private bool WasLately(ConcurrentDictionary<string, long> when, string player, TimeSpan time) =>
        when.TryGetValue(player, out var last) && _clock.GetElapsedTime(last) < time;

    /// <summary>Nobody waits for a device that does not answer.</summary>
    private async Task Send(Func<CancellationToken, Task> send)
    {
        try
        {
            using var enough = new CancellationTokenSource(BetweenOrders, _clock);
            await send(enough.Token);
        }
        catch (Exception e)
        {
            // It may have gone in the meantime. What it loads ends all the same.
            Say(e);
        }
    }

    private Allowance NewAllowance(Guid person)
    {
        var allowance = new Allowance(ReadNote(person));
        _noted[person] = allowance.Note;
        return allowance;
    }

    private LimitsNote ReadNote(Guid person)
    {
        try
        {
            if (_kept.GetNote<LimitsNote>(Name, new(person)) is { } note)
            {
                return note;
            }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            Say(e);
        }

        return new(_days.Find(_clock.GetUtcNow()), 0);
    }

    private void NoteAll()
    {
        foreach (var (person, allowance) in _allowances)
        {
            Note(person, allowance);
        }
    }

    private void Note(Guid person, Allowance allowance)
    {
        // A disk may sleep while nobody watches.
        var note = allowance.Note;
        if (_noted.GetValueOrDefault(person) == note)
        {
            return;
        }

        try
        {
            _kept.SetNote(Name, note, new(person));
            (_noted[person], Problem) = (note, null);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            Problem = "What was watched today cannot be written down, and is forgotten when Jellyfin starts again. The log says why.";
            Say(e);
        }
    }

    private void Guard(Action act)
    {
        try
        {
            act();
        }
        catch (Exception e)
        {
            Say(e);
        }
    }

    // One that comes again every second would fill the log, and so would many.
    private void Say(Exception e)
    {
        if (_faults.Count < MostFaults && _faults.TryAdd(e.Message, true))
        {
            _logger.LogWarning(e, "Everyfin goes on counting, but this has failed");
        }
    }
}

/// <summary>By what a device goes that counts by itself. It needs no time zone and no days of the week for that.</summary>
/// <param name="Now">What the server's clock says, as that of the device may be wrong.</param>
/// <param name="Until">When this is over. The device has to hear of the server before.</param>
internal sealed record AwayPlan(DateTime Now, DateTime Until, IReadOnlyList<AwayPlan.PlannedDay> Days)
{
    /// <param name="Day">Its date, by which the device says what was watched on it.</param>
    /// <param name="From">When it begins. It ends when the next one does.</param>
    /// <param name="Left">In seconds, without what the server has not heard of.</param>
    /// <param name="Counted">How many of the seconds that are gone it knows from this device.</param>
    internal sealed record PlannedDay(string Day, DateTime From, int Minutes, int Left, double Counted);
}
