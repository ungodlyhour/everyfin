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
    private DateOnly _day = note.Day;
    private TimeSpan _used = TimeSpan.FromSeconds(note.Seconds);

    // What was counted since the last sign of a player. It is given back when there never comes another one.
    private TimeSpan _unconfirmed;
    private Player[] _playing = [];

    // What may finish, up to when, and for how long nobody has watched it.
    private HashSet<Guid> _finishing = [];
    private TimeSpan _end;
    private TimeSpan _absent;
    private bool _isOver;
    private Word? _said;

    public TimeSpan Limit { get; set; }

    public LimitsNote Note
    {
        get
        {
            lock (_turn)
            {
                return new(_day, _used.TotalSeconds);
            }
        }
    }

    public TimeSpan Left
    {
        get
        {
            lock (_turn)
            {
                return _used < Limit ? Limit - _used : TimeSpan.Zero;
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
                return _used >= Limit && _finishing.Count > 0;
            }
        }
    }

    public bool MayHave(Guid title)
    {
        lock (_turn)
        {
            return _used < Limit || (_finishing.Contains(title) && _used < _end);
        }
    }

    /// <summary>Counts what was watched since the last time, and returns what the person has to be told now.</summary>
    /// <param name="today">A clock that goes back leaves the day as it is, or it would begin anew.</param>
    /// <param name="passed">How long ago the last time was.</param>
    /// <param name="alive">The players that play or pause a film and have given a sign of themselves lately.</param>
    /// <param name="all">Every app of this person, by which it tells one that has stopped from one that was switched off.</param>
    /// <param name="unreported">How long the films are that went out and that no player has told of.</param>
    public Word? Count(DateOnly today, TimeSpan passed, IReadOnlyList<Player> alive, IReadOnlyList<Player> all, TimeSpan unreported)
    {
        lock (_turn)
        {
            if (today != _day && today != _day.AddDays(-1))
            {
                (_day, _used, _unconfirmed) = (today, TimeSpan.Zero, TimeSpan.Zero);
            }

            Confirm(alive, all);
            // Two at once cost no more than one.
            _playing = [.. alive.Where(player => !player.IsPaused)];
            if (_playing.Length > 0)
            {
                _used += passed;
                _unconfirmed += passed;
            }

            _used += unreported;
            return _used < Limit ? Warn(isWatching: _playing.Length > 0 || unreported > TimeSpan.Zero) : End(passed, alive);
        }
    }

    private void Confirm(IReadOnlyList<Player> alive, IReadOnlyList<Player> all)
    {
        if (_playing.Any(before => all.Any(now => now.Id == before.Id && (now.LastSign != before.LastSign || now.Title is null))))
        {
            _unconfirmed = TimeSpan.Zero;
        }
        else if (!_playing.Any(before => alive.Any(now => now.Id == before.Id)))
        {
            _used -= _unconfirmed;
            _unconfirmed = TimeSpan.Zero;
        }
    }

    private Word? Warn(bool isWatching)
    {
        (_isOver, _finishing) = (false, []);
        var left = Limit - _used;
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

    private Word? End(TimeSpan passed, IReadOnlyList<Player> alive)
    {
        if (!_isOver)
        {
            var last = _playing.Where(player => player.Rest <= MostToFinish).ToArray();
            (_isOver, _said, _absent) = (true, null, TimeSpan.Zero);
            _finishing = [.. last.Select(player => player.Title!.Value)];
            _end = _used + Slack + (last.Max(player => player.Rest) ?? TimeSpan.Zero);
            return _finishing.Count > 0 ? Word.MayFinish : Word.Over;
        }

        if (_finishing.Count == 0)
        {
            return null;
        }

        _absent = alive.Any(player => _finishing.Contains(player.Title!.Value)) ? TimeSpan.Zero : _absent + passed;
        if (_used < _end && _absent < Slack)
        {
            return null;
        }

        _finishing = [];
        return _used < _end ? null : Word.Over;
    }
}
