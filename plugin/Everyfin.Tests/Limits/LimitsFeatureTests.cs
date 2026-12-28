using System.Net;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Data;
using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Hurry;
using Jellyfin.Plugin.Everyfin.Limits;
using Jellyfin.Plugin.Everyfin.Tests.Subtitles;
using MediaBrowser.Controller.Entities.Audio;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Session;
using MediaBrowser.Model.Dlna;
using MediaBrowser.Model.MediaInfo;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.Extensions.Logging;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Limits;

public sealed class LimitsFeatureTests : IDisposable
{
    private const string Berlin = "Europe/Berlin";
    private const string Over = "That's it for today. You can go on tomorrow.";
    private const string Stop = "Stop";

    private static readonly Guid Title = Guid.NewGuid();
    private static readonly Guid Song = Guid.NewGuid();
    private static readonly TimeSpan Second = TimeSpan.FromSeconds(1);
    private static readonly TimeSpan Minute = TimeSpan.FromMinutes(1);

    private readonly Inside _jellyfin = new();
    private readonly Dictionary<Guid, User> _accounts = [];
    private readonly ServerLog _log = new();
    private readonly Guid _dad;
    private readonly Guid _kim;
    private readonly Guid _tom;
    private readonly TimeLeft _left = new();
    private Together _together = null!;
    private Watching _watching = null!;
    private Keeper _keeper = null!;
    private LimitsFeature _sut;

    public LimitsFeatureTests()
    {
        _dad = AddAccount("Dad", isAdministrator: true);
        _tom = AddAccount("tom");
        _kim = AddAccount("Kim");
        _jellyfin.Titles[Title] = new Movie { Id = Title, Size = 1000, RunTimeTicks = (100 * Minute).Ticks };
        _jellyfin.Titles[Song] = new Audio { Id = Song };
        _sut = NewSut();
    }

    public void Dispose()
    {
        _log.Dispose();
        _jellyfin.Dispose();
    }

    [Fact]
    public async Task It_is_off_until_an_administrator_sets_a_time()
    {
        Assert.Equal(("""{"on":false,"minutes":null,"people":null,"away":null}""", """{"on":false,"minutes":null,"people":0,"away":null}""", null), (Describe(_kim), Describe(_dad), _sut.GetState()));
        Assert.Empty(_watching.Counted);
        Assert.Null(Ask(_kim).After);

        Assert.Null(await Save((_kim, 120)));

        Assert.Equal("""{"on":true,"minutes":120,"people":null,"away":false}""", Describe(_kim));
        Assert.Equal("""{"on":true,"minutes":null,"people":1,"away":null}""", Describe(_dad));
        Assert.Equal("""{"on":false,"minutes":null,"people":null,"away":null}""", Describe(_tom));
        Assert.Equal([_kim], _watching.Counted);
    }

    [Theory]
    [InlineData(-1, Berlin, "A day has between 0 and 1440 minutes. Leave it empty for no limit.")]
    [InlineData(1441, Berlin, "A day has between 0 and 1440 minutes. Leave it empty for no limit.")]
    [InlineData(60, "Berlin", "This is no time zone. One looks like this: Europe/Berlin")]
    [InlineData(60, " ", "This is no time zone. One looks like this: Europe/Berlin")]
    [InlineData(60, $" {Berlin} ", null)]
    [InlineData(null, "", null)]
    public async Task What_makes_no_sense_is_not_saved(int? minutes, string zone, string? problem)
    {
        Assert.Equal(problem, await Save(zone, (_kim, minutes)));

        Assert.Equal(problem is null && minutes is not null, _keeper.IsNeeded);
    }

    [Fact]
    public async Task What_was_set_is_there_after_a_restart()
    {
        await Save((_kim, 120));

        _sut = NewSut();

        Assert.Equal("""{"on":true,"minutes":120,"people":null,"away":false}""", Describe(_kim));
        Assert.Equal(
            $$"""{"zone":"Europe/Berlin","people":[{"id":"{{_kim}}","name":"Kim","minutes":120,"days":null,"rev":"120","extra":0,"device":null,"devices":[],"previousUntil":null},{"id":"{{_tom}}","name":"tom","minutes":null,"days":null,"rev":"","extra":0,"device":null,"devices":[],"previousUntil":null}]}""",
            JsonSerializer.Serialize(_sut.GetSettings(), JsonSerializerOptions.Web));
    }

