using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Limits;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Limits;

/// <summary>The rules without Jellyfin. A second passes only when a test says so.</summary>
public sealed class AllowanceTests
{
    private static readonly Days Days = new(TimeZoneInfo.Utc);
    private static readonly DateOnly Today = new(2026, 12, 27);
    private static readonly DateTimeOffset Noon = new(2026, 12, 27, 12, 0, 0, TimeSpan.Zero);
    private static readonly TimeSpan Second = TimeSpan.FromSeconds(1);
    private static readonly TimeSpan Minute = TimeSpan.FromMinutes(1);
    private static readonly TimeSpan Patience = TimeSpan.FromMinutes(5);

    private readonly Allowance _sut = NewSut(minutes: 60);
    private readonly Dictionary<string, Player> _players = [];
    private readonly List<Word> _said = [];
    private DateOnly _today = Today;
    private DateTimeOffset _now = Noon;

    [Theory]
    [InlineData(30, 0, 0, 30)]
    [InlineData(0, 0, 30, 30)]
    [InlineData(30, 0, 30, 30)]
    [InlineData(30, 20, 50, 50)]
    [InlineData(30, 35, 45, 40)]
    public void Each_moment_costs_once_even_when_told_twice_after_a_restart(int online, int from, int to, int total)
    {
        Play("tv");
        Pass(online * Minute);
        var again = new Allowance(_sut.Note) { Rule = new(60) };
        Viewing[] watched = from < to ? [new(Noon + from * Minute, Noon + to * Minute)] : [];
        again.Report(Days, _now, watched);
        again.Report(Days, _now, watched);

        Assert.Equal(total * Minute, again.Used);
        Assert.Equal(total * Minute, new Allowance(again.Note).Used);
    }

    [Theory]
    [InlineData(true, 4)]
    [InlineData(false, 3)]
    public void A_report_stays_when_a_player_confirms_or_falls_silent(bool confirms, int minutes)
    {
        Play("tv");
        Pass(4 * Minute, isSilent: true);
        _sut.Report(Days, _now, [new(Noon, Noon + 3 * Minute)]);
        Assert.Equal(4 * Minute, _sut.Used);
        Assert.Equal(3 * Minute, new Allowance(_sut.Note).Used);

        if (confirms)
        {
            Stop("tv");
        }

        Pass(6 * Minute, isSilent: true);
        Assert.Equal(minutes * Minute, _sut.Used);
    }

    [Fact]
    public void A_report_before_the_player_and_a_file_loaded_for_later()
    {
        _sut.Report(Days, Noon, [new(Noon, Noon + Minute)]);
        Play("tv");
        Pass(Minute, unreported: ForLater(Minute));
        Assert.Equal(2 * Minute, _sut.Used);
    }

    [Fact]
    public void A_day_is_kept_only_as_long_as_a_plan_can_name_it()
    {
        Play("tv");
        Pass(Minute);
        var last = Noon.AddDays(29);
        _sut.Report(Days, last, [new(Noon, Noon + Minute)]);
        Assert.Equal(TimeSpan.Zero, _sut.Used);
        Assert.NotNull(_sut.Note.Watched);

        _sut.Report(Days, last.AddDays(1), [new(Noon, Noon + Minute)]);
        Assert.Null(_sut.Note.Watched);
    }

    [Theory]
    [InlineData(3, 29, 2, 23)]
    [InlineData(10, 25, 3, 25)]
    public void The_day_is_cut_at_four_even_when_the_clocks_change(int month, int day, int hour, int hours)
    {
        var days = new Days(TimeZoneInfo.FindSystemTimeZoneById("Europe/Berlin"));
        var four = new DateTimeOffset(2026, month, day, hour, 0, 0, TimeSpan.Zero);
        var before = four.AddSeconds(-9);
        var sut = new Allowance(new(days.Find(before), 0)) { Rule = new(60, new Dictionary<string, int> { ["sun"] = 30 }) };
        Assert.Equal(TimeSpan.FromHours(hours), four - days.GetStart(days.Find(before)));
        sut.Report(days, before, [new(before, four + Second)]);
        Assert.Equal((3591 * Second, 1799 * Second), (sut.Left, sut.Plan()[1].Left));

        Play("tv");
        Player[] players = [.. _players.Values];
        sut.Count(days, four + Second, 10 * Second, 10 * Second, players, players, []);
        Assert.Equal(Second, sut.Used);
    }

