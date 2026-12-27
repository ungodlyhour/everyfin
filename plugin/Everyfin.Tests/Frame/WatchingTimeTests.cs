using Jellyfin.Data.Enums;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Entities.Movies;
using Microsoft.AspNetCore.Mvc;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Frame;

/// <summary>Whose films go out and how much of them, for people whose time is counted.</summary>
public sealed class WatchingTimeTests : IDisposable
{
    private const int Size = 1_000_000;

    private static readonly (Guid Dad, Guid Kim, Guid Tom) People = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
    private static readonly Guid Title = Guid.NewGuid();
    private static readonly TimeSpan Second = TimeSpan.FromSeconds(1);
    private static readonly TimeSpan Length = TimeSpan.FromMinutes(100);

    private readonly Inside _jellyfin = new();
    private readonly Together _together;
    private readonly Watching _sut;
    private readonly HashSet<Guid> _over = [];

    public WatchingTimeTests()
    {
        _jellyfin.Titles[Title] = new Movie { Id = Title, Size = Size, RunTimeTicks = Length.Ticks };
        _together = new(_jellyfin.SessionManager, _jellyfin.Clock);
        _sut = _jellyfin.NewWatching(_together);
        _sut.Counted = new HashSet<Guid> { People.Kim, People.Tom };
        _sut.MayHave = (person, _) => !_over.Contains(person);
    }

    public void Dispose() => _jellyfin.Dispose();

    [Fact]
    public async Task A_part_of_a_file_is_as_long_as_its_share_of_the_film()
    {
        await Look(People.Kim, "Videos", "GetVideoStream", "?static=true").Send(Size / 4);

        Assert.Equal(TimeSpan.Zero, Take(People.Kim));
        _jellyfin.Clock.Pass(Watching.TimeToTell);
        Assert.Equal(Length / 4, Take(People.Kim));
        Assert.Equal(TimeSpan.Zero, Take(People.Kim));
    }

    [Fact]
    public async Task Another_file_of_the_title_has_a_length_and_a_size_of_its_own()
    {
        var version = Guid.NewGuid();
        _jellyfin.Titles[version] = new Movie { Id = version, Size = Size * 2, RunTimeTicks = (Length * 2).Ticks };

        await Look(People.Kim, "Videos", "GetVideoStream", $"?static=true&mediaSourceId={version:N}").Send(Size / 4);

        _jellyfin.Clock.Pass(Watching.TimeToTell);
        Assert.Equal(Length / 4, Take(People.Kim));
    }

    // Its address says how long it is, and nobody gets time by making that up.
    [Theory]
    [InlineData("60000000", 6)]
    [InlineData("-60000000", 0)]
    [InlineData("9223372036854775807", 60)]
    public async Task A_piece_is_as_long_as_its_address_says(string ticks, int seconds)
    {
        var piece = Look(People.Kim, "DynamicHls", "GetHlsVideoSegment", $"?actualSegmentLengthTicks={ticks}");
        await piece.Send(1000);
        await piece.Send(1000);

        _jellyfin.Clock.Pass(Watching.TimeToTell);
        Assert.Equal(TimeSpan.FromSeconds(seconds), Take(People.Kim));
    }

    [Fact]
    public void A_piece_that_never_came_costs_nothing()
    {
        Look(People.Kim, "DynamicHls", "GetHlsVideoSegment", "?actualSegmentLengthTicks=60000000");

        _jellyfin.Clock.Pass(Watching.TimeToTell);
        Assert.Equal(TimeSpan.Zero, Take(People.Kim));
    }

    // Such as a channel.
    [Theory]
    [InlineData("HlsSegment", "GetHlsVideoSegmentLegacy", "")]
    [InlineData("Videos", "GetVideoStream", "?static=true&liveStreamId=opened")]
    [InlineData("Videos", "GetVideoStream", "")]
    public async Task What_has_no_known_length_lasts_as_long_as_it_goes_out(string controller, string action, string query)
    {
        for (var at = 0; at < 20; at++)
        {
            _jellyfin.Clock.Pass(3 * Second);
            await Look(People.Kim, controller, action, query).Send(1000);
            // Whoever plays it in pieces asks for their list each time. It has the number of the playback, and the pieces have not.
            await Look(People.Kim, "DynamicHls", "GetLiveHlsStream", "?PlaySessionId=play").Send(1000);
        }

        // Nobody watches in between.
        _jellyfin.Clock.Pass(TimeSpan.FromMinutes(2));
        await Look(People.Kim, controller, action, query).Send(1000);

        // The first one is where it begins.
        Assert.Equal(57 * Second, Take(People.Kim));
    }

