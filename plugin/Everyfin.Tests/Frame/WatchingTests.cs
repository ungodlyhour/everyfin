using System.Net;
using System.Security.Claims;
using Jellyfin.Data.Enums;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Hurry;
using Jellyfin.Plugin.Everyfin.Tests.Subtitles;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Abstractions;
using Microsoft.AspNetCore.Mvc.Controllers;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.AspNetCore.Routing;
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
        _sut = new(_jellyfin.SessionManager, _jellyfin.Clock);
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
        _sut.Look(NewRequest(controller, action));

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
        var request = NewRequest(controller, action);
        var body = request.HttpContext.Response.Body;

        _sut.Look(request);

        Assert.False(_sut.IsSomebody);
        Assert.Equal(0, _began);
        Assert.Same(body, request.HttpContext.Response.Body);
    }

    [Fact]
    public async Task What_goes_out_later_counts_from_then_on()
    {
        var request = NewRequest("Videos", "GetVideoStream");
        _sut.Look(request);
        _jellyfin.Clock.Pass(_sut.Patience);

        await request.HttpContext.Response.WriteAsync("more", TestContext.Current.CancellationToken);

        Assert.True(_sut.IsSomebody);
    }

    [Fact]
    public void A_film_in_pieces_begins_once()
    {
        _sut.Look(NewRequest("DynamicHls", "GetHlsVideoSegment"));
        _sut.Look(NewRequest("DynamicHls", "GetHlsVideoSegment"));
        Assert.Equal(1, _began);

        _jellyfin.Clock.Pass(_sut.Patience);
        _sut.Look(NewRequest("DynamicHls", "GetHlsVideoSegment"));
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
        _sut.Look(NewRequest("Videos", "GetVideoStream", query, signedIn));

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
        _sut.Look(NewRequest("Videos", "GetVideoStream", "?DeviceId=phone"));
        _sut.Look(NewRequest("Videos", "GetVideoStream", query, signedIn));

        _jellyfin.Stop(Title, "phone");
        Assert.True(_sut.IsSomebody);

        _jellyfin.Clock.Pass(_sut.Patience);
        Assert.False(_sut.IsSomebody);
    }

    [Fact]
    public void A_channel_has_no_title()
    {
        var request = NewRequest("LiveTv", "GetLiveStreamFile");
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

    private static ResourceExecutingContext NewRequest(string controller, string action, string query = "", string? device = null)
    {
        var route = new RouteData();
        route.Values["itemId"] = Title.ToString("N");
        var about = new ControllerActionDescriptor { ControllerName = controller, ActionName = action };
        var http = new DefaultHttpContext();
        http.Request.QueryString = new(query);
        if (device is not null)
        {
            http.User = new(new ClaimsIdentity([new("Jellyfin-DeviceId", device)]));
        }

        return new(new ActionContext(http, route, about), Array.Empty<IFilterMetadata>(), []);
    }
}