    [Fact]
    public void A_sum_from_before_there_were_devices_stays_beside_the_stretches()
    {
        var sut = new Allowance(new(Today, 120)) { Rule = new(60) };
        sut.Report(Days, Noon, [new(Noon - Minute, Noon)]);
        Assert.Equal(3 * Minute, new Allowance(sut.Note).Used);
    }

    [Fact]
    public void An_episode_starting_without_any_time_cannot_finish()
    {
        _sut.Rule = new(0);
        Play("tv", rest: 5 * Minute);
        Pass(Second);
        Assert.False(_sut.IsFinishing);
        Assert.Equal([Word.Over], _said);
    }

    [Fact]
    public void An_episode_can_finish_at_the_moment_a_report_spends_the_last_second()
    {
        Play("tv", rest: 5 * Minute);
        Pass(Minute);
        Assert.Equal(Word.MayFinish, _sut.Report(Days, _now, [new(Noon - 59 * Minute, Noon)]));
        Assert.Null(_sut.Report(Days, _now, [new(Noon - 59 * Minute, Noon)]));
        Assert.True(_sut.IsFinishing);
        Assert.Equal(TimeSpan.Zero, _sut.Left);
    }

    [Fact]
    public void Watching_the_same_half_hour_again_after_a_clock_correction_costs_another_half_hour()
    {
        Play("tv");
        Pass(30 * Minute);
        var again = new Allowance(_sut.Note) { Rule = new(120) };
        Player[] players = [.. _players.Values];
        again.Count(Days, Noon, TimeSpan.Zero, TimeSpan.Zero, players, players, []);
        players[0] = players[0] with { LastSign = Noon + 31 * Minute };
        again.Count(Days, Noon + 31 * Minute, 31 * Minute, 31 * Minute, players, players, [Loaded(0, 1, 2)]);
        Assert.Equal(61 * Minute, again.Used);
        again.Report(Days, Noon + 31 * Minute, [new(Noon, Noon + 31 * Minute)]);
        Assert.Equal(61 * Minute, new Allowance(again.Note).Used);
    }

    [Fact]
    public void Everything_is_left_at_first()
    {
        Pass(Minute);

        Assert.Equal((60 * Minute, true), (_sut.Left, _sut.MayHave(Guid.NewGuid(), "tv")));
    }

    [Fact]
    public void Whoever_plays_has_less_left()
    {
        Play("tv");
        Pass(10 * Minute);

        Assert.Equal(50 * Minute, _sut.Left);
    }

    [Fact]
    public void A_pause_costs_nothing()
    {
        Play("tv");
        Pass(10 * Minute);
        Play("tv", isPaused: true);
        Pass(10 * Minute);

        Assert.Equal(50 * Minute, _sut.Left);
    }

    [Fact]
    public void Two_devices_at_once_cost_no_more_than_one()
    {
        Play("tv");
        Play("tablet");
        Pass(10 * Minute);

        Assert.Equal(50 * Minute, _sut.Left);
    }

    // It says nothing of that. Its last word was ten minutes ago, or Jellyfin has noticed before.
    [Theory]
    [InlineData(4, false)]
    [InlineData(1, true)]
    public void A_television_that_was_switched_off_costs_nothing_more(int minutes, bool isGone)
    {
        Play("tv");
        Pass(10 * Minute);
        Pass(minutes * Minute, isSilent: true);
        Assert.Equal((50 - minutes) * Minute, _sut.Left);
        if (isGone)
        {
            _players.Clear();
        }

        Pass(6 * Minute, isSilent: true);

        Assert.Equal(50 * Minute, _sut.Left);
    }

    [Fact]
    public void An_app_that_tells_only_of_the_end_costs_what_it_played()
    {
        Play("old");
        Pass(4 * Minute, isSilent: true);
        Stop("old");
        Pass(6 * Minute);

        Assert.Equal(56 * Minute, _sut.Left);
    }

    [Fact]
    public void One_that_goes_silent_costs_nothing_while_another_plays()
    {
        Play("tv");
        Play("tablet");
        for (var at = 0; at < 10; at++)
        {
            Pass(Minute, isSilent: true);
            Play("tablet");
        }

        Assert.Equal(50 * Minute, _sut.Left);
    }

