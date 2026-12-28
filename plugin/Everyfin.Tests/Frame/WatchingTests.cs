using System.Net;
using Jellyfin.Data.Enums;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Hurry;
using Jellyfin.Plugin.Everyfin.Tests.Subtitles;
using MediaBrowser.Model.Session;
using Microsoft.AspNetCore.Http;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Frame;

public sealed class WatchingTests : IDisposable
{
    private static readonly Guid Title = Guid.NewGuid();
    private static readonly TimeSpan Second = TimeSpan.FromSeconds(1);

    private readonly Inside _jellyfin = new();
    private readonly Watching _sut;
    private int _began;

    public WatchingTests()
    {
        _sut = _jellyfin.NewWatching();
        _sut.Began += () => _began++;
    }

    public void Dispose() => _jellyfin.Dispose();

    [Fact]
    public void Nobody_watches_at_first() => Assert.False(_sut.IsSomebody);

    [Fact]
    public void Whoever_plays_a_video_watches()
    {
        _jellyfin.Play();

        Assert.True(_sut.IsSomebody);
        Assert.Equal(1, _began);
    }

    [Fact]
    public void Somebody_with_an_app_open_does_not_watch()
    {
        _jellyfin.Play().NowPlayingItem = null;

        Assert.False(_sut.IsSomebody);
    }

    [Fact]
    public void Music_does_not_count()
    {
        _jellyfin.Play(MediaType.Audio);

        Assert.False(_sut.IsSomebody);
    }

    [Fact]
    public void Whoever_pauses_watches_for_five_minutes_more()
    {
        _jellyfin.Play(pausedAt: _jellyfin.Clock.GetUtcNow());

        _jellyfin.Clock.Pass(_sut.Patience - Second);
        Assert.True(_sut.IsSomebody);

        _jellyfin.Clock.Pass(Second);
        Assert.False(_sut.IsSomebody);
    }

    [Theory]
    [InlineData("Videos", "GetVideoStream")]
    [InlineData("Videos", "GetVideoStreamByContainer")]
    [InlineData("DynamicHls", "GetHlsVideoSegment")]
    [InlineData("DynamicHls", "GetMasterHlsVideoPlaylist")]
    [InlineData("HlsSegment", "GetHlsVideoSegmentLegacy")]
    [InlineData("LiveTv", "GetLiveStreamFile")]
    [InlineData("LiveTv", "GetLiveRecordingFile")]
    [InlineData("Library", "GetDownload")]
    [InlineData("Library", "GetFile")]
    [InlineData("Subtitle", "GetSubtitle")]
    public void Whoever_has_a_film_sent_without_a_word_watches_for_five_minutes_more(string controller, string action)
    {
        _sut.Look(FilmRequest.New(Title, controller, action));

        Assert.True(_sut.IsSomebody);
        Assert.Equal(1, _began);

        _jellyfin.Clock.Pass(_sut.Patience);
        Assert.False(_sut.IsSomebody);
    }

    [Theory]
    [InlineData("Videos", "GetAdditionalPart")]
    [InlineData("Audio", "GetAudioStream")]
    [InlineData("DynamicHls", "GetHlsAudioSegment")]
    [InlineData("HlsSegment", "StopEncodingProcess")]
    [InlineData("LiveTv", "GetChannels")]
    [InlineData("Library", "GetThemeMedia")]
    [InlineData("Subtitle", "SearchRemoteSubtitles")]
    public void Whatever_else_is_asked_for_is_not_watching(string controller, string action)
    {
        var request = FilmRequest.New(Title, controller, action);
        var body = request.HttpContext.Response.Body;

        _sut.Look(request);

        Assert.False(_sut.IsSomebody);
        Assert.Equal(0, _began);
        Assert.Same(body, request.HttpContext.Response.Body);
    }

    [Fact]
    public async Task What_goes_out_later_counts_from_then_on()
    {
        var request = FilmRequest.New(Title, "Videos", "GetVideoStream");
        _sut.Look(request);
        _jellyfin.Clock.Pass(_sut.Patience);

        await request.HttpContext.Response.WriteAsync("more", TestContext.Current.CancellationToken);

        Assert.True(_sut.IsSomebody);
    }