    // Pieces of six seconds, which come now sooner and now later.
    [Theory]
    [InlineData(new[] { 6, 6, 6, 6, 6, 6 }, 6, 36)]
    [InlineData(new[] { 4, 8, 4, 8, 4, 8 }, 8, 34)]
    [InlineData(new[] { 0, 0, 0, 0, 0, 40 }, 36, 6)]
    [InlineData(new[] { 60, 1, 1, 1, 1, 1 }, 31, 11)]
    public async Task What_is_loaded_for_later_is_told_from_what_can_have_been_watched_by_then(int[] pauses, int later, int watched)
    {
        foreach (var pause in pauses.Prepend(0))
        {
            _jellyfin.Clock.Pass(pause * Second);
            await Look(People.Kim, "DynamicHls", "GetHlsVideoSegment", "?actualSegmentLengthTicks=60000000").Send(1);
        }

        var loaded = Assert.Single(_sut.TakeUnreported(People.Kim, []));

        Assert.Equal((later * Second, watched * Second), (loaded.Later, loaded.Watched.Length));
    }

    // Half of the film came at once, which says nothing of the whole hour after that.
    [Fact]
    public async Task What_was_loaded_long_ago_is_no_reason_to_have_watched_since()
    {
        var film = Look(People.Kim, "Videos", "GetVideoStream", "?static=true");
        await film.Send(Size / 2);
        _jellyfin.Clock.Pass(Length / 2);
        for (var minutes = 0; minutes < 12; minutes += 2)
        {
            await film.Send(Size / 50);
            _jellyfin.Clock.Pass(Second);
        }

        var loaded = Assert.Single(_sut.TakeUnreported(People.Kim, []));

        Assert.Equal((TimeSpan.FromMinutes(62), TimeSpan.FromMinutes(10) + (5 * Second)), (loaded.Length, loaded.Watched.Length));
    }

    [Fact]
    public async Task What_a_player_tells_of_is_not_counted_a_second_time()
    {
        var film = Look(People.Kim, "Videos", "GetVideoStream", "?static=true");
        await film.Send(Size / 4);
        var player = _jellyfin.Open(People.Kim, "phone", title: Title);
        Assert.Equal(TimeSpan.Zero, Take(People.Kim));

        // It says no more, and goes on.
        player.NowPlayingItem = null;
        _jellyfin.Clock.Pass(10 * Second);
        await film.Send(Size / 4);
        _jellyfin.Clock.Pass(Watching.TimeToTell);
        Assert.Equal(Length / 4, Take(People.Kim));
    }

    // A player may load minutes of a film within its last second.
    [Fact]
    public async Task What_comes_just_before_a_player_stops_is_not_counted()
    {
        var film = Look(People.Kim, "Videos", "GetVideoStream", "?static=true");
        var player = _jellyfin.Open(People.Kim, "phone", title: Title);
        Take(People.Kim);
        _jellyfin.Clock.Pass(Second);
        await film.Send(Size / 4);
        player.NowPlayingItem = null;

        _jellyfin.Clock.Pass(Watching.TimeToTell);
        Assert.Equal(TimeSpan.Zero, Take(People.Kim));
    }

    // Both have the same film, and only what goes to the television is of the player that tells of it.
    [Theory]
    [InlineData("?static=true&deviceId=phone", null, true)]
    [InlineData("?static=true", "phone", true)]
    [InlineData("?static=true&deviceId=tv", null, false)]
    [InlineData("?static=true", null, false)]
    public async Task A_paused_player_hides_nothing_that_goes_to_another_device(string query, string? signedIn, bool isCounted)
    {
        var tv = _jellyfin.Open(People.Kim, "tv", title: Title);
        _jellyfin.Report(tv, isPaused: true);
        var film = Look(People.Kim, "Videos", "GetVideoStream", query, signedIn);
        await film.Send(Size / 4);
        _jellyfin.Clock.Pass(Watching.TimeToTell);

        Assert.Equal(isCounted ? Length / 4 : TimeSpan.Zero, Take(People.Kim));

        _jellyfin.Clock.Pass(_sut.Patience);
        await film.Send(1);
        Assert.Equal(!isCounted, _sut.IsAlive(Assert.Single(_sut.FindPlayers(People.Kim))));
    }