    [Fact]
    public void What_no_player_tells_of_costs_as_much_as_it_lasts()
    {
        Pass(Second, unreported: ForLater(90 * Second));
        Play("tv");
        Pass(Second, unreported: ForLater(30 * Second));

        Assert.Equal((60 * Minute) - (121 * Second), _sut.Left);
    }

    // Three minutes have passed, and in the last two of them somebody watched a film that no player tells of.
    [Theory]
    [InlineData(true, 0, 57)]
    [InlineData(true, 1, 56)]
    [InlineData(false, 0, 58)]
    public void What_was_loaded_while_another_device_played_costs_nothing_more(bool isPlaying, int later, int left)
    {
        if (isPlaying)
        {
            Play("tv");
        }

        Pass(3 * Minute - Second);
        // On a third device in one of them, too.
        Pass(Second, unreported: [Loaded(later, 1, 3), Loaded(0, 1, 2)]);

        Assert.Equal(left * Minute, _sut.Left);
    }

    // The television says nothing any more, and the film went to the phone.
    [Fact]
    public void Only_what_no_other_device_had_is_given_back()
    {
        Play("tv");
        Pass(Minute);
        Pass(4 * Minute, isSilent: true);
        Pass(Second, isSilent: true, unreported: Loaded(0, 2, 4));
        Assert.Equal((55 * Minute) - Second, _sut.Left);

        Pass(Minute, isSilent: true);

        // The minute before its last word, and two that the phone had.
        Assert.Equal(57 * Minute, _sut.Left);
        Pass(Second, isSilent: true, unreported: Loaded(0, 4, 5));
        Assert.Equal(56 * Minute, _sut.Left);
    }

    [Fact]
    public void They_are_told_when_little_is_left_and_when_nothing_is()
    {
        Play("tv");

        Pass(50 * Minute - Second);
        Assert.Empty(_said);
        Pass(Second);
        Assert.Equal([Word.FewMinutes], _said);
        Pass(9 * Minute);
        Assert.Equal([Word.FewMinutes, Word.LastMinute], _said);
        Pass(Minute - Second);
        Assert.True(_sut.MayHave(_players["tv"].Title!.Value, "tv"));
        Pass(Second);
        Assert.Equal([Word.FewMinutes, Word.LastMinute, Word.Over], _said);
        Assert.Equal((TimeSpan.Zero, false, false), (_sut.Left, _sut.MayHave(_players["tv"].Title!.Value, "tv"), _sut.IsFinishing));

        Pass(5 * Minute);
        Assert.Equal(3, _said.Count);
    }

    [Fact]
    public void Nobody_is_told_who_does_not_watch()
    {
        Pass(Second, unreported: ForLater(55 * Minute));
        Assert.Equal([Word.FewMinutes], _said);
        Pass(Minute);
        Play("tv", isPaused: true);
        Pass(Minute);
        Assert.Equal([Word.FewMinutes], _said);

        var sut = NewSut(minutes: 5);
        Assert.Null(sut.Count(Days, Noon + Second, Second, Second, [], [], []));
        Assert.Equal(Word.FewMinutes, sut.Count(Days, Noon + 2 * Second, 2 * Second, Second, [], [], [ForLater(Second)]));
    }

    [Theory]
    [InlineData(10, true)]
    [InlineData(11, false)]
    [InlineData(null, false)]
    public void An_episode_with_little_left_may_finish(int? rest, bool mayFinish)
    {
        var title = Play("tv", rest: rest * Minute);
        Pass(60 * Minute);

        Assert.Equal(mayFinish ? Word.MayFinish : Word.Over, _said[^1]);
        Assert.Equal((mayFinish, false, mayFinish), (_sut.MayHave(title, "tv"), _sut.MayHave(Guid.NewGuid(), "tv"), _sut.IsFinishing));
    }

    // It is no way to watch it again.
    [Fact]
    public void It_has_only_as_long_as_it_needs()
    {
        var title = Play("tv", rest: 5 * Minute);
        Pass(60 * Minute);
        Pass(6 * Minute - Second);
        Assert.True(_sut.MayHave(title, "tv"));

        Pass(Second);
        Assert.Equal((false, Word.Over), (_sut.MayHave(title, "tv"), _said[^1]));
    }