    [Fact]
    public void A_film_in_pieces_begins_once()
    {
        _sut.Look(FilmRequest.New(Title, "DynamicHls", "GetHlsVideoSegment"));
        _sut.Look(FilmRequest.New(Title, "DynamicHls", "GetHlsVideoSegment"));
        Assert.Equal(1, _began);

        _jellyfin.Clock.Pass(_sut.Patience);
        _sut.Look(FilmRequest.New(Title, "DynamicHls", "GetHlsVideoSegment"));
        Assert.Equal(2, _began);
    }

    // By the device in the address, by that of the sign-in, or by the number that the server gave the playback.
    [Theory]
    [InlineData("?deviceId=phone", null)]
    [InlineData("?DeviceId=phone&PlaySessionId=earlier", null)]
    [InlineData("?DeviceId=cast&PlaySessionId=now", null)]
    [InlineData("", "phone")]
    [InlineData("?DeviceId=phone", "sender")]
    public void Whoever_tells_of_the_end_watches_no_more(string query, string? signedIn)
    {
        _sut.Look(FilmRequest.New(Title, "Videos", "GetVideoStream", query, device: signedIn));

        _jellyfin.Stop(Guid.NewGuid(), "phone", "now");
        Assert.True(_sut.IsSomebody);

        _jellyfin.Stop(Title, "phone", "now");
        Assert.False(_sut.IsSomebody);
    }

    // They may do so in private. Nothing says whose the last one is, so it counts for its five minutes.
    [Theory]
    [InlineData("?DeviceId=tablet", null)]
    [InlineData("", "tablet")]
    [InlineData("?DeviceId=tablet&PlaySessionId=other", null)]
    [InlineData("?DeviceId=&PlaySessionId=", "")]
    [InlineData("", null)]
    public void Somebody_else_with_the_same_film_goes_on(string query, string? signedIn)
    {
        _sut.Look(FilmRequest.New(Title, "Videos", "GetVideoStream", "?DeviceId=phone"));
        _sut.Look(FilmRequest.New(Title, "Videos", "GetVideoStream", query, device: signedIn));

        _jellyfin.Stop(Title, "phone");
        Assert.True(_sut.IsSomebody);

        _jellyfin.Clock.Pass(_sut.Patience);
        Assert.False(_sut.IsSomebody);
    }

    [Fact]
    public void Whoever_watches_an_episode_alone_is_known_with_what_comes_next()
    {
        var (kim, next) = (Guid.NewGuid(), Guid.NewGuid());
        Assert.Null(_sut.FindLone());

        var session = _jellyfin.Open(kim, "tv", title: Title, kind: BaseItemKind.Episode);
        LoadOnTv();
        Assert.Equal(new(kim, Title, null, false), _sut.FindLone());

        session.PlayState.SubtitleStreamIndex = 2;
        session.NowPlayingQueue = [new() { Id = Guid.NewGuid() }, new() { Id = Title }, new() { Id = next }];
        Assert.Equal(new(kim, Title, next, true), _sut.FindLone());

        // At its end, and one of something that was played there before.
        session.PlayState.SubtitleStreamIndex = -1;
        foreach (var queue in new[] { new[] { next, Title }, [next, kim] })
        {
            session.NowPlayingQueue = [.. queue.Select(id => new QueueItem { Id = id })];
            Assert.Equal(new(kim, Title, null, false), _sut.FindLone());
        }
    }

    // Somebody has put the same episode into a list twice. An app that does not say which of them plays is taken to be at the first. What plays under
    // a name that is not in there is of another list, which the server does not know.
    [Theory]
    [InlineData("third", true, 3)]
    [InlineData("first", true, 1)]
    [InlineData("", true, 1)]
    [InlineData(null, true, 1)]
    [InlineData("third", false, 1)]
    [InlineData("second", true, null)]
    [InlineData("other", true, null)]
    public void What_comes_next_goes_by_the_entry_that_plays(string? entry, bool haveNames, int? next)
    {
        var queue = new[] { ("first", Title), ("second", Guid.NewGuid()), ("third", Title), ("fourth", Guid.NewGuid()) };
        var session = _jellyfin.Open(Guid.NewGuid(), "tv", title: Title, kind: BaseItemKind.Episode);
        LoadOnTv();
        session.PlaylistItemId = entry;
        session.NowPlayingQueue = [.. queue.Select(one => new QueueItem { PlaylistItemId = haveNames ? one.Item1 : null, Id = one.Item2 })];

        Assert.Equal(next is { } at ? queue[at].Item2 : null, _sut.FindLone()!.Next);
    }

