using Jellyfin.Plugin.Everyfin.Frame;

namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>What somebody is told while they watch.</summary>
internal enum Word
{
    FewMinutes,
    LastMinute,
    MayFinish,
    Over,
}

/// <summary>
/// How much one person may still watch today. It knows nothing of Jellyfin, and is told every second what has gone on since the last one.
/// </summary>
internal sealed class Allowance
{
    /// <summary>An episode that has no more left when the time is over may finish.</summary>
    internal static readonly TimeSpan MostToFinish = TimeSpan.FromMinutes(10);

    /// <summary>What a player says of its place may be some seconds old, and it may lose its line to the server for a moment.</summary>
    private static readonly TimeSpan Slack = TimeSpan.FromMinutes(1);

    private static readonly (TimeSpan Left, Word Word)[] Warnings = [(TimeSpan.FromMinutes(1), Word.LastMinute), (TimeSpan.FromMinutes(10), Word.FewMinutes)];

    /// <summary>A plan lasts this many days, so a report may still be about that many, including today.</summary>
    private const int DaysAway = 30;

    private readonly Lock _turn = new();
    private readonly Dictionary<DateOnly, Watched> _watched;
    private readonly HashSet<Watched> _waiting = [];
    private DateOnly _day;

    // What the clock says. It is an earlier day than that after it was put back.
    private DateOnly _today;
    private TimeSpan _later;
    private DateTimeOffset? _through;
    private DateTimeOffset? _until;
    private DateTimeOffset? _planOrigin;
    private TimeSpan _ahead;
    private Watched _repeated = new();
    private TimeSpan? _backSince;
    private Gifts _gifts;

    // Of this day, and of the one before: whoever got no answer in the night sends it once more in the new day.
    private string[] _orders;
    private string[] _oldOrders;
    private Player[] _playing = [];

    // What may finish and where, up to when, and for how long nobody has watched it.
    private Player[] _finishing = [];
    private TimeSpan _end;
    private TimeSpan _absent;
    private bool _isOver;
    private Word? _said;

    public Allowance(LimitsNote note)
    {
        (_day, _today) = (note.Day, note.Today ?? note.Day);
        _watched = Watched.Read(note.Watched);
        (_through, _until, _ahead) = (note.Through, note.Until, note.Ahead);
        // An older plugin has only the sum. It stays beside everything we learn from now on.
        _later = TimeSpan.FromSeconds(note.Seconds) - On(_day).Certain;
        _gifts = new(note.Gifts);
        _orders = note.Orders?.Split(' ') ?? [];
        _oldOrders = note.OldOrders?.Split(' ') ?? [];
    }

    private TimeSpan Counted => _later + _repeated.Used + On(_day).Used;

    private Watched On(DateOnly day) => _watched.TryGetValue(day, out var watched) ? watched : _watched[day] = new();

    /// <summary>How long they may watch on which day.</summary>
    public Limit Rule { get; set; } = new(null);

    /// <summary>For all of the day, with what they were given for it.</summary>
    public TimeSpan Whole
    {
        get
        {
            lock (_turn)
            {
                return GetWhole();
            }
        }
    }

    public TimeSpan Used
    {
        get
        {
            lock (_turn)
            {
                return Counted;
            }
        }
    }

    /// <summary>What they were given for this day alone.</summary>
    public TimeSpan Extra
    {
        get
        {
            lock (_turn)
            {
                return _gifts.Sum;
            }
        }
    }

    /// <summary>What is known for certain. After a restart nobody could say any more that a player was switched off before it.</summary>
    public LimitsNote Note
    {
        get
        {
            lock (_turn)
            {
                return new(_day, (_later + _repeated.Certain + On(_day).Certain).TotalSeconds, _today == _day ? null : _today, _gifts.Note, Join(_orders), Join(_oldOrders), Watched.Write(_watched), _through, _until, _ahead);
            }
        }
    }

    /// <summary>The last day on which what was watched counts.</summary>
    public DateOnly LastDay
    {
        get
        {
            lock (_turn)
            {
                return _today.AddDays(1) == _day ? _day : _today;
            }
        }
    }

    public TimeSpan Left
    {
        get
        {
            lock (_turn)
            {
                return Counted < GetWhole() ? GetWhole() - Counted : TimeSpan.Zero;
            }
        }
    }

    /// <summary>Whether something may still finish, although the time is over.</summary>
    public bool IsFinishing
    {
        get
        {
            lock (_turn)
            {
                return Counted >= GetWhole() && _finishing.Length > 0;
            }
        }
    }

    /// <param name="device">Null when it is not known for certain.</param>
    public bool MayHave(Guid title, string? device)
    {
        lock (_turn)
        {
            return Counted < GetWhole() || (Counted < _end && _finishing.Any(player => player.Title == title && (device is null || player.Device == device)));
        }
    }