    // Jellyfin's page for a Chromecast has the sign-in of the phone, and tells of the film as a device of its own.
    [Theory]
    [InlineData("?static=true", "phone", false)]
    [InlineData("?static=true&deviceId=phone", null, true)]
    public async Task What_goes_out_with_the_sign_in_of_another_device_is_of_the_player_that_plays_it(string query, string? signedIn, bool isCounted)
    {
        _jellyfin.Open(People.Kim, "chromecast", title: Title);
        await Look(People.Kim, "Videos", "GetVideoStream", query, signedIn).Send(Size / 4);
        _jellyfin.Clock.Pass(Watching.TimeToTell);

        Assert.Equal(isCounted ? Length / 4 : TimeSpan.Zero, Take(People.Kim));
    }

    // The next episode is loaded while the last one plays.
    [Theory]
    [InlineData("phone", true)]
    [InlineData("tablet", false)]
    public async Task What_a_player_loads_ahead_is_not_counted(string device, bool isAhead)
    {
        await Look(People.Kim, "Videos", "GetVideoStream", $"?static=true&deviceId={device}").Send(Size / 4);
        _jellyfin.Clock.Pass(Watching.TimeToTell);
        _jellyfin.Open(People.Kim, "phone", title: Guid.NewGuid());

        Assert.Equal(isAhead ? TimeSpan.Zero : Length / 4, Take(People.Kim));
    }

    [Fact]
    public async Task A_player_that_was_switched_off_tells_of_nothing()
    {
        _jellyfin.Open(People.Kim, "tv", title: Title);
        _jellyfin.Clock.Pass(_sut.Patience);
        Assert.False(_sut.IsAlive(Assert.Single(_sut.FindPlayers(People.Kim))));

        // This one says nothing, but goes on.
        await Look(People.Kim, "Videos", "GetVideoStream", "?static=true").Send(1000);
        Assert.True(_sut.IsAlive(Assert.Single(_sut.FindPlayers(People.Kim))));
    }

    [Fact]
    public async Task An_app_may_load_a_film_and_say_nothing_of_it()
    {
        _jellyfin.Open(People.Kim, "phone");
        var tablet = _jellyfin.Open(People.Kim, "tablet");
        await Look(People.Kim, "Videos", "GetVideoStream", "?static=true&deviceId=tablet").Send(1000);
        Assert.Equal([false, true], _sut.FindPlayers(People.Kim).Select(player => player.IsSilent));

        tablet.NowPlayingItem = new() { Id = Title, MediaType = MediaType.Video };
        Assert.Equal([false, false], _sut.FindPlayers(People.Kim).Select(player => player.IsSilent));

        // Music comes after the film, and goes on.
        tablet.NowPlayingItem = new() { Id = Guid.NewGuid(), MediaType = MediaType.Audio };
        Assert.Equal([false, false], _sut.FindPlayers(People.Kim).Select(player => player.IsSilent));

        tablet.NowPlayingItem = null;
        Assert.Equal([false, true], _sut.FindPlayers(People.Kim).Select(player => player.IsSilent));
        _jellyfin.Clock.Pass(_sut.Patience);
        Assert.Equal([false, false], _sut.FindPlayers(People.Kim).Select(player => player.IsSilent));
    }

    [Fact]
    public async Task Nobody_pays_for_what_may_be_of_somebody_else()
    {
        _jellyfin.Open(People.Kim, "tv");
        _jellyfin.Open(People.Tom, "tv");
        await Look(null, "Videos", "GetVideoStream", "?static=true").Send(Size / 4);

        _jellyfin.Clock.Pass(Watching.TimeToTell);
        Assert.Equal((TimeSpan.Zero, TimeSpan.Zero), (Take(People.Kim), Take(People.Tom)));
    }