    [Fact]
    public async Task Administrators_and_people_who_are_gone_have_no_limit()
    {
        Assert.Null(await Save((_dad, 60), (Guid.NewGuid(), 60)));
        Assert.False(_keeper.IsNeeded);

        await Save((_kim, 60), (_tom, 60));
        _accounts[_kim].SetPermission(PermissionKind.IsAdministrator, true);
        Look(Minute);

        Assert.Equal(("""{"on":true,"minutes":null,"people":1,"away":null}""", """{"on":true,"minutes":60,"people":null,"away":false}"""), (Describe(_kim), Describe(_tom)));
    }

    [Fact]
    public async Task The_page_says_how_much_was_watched()
    {
        await Save((_kim, 120), (_tom, 60));
        Watch(_tom, 60 * Minute);
        Watch(_kim, 45 * Minute);

        Assert.Equal("Watched today: Kim 45 of 120 minutes, tom 60 of 60 minutes.", _sut.GetState());
    }

    // As an app reads them, which has the same examples in its tests.
    [Fact]
    public async Task Somebody_hears_how_they_stand()
    {
        Assert.Equal(ReadExample("limits/me-off"), GetStanding(_kim));

        await Save((_kim, 120));
        Watch(_kim, 72 * Minute);
        Assert.Equal(ReadExample("limits/me"), GetStanding(_kim));

        Watch(_kim, 48 * Minute, kind: BaseItemKind.Episode, at: 95 * Minute);
        Assert.Equal(ReadExample("limits/me-finishing"), GetStanding(_kim));

        Watch(_kim, 6 * Minute);
        Assert.Equal(ReadExample("limits/me-over"), GetStanding(_kim));
        Assert.Equal(ReadExample("limits/me-off"), GetStanding(_dad));
    }

    [Theory]
    [InlineData("with-a-limit", false)]
    [InlineData("with-limits-for-others", true)]
    public async Task An_app_hears_what_the_examples_say(string example, bool isAdministrator)
    {
        await Save((_kim, 120));

        var said = _sut.Describe(new(isAdministrator ? _dad : _kim));

        said["v"] = new JsonArray(1);
        Assert.Equal(JsonNode.Parse(ReadExample($"about/{example}"))!["features"]!["limits"]!.ToJsonString(), said.ToJsonString());
    }

    [Fact]
    public async Task Whoever_watches_is_told_that_little_is_left()
    {
        await Save((_kim, 60));
        _jellyfin.Open(_kim, "phone");

        Watch(_kim, 50 * Minute, app: "tv");
        Assert.Equal([("tv", "10 minutes left today.")], _jellyfin.Sent);
        Watch(_kim, 9 * Minute, app: "tv");
        Assert.Equal(("tv", "1 minute left today."), _jellyfin.Sent[^1]);
        Assert.Equal(2, _jellyfin.Sent.Count);
    }

    [Fact]
    public async Task Every_app_of_theirs_is_told_to_stop_when_the_time_is_over()
    {
        await Save((_kim, 1), (_tom, 60));
        var (tablet, others) = (_jellyfin.Open(_kim, "tablet", title: Title), _jellyfin.Open(_tom, "laptop", title: Title));
        _jellyfin.Report(tablet, isPaused: true);
        _jellyfin.Open(_kim, "phone");

        Watch(_kim, 59 * Second, app: "tv");
        _jellyfin.Sent.Clear();
        Watch(_kim, Second, app: "tv");

        Assert.Equal([("tablet", Over), ("tv", Over), ("tablet", Stop), ("tv", Stop)], _jellyfin.Sent);
        Assert.NotNull(others.NowPlayingItem);
    }

    [Fact]
    public async Task One_that_goes_on_is_told_again_every_ten_seconds()
    {
        await Save((_kim, 1));
        Watch(_kim, Minute, app: "tv");
        _jellyfin.Sent.Clear();

        Watch(_kim, 9 * Second, app: "tv");
        Assert.Empty(_jellyfin.Sent);
        Watch(_kim, 11 * Second, app: "tv");
        Assert.Equal([("tv", Stop), ("tv", Stop)], _jellyfin.Sent);
    }

