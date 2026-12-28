using System.Diagnostics;
using Jellyfin.Data.Enums;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Subtitles;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Session;
using Xunit;
using static Jellyfin.Plugin.Everyfin.Tests.Subtitles.Tracks;

namespace Jellyfin.Plugin.Everyfin.Tests.Subtitles;

public sealed class NextEpisodeTests : IDisposable
{
    private static readonly TimeSpan Second = TimeSpan.FromSeconds(1);

    private readonly Cinema _jellyfin = new();
    private readonly List<string> _leftAlone = [];
    private readonly Episode[] _episodes;
    private readonly Guid _kim;
    private readonly Watching _watching;
    private readonly Preparation _preparation;
    private readonly NextEpisode _sut;

    public NextEpisodeTests()
    {
        _episodes = [.. Enumerable.Range(1, 4).Select(number => _jellyfin.AddEpisode(number, Words()))];
        _kim = _jellyfin.AddPerson().Id;
        _watching = _jellyfin.Jellyfin.NewWatching();
        _preparation = _jellyfin.NewPreparation();
        _sut = _jellyfin.NewNextEpisode(_watching, _preparation);
    }

    public void Dispose() => _jellyfin.Dispose();

    [Fact]
    public async Task The_one_after_what_somebody_watches_is_made_ready_once()
    {
        Watch(_episodes[0]);

        await DoAll();

        Assert.Equal(["Episode 2: 1"], _jellyfin.Read);
        Assert.Equal(["1.srt: words", "1.srt.meta: note"], _jellyfin.ListFiles(_episodes[1]));
        Assert.True(_jellyfin.Shelf.Knows($"{_episodes[1].Id:N}"));
        Assert.False(_sut.IsWaiting);
    }

    [Fact]
    public async Task Each_episode_has_its_turn()
    {
        var session = Watch(_episodes[0]);
        await DoAll();

        GoOn(session, _episodes[1]);
        Assert.True(_sut.IsWaiting);
        await DoAll();
        GoOn(session, _episodes[3]);
        await DoAll();

        Assert.Equal(["Episode 2: 1", "Episode 3: 1"], _jellyfin.Read);
    }

    [Fact]
    public async Task What_the_player_goes_on_with_counts_more_than_its_number()
    {
        Watch(_episodes[0]).NowPlayingQueue = [new() { Id = _episodes[0].Id }, new() { Id = _episodes[3].Id }];

        await DoAll();

        Assert.Equal(["Episode 4: 1"], _jellyfin.Read);
    }

    // Whoever watches a series again has seen the next one, too.
    [Fact]
    public async Task It_is_asked_for_as_this_person_whether_they_have_seen_it_or_not()
    {
        Watch(_episodes[0]);

        await DoAll();

        Assert.All(_jellyfin.Asked, asked => Assert.Equal((_kim, null, 1), (asked.User!.Id, asked.IsPlayed, asked.Limit)));
        Assert.NotEmpty(_jellyfin.Asked);
    }

    [Fact]
    public void Until_the_film_has_loaded_nothing_begins()
    {
        Watch(_episodes[0], TimeSpan.Zero);
        _jellyfin.Jellyfin.Clock.Pass(_sut.Head - Second);
        Assert.False(_sut.IsWaiting);

        _jellyfin.Jellyfin.Clock.Pass(Second);
        Assert.True(_sut.IsWaiting);
    }

    [Fact]
    public void Without_subtitles_nobody_needs_any()
    {
        Watch(_episodes[0]).PlayState.SubtitleStreamIndex = -1;

        AssertWorks(false);
        Assert.Null(_sut.FindNext(IsLeftAlone, CancellationToken.None));
    }

    [Fact]
    public void When_it_is_off_nothing_is_made_ready()
    {
        Watch(_episodes[0]);
        AssertWorks(true);

        _preparation.IsOn = false;

        AssertWorks(false);
    }

    [Fact]
    public void Beside_somebody_else_it_does_nothing()
    {
        Watch(_episodes[0]);

        _jellyfin.Jellyfin.Open(Guid.NewGuid(), "phone", title: Guid.NewGuid());

        AssertWorks(false);
    }