    [Fact]
    public void A_pause_takes_nothing_from_its_end()
    {
        var title = Play("tv", rest: 5 * Minute);
        Pass(60 * Minute);
        Play("tv", title, isPaused: true, rest: 5 * Minute);
        Pass(60 * Minute);

        Assert.True(_sut.MayHave(title, "tv"));
    }

    [Fact]
    public void It_is_over_once_it_has_finished()
    {
        var title = Play("tv", rest: 5 * Minute);
        Pass(60 * Minute);
        Pass(4 * Minute);
        // Its line to the server was gone for a moment.
        _players.Clear();
        Pass(Minute - Second);
        Assert.True(_sut.MayHave(title, "tv"));
        Play("tv", title, rest: Minute);
        Pass(Second);
        Stop("tv");
        Pass(Minute);

        Assert.Equal((false, false, Word.MayFinish), (_sut.MayHave(title, "tv"), _sut.IsFinishing, _said[^1]));
    }

    [Fact]
    public void It_finishes_nowhere_else()
    {
        var title = Play("tv", rest: 5 * Minute);
        Play("phone", title, isPaused: true, rest: 5 * Minute);
        Pass(60 * Minute);

        // Some films go out without a word of the device.
        Assert.Equal((true, false, true), (_sut.MayHave(title, "tv"), _sut.MayHave(title, "phone"), _sut.MayHave(title, null)));

        Stop("tv");
        Pass(Minute);
        Assert.False(_sut.IsFinishing);
    }

    [Fact]
    public void An_episode_that_begins_later_may_not_finish()
    {
        Play("tv");
        Pass(60 * Minute);

        Assert.False(_sut.MayHave(Play("tv", rest: Minute), "tv"));
    }

    [Fact]
    public void More_time_opens_everything_again()
    {
        var title = Play("tv");
        Pass(60 * Minute);
        _said.Clear();

        _sut.Rule = new(75);
        Pass(Second);
        Assert.Equal((true, 15 * Minute - Second), (_sut.MayHave(title, "tv"), _sut.Left));
        Pass(15 * Minute);
        Assert.Equal([Word.FewMinutes, Word.LastMinute, Word.Over], _said);
    }

    [Fact]
    public void What_is_given_is_for_this_day_and_counts_once()
    {
        Play("tv");
        Pass(60 * Minute);
        Assert.False(_sut.MayHave(Guid.NewGuid(), "tv"));

        _sut.Give(15 * Minute, "a");
        _sut.Give(15 * Minute, "a");
        Assert.Equal((15 * Minute, 75 * Minute, 15 * Minute), (_sut.Left, _sut.Whole, _sut.Extra));

        // Nor after a restart.
        var again = new Allowance(_sut.Note) { Rule = new(60) };
        again.Give(15 * Minute, "a");
        Assert.Equal(15 * Minute, again.Left);

        _today = Today.AddDays(1);
        Pass(Minute);
        Assert.Equal((59 * Minute, TimeSpan.Zero), (_sut.Left, _sut.Extra));
    }

    [Fact]
    public void An_episode_that_has_finished_takes_nothing_of_it()
    {
        Play("tv", rest: 5 * Minute);
        Pass(64 * Minute);
        Assert.True(_sut.IsFinishing);

        _sut.Give(15 * Minute, "a");

        Assert.Equal(15 * Minute, _sut.Left);
        Assert.False(_sut.IsFinishing);
    }

    [Fact]
    public void It_can_be_taken_back_but_no_more_than_that()
    {
        _sut.Give(15 * Minute, "a");
        _sut.Give(-30 * Minute, "b");

        Assert.Equal((60 * Minute, TimeSpan.Zero), (_sut.Left, _sut.Extra));
    }

    [Theory]
    [InlineData(30, 0)]
    [InlineData(60, 0)]
    [InlineData(90, 30)]
    public void What_is_taken_back_leaves_nothing_behind(int minutes, int left)
    {
        Play("tv");
        Pass(60 * Minute);
        _sut.Rule = new(30);

        _sut.Give(15 * Minute, "a");
        Assert.Equal((15 * Minute, 15 * Minute), (_sut.Left, _sut.Extra));
        _sut.Give(-15 * Minute, "b");
        _sut.Rule = new(minutes);

        Assert.Equal((left * Minute, TimeSpan.Zero), (_sut.Left, _sut.Extra));
    }