    [Theory]
    [InlineData(true, false)]
    [InlineData(false, true)]
    [InlineData(true, true)]
    public async Task Forty_minutes_still_cost_forty_when_the_server_clock_goes_back(bool player, bool tablet)
    {
        await Save((_kim, 120));
        Choose(_kim, "tablet");
        var devices = new AwayDevices(new Kept(_jellyfin.Paths), _jellyfin.DeviceManager);
        var plan = _keeper.Report(_kim, "tablet", new([], null), devices)!;

        void Pass(TimeSpan time)
        {
            if (player)
            {
                Watch(_kim, time, app: "tablet");
            }
            else
            {
                Look(time);
            }
        }

        Pass(30 * Minute);
        _jellyfin.Clock.PutBack = 30 * Minute;
        Pass(10 * Minute);
        if (tablet)
        {
            var report = new AwayReport([new(plan.Now, plan.Now + 40 * Minute)], plan.Until);
            _keeper.Report(_kim, "tablet", report, devices);
            _keeper.Report(_kim, "tablet", report, devices);
        }

        Assert.Equal(40 * Minute, _keeper.Find(_kim)!.Used);
    }

    [Fact]
    public async Task An_episode_that_is_nearly_over_goes_on()
    {
        await Save((_kim, 1));
        _jellyfin.Sent.Clear();

        Watch(_kim, Minute, app: "tv", kind: BaseItemKind.Episode, at: 95 * Minute);

        Assert.Equal(("tv", "That's it for today. This episode may finish."), _jellyfin.Sent[^1]);
        Assert.Null(Ask(_kim, app: "tv").Result);
        Assert.NotNull(Ask(_kim, title: Guid.NewGuid(), app: "tv").Result);
        Assert.DoesNotContain(("tv", Stop), _jellyfin.Sent);
    }

    [Fact]
    public async Task An_episode_finishes_only_where_it_plays()
    {
        await Save((_kim, 1));
        var phone = _jellyfin.Open(_kim, "phone", title: Title);
        _jellyfin.Report(phone, isPaused: true);

        Watch(_kim, Minute, app: "tv", kind: BaseItemKind.Episode, at: 95 * Minute);

        Assert.Contains(("phone", Stop), _jellyfin.Sent);
        Assert.NotNull(Ask(_kim).Result);
        Assert.Equal((403, null), (Load("?static=true&deviceId=phone"), Load("?static=true&deviceId=tv")));
        // Some apps do not say which device it is for. A Chromecast has the sign-in of the phone.
        Assert.Equal((null, null), (Load("?static=true"), Load("?static=true", "phone")));

        int? Load(string query, string? signedIn = null)
        {
            var film = NewRequest(_kim, "Videos", "GetVideoStream", query, device: signedIn);
            _watching.Look(film);
            return (film.Result as StatusCodeResult)?.StatusCode;
        }
    }

    // That one is of whoever plays it.
    [Fact]
    public async Task Nobody_begins_an_episode_that_finishes_for_somebody_else()
    {
        await Save((_kim, 1));
        _together.Add("evening", "tv", _dad, new Dictionary<Guid, TimeSpan?> { [Title] = null }, [_kim]);
        var tv = _jellyfin.Open(_dad, "tv", title: Title, kind: BaseItemKind.Episode);
        for (var second = 0; second < 60; second++)
        {
            _jellyfin.Report(tv, 95 * Minute);
            Look(Second);
        }

        Assert.NotNull(Ask(_kim).Result);
        Assert.NotNull(Ask(_kim, app: "tv").Result);
    }

    [Fact]
    public async Task Two_devices_at_once_cost_no_more_when_one_says_nothing()
    {
        await Save((_kim, 60));
        var tv = _jellyfin.Open(_kim, "tv", title: Guid.NewGuid());
        var film = NewRequest(_kim, "Videos", "GetVideoStream", "?static=true", device: "phone");
        _watching.Look(film);
        for (var at = 0; at < 100; at++)
        {
            // As much as somebody watches.
            await film.Send(1);
            for (var second = 0; second < 6; second++)
            {
                _jellyfin.Report(tv);
                Look(Second);
            }
        }

        // The first part lay ahead.
        Assert.Equal((50 * Minute) - (6 * Second), _keeper.Find(_kim)!.Left);
    }

    // Only once, because from then on it may play music, of which the server hears no more either.
    [Fact]
    public async Task Whoever_watches_without_a_word_is_told_everywhere_and_that_app_to_stop()
    {
        await Save((_kim, 100));
        _jellyfin.Open(_kim, "phone");
        _jellyfin.Open(_kim, "tv");
        var film = NewRequest(_kim, "Videos", "GetVideoStream", "?static=true", device: "tv");
        _watching.Look(film);
        await film.Send(1000);

        Look(Watching.TimeToTell);

        Assert.Equal([("phone", Over), ("tv", Over), ("tv", Stop)], _jellyfin.Sent);
        Look(2 * Watching.TimeToStop);
        Assert.Equal(3, _jellyfin.Sent.Count);
        Assert.True(film.IsCut());
    }