    [Theory]
    [InlineData(10_000_000_000, true)]
    [InlineData(10_000_000_001, false)]
    public async Task A_file_that_is_too_large_is_left_to_quiet_moments(long bytes, bool expected)
    {
        _jellyfin.GetFile(_episodes[1]).Size = bytes;
        Watch(_episodes[0]);

        await DoAll();

        Assert.Equal(expected, _jellyfin.Read.Count == 1);
        Assert.False(_sut.IsWaiting);
    }

    [Fact]
    public async Task What_has_failed_too_often_is_left_alone()
    {
        _leftAlone.Add($"{_episodes[1].Id:N}");
        Watch(_episodes[0]);

        await DoAll();

        Assert.Empty(_jellyfin.Read);
        Assert.False(_sut.IsWaiting);
    }

    [Fact]
    public async Task Without_room_nothing_is_made()
    {
        _jellyfin.Shelf.Most = 0;
        Watch(_episodes[0]);

        await DoAll();

        Assert.Empty(_jellyfin.Read);
    }

    [Fact]
    public async Task What_people_are_likely_to_watch_soon_stays_and_the_rest_makes_room()
    {
        var (wanted, other) = (_jellyfin.AddFilm("Wanted", Words()), _jellyfin.AddFilm("Other", Words()));
        _jellyfin.New.AddRange([wanted, other]);
        await Prepare();
        _jellyfin.New.Remove(other);
        _jellyfin.TellNews();
        _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromMinutes(10));
        await Prepare();
        _jellyfin.Shelf.Most = _jellyfin.Shelf.Bytes + 1;
        Watch(_episodes[0]);

        await DoAll();