    /// <summary>Gives them more for this day alone, or takes some of that back.</summary>
    /// <param name="order">The same one counts once, however often it comes.</param>
    public void Give(TimeSpan more, string order)
    {
        lock (_turn)
        {
            if (_orders.Contains(order) || _oldOrders.Contains(order))
            {
                return;
            }

            _orders = [.. _orders, order];
            if (more > TimeSpan.Zero)
            {
                _gifts.Add(more, watched: Counted > GetWhole() ? Counted : TimeSpan.Zero);
            }
            else
            {
                _gifts.TakeBack(-more);
            }
        }
    }

    /// <summary>Keep player stretches on the same clock as a running plan. The device advances its
    /// last server time by elapsed time, even when the server clock has since been put back.</summary>
    public DateTimeOffset PlanTime(DateTimeOffset utc, TimeSpan elapsed, Days? grant = null)
    {
        lock (_turn)
        {
            if (_until is { } until)
            {
                _planOrigin ??= utc + _ahead - elapsed;
                var expected = _planOrigin.Value + elapsed;
                if ((expected - (utc + _ahead)).Duration() >= TimeSpan.FromSeconds(1))
                {
                    _ahead = expected > utc ? expected - utc : TimeSpan.Zero;
                    _planOrigin = utc + _ahead - elapsed;
                }

                if (utc + _ahead >= until)
                {
                    (_until, _planOrigin, _ahead) = (null, null, TimeSpan.Zero);
                }
            }

            var at = utc + _ahead;
            if (grant is not null)
            {
                _planOrigin ??= at - elapsed;
                _until = grant.GetStart(grant.Find(at).AddDays(DaysAway));
            }

            return at;
        }
    }

    /// <summary>What the device saw, including moments a player may still confirm or take back.</summary>
    public Word? Report(Days days, DateTimeOffset now, IReadOnlyList<Viewing> watched)
    {
        lock (_turn)
        {
            Begin(days.Find(now));
            var first = days.GetStart(_today.AddDays(1 - DaysAway));
            var end = days.GetStart(_today.AddDays(DaysAway));
            foreach (var one in watched)
            {
                Add(days, one.From < first ? first : one.From, one.To > end ? end : one.To);
            }

            return Decide(TimeSpan.Zero, _playing, _playing.Length > 0);
        }
    }

    /// <summary>How it stands from this day on for a device that counts by itself.</summary>
    public IReadOnlyList<AwayDay> Plan(DateTimeOffset since = default)
    {
        lock (_turn)
        {
            return
            [
                .. Enumerable.Range(0, DaysAway).Select(_day.AddDays).Select(day =>
                {
                    var (whole, used) = day == _day ? (GetWhole(), Counted) : (Rule.On(day), _watched.GetValueOrDefault(day)?.Used ?? TimeSpan.Zero);
                    var covered = _watched.GetValueOrDefault(day)?.Since(since).ToArray() ?? [];
                    return new AwayDay(day, whole, used < whole ? whole - used : TimeSpan.Zero, covered);
                }),
            ];
        }
    }

    public static LimitsNote? Prune(LimitsNote note, DateOnly today)
    {
        var days = Watched.Read(note.Watched);
        return ForgetOld(days, today) ? note with { Watched = Watched.Write(days), Through = days.Count == 0 ? null : note.Through } : null;
    }

    private static bool ForgetOld(Dictionary<DateOnly, Watched> days, DateOnly today)
    {
        var old = days.Keys.Where(day => Math.Abs(day.DayNumber - today.DayNumber) >= DaysAway).ToArray();
        foreach (var day in old)
        {
            days.Remove(day);
        }

        return old.Length > 0;
    }

    private void Begin(DateOnly today)
    {
        if (today > _today && today != _day)
        {
            ForgetOld(_watched, today);
            (_through, _backSince, _repeated) = (null, null, new());
            (_day, _later, _gifts) = (today, TimeSpan.Zero, new());
            (_orders, _oldOrders) = ([], _orders);
        }

        _today = today;
    }

    private void Add(Days days, DateTimeOffset from, DateTimeOffset to, bool isCertain = true)
    {
        while (from < to)
        {
            var day = days.Find(from);
            var end = days.GetEnd(day);
            var part = end < to ? end : to;
            var watched = On(day == _today ? _day : day);
            watched.Add(TimeSpan.FromTicks(from.UtcTicks), TimeSpan.FromTicks(part.UtcTicks), isCertain);
            if (!isCertain)
            {
                _waiting.Add(watched);
            }

            from = part;
        }
    }