    [Fact]
    public async Task Nothing_begins_once_the_time_is_over()
    {
        await Save((_kim, 1));
        Watch(_kim, Minute, app: "tv");

        var said = Assert.IsType<PlaybackInfoResponse>(Assert.IsType<ObjectResult>(Ask(_kim).Result).Value);
        Assert.Equal((PlaybackErrorCode.NotAllowed, 0), (said.ErrorCode, said.MediaSources.Count));
        Assert.Equal(403, Assert.IsType<StatusCodeResult>(Ask(_kim, "OpenLiveStream").Result).StatusCode);
        // Some apps say only in the content which channel it is.
        Assert.Equal(403, Assert.IsType<StatusCodeResult>(Ask(_kim, "OpenLiveStream", Guid.Empty).Result).StatusCode);
        Assert.Null(Ask(_dad).Result);
        Assert.Null(Ask(_tom).Result);
        Assert.Null(Ask(null).Result);
    }

    [Theory]
    [InlineData("GetPlaybackInfo")]
    [InlineData("OpenLiveStream")]
    public async Task Music_goes_on(string action)
    {
        await Save((_kim, 1));
        Watch(_kim, Minute);

        Assert.Null(Ask(_kim, action, Song).Result);
    }

    // An app asks also when somebody only looks at a title.
    [Fact]
    public async Task They_hear_why_but_not_each_time()
    {
        await Save((_kim, 1));
        Watch(_kim, Minute, app: "tv");
        _jellyfin.Open(_kim, "phone");
        _jellyfin.Sent.Clear();

        Ask(_kim, app: "phone");
        Ask(_kim, app: "phone");
        Ask(_kim, app: "tv");
        Assert.Equal([("phone", Over)], _jellyfin.Sent);

        Look(10 * Minute);
        _jellyfin.Sent.Clear();
        Ask(_kim, app: "phone");
        Assert.Equal([("phone", Over)], _jellyfin.Sent);
    }

    [Fact]
    public async Task Whoever_has_a_limit_cannot_download_a_film()
    {
        await Save((_kim, 60));

        Assert.Equal(403, Load(_kim, "GetDownload", Title));
        Assert.Equal(403, Load(_kim, "GetFile", Title));
        Assert.Null(Load(_kim, "GetDownload", Song));
        Assert.Null(Load(_kim, "GetDownload", Guid.NewGuid()));
        Assert.Null(Load(_tom, "GetDownload", Title));
        Assert.Null(Load(_dad, "GetDownload", Title));
    }

    [Theory]
    [InlineData("Library", "GetDownload", "")]
    [InlineData("Library", "GetFile", "")]
    [InlineData("DynamicHls", "GetHlsVideoSegment", "?DeviceId=tablet-copies&PlaySessionId=tablet-copies-1-1&ActualSegmentLengthTicks=600000000")]
    [InlineData("DynamicHls", "GetMasterHlsVideoPlaylist", "?DeviceId=tablet&everyfinCopy=true")]
    public async Task They_take_films_along_on_one_device_alone_at_any_hour(string controller, string action, string query)
    {
        var (tablet, phone, tom) = (_jellyfin.SignIn(_kim, "tablet"), _jellyfin.SignIn(_kim, "phone"), _jellyfin.SignIn(_tom, "tablet"));
        await Save((_kim, 1), (_tom, 1));
        Watch(_kim, Minute);
        Assert.Equal(403, Load(_kim, "tablet", tablet));

        Choose(_kim, "tablet");

        Assert.Null(Load(_kim, "tablet", tablet));
        Assert.Equal(403, Load(_kim, "phone", phone));
        // One that says that it is the tablet, and one that does not say who it is.
        Assert.Equal(403, Load(_kim, "tablet", phone));
        Assert.Equal(403, Load(_kim, "tablet", null));
        // Somebody else on the same tablet.
        Assert.Equal(403, Load(_tom, "tablet", tom));

        // They watch it later, and the server hears then how long.
        Look(Minute);
        Assert.Equal(Minute, _keeper.Find(_kim)!.Used);

        int? Load(Guid person, string device, string? token)
        {
            var request = FilmRequest.New(Title, controller, action, query, person, device, token: token);
            _watching.Look(request);
            request.Send(1000).GetAwaiter().GetResult();
            return (request.Result as StatusCodeResult)?.StatusCode;
        }
    }