        Assert.Empty(_jellyfin.ListFiles(other));
        Assert.NotEmpty(_jellyfin.ListFiles(wanted));
        Assert.NotEmpty(_jellyfin.ListFiles(_episodes[1]));
    }

    // Whoever watches a series again is on no list of what is likely to be watched soon.
    [Fact]
    public async Task What_is_made_for_them_stays_also_when_it_is_too_much()
    {
        var wanted = _jellyfin.AddFilm("Wanted", Words());
        _jellyfin.New.Add(wanted);
        await Prepare();
        _jellyfin.Shelf.Most = _jellyfin.Shelf.Bytes + 1;
        Watch(_episodes[0]);

        await DoAll();

        Assert.Equal(["Wanted: 1", "Episode 2: 1"], _jellyfin.Read);
        Assert.NotEmpty(_jellyfin.ListFiles(wanted));
        Assert.NotEmpty(_jellyfin.ListFiles(_episodes[1]));
    }

    // They would have to wait for them again as soon as they jump.
    [Fact]
    public async Task What_they_watch_stays_too()
    {
        var session = Watch(_episodes[0]);
        await DoAll();
        _jellyfin.Shelf.Most = _jellyfin.Shelf.Bytes + 1;

        GoOn(session, _episodes[1]);
        await DoAll();

        Assert.NotEmpty(_jellyfin.ListFiles(_episodes[1]));
        Assert.NotEmpty(_jellyfin.ListFiles(_episodes[2]));
    }

    [Fact]
    public async Task Of_two_files_without_room_for_both_the_first_stays()
    {
        var other = _jellyfin.AddVersion(_episodes[1], Words());
        _jellyfin.Shelf.Most = 1;
        Watch(_episodes[0]);

        await DoAll();

        Assert.Equal(["Episode 2: 1"], _jellyfin.Read);
        Assert.Empty(_jellyfin.ListFiles(other));
        Assert.NotEmpty(_jellyfin.ListFiles(_episodes[1]));
    }

    [Fact]
    public async Task Whoever_watches_the_same_after_them_may_go_on_with_something_else()
    {
        Queue(Watch(_episodes[0]), _episodes[1]);
        await DoAll();
        Stop();

        Queue(Watch(_episodes[0], person: _jellyfin.AddPerson().Id), _episodes[3]);
        await DoAll();

        Assert.Equal(["Episode 2: 1", "Episode 4: 1"], _jellyfin.Read);
    }

    // There was no room for it, or it has gone since.
    [Fact]
    public async Task Whoever_begins_anew_has_it_looked_for_again()
    {
        _jellyfin.Shelf.Most = 0;
        Watch(_episodes[0]);
        await DoAll();
        Assert.Empty(_jellyfin.Read);
        Stop();

        _jellyfin.Shelf.Most = 1000;
        Watch(_episodes[0]);
        await DoAll();

        Assert.Equal(["Episode 2: 1"], _jellyfin.Read);
    }

    [Fact]
    public async Task Whoever_changes_what_comes_next_has_that_made_ready()
    {
        var session = Watch(_episodes[0]);
        Queue(session, _episodes[1]);
        await DoAll();

        Queue(session, _episodes[3]);
        await DoAll();

        Assert.Equal(["Episode 2: 1", "Episode 4: 1"], _jellyfin.Read);
    }

    [Fact]
    public async Task It_is_over_when_they_change_what_comes_next()
    {
        var session = Watch(_episodes[0]);
        Queue(session, _episodes[1]);
        using var stop = new CancellationTokenSource();
        var doing = Begin(stop.Token);
        Assert.True(_sut.MayWork(_watching));

        Queue(session, _episodes[3]);
        Assert.False(_sut.MayWork(_watching));

        await stop.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => doing);
        AssertWorks(true);
    }

    // As Everyfin does shortly before the end.
    [Fact]
    public async Task It_goes_on_when_their_player_loads_the_next_one_ahead()
    {
        Watch(_episodes[0]);
        using var stop = new CancellationTokenSource();
        var doing = Begin(stop.Token);

        Load(_episodes[1]);

        Assert.True(_sut.MayWork(_watching));
        await stop.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => doing);
    }

    // They want these now, and the server has to read for them alone.
    [Fact]
    public async Task It_is_over_when_they_go_on_with_the_next_one()
    {
        var session = Watch(_episodes[0]);
        using var stop = new CancellationTokenSource();
        var doing = Begin(stop.Token);
        Assert.True(_sut.MayWork(_watching));

        GoOn(session, _episodes[1]);
        Assert.False(_sut.MayWork(_watching));

        await stop.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => doing);
        AssertWorks(true);
    }

    // Before Jellyfin 12 it has to be found and ended, and then it stands still.
    [Theory]
    [InlineData(12, true)]
    [InlineData(10, false)]
    public async Task Its_ffmpeg_stands_still_and_ends_when_it_is_over(int version, bool endsWhenTold)
    {
        _jellyfin.Version = new(version, 11, 0);
        Watch(_episodes[0]);
        var sut = _jellyfin.NewNextEpisode(_watching, _preparation);
        Process? ffmpeg = null;
        _jellyfin.Reading = async (places, token) =>
        {
            ffmpeg = Process.Start(new ProcessStartInfo("sh", ["-c", "echo half > \"$1\"; read never", "sh", places[0]]) { RedirectStandardInput = true })!;
            await using var _ = endsWhenTold ? token.Register(() => ffmpeg.Kill()) : default;
            await ffmpeg.WaitForExitAsync(CancellationToken.None);
            throw new InvalidOperationException("ffmpeg has failed");
        };
        using var stop = new CancellationTokenSource();

        var doing = sut.Do(sut.FindNext(IsLeftAlone, stop.Token)!, stop.Token);
        for (var left = 500; ffmpeg is null || !(await File.ReadAllTextAsync($"/proc/{ffmpeg.Id}/stat", stop.Token)).Contains(") T ", StringComparison.Ordinal); left--)
        {
            Assert.True(left > 0);
            _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromMilliseconds(100));
            await Task.Delay(20, stop.Token);
        }

        await stop.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => doing.WaitAsync(TimeSpan.FromSeconds(10), CancellationToken.None));
        Assert.True(ffmpeg.HasExited);
        ffmpeg.Dispose();
    }

    [Fact]
    public async Task What_was_stopped_begins_anew()
    {
        Watch(_episodes[0]);
        using var stop = new CancellationTokenSource();
        var doing = Begin(stop.Token);
        await stop.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => doing);

        _jellyfin.Reading = null;
        await DoAll();

        Assert.Equal(["Episode 2: 1", "Episode 2: 1"], _jellyfin.Read);
        Assert.NotEmpty(_jellyfin.ListFiles(_episodes[1]));
    }

    [Fact]
    public async Task What_has_failed_is_not_tried_again_for_the_same_episode()
    {
        var session = Watch(_episodes[0]);
        _jellyfin.Reading = (_, _) => throw new InvalidOperationException("ffmpeg has failed");

        await Assert.ThrowsAsync<InvalidDataException>(DoAll);
        AssertWorks(false, mayWork: true);

        GoOn(session, _episodes[1]);
        Assert.True(_sut.IsWaiting);
    }

    // Jellyfin would end it after half an hour.
    [Fact]
    public async Task What_takes_too_long_is_given_up()
    {
        Watch(_episodes[0]);
        var doing = Begin(CancellationToken.None);
        for (var minute = 1; minute < 25; minute++)
        {
            _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromMinutes(1));
            Load(_episodes[0]);
        }

        _jellyfin.Jellyfin.Clock.Pass(TimeSpan.FromMinutes(1) - Second);
        Assert.False(doing.IsCompleted);

        _jellyfin.Jellyfin.Clock.Pass(Second);

        await Assert.ThrowsAsync<TimeoutException>(() => doing);
        AssertWorks(false, mayWork: true);
    }

    // Such as a folder that belongs to somebody else.
    [Fact]
    public void What_cannot_be_read_is_not_tried_again_for_the_same_episode()
    {
        var closed = Directory.CreateDirectory(_jellyfin.Jellyfin.At($"data/subtitles/{_episodes[1].Id:N}")).FullName;
        Watch(_episodes[0]);
        File.SetUnixFileMode(closed, UnixFileMode.None);
        try
        {
            Assert.Throws<UnauthorizedAccessException>(() => _sut.FindNext(IsLeftAlone, CancellationToken.None));
        }
        finally
        {
            File.SetUnixFileMode(closed, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        }

        Assert.False(_sut.IsWaiting);
    }

    [Fact]
    public void What_is_half_done_goes_and_what_was_there_stays()
    {
        Watch(_episodes[0]);
        var folder = Directory.CreateDirectory(_jellyfin.Jellyfin.At($"data/subtitles/{_episodes[1].Id:N}")).FullName;
        File.WriteAllText(Path.Combine(folder, "1.srt"), "earlier");
        var job = _sut.FindNext(IsLeftAlone, CancellationToken.None)!;
        File.WriteAllText(Path.Combine(folder, "2.srt"), "half");

        _sut.CleanUp(job);

        Assert.Equal(["1.srt: earlier"], _jellyfin.ListFiles(_episodes[1]));
    }

    private SessionInfo Watch(BaseItem title, TimeSpan? since = null, Guid? person = null)
    {
        var session = _jellyfin.Jellyfin.Open(person ?? _kim, "tv", title: title.Id, kind: BaseItemKind.Episode);
        session.PlayState.SubtitleStreamIndex = 1;
        Load(title);
        _jellyfin.Jellyfin.Clock.Pass(since ?? _sut.Head);
        return session;
    }

    private void GoOn(SessionInfo session, BaseItem title)
    {
        session.NowPlayingItem.Id = title.Id;
        Load(title);
        _jellyfin.Jellyfin.Clock.Pass(_sut.Head);
    }

    private void Stop()
    {
        _jellyfin.Jellyfin.Sessions.Clear();
        _jellyfin.Jellyfin.Stop(_episodes[0].Id, "tv");
    }

    /// <summary>Their player goes on with this one.</summary>
    private static void Queue(SessionInfo session, BaseItem next) => session.NowPlayingQueue = [new() { Id = session.NowPlayingItem.Id }, new() { Id = next.Id }];

    private void Load(BaseItem title) => _watching.Look(FilmRequest.New(title.Id, "Videos", "GetVideoStream", "?DeviceId=tv"));

    private void AssertWorks(bool isWaiting, bool? mayWork = null) => Assert.Equal((isWaiting, mayWork ?? isWaiting), (_sut.IsWaiting, _sut.MayWork(_watching)));

    private bool IsLeftAlone(Job job) => _leftAlone.Contains(job.Id);

    /// <summary>Begins to read what does not come to an end by itself.</summary>
    private Task Begin(CancellationToken stop)
    {
        _jellyfin.Reading = (_, token) => Task.Delay(Timeout.Infinite, token);
        return _sut.Do(_sut.FindNext(IsLeftAlone, stop)!, stop);
    }

    private Task DoAll() => DoAll(_sut);

    private Task Prepare() => DoAll(_preparation);

    /// <summary>As the queue does it, but without its guards.</summary>
    private async Task DoAll(Work work)
    {
        for (var left = 20; work.IsWaiting && work.FindNext(IsLeftAlone, CancellationToken.None) is { } job; left--)
        {
            Assert.True(left > 0, "It never comes to an end");
            await work.Do(job, CancellationToken.None);
        }
    }
}
