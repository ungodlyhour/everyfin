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
internal sealed class Allowance(LimitsNote note)
{
    /// <summary>An episode that has no more left when the time is over may finish.</summary>
    internal static readonly TimeSpan MostToFinish = TimeSpan.FromMinutes(10);

    /// <summary>What a player says of its place may be some seconds old, and it may lose its line to the server for a moment.</summary>
    private static readonly TimeSpan Slack = TimeSpan.FromMinutes(1);

    private static readonly (TimeSpan Left, Word Word)[] Warnings = [(TimeSpan.FromMinutes(1), Word.LastMinute), (TimeSpan.FromMinutes(10), Word.FewMinutes)];

    private readonly Lock _turn = new();
    private LastMinutes _last = new();
    private DateOnly _day = note.Day;

    // What the clock says. It is an earlier day than that after it was put back.
    private DateOnly _today = note.Today ?? note.Day;
    private TimeSpan _used = TimeSpan.FromSeconds(note.Seconds);
    private Gifts _gifts = new(note.Gifts);
    private readonly Away _away = new(note.Away);

    // Of this day, and of the one before: whoever got no answer in the night sends it once more in the new day.
    private string[] _orders = note.Orders?.Split(' ') ?? [];
    private string[] _oldOrders = note.OldOrders?.Split(' ') ?? [];
    private Player[] _playing = [];

    // What may finish and where, up to when, and for how long nobody has watched it.
    private Player[] _finishing = [];
    private TimeSpan _end;
    private TimeSpan _absent;
    private bool _isOver;
    private Word? _said;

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
                return _used;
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
                return new(_day, (_used - _last.Unconfirmed).TotalSeconds, _today == _day ? null : _today, _gifts.Note, Join(_orders), Join(_oldOrders), _away.Note);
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
                return _used < GetWhole() ? GetWhole() - _used : TimeSpan.Zero;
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
                return _used >= GetWhole() && _finishing.Length > 0;
            }
        }
    }

    /// <param name="device">Null when it is not known for certain.</param>
    public bool MayHave(Guid title, string? device)
    {
        lock (_turn)
        {
            return _used < GetWhole() || (_used < _end && _finishing.Any(player => player.Title == title && (device is null || player.Device == device)));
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
                _gifts.Add(more, watched: _used > GetWhole() ? _used : TimeSpan.Zero);
            }
            else
            {
                _gifts.TakeBack(-more);
            }
        }
    }

    /// <summary>
    /// Counts what a device has watched on a day without the server, all of that day each time. A day that is over is over, and one that is still
    /// to come has so much less.
    /// </summary>
    /// <param name="name">Of what that device counts.</param>
    public void Report(string name, DateOnly day, TimeSpan watched)
    {
        lock (_turn)
        {
            if (day < _day)
            {
                return;
            }

            var added = _away.Add(day, name, watched);
            _used += day == _day ? added : TimeSpan.Zero;
        }
    }

    /// <summary>How it stands with so many days from this one on, for a device that counts by itself.</summary>
    /// <param name="name">Of what that device counts.</param>
    public IReadOnlyList<AwayDay> Plan(string name, int days)
    {
        lock (_turn)
        {
            return
            [
                .. Enumerable.Range(0, days).Select(_day.AddDays).Select(day =>
                {
                    var (whole, used) = day == _day ? (GetWhole(), _used) : (Rule.On(day), _away.On(day));
                    return new AwayDay(day, whole, used < whole ? whole - used : TimeSpan.Zero, _away.On(day, name));
                }),
            ];
        }
    }

    /// <summary>Counts what was watched since the last time, and returns what the person has to be told now.</summary>
    /// <param name="today">What the clock says. It may have been put back, or have been years ahead: a new day is one that comes after another.</param>
    /// <param name="now">By the clock that only runs, as what is unreported has it.</param>
    /// <param name="passed">How long ago the last time was.</param>
    /// <param name="alive">The players that play or pause a film and have given a sign of themselves lately.</param>
    /// <param name="all">Every app of this person, by which it tells one that has stopped from one that was switched off.</param>
    /// <param name="unreported">What went out and no player has told of.</param>
    public Word? Count(DateOnly today, TimeSpan now, TimeSpan passed, IReadOnlyList<Player> alive, IReadOnlyList<Player> all, IReadOnlyList<Loaded> unreported)
    {
        lock (_turn)
        {
            if (today > _today && today != _day)
            {
                _away.ForgetBefore(today);
                (_day, _used, _gifts, _last) = (today, _away.On(today), new(), new());
                (_orders, _oldOrders) = ([], _orders);
            }

            _today = today;
            // A player that has just stopped has told of that.
            var isSignOfLife = _playing.Any(before => all.Any(player => player.Id == before.Id && (player.LastSign != before.LastSign || player.Title is null)));
            if (!isSignOfLife && !_playing.Any(before => alive.Any(player => player.Id == before.Id)))
            {
                _used -= _last.TakeBack();
            }

            _playing = [.. alive.Where(player => !player.IsPaused)];
            _used += _last.Pass(now, passed, isPlaying: _playing.Length > 0);
            if (isSignOfLife)
            {
                _last.Confirm();
            }

            foreach (var loaded in unreported)
            {
                _used += _last.Load(loaded);
            }

            var isWatching = _playing.Length > 0 || unreported.Count > 0;
            return _used < GetWhole() ? Warn(isWatching) : End(passed, alive, isWatching);
        }
    }

    private static string? Join(string[] orders) => orders.Length > 0 ? string.Join(' ', orders) : null;

    private TimeSpan GetWhole() => _gifts.AddTo(Rule.On(_day));

    private Word? Warn(bool isWatching)
    {
        (_isOver, _finishing) = (false, []);
        var left = GetWhole() - _used;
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

    private Word? End(TimeSpan passed, IReadOnlyList<Player> alive, bool isWatching)
    {
        if (!_isOver)
        {
            (_isOver, _said, _absent) = (true, null, TimeSpan.Zero);
            // What somebody else plays for them as well finishes without them.
            _finishing = [.. _playing.Where(player => player.IsTheirs && player.Rest <= MostToFinish)];
            _end = _used + Slack + (_finishing.Max(player => player.Rest) ?? TimeSpan.Zero);
            // A day without any time begins at night, when nobody is to be told of it.
            return _finishing.Length > 0 ? Word.MayFinish : isWatching || _used > TimeSpan.Zero ? Word.Over : null;
        }

        if (_finishing.Length == 0)
        {
            return null;
        }

        _absent = alive.Any(player => _finishing.Any(last => (last.Title, last.Device) == (player.Title, player.Device))) ? TimeSpan.Zero : _absent + passed;
        if (_used < _end && _absent < Slack)
        {
            return null;
        }

        _finishing = [];
        return _used < _end ? null : Word.Over;
    }
}

/// <summary>A day as a device needs it that counts by itself.</summary>
/// <param name="Whole">For all of it, with what was given.</param>
/// <param name="Left">Of that, as far as the server knows.</param>
/// <param name="Counted">What it knows from that very device.</param>
internal sealed record AwayDay(DateOnly Day, TimeSpan Whole, TimeSpan Left, TimeSpan Counted);