    // A film has none after it, and an app that is only open does not matter.
    [Theory]
    [InlineData(BaseItemKind.Movie, null, false)]
    [InlineData(BaseItemKind.Episode, null, true)]
    [InlineData(BaseItemKind.Episode, BaseItemKind.Movie, false)]
    public void Nobody_is_alone_beside_somebody_who_watches(BaseItemKind first, BaseItemKind? second, bool expected)
    {
        _jellyfin.Open(Guid.NewGuid(), "tv", title: Title, kind: first);
        _jellyfin.Open(Guid.NewGuid(), "phone", title: second is null ? null : Guid.NewGuid(), kind: second ?? BaseItemKind.Movie);
        LoadOnTv();

        Assert.Equal(expected, _sut.FindLone() is not null);
    }

    // What their player loads is theirs, also when it is what comes next. What may be for somebody else is not.
    [Theory]
    [InlineData(true, "?DeviceId=tv", null, true)]
    [InlineData(true, "", "tv", true)]
    [InlineData(true, "", null, true)]
    [InlineData(false, "?DeviceId=tv", null, true)]
    [InlineData(false, "", null, false)]
    [InlineData(true, "?DeviceId=tablet", "tv", false)]
    [InlineData(true, "", "tablet", false)]
    public void Nobody_is_alone_while_something_goes_out_to_somebody_else(bool isSameTitle, string query, string? signedIn, bool expected)
    {
        _jellyfin.Open(Guid.NewGuid(), "tv", title: Title, kind: BaseItemKind.Episode);
        LoadOnTv();

        _sut.Look(FilmRequest.New(isSameTitle ? Title : Guid.NewGuid(), "Videos", "GetVideoStream", query, device: signedIn));

        Assert.Equal(expected, _sut.FindLone() is not null);
        _jellyfin.Clock.Pass(_sut.Patience);
        LoadOnTv();
        Assert.NotNull(_sut.FindLone());
    }

    // It may come to their player from the disk without this server, which cannot tell then whether they have to wait.
    [Fact]
    public void Nobody_is_known_whose_film_does_not_go_out_here()
    {
        _jellyfin.Open(Guid.NewGuid(), "tv", title: Title, kind: BaseItemKind.Episode);
        Assert.Null(_sut.FindLone());

        LoadOnTv();
        Assert.NotNull(_sut.FindLone());

        _jellyfin.Clock.Pass(_sut.Patience);
        Assert.Null(_sut.FindLone());
    }

    // Whoever reads the film from a share themselves may still ask here for its subtitles, or take another one along meanwhile.
    [Theory]
    [InlineData("Subtitle", "GetSubtitle", true)]
    [InlineData("Library", "GetDownload", true)]
    [InlineData("DynamicHls", "GetMasterHlsVideoPlaylist", true)]
    [InlineData("Videos", "GetVideoStream", false)]
    public void What_else_goes_to_their_player_says_nothing_of_their_film(string controller, string action, bool isSameTitle)
    {
        _jellyfin.Open(Guid.NewGuid(), "tv", title: Title, kind: BaseItemKind.Episode);
        void LoadElse() => _sut.Look(FilmRequest.New(isSameTitle ? Title : Guid.NewGuid(), controller, action, "?DeviceId=tv"));

        LoadElse();
        Assert.Null(_sut.FindLone());

        LoadOnTv();
        Assert.NotNull(_sut.FindLone());

        _jellyfin.Clock.Pass(_sut.Patience - Second);
        LoadElse();
        Assert.NotNull(_sut.FindLone());

        _jellyfin.Clock.Pass(Second);
        Assert.Null(_sut.FindLone());
    }

    [Theory]
    [InlineData("GetVideoStream", "GetSubtitle")]
    [InlineData("GetSubtitle", "GetVideoStream")]
    public void A_film_and_its_subtitles_begin_once(string first, string then)
    {
        void Ask(string action) => _sut.Look(FilmRequest.New(Title, action == "GetSubtitle" ? "Subtitle" : "Videos", action, "?DeviceId=tv"));
        Ask(first);
        _jellyfin.Clock.Pass(Second);

        Ask(then);

        Assert.Equal(Second, _sut.SinceBegan);
    }

    [Fact]
    public void It_knows_how_long_nobody_has_pressed_play()
    {
        _jellyfin.Clock.Pass(Second);
        Assert.Equal(Second, _sut.SinceBegan);

        _jellyfin.Play();
        Assert.Equal(TimeSpan.Zero, _sut.SinceBegan);

        _jellyfin.Clock.Pass(Second);
        _sut.Look(FilmRequest.New(Title, "Videos", "GetVideoStream"));
        Assert.Equal(TimeSpan.Zero, _sut.SinceBegan);
    }