    [Fact]
    public async Task What_was_loaded_at_once_still_counts_when_nothing_more_comes()
    {
        var film = Look(People.Kim, "Videos", "GetVideoStream", "?static=true");
        await film.Send(Size);
        await film.End();
        _sut.Patience = Second;
        _jellyfin.Clock.Pass(2 * Second);
        _sut.CutWhatIsOver();

        _jellyfin.Clock.Pass(Watching.TimeToTell);
        Assert.Equal(Length, Take(People.Kim));
    }

    [Theory]
    [InlineData("Videos", "GetVideoStream", 403)]
    [InlineData("DynamicHls", "GetHlsVideoSegment", 403)]
    [InlineData("HlsSegment", "GetHlsVideoSegmentLegacy", 403)]
    [InlineData("Library", "GetDownload", 403)]
    [InlineData("DynamicHls", "GetMasterHlsVideoPlaylist", 403)]
    [InlineData("Subtitle", "GetSubtitle", null)]
    [InlineData("Audio", "GetAudioStream", null)]
    public void Whoever_may_have_no_more_is_refused(string controller, string action, int? status)
    {
        _over.Add(People.Kim);

        var request = Look(People.Kim, controller, action);

        Assert.Equal(status, (request.Result as StatusCodeResult)?.StatusCode);
        Assert.Equal(controller == "Subtitle", _sut.IsSomebody);
    }

    [Fact]
    public void Nobody_else_is_refused_because_of_them()
    {
        _over.Add(People.Kim);
        Assert.Null(Look(People.Dad, "Videos", "GetVideoStream").Result);
        Assert.Null(Look(Guid.Empty, "Videos", "GetVideoStream").Result);
        Assert.Null(Look(null, "Videos", "GetVideoStream").Result);

        _jellyfin.Open(People.Kim, "tv");
        _jellyfin.Open(People.Dad, "tv");
        Assert.Null(Look(null, "Videos", "GetVideoStream").Result);

        _jellyfin.Sessions.RemoveAt(1);
        _jellyfin.Open(People.Tom, "tv");
        Assert.Null(Look(null, "Videos", "GetVideoStream").Result);

        _over.Add(People.Tom);
        Assert.NotNull(Look(null, "Videos", "GetVideoStream").Result);
    }

    // Jellyfin's ffmpeg reads a channel by the address of the server, whoever watches it.
    [Theory]
    [InlineData("127.0.0.1", null)]
    [InlineData("192.168.1.2", null)]
    [InlineData("192.168.1.20", 403)]
    public void The_server_itself_is_never_refused_a_channel(string address, int? status)
    {
        _over.Add(People.Kim);
        _jellyfin.Open(People.Kim, "browser", address);
        var request = FilmRequest.New(Guid.Empty, "LiveTv", "GetLiveStreamFile", address: address, channel: "abc");

        _sut.Look(request);

        Assert.Equal(status, (request.Result as StatusCodeResult)?.StatusCode);
    }

    [Fact]
    public void What_still_goes_out_is_cut_when_a_player_does_not_stop()
    {
        var (film, other) = (Look(People.Kim, "Videos", "GetVideoStream"), Look(People.Dad, "Videos", "GetVideoStream"));
        _over.Add(People.Kim);
        _sut.CutWhatIsOver();

        _jellyfin.Clock.Pass(Watching.TimeToStop - Second);
        _sut.CutWhatIsOver();
        Assert.False(film.IsCut());

        _jellyfin.Clock.Pass(Second);
        _sut.CutWhatIsOver();
        Assert.Equal((true, false), (film.IsCut(), other.IsCut()));
    }

    [Fact]
    public void Nothing_is_cut_when_there_is_more_time_again()
    {
        var film = Look(People.Kim, "Videos", "GetVideoStream");
        _over.Add(People.Kim);
        _sut.CutWhatIsOver();
        _jellyfin.Clock.Pass(Watching.TimeToStop);
        _over.Clear();
        _sut.CutWhatIsOver();
        _over.Add(People.Kim);
        _sut.CutWhatIsOver();

        Assert.False(film.IsCut());
    }

