using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.MediaInfo;
using Microsoft.AspNetCore.Http;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Frame;

public sealed class ViewersTests : IDisposable
{
    private const string Home = "192.168.1.20";
    private const string Elsewhere = "192.168.1.30";

    private static readonly (Guid Dad, Guid Kim, Guid Tom) People = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
    private static readonly Guid Title = Guid.NewGuid();

    private readonly Inside _jellyfin = new();
    private readonly Viewers _sut;

    public ViewersTests() => _sut = new(_jellyfin.SessionManager, _jellyfin.Clock);

    public void Dispose() => _jellyfin.Dispose();

    [Fact]
    public void Nobody_is_known_at_first() => Assert.Empty(Find());

    [Fact]
    public void The_sign_in_goes_before_everything_else()
    {
        Ask(People.Dad, new PlaybackInfoResponse { PlaySessionId = "play" });

        Assert.Equal([People.Kim], Find("?PlaySessionId=play", People.Kim));
    }

    [Fact]
    public void A_key_is_nobody()
    {
        Ask(People.Kim);

        Assert.Empty(Find(person: Guid.Empty));
    }

    [Fact]
    public void A_playback_is_that_of_whoever_got_its_number()
    {
        Ask(People.Kim, new PlaybackInfoResponse { PlaySessionId = "play" });
        Ask(People.Dad, new PlaybackInfoResponse { PlaySessionId = "other" });

        Assert.Equal([People.Kim], Find("?PlaySessionId=play", address: Elsewhere));
    }

    // Two who watch the same channel share it, and its numbers.
    [Fact]
    public void A_channel_is_of_everybody_who_has_opened_it()
    {
        var channel = new MediaSourceInfo { LiveStreamId = "opened", Path = "http://10.0.0.2:8096/LiveTv/LiveStreamFiles/abc/stream.ts" };
        Ask(People.Kim, new PlaybackInfoResponse { MediaSources = [channel] });
        Ask(People.Tom, new LiveStreamResponse(channel), Elsewhere);

        Assert.Equal([People.Kim, People.Tom], Find("?LiveStreamId=opened", address: "192.168.1.40"), Same);
        Assert.Equal([People.Kim, People.Tom], Find(channel: "abc", address: "192.168.1.40"), Same);
        Assert.Empty(Find(channel: "xyz", address: "192.168.1.40"));
    }

    [Theory]
    [InlineData(Home, true)]
    [InlineData("::ffff:192.168.1.20", true)]
    [InlineData(Elsewhere, false)]
    public void Without_a_number_it_is_of_whoever_asked_for_this_title_from_there(string address, bool isKnown)
    {
        _jellyfin.Open(People.Dad, "tv", Home);
        Ask(People.Kim);

        Assert.Equal(isKnown ? [People.Kim] : [], Find("?PlaySessionId=unknown", address: address));
    }

    [Fact]
    public void Everybody_counts_who_asked_for_it()
    {
        Ask(People.Kim);
        Ask(People.Dad);

        Assert.Equal([People.Kim, People.Dad], Find(), Same);
    }

    [Fact]
    public void When_nobody_has_asked_it_is_of_everybody_who_is_signed_in_there()
    {
        _jellyfin.Open(People.Dad, "tv", Home);
        _jellyfin.Open(People.Kim, "tv", Home);
        _jellyfin.Open(People.Kim, "phone", Home);
        _jellyfin.Open(People.Tom, "tablet", Elsewhere);
        _jellyfin.Open(Guid.Empty, "key", Home);
        Ask(People.Tom, title: Guid.NewGuid());
        // One that is only opened does not say for which title.
        Ask(People.Tom, title: Guid.Empty);

        Assert.Equal([People.Dad, People.Kim], Find(), Same);
    }

    [Fact]
    public void It_is_forgotten_after_a_day()
    {
        Ask(People.Kim, new PlaybackInfoResponse { PlaySessionId = "play" });

        _jellyfin.Clock.Pass(TimeSpan.FromHours(23));
        Assert.Equal([People.Kim], Find("?PlaySessionId=play"));

        _jellyfin.Clock.Pass(TimeSpan.FromHours(1));
        Assert.Empty(Find("?PlaySessionId=play"));
        Ask(People.Dad);
        Assert.Equal([People.Dad], Find("?PlaySessionId=play"));
    }

    private static bool Same(IEnumerable<Guid> one, IEnumerable<Guid> other) => one.Order().SequenceEqual(other.Order());

    private void Ask(Guid person, object? answer = null, string address = Home, Guid? title = null) =>
        _sut.Note(new(person), title ?? Title, FilmRequest.New(Title, "MediaInfo", "GetPlaybackInfo", address: address).HttpContext, answer);

    private IReadOnlyCollection<Guid> Find(string query = "", Guid? person = null, string address = Home, string? channel = null)
    {
        var request = FilmRequest.New(Title, "Videos", "GetVideoStream", query, person, address: address, channel: channel);
        return _sut.Find(Film.Find(request)!, request.HttpContext);
    }
}