    // The server reads for them, and then they take their time with what they have got.
    [Fact]
    public async Task Whoever_watches_waits_for_the_server_but_the_server_waits_for_them_too()
    {
        var request = FilmRequest.New(Title, "Videos", "GetVideoStream");
        request.HttpContext.Response.Body = new Slow(() => _jellyfin.Clock.Pass(TimeSpan.FromMinutes(1)));
        _jellyfin.Clock.Pass(Second);
        Assert.Equal(TimeSpan.Zero, _sut.Waited);

        _sut.Look(request);
        _jellyfin.Clock.Pass(Second);
        Assert.Equal(Second, _sut.Waited);

        await request.Send(100);
        Assert.Equal(Second, _sut.Waited);
        _jellyfin.Clock.Pass(Second);
        Assert.Equal(2 * Second, _sut.Waited);

        request.HttpContext.Response.Body.Write([1, 2]);
        Assert.Equal(2 * Second, _sut.Waited);
        _jellyfin.Clock.Pass(Second);
        await request.End();
        _jellyfin.Clock.Pass(Second);
        Assert.Equal(3 * Second, _sut.Waited);
    }

    [Fact]
    public async Task What_several_wait_for_at_the_same_time_counts_once()
    {
        var (first, second) = (FilmRequest.New(Title, "Videos", "GetVideoStream"), FilmRequest.New(Title, "DynamicHls", "GetHlsVideoSegment"));
        _sut.Look(first);
        _jellyfin.Clock.Pass(Second);
        _sut.Look(second);
        _jellyfin.Clock.Pass(Second);
        await first.End();
        _jellyfin.Clock.Pass(Second);

        Assert.Equal(3 * Second, _sut.Waited);
    }

    // Such as when they close the app in the middle.
    [Fact]
    public async Task Whoever_goes_away_waits_no_more()
    {
        var request = FilmRequest.New(Title, "Videos", "GetVideoStream");
        request.HttpContext.Response.Body = new Slow(() => throw new OperationCanceledException());
        _sut.Look(request);

        await Assert.ThrowsAsync<OperationCanceledException>(() => request.Send(100));
        await request.End();
        _jellyfin.Clock.Pass(Second);

        Assert.Equal(TimeSpan.Zero, _sut.Waited);
    }

    [Fact]
    public void A_channel_has_no_title()
    {
        var request = FilmRequest.New(Title, "LiveTv", "GetLiveStreamFile");
        request.RouteData.Values.Clear();

        _sut.Look(request);

        Assert.True(_sut.IsSomebody);
    }

    [Theory]
    [InlineData("stream", HttpStatusCode.OK, "first second", true)]
    [InlineData("missing", HttpStatusCode.NotFound, """{"why":"gone"}""", true)]
    [InlineData("AdditionalParts", HttpStatusCode.OK, """{"parts":0}""", false)]
    public async Task In_the_plugin_it_sees_what_Jellyfin_sends_and_changes_nothing(string path, HttpStatusCode status, string content, bool isWatching)
    {
        using var jellyfin = new Cinema();
        await using var server = new WebServer([typeof(HurryFeature)], jellyfin: jellyfin);
        await server.InitializeAsync();
        // Its features are there once it has answered this.
        await server.AskAs("administrator", "/everyfin/api/about");

        using var answer = await server.Ask($"/Videos/{Title}/{path}");

        Assert.Equal((status, content), (answer.StatusCode, await answer.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)));
        var (_, says) = await server.AskAs("administrator", "/everyfin/api/hurry/1/watching");
        Assert.Equal(isWatching, (bool)says!["isSomebody"]!);
    }

    private void LoadOnTv() => _sut.Look(FilmRequest.New(Title, "Videos", "GetVideoStream", "?DeviceId=tv"));

    /// <summary>A line to an app that takes its time.</summary>
    private sealed class Slow(Action onWrite) : MemoryStream
    {
        public override void Write(ReadOnlySpan<byte> buffer) => onWrite();

        public override ValueTask WriteAsync(ReadOnlyMemory<byte> buffer, CancellationToken cancellationToken = default)
        {
            onWrite();
            return ValueTask.CompletedTask;
        }
    }
}