    // Afterwards the server uses the same object for the request of somebody else.
    [Fact]
    public async Task A_request_that_is_over_is_not_cut()
    {
        var film = Look(People.Kim, "Videos", "GetVideoStream");
        await film.End();
        _over.Add(People.Kim);
        _sut.CutWhatIsOver();
        _jellyfin.Clock.Pass(Watching.TimeToStop);
        _sut.CutWhatIsOver();

        Assert.False(film.IsCut());
    }

    [Theory]
    [InlineData("Library", "GetDownload", "", true)]
    [InlineData("Library", "GetFile", "", true)]
    // As the app numbers a copy that it has made, and as Jellyfin numbers a playback.
    [InlineData("DynamicHls", "GetHlsVideoSegment", "?DeviceId=phone&PlaySessionId=phone-1798400978093-1", true)]
    [InlineData("DynamicHls", "GetHlsVideoSegment", "?DeviceId=phone&PlaySessionId=phone-one", false)]
    [InlineData("DynamicHls", "GetHlsVideoSegment", "?DeviceId=phone&PlaySessionId=3b98a17dfde741ec8434aa10981ec03e", false)]
    [InlineData("Videos", "GetVideoStream", "?static=true", false)]
    public void What_somebody_takes_along_is_told_from_what_they_watch(string controller, string action, string query, bool isDownload) =>
        Assert.Equal(isDownload, Film.Find(FilmRequest.New(Title, controller, action, query))!.IsDownload);

    [Fact]
    public void An_app_says_what_it_plays()
    {
        var film = _jellyfin.Open(People.Kim, "tv", title: Title);
        _jellyfin.Report(film, TimeSpan.FromMinutes(10), isPaused: true);
        var episode = _jellyfin.Open(People.Kim, "phone", title: Guid.NewGuid(), kind: BaseItemKind.Episode);
        _jellyfin.Report(episode, TimeSpan.FromMinutes(95));
        _jellyfin.Open(People.Kim, "tablet");
        _jellyfin.Open(People.Kim, "radio", title: Guid.NewGuid()).NowPlayingItem.MediaType = MediaType.Audio;
        _jellyfin.Open(People.Dad, "laptop", title: Title);

        var found = _sut.FindPlayers(People.Kim).Select(player => (player.Id, player.Title, player.IsPaused, player.Rest));

        Assert.Equal(
            [("tv", Title, true, null), ("phone", episode.NowPlayingItem.Id, false, TimeSpan.FromMinutes(5)), ("tablet", null, false, null), ("radio", null, false, (TimeSpan?)null)],
            found);
    }

    // "Pick for us" has said who sits there.
    [Fact]
    public async Task The_player_of_somebody_else_plays_for_whoever_watches_with_them()
    {
        var tv = _jellyfin.Open(People.Dad, "tv", title: Title);
        _together.Add("evening", "tv", People.Dad, new Dictionary<Guid, TimeSpan?> { [Title] = null }, [People.Kim]);
        _jellyfin.Open(People.Kim, "phone");

        Assert.Equal([("tv", Title, false), ("phone", null, true)], _sut.FindPlayers(People.Kim).Select(player => (player.Id, player.Title, player.IsTheirs)));
        Assert.Empty(_sut.FindPlayers(People.Tom));

        // What goes to their own phone meanwhile is a film of its own.
        await Look(People.Kim, "Videos", "GetVideoStream", "?static=true&deviceId=phone").Send(Size / 4);
        _jellyfin.Clock.Pass(Watching.TimeToTell);
        Assert.Equal(Length / 4, Take(People.Kim));

        tv.NowPlayingItem.Id = Guid.NewGuid();
        Assert.Equal("phone", Assert.Single(_sut.FindPlayers(People.Kim)).Id);
    }

    private TimeSpan Take(Guid person) => TimeSpan.FromTicks(_sut.TakeUnreported(person, _sut.FindPlayers(person)).Sum(loaded => loaded.Length.Ticks));

    private Microsoft.AspNetCore.Mvc.Filters.ResourceExecutingContext Look(Guid? person, string controller, string action, string query = "", string? device = null)
    {
        var request = FilmRequest.New(Title, controller, action, query, person, device);
        _sut.Look(request);
        return request;
    }
}