    // The app asks how the server would convert it, as it does before it plays one.
    [Fact]
    public async Task What_is_asked_for_a_copy_is_answered_at_any_hour()
    {
        var token = _jellyfin.SignIn(_kim, "tablet");
        await Save((_kim, 1));
        Choose(_kim, "tablet");
        Watch(_kim, Minute);

        Assert.True(IsRefused("tablet", token, ""));
        Assert.True(IsRefused("tablet", token, "?everyfinCopy=false"));
        Assert.False(IsRefused("tablet", token, "?everyfinCopy=true"));
        Assert.True(IsRefused("phone", _jellyfin.SignIn(_kim, "phone"), "?everyfinCopy=true"));
        Assert.True(IsRefused("tablet", "made up", "?everyfinCopy=true"));

        bool IsRefused(string device, string token, string query)
        {
            var request = FilmRequest.New(Title, "MediaInfo", "GetPostedPlaybackInfo", query, _kim, device, token: token);
            _sut.Look(request);
            return request.Result is not null;
        }
    }

    // What goes out has no sign-in, and only who asked for it says whose it is.
    [Fact]
    public async Task Who_asked_how_to_play_it_is_known_later()
    {
        await Save((_kim, 1), (_tom, 1));
        Watch(_kim, Minute);
        _jellyfin.Open(_tom, "tv");
        await Ask(_tom).After!(new(NewRequest(_tom, "MediaInfo", "GetPlaybackInfo"), []) { Result = new ObjectResult(new PlaybackInfoResponse { PlaySessionId = "play" }) });

        var film = NewRequest(null, "Videos", "GetVideoStream", "?PlaySessionId=play", address: "192.168.1.99");
        _watching.Look(film);
        Assert.Null(film.Result);

        Watch(_tom, Minute);
        _watching.Look(film);
        Assert.NotNull(film.Result);
    }

    [Fact]
    public async Task What_was_watched_is_there_after_a_restart()
    {
        await Save((_kim, 60));
        Watch(_kim, 10 * Second);
        Assert.False(File.Exists(GetNote(_kim)));
        Watch(_kim, 50 * Second);
        Assert.Equal((new DateOnly(2026, 12, 27), 60), ReadNote(_kim));

        // The rest is noted when the server ends.
        Watch(_kim, 30 * Second);
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => _sut.Run(new(canceled: true)));
        Assert.Equal(90, ReadNote(_kim).Seconds);
        Assert.Empty(_watching.Counted);