    // What they had watched by then counts as far as there is time for it now, and no further.
    [Theory]
    [InlineData(20, 15)]
    [InlineData(60, 15)]
    [InlineData(90, 45)]
    public void What_is_given_stays_the_same_with_another_limit(int minutes, int left)
    {
        Play("tv");
        Pass(60 * Minute);
        _sut.Rule = new(30);
        _sut.Give(15 * Minute, "a");

        _sut.Rule = new(minutes);
        Assert.Equal((left * Minute, 15 * Minute), (_sut.Left, _sut.Extra));

        var again = new Allowance(_sut.Note) { Rule = new(minutes) };
        Assert.Equal((left * Minute, 15 * Minute), (again.Left, again.Extra));
    }

    [Fact]
    public void What_was_given_last_is_taken_back_first()
    {
        _sut.Give(15 * Minute, "a");
        Play("tv");
        Pass(80 * Minute);
        _sut.Give(30 * Minute, "b");

        _sut.Give(-15 * Minute, "c");
        Assert.Equal((15 * Minute, 30 * Minute), (_sut.Left, _sut.Extra));
        _sut.Give(-20 * Minute, "d");
        Assert.Equal((TimeSpan.Zero, 10 * Minute, 70 * Minute), (_sut.Left, _sut.Extra, _sut.Whole));
    }

    // However many came since, on the day after it as well, and after a restart. It was meant for the day on which somebody pressed.
    [Fact]
    public void No_order_counts_twice_however_late_it_comes_again()
    {
        _sut.Give(15 * Minute, "first");
        for (var at = 0; at < 30; at++)
        {
            _sut.Give((at % 2 == 0 ? -15 : 15) * Minute, $"{at}");
        }

        _sut.Give(15 * Minute, "first");
        Assert.Equal(15 * Minute, _sut.Extra);

        _today = Today.AddDays(1);
        Pass(Second);
        foreach (var one in new[] { _sut, new Allowance(_sut.Note) { Rule = new(60) } })
        {
            one.Give(15 * Minute, "first");
            Assert.Equal((60 * Minute, TimeSpan.Zero), (one.Left, one.Extra));
            one.Give(15 * Minute, "today");
            Assert.Equal(15 * Minute, one.Extra);
        }
    }

    [Fact]
    public void Each_day_has_its_own_time()
    {
        _sut.Rule = new(60, new Dictionary<string, int> { ["mon"] = 0, ["tue"] = 90 });
        Pass(Second);
        Assert.Equal(60 * Minute, _sut.Left);

        // Nobody is woken at night to be told that Monday has none.
        _today = Today.AddDays(1);
        Pass(Minute);
        Assert.Equal((TimeSpan.Zero, false), (_sut.Left, _sut.MayHave(Guid.NewGuid(), null)));
        Assert.Empty(_said);

        _today = Today.AddDays(2);
        Pass(Second);
        Assert.Equal(90 * Minute, _sut.Left);
    }

    [Fact]
    public void Whoever_watches_into_a_day_without_any_time_is_told()
    {
        _sut.Rule = new(60, new Dictionary<string, int> { ["mon"] = 0 });
        Play("tv");
        Pass(Minute);
        _today = Today.AddDays(1);
        Pass(Minute);

        Assert.Equal([Word.Over], _said);
    }

    [Fact]
    public void A_new_day_begins_with_everything()
    {
        var title = Play("tv");
        Pass(60 * Minute);
        Assert.False(_sut.MayHave(title, "tv"));

        _today = Today.AddDays(1);
        Pass(Second);

        Assert.Equal((true, 60 * Minute - Second), (_sut.MayHave(title, "tv"), _sut.Left));
        Assert.Equal((_today, 1), (_sut.Note.Day, _sut.Note.Seconds));
    }