    /// <summary>Counts what was watched since the last time, and returns what the person has to be told now.</summary>
    /// <param name="days">When their day begins.</param>
    /// <param name="at">What the clock says. It may have been put back, or have been years ahead: a new day is one that comes after another.</param>
    /// <param name="now">By the clock that only runs, as what is unreported has it.</param>
    /// <param name="passed">How long ago the last time was.</param>
    /// <param name="alive">The players that play or pause a film and have given a sign of themselves lately.</param>
    /// <param name="all">Every app of this person, by which it tells one that has stopped from one that was switched off.</param>
    /// <param name="unreported">What went out and no player has told of.</param>
    public Word? Count(Days days, DateTimeOffset at, TimeSpan now, TimeSpan passed, IReadOnlyList<Player> alive, IReadOnlyList<Player> all, IReadOnlyList<Loaded> unreported)
    {
        lock (_turn)
        {
            at = PlanTime(at, now);
            Begin(days.Find(at));
            // A player that has just stopped has told of that.
            var isSignOfLife = _playing.Any(before => all.Any(player => player.Id == before.Id && (player.LastSign != before.LastSign || player.Title is null)));
            var isGone = !isSignOfLife && !_playing.Any(before => alive.Any(player => player.Id == before.Id));
            // A player first seen after the time ran out has no episode to finish.
            var alreadyPlaying = Counted >= GetWhole() ? _playing : null;
            _playing = [.. alive.Where(player => !player.IsPaused)];
            if (isSignOfLife || isGone)
            {
                foreach (var waiting in _waiting)
                {
                    waiting.Settle(isSignOfLife);
                }

                _waiting.Clear();
            }

            // While UTC repeats, only the running clock can distinguish the two viewings. Join players
            // and files on that clock and keep just the sum beside the ordinary stretches.
            var origin = at - now;
            var until = _through - origin;
            _backSince = until > now - passed ? _backSince ?? now - passed : null;
            void Played(TimeSpan from, TimeSpan to, bool certain)
            {
                if (_backSince is { } start && until is { } end && from < end && to > start)
                {
                    if (from < start)
                    {
                        Add(days, origin + from, origin + start, certain);
                        from = start;
                    }

                    _repeated.Add(from, to < end ? to : end, certain);
                    if (!certain)
                    {
                        _waiting.Add(_repeated);
                    }

                    from = end;
                }

                if (from < to)
                {
                    Add(days, origin + from, origin + to, certain);
                    if (_through is null || origin + to > _through)
                    {
                        _through = origin + to;
                    }
                }
            }

            if (_playing.Length > 0)
            {
                Played(now - passed, now, isSignOfLife);
            }

            foreach (var loaded in unreported)
            {
                _later += loaded.Later;
                foreach (var (from, to) in loaded.Watched.Stretches)
                {
                    Played(from, to, true);
                }
            }

            var isWatching = _playing.Length > 0 || unreported.Count > 0;
            return Decide(passed, alive, isWatching, alreadyPlaying);
        }
    }

    private static string? Join(string[] orders) => orders.Length > 0 ? string.Join(' ', orders) : null;

    private TimeSpan GetWhole() => _gifts.AddTo(Rule.On(_day));

    private Word? Warn(bool isWatching)
    {
        (_isOver, _finishing) = (false, []);
        var left = GetWhole() - Counted;
        var due = Warnings.Where(warning => left <= warning.Left).Select(warning => (Word?)warning.Word).FirstOrDefault();
        if (due is null || _said > due)
        {
            // There is more again than there was.
            _said = null;
        }

        if (due is null || due == _said || !isWatching)
        {
            return null;
        }

        _said = due;
        return due;
    }

    private Word? Decide(TimeSpan passed, IReadOnlyList<Player> alive, bool isWatching, Player[]? alreadyPlaying = null)
    {
        if (Counted < GetWhole())
        {
            return Warn(isWatching);
        }

        if (!_isOver)
        {
            (_isOver, _said, _absent) = (true, null, TimeSpan.Zero);
            // What somebody else plays for them as well finishes without them.
            _finishing = [.. _playing.Where(player => player.IsTheirs && player.Rest <= MostToFinish
                && (alreadyPlaying is null || alreadyPlaying.Any(before => (before.Id, before.Title) == (player.Id, player.Title))))];
            _end = Counted + Slack + (_finishing.Max(player => player.Rest) ?? TimeSpan.Zero);
            // A day without any time begins at night, when nobody is to be told of it.
            return _finishing.Length > 0 ? Word.MayFinish : isWatching || Counted > TimeSpan.Zero ? Word.Over : null;
        }

        if (_finishing.Length == 0)
        {
            return null;
        }

        _absent = alive.Any(player => _finishing.Any(last => (last.Title, last.Device) == (player.Title, player.Device))) ? TimeSpan.Zero : _absent + passed;
        if (Counted < _end && _absent < Slack)
        {
            return null;
        }

        _finishing = [];
        return Counted < _end ? null : Word.Over;
    }
}

/// <summary>A day as a device needs it that counts by itself.</summary>
/// <param name="Whole">For all of it, with what was given.</param>
/// <param name="Left">Of that, as far as the server knows.</param>
internal sealed record AwayDay(DateOnly Day, TimeSpan Whole, TimeSpan Left, IReadOnlyList<Covered> Covered);