        _sut = NewSut();
        Assert.Equal((60 * Minute) - (90 * Second), _keeper.Find(_kim)!.Left);
    }

    [Fact]
    public async Task Nothing_is_noted_of_somebody_who_watches_nothing()
    {
        await Save((_kim, 60));
        Look(2 * Minute);

        Assert.False(File.Exists(GetNote(_kim)));
    }

    // A disk may sleep while nobody watches.
    [Fact]
    public async Task Nothing_is_written_while_nobody_watches()
    {
        await Save((_kim, 60));
        Watch(_kim, Minute);
        File.Delete(GetNote(_kim));

        Look(5 * Minute);

        Assert.False(File.Exists(GetNote(_kim)));
    }

    [Fact]
    public async Task It_counts_on_when_a_disk_is_full()
    {
        await Save((_kim, 2));
        await File.WriteAllTextAsync(_jellyfin.At("data/everyfin"), "in the way", TestContext.Current.CancellationToken);
        Watch(_kim, 2 * Minute);

        Assert.Equal(
            "Watched today: Kim 2 of 2 minutes. What was watched today cannot be written down, and is forgotten when Jellyfin starts again. The log says why.", _sut.GetState());
        Assert.NotNull(Ask(_kim).Result);
        Assert.Single(_log.Lines);

        File.Delete(_jellyfin.At("data/everyfin"));
        Look(Minute);
        Assert.Equal("Watched today: Kim 2 of 2 minutes.", _sut.GetState());
    }

    [Fact]
    public async Task Another_time_counts_at_once_and_what_was_watched_stays()
    {
        _jellyfin.Open(_kim, "phone");
        await Save((_kim, 1));
        Assert.Equal([("phone", "1 minute left today.")], _jellyfin.Sent);
        Watch(_kim, Minute);
        Assert.NotNull(Ask(_kim).Result);

        // Whoever has none left hears that there is some, wherever they are signed in, and nobody hears of every change.
        _jellyfin.Sent.Clear();
        await Save((_kim, 16));
        Assert.Contains(("phone", "15 minutes left today."), _jellyfin.Sent);
        _jellyfin.Sent.Clear();
        await Save((_kim, 30));
        await Save((_kim, 16));
        Assert.Empty(_jellyfin.Sent);
        Assert.Null(Ask(_kim).Result);
        Assert.Equal(15 * Minute, _keeper.Find(_kim)!.Left);

        // Nobody gets a new day by having no limit for a moment.
        await Save();
        Assert.False(_keeper.IsNeeded);
        await Save((_kim, 16));
        Assert.Equal(15 * Minute, _keeper.Find(_kim)!.Left);
    }

    // An app that knows of no limit offers what they may not have any more, and would take the order to stop for one of somebody else.
    [Fact]
    public async Task The_first_limit_is_told_everywhere_also_when_it_leaves_nothing()
    {
        _jellyfin.Open(_kim, "phone");
        var film = _jellyfin.Open(_kim, "tv", title: Title);
        _jellyfin.Report(film);

        await Save((_kim, 0));
        Assert.Equal([("phone", "That's it for today."), ("tv", "That's it for today.")], _jellyfin.Sent);

        // What ends there then is not told a second time.
        _jellyfin.Sent.Clear();
        Look(Second);
        Assert.Equal([("tv", Stop)], _jellyfin.Sent);
    }

    [Theory]
    [InlineData(60, null, "There is no limit today.")]
    [InlineData(null, 1440, "There is no limit today.")]
    [InlineData(null, 0, "That's it for today.")]
    [InlineData(60, 0, "That's it for today.")]
    [InlineData(0, null, "There is no limit today.")]
    [InlineData(0, 60, "60 minutes left today.")]
    [InlineData(60, 90, null)]
    [InlineData(0, 0, null)]
    [InlineData(null, null, null)]
    public async Task Whoever_browses_hears_that_they_have_a_limit_or_none_or_no_time(int? before, int? after, string? words)
    {
        await Set(before);
        _jellyfin.Open(_kim, "phone");

        await Set(after);

        Assert.Equal(words is null ? [] : [("phone", words)], _jellyfin.Sent);
        Look(Minute);
        Assert.Equal(words is null ? 0 : 1, _jellyfin.Sent.Count);

        // All of a Sunday is as good as no limit, for whoever has one on Mondays.
        Task<string?> Set(int? minutes)
        {
            object limit = minutes == Limit.WholeDay ? new { days = new { mon = 0 } } : new { minutes };
            return _sut.SaveSettings(JsonSerializer.SerializeToElement(new { zone = Berlin, people = new Dictionary<Guid, object> { [_kim] = limit } }));
        }
    }

    [Fact]
    public async Task More_time_is_told_everywhere_and_noted_at_once()
    {
        await Save((_kim, 1));
        Watch(_kim, Minute, app: "tv");
        _jellyfin.Open(_kim, "phone");
        _jellyfin.Open(_kim, "tablet", title: Title);
        _jellyfin.Open(_tom, "laptop");
        _jellyfin.Sent.Clear();

        _keeper.Give(_kim, 15, "a");
        _keeper.Give(_kim, 15, "a");

        Assert.Equal([("phone", "15 more minutes today."), ("tablet", "15 more minutes today.")], _jellyfin.Sent);
        Assert.Equal(15 * Minute, _keeper.Find(_kim)!.Left);

        _sut = NewSut();
        Assert.Equal(15 * Minute, _keeper.Find(_kim)!.Left);
        // The page offers to take it back.
        Assert.Contains("""rev":"1","extra":15,""", JsonSerializer.Serialize(_sut.GetSettings(), JsonSerializerOptions.Web));
    }

    [Theory]
    [InlineData("mon", 60, "That's it for today. You can go on tomorrow.")]
    [InlineData("mon", 0, "That's it for today. You can go on again on Tuesday.")]
    public async Task The_end_says_when_there_is_more(string day, int minutes, string words)
    {
        var days = new Dictionary<string, int> { [day] = minutes };
        await _sut.SaveSettings(JsonSerializer.SerializeToElement(new { zone = Berlin, people = new Dictionary<Guid, object> { [_kim] = new { minutes = 1, days } } }));

        Watch(_kim, Minute, app: "tv");

        Assert.Contains(("tv", words), _jellyfin.Sent);
    }

    // The film is that of whoever plays it. It goes on, as nobody would have proposed it if it were longer than what they had left.
    [Fact]
    public async Task Whoever_watches_with_somebody_else_pays_for_it_and_stops_nobody()
    {
        await Save((_kim, 1));
        _jellyfin.Open(_kim, "phone");
        _together.Add("evening", "tv", _dad, new Dictionary<Guid, TimeSpan?> { [Title] = null }, [_kim]);
        Watch(_dad, 30 * Second, app: "tv");
        Assert.Equal(30 * Second, _keeper.Find(_kim)!.Left);

        _jellyfin.Sent.Clear();
        Watch(_dad, 40 * Second, app: "tv");
        Assert.Equal(TimeSpan.Zero, _keeper.Find(_kim)!.Left);
        Assert.Empty(_jellyfin.Sent);
        Assert.NotNull(Ask(_kim).Result);
    }

    [Fact]
    public async Task What_proposes_a_film_knows_how_long_it_may_be()
    {
        await Save((_kim, 60));
        Watch(_kim, 10 * Minute);

        Assert.Equal((50 * Minute, null), (_left.Of(_kim), _left.Of(_dad)));
    }

    // Something in Jellyfin fails for a while.
    [Fact]
    public async Task A_fault_does_not_end_the_counting()
    {
        await Save((_kim, 60), (_tom, 60));
        _jellyfin.Sessions.Add(null!);
        Watch(_kim, Minute);
        Watch(_tom, Minute);
        Assert.Equal((60 * Minute, 60 * Minute), (_keeper.Find(_kim)!.Left, _keeper.Find(_tom)!.Left));
        Assert.Single(_log.Lines);

        _jellyfin.Sessions.RemoveAll(session => session is null);
        Watch(_kim, Minute);

        Assert.Equal((59 * Minute, 60 * Minute), (_keeper.Find(_kim)!.Left, _keeper.Find(_tom)!.Left));
    }

    [Fact]
    public async Task Somebody_whose_app_does_not_answer_holds_up_nobody()
    {
        await Save((_kim, 1), (_tom, 1));
        _jellyfin.WhenSending = app => app == "tv" ? throw new IOException("gone") : Task.CompletedTask;
        _jellyfin.Open(_kim, "tv", title: Title);
        _jellyfin.Open(_tom, "tablet", title: Title);
        for (var at = 0; at < 60; at++)
        {
            _jellyfin.Sessions.ForEach(session => _jellyfin.Report(session));
            Look(Second);
        }

        Assert.Equal([("tablet", "1 minute left today."), ("tablet", Over), ("tablet", Stop)], _jellyfin.Sent);
    }

    // An answer that goes out as Jellyfin sends it, with the filter of the plugin around it.
    [Fact]
    public async Task In_the_plugin_a_fault_lets_the_film_through_and_the_next_one_is_counted()
    {
        using var jellyfin = new Cinema();
        var (kim, film) = (jellyfin.AddPerson().Id, jellyfin.AddFilm("Metropolis").Id);
        await using var server = new WebServer([typeof(HurryFeature), typeof(LimitsFeature)], jellyfin: jellyfin);
        await server.InitializeAsync();
        var limits = new { zone = Berlin, people = new Dictionary<Guid, object> { [kim] = new { minutes = 60 } } };
        Assert.Equal("""{"problem":null}""", (await server.AskAs("administrator", "/everyfin/api/settings/limits", HttpMethod.Post, limits)).Says!.ToJsonString());

        // Jellyfin fails when it is asked about a title.
        jellyfin.Items.Insert(0, null!);
        for (var at = 0; at < 2; at++)
        {
            using var answer = await server.Ask($"/Videos/{film}/stream?static=true", [$"X-Who: {kim}"]);
            Assert.Equal("first second", await answer.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        }

        Assert.StartsWith("Everyfin could not see who watches", Assert.Single(server.Log.Lines));
        jellyfin.Items.RemoveAt(0);
        await server.AskAs("administrator", "/everyfin/api/hurry/1/left", HttpMethod.Post, new { person = kim, seconds = 0 });
        Assert.Equal(HttpStatusCode.Forbidden, (await server.AskAs($"{kim}", $"/Videos/{film}/stream")).Status);
        Assert.Equal("over", (string)(await server.AskAs($"{kim}", "/everyfin/api/limits/1/me")).Says!["state"]!);
        Assert.Equal(HttpStatusCode.Unauthorized, (await server.Ask("/everyfin/api/limits/1/me")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await server.AskAs("key", "/everyfin/api/limits/1/me")).Status);
    }

    private static string ReadExample(string name) =>
        JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "examples", $"{name}.json")))!.ToJsonString();

    private static ResourceExecutingContext NewRequest(
        Guid? person, string controller, string action, string query = "", Guid? title = null, string? device = null, string address = "192.168.1.20") =>
        FilmRequest.New(title ?? Title, controller, action, query, person, device, address);

    private Guid AddAccount(string name, bool isAdministrator = false)
    {
        var user = new User(name, "password", "reset") { Id = Guid.NewGuid() };
        user.AddDefaultPermissions();
        user.SetPermission(PermissionKind.IsAdministrator, isAdministrator);
        _accounts[user.Id] = user;
        return user.Id;
    }

    /// <summary>As after a start of the server.</summary>
    private LimitsFeature NewSut()
    {
        var users = JellyfinStub.Create<IUserManager>(("GetUserById", asked => _accounts.GetValueOrDefault((Guid)asked[0]!)), ("get_UsersIds", _ => _accounts.Keys));
        var children = new Children(new(users), users);
        var viewers = new Viewers(_jellyfin.SessionManager, _jellyfin.Clock);
        _together = new(_jellyfin.SessionManager, _jellyfin.Clock);
        _watching = new(_jellyfin.SessionManager, _jellyfin.Library, viewers, _together, _jellyfin.Clock);
        var logger = LoggerFactory.Create(logs => logs.AddProvider(_log)).CreateLogger<Keeper>();
        var kept = new Kept(_jellyfin.Paths);
        var taking = new TakingAlong(_jellyfin.DeviceManager);
        _keeper = new(kept, _watching, children, _jellyfin.SessionManager, _jellyfin.Library, _left, taking, _jellyfin.Clock, logger);
        return new(_keeper, children, new(kept, _jellyfin.DeviceManager), taking, viewers, _jellyfin.Clock);
    }

    /// <summary>An administrator chooses the one device on which they take films along.</summary>
    private void Choose(Guid person, string device) => _keeper.Change(now => now with
    {
        People = now.People!.ToDictionary(one => one.Key, one => one.Key == person ? one.Value with { Device = new(device, "Tablet") } : one.Value),
    });

    private Task<string?> Save(params (Guid Person, int? Minutes)[] people) => Save(Berlin, people);

    /// <summary>As the page does it, which has everybody. Whoever is not named here has no limit.</summary>
    private Task<string?> Save(string zone, params (Guid Person, int? Minutes)[] people) => _sut.SaveSettings(JsonSerializer.SerializeToElement(new
    {
        zone,
        people = _accounts.Keys.Union(people.Select(one => one.Person))
            .ToDictionary(id => id, id => new { minutes = people.FirstOrDefault(one => one.Person == id).Minutes }),
    }));

    private string Describe(Guid person) => _sut.Describe(new(person)).ToJsonString();

    private string GetStanding(Guid person) => JsonSerializer.Serialize(_sut.GetStanding(new(person)), JsonSerializerOptions.Web);

    /// <summary>Time passes, and nobody does anything.</summary>
    private void Look(TimeSpan passed)
    {
        for (var at = TimeSpan.Zero; at < passed; at += Second)
        {
            _jellyfin.Clock.Pass(Second);
            _keeper.Look();
        }
    }

    /// <summary>Somebody plays a film, tells of it every second, and stops.</summary>
    private void Watch(Guid person, TimeSpan time, string app = "app", BaseItemKind kind = BaseItemKind.Movie, TimeSpan at = default)
    {
        var session = _jellyfin.Open(person, app, title: Title, kind: kind);
        for (var passed = TimeSpan.Zero; passed < time; passed += Second)
        {
            _jellyfin.Report(session, at);
            Look(Second);
        }

        _jellyfin.Sessions.Remove(session);
        // It says so, and is there for a moment longer.
        SessionInfo stopped = _jellyfin.Open(person, app);
        _keeper.Look();
        _jellyfin.Sessions.Remove(stopped);
    }

    private (IActionResult? Result, Func<ResourceExecutedContext?, Task>? After) Ask(Guid? person, string action = "GetPostedPlaybackInfo", Guid? title = null, string app = "phone")
    {
        var request = NewRequest(person, "MediaInfo", action, $"?itemId={title ?? Title:N}", title, app);
        var after = _sut.Look(request);
        return (request.Result, after);
    }

    private int? Load(Guid person, string action, Guid title)
    {
        var request = NewRequest(person, "Library", action, title: title);
        _watching.Look(request);
        return (request.Result as StatusCodeResult)?.StatusCode;
    }

    private string GetNote(Guid person) => _jellyfin.At($"data/everyfin/people/{person:N}/limits.json");

    private (DateOnly Day, double Seconds) ReadNote(Guid person)
    {
        var note = JsonSerializer.Deserialize<LimitsNote>(File.ReadAllText(GetNote(person)), JsonSerializerOptions.Web)!;
        return (note.Day, note.Seconds);
    }
}