    // A server without a battery begins years ago or ahead, and somebody may set another zone.
    [Theory]
    [InlineData(-1, 50)]
    [InlineData(-2, 50)]
    [InlineData(-3000, 50)]
    [InlineData(3000, 60)]
    public void A_clock_that_goes_back_gives_nobody_a_new_day(int days, int left)
    {
        Play("tv");
        Pass(10 * Minute);
        Stop("tv");

        _today = Today.AddDays(days);
        Pass(Second);
        Assert.Equal(left * Minute, _sut.Left);

        _today = Today;
        Pass(Second);
        Assert.Equal(left * Minute, _sut.Left);
    }

    // An app says when they can go on.
    [Theory]
    [InlineData(0, 0)]
    [InlineData(-1, 0)]
    [InlineData(-2, -2)]
    [InlineData(1, 1)]
    public void What_was_watched_counts_until_another_day_begins(int days, int last)
    {
        _today = Today.AddDays(days);
        Pass(Second);

        Assert.Equal(Today.AddDays(last), _sut.LastDay);
    }

    // Or nobody who watched while it was years ahead would ever have another day.
    [Fact]
    public void The_next_day_by_such_a_clock_is_a_new_one()
    {
        Play("tv");
        Pass(60 * Minute);
        Stop("tv");
        _today = Today.AddDays(-3000);
        Pass(Second);

        Assert.Equal((TimeSpan.Zero, 60 * Minute), (GetLeftAfterRestart(0), GetLeftAfterRestart(1)));

        TimeSpan GetLeftAfterRestart(int days)
        {
            var sut = new Allowance(_sut.Note) { Rule = new(60) };
            sut.Count(Days, Noon.AddDays(_today.DayNumber - Today.DayNumber + days), Second, Second, [], [], []);
            return sut.Left;
        }
    }

    [Fact]
    public void Nothing_of_yesterday_is_given_back_today()
    {
        Play("tv");
        Pass(Minute);
        Pass(2 * Minute, isSilent: true);
        _today = Today.AddDays(1);
        Pass(6 * Minute, isSilent: true);

        Assert.Equal(60 * Minute, _sut.Left);
    }

    [Fact]
    public void What_was_noted_counts_after_a_restart()
    {
        Play("tv");
        Pass(20 * Minute);

        Assert.Equal((Today, 1200), (_sut.Note.Day, _sut.Note.Seconds));
        Assert.Equal(40 * Minute, new Allowance(_sut.Note) { Rule = new(60) }.Left);
    }

    [Fact]
    public void A_television_that_was_switched_off_before_a_restart_costs_nothing_more()
    {
        Play("tv");
        Pass(10 * Minute);
        Pass(3 * Minute, isSilent: true);

        Assert.Equal((47 * Minute, 50 * Minute), (_sut.Left, new Allowance(_sut.Note) { Rule = new(60) }.Left));
    }

    private static Loaded ForLater(TimeSpan length) => new(length, new());

    /// <summary>In minutes: what is for later, and from when to when the rest was watched.</summary>
    private static Loaded Loaded(int later, int from, int to)
    {
        var watched = new Times();
        watched.Add(from * Minute, to * Minute);
        return new(later * Minute, watched);
    }

    private static Allowance NewSut(int minutes) => new(new(Today, 0)) { Rule = new(minutes) };

    private Guid Play(string app, Guid? title = null, bool isPaused = false, TimeSpan? rest = null)
    {
        _players[app] = new(app, app, title ?? Guid.NewGuid(), isPaused, _now, rest, IsSilent: false, IsTheirs: true);
        return _players[app].Title!.Value;
    }

    private void Stop(string app) => _players[app] = _players[app] with { Title = null };

    /// <summary>Lets it pass second by second, in which every app tells of what it does.</summary>
    private void Pass(TimeSpan time, bool isSilent = false, params Loaded[] unreported)
    {
        for (var end = _now + time; _now < end;)
        {
            _now += Second;
            if (!isSilent)
            {
                foreach (var (app, player) in _players)
                {
                    _players[app] = player with { LastSign = _now };
                }
            }

            Player[] all = [.. _players.Values];
            var alive = all.Where(player => player.Title is not null && _now - player.LastSign < Patience).ToArray();
            if (_sut.Count(Days, _now.AddDays(_today.DayNumber - Today.DayNumber), _now - Noon, Second, alive, all, unreported) is { } word)
            {
                _said.Add(word);
            }

            unreported = [];
        }
    }
}
