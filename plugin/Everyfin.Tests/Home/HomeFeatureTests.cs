using System.Net;
using System.Text.Json.Nodes;
using Jellyfin.Data;
using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Home;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller;
using MediaBrowser.Controller.Drawing;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.TV;
using MediaBrowser.Model.Entities;
using MediaBrowser.Model.Querying;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Home;

public sealed class HomeFeatureTests
{
    [Fact]
    public void The_persons_slots_set_the_order_without_duplicates()
    {
        var cases = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "examples", "home", "order.json")))!.AsArray();
        foreach (var example in cases)
        {
            var sections = example!["sections"]!.AsArray().Select((name, index) => new HomeSection
            {
                Order = index,
                Type = Enum.Parse<HomeSectionType>(name!.ToString(), true),
            });
            var actual = HomeFeature.Order(sections).Select(type => type switch
            {
                HomeSectionType.Resume => "continue_watching",
                HomeSectionType.NextUp => "next_up",
                HomeSectionType.LiveTv => "on_now",
                HomeSectionType.LatestMedia => "latest_in",
                _ => throw new InvalidOperationException(),
            });
            Assert.Equal(example["rows"]!.AsArray().Select(name => name!.ToString()), actual);
        }
    }

    [Fact]
    public void A_live_tv_view_appears_only_for_someone_allowed_to_watch()
    {
        var user = new User("Reader", "a", "b");
        user.SetPermission(PermissionKind.EnableLiveTvAccess, false);
        Assert.False(HomeFeature.ShowPlace("livetv", user));
        Assert.True(HomeFeature.ShowPlace("Movies", user));
        user.SetPermission(PermissionKind.EnableLiveTvAccess, true);
        Assert.True(HomeFeature.ShowPlace("LiveTv", user));
        Assert.True(HomeFeature.ShowPlace("music", user));
        Assert.True(HomeFeature.ShowPlace("BoxSets", user));
        Assert.True(HomeFeature.ShowPlace("Playlists", user));
        Assert.True(HomeFeature.ShowPlace("", user));
        Assert.False(HomeFeature.ShowPlace(null, user));
        Assert.False(HomeFeature.ShowPlace("books", user));
    }

    [Fact]
    public void Hundreds_of_finished_series_can_cost_at_most_twenty_lookups()
    {
        var queries = 0;
        var shows = Enumerable.Range(0, 500).Select(_ => Guid.NewGuid());
        var series = JellyfinStub.Create<ITVSeriesManager>(("GetNextUp", given =>
        {
            var query = (NextUpQuery)given[0]!;
            Assert.NotEqual(Guid.Empty, query.SeriesId);
            queries++;
            return new QueryResult<BaseItem>([]);
        }
        ));
        Assert.Empty(HomeFeature.Next(series, new User("Reader", "a", "b"), shows));
        Assert.Equal(20, queries);
    }

    [Fact]
    public async Task One_answer_has_only_this_persons_films_and_omits_empty_rows()
    {
        var film = new Film { Id = Guid.Parse("dced0000000000000000000000000001"), Name = "Island" };
        var hidden = new Film { Id = Guid.NewGuid(), Name = "Hidden" };
        var folder = new Folder { Id = Guid.NewGuid(), Name = "Films" };
        IReadOnlyList<BaseItem> Find(InternalItemsQuery query) =>
            query.AncestorIds.SequenceEqual([folder.Id]) && query.IncludeItemTypes.Contains(BaseItemKind.Movie) ? [film, hidden] : [];
        await using var server = new WebServer([typeof(HomeFeature)], configure: services => services
            .AddSingleton(JellyfinStub.Create<IMediaSourceManager>())
            .AddSingleton(JellyfinStub.Create<IImageProcessor>())
            .AddSingleton(JellyfinStub.Create<IUserDataManager>(("GetUserData", _ => null)))
            .AddSingleton(JellyfinStub.Create<IDisplayPreferencesManager>(("GetDisplayPreferences", _ => new DisplayPreferences(Guid.NewGuid(), Guid.Empty, "emby"))))
            .AddSingleton(JellyfinStub.Create<IUserViewManager>(("GetUserViews", _ => new[] { folder })))
            .AddSingleton(JellyfinStub.Create<ILibraryManager>(
                ("GetUserRootFolder", _ => new Root(folder)),
                ("GetItemList", args => Find((InternalItemsQuery)args[0]!))))
            .AddSingleton(JellyfinStub.Create<ITVSeriesManager>(("GetNextUp", _ => new QueryResult<BaseItem>([])))));
        var who = server.AddAccount("Reader");
        film.VisibleTo = Guid.Parse(who);
        await server.InitializeAsync();
        var answer = await server.AskAs(who, "/everyfin/api/home/1");
        Assert.Equal(HttpStatusCode.OK, answer.Status);
        var example = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "examples", "home", "rows.json")));
        Assert.True(JsonNode.DeepEquals(example, answer.Says), answer.Says?.ToJsonString());
        var other = server.AddAccount("Other");
        Assert.Empty((await server.AskAs(other, "/everyfin/api/home/1")).Says!["rows"]!.AsArray());
        server.Accounts[Guid.Parse(who)].SetPermission(PermissionKind.IsDisabled, true);
        Assert.Equal(HttpStatusCode.NotFound, (await server.AskAs(who, "/everyfin/api/home/1")).Status);
        Assert.Equal(HttpStatusCode.Forbidden, (await server.AskAs("key", "/everyfin/api/home/1")).Status);
    }

    [Fact]
    public async Task Next_up_looks_back_as_far_as_somebody_wants()
    {
        var folder = new Folder { Id = Guid.NewGuid(), Name = "Series" };
        int[] ago = [10, 100, 400];
        var watched = ago.Select(days => (Days: days, Episode: new Part { Id = Guid.NewGuid(), SeriesId = Guid.NewGuid(), Name = "Watched" })).ToArray();
        var asked = new List<NextUpQuery>();
        await using var server = new WebServer([typeof(HomeFeature)], configure: services => services
            .AddSingleton(JellyfinStub.Create<IMediaSourceManager>())
            .AddSingleton(JellyfinStub.Create<IImageProcessor>())
            .AddSingleton(JellyfinStub.Create<IUserDataManager>(("GetUserData", given =>
                watched.Where(pair => pair.Episode == given[1]).Select(pair => new UserItemData { Key = "a", LastPlayedDate = DateTime.UtcNow.AddDays(-pair.Days) }).FirstOrDefault())))
            .AddSingleton(JellyfinStub.Create<IDisplayPreferencesManager>(("GetDisplayPreferences", _ => new DisplayPreferences(Guid.NewGuid(), Guid.Empty, "emby"))))
            .AddSingleton(JellyfinStub.Create<IUserViewManager>(("GetUserViews", _ => new[] { folder })))
            .AddSingleton(JellyfinStub.Create<ILibraryManager>(
                ("GetUserRootFolder", _ => new Root(folder)),
                ("GetItemById", _ => null),
                ("GetItemList", given => ((InternalItemsQuery)given[0]!).IsPlayed == true ? watched.Select(pair => (BaseItem)pair.Episode).ToArray() : [])))
            .AddSingleton(JellyfinStub.Create<ITVSeriesManager>(("GetNextUp", given =>
            {
                var query = (NextUpQuery)given[0]!;
                asked.Add(query);
                return new QueryResult<BaseItem>([new Part { Id = Guid.NewGuid(), Name = "Next" }]);
            }
        ))));
        var who = server.AddAccount("Reader");
        await server.InitializeAsync();

        async Task<int> Count(string wishes)
        {
            asked.Clear();
            var answer = await server.AskAs(who, "/everyfin/api/home/1" + wishes);
            return answer.Says!["rows"]!.AsArray().Where(row => (string?)row!["kind"] == "next_up").Sum(row => row!["items"]!.AsArray().Count);
        }

        Assert.Equal(1, await Count("?nextUpDays=30&rewatching=true"));
        Assert.Equal(watched[0].Episode.SeriesId, Assert.Single(asked).SeriesId);
        Assert.True(asked[0].EnableRewatching);
        Assert.Equal(2, await Count("?nextUpDays=365&rewatching=false"));
        Assert.DoesNotContain(asked, query => query.EnableRewatching);
        Assert.Equal(3, await Count("?nextUpDays=0"));
        Assert.Equal(3, await Count(""));
    }

    [Fact]
    public async Task An_episode_brings_the_pictures_of_its_series()
    {
        var folder = new Folder { Id = Guid.NewGuid(), Name = "Series" };
        var show = new Show { Id = Guid.NewGuid(), Name = "Show" };
        var watched = new Part { Id = Guid.NewGuid(), SeriesId = show.Id, Name = "Watched" };
        var next = new Part { Id = Guid.NewGuid(), SeriesId = show.Id, Name = "Next", ImageInfos = [new ItemImageInfo { Type = ImageType.Primary, Path = "/" }] };
        await using var server = new WebServer([typeof(HomeFeature)], configure: services => services
            .AddSingleton(JellyfinStub.Create<IMediaSourceManager>())
            .AddSingleton(JellyfinStub.Create<IImageProcessor>(("GetImageCacheTag", given => ((BaseItem)given[0]!).Name + ((ItemImageInfo)given[1]!).Type)))
            .AddSingleton(JellyfinStub.Create<IUserDataManager>(("GetUserData", _ => null)))
            .AddSingleton(JellyfinStub.Create<IDisplayPreferencesManager>(("GetDisplayPreferences", _ => new DisplayPreferences(Guid.NewGuid(), Guid.Empty, "emby"))))
            .AddSingleton(JellyfinStub.Create<IUserViewManager>(("GetUserViews", _ => new[] { folder })))
            .AddSingleton(JellyfinStub.Create<ILibraryManager>(
                ("GetUserRootFolder", _ => new Root(folder)),
                ("GetItemById", given => given[0]!.Equals(show.Id) ? show : null),
                ("GetItemList", given => ((InternalItemsQuery)given[0]!).IsPlayed == true ? new BaseItem[] { watched } : [])))
            .AddSingleton(JellyfinStub.Create<ITVSeriesManager>(("GetNextUp", _ => new QueryResult<BaseItem>([next])))));
        var who = server.AddAccount("Reader");
        await server.InitializeAsync();

        async Task<JsonNode> Card()
        {
            var answer = await server.AskAs(who, "/everyfin/api/home/1");
            return Assert.Single(Assert.Single(answer.Says!["rows"]!.AsArray(), row => (string?)row!["kind"] == "next_up")!["items"]!.AsArray())!;
        }

        var plain = await Card();
        Assert.Equal("NextPrimary", (string?)plain["primary"]);
        Assert.Null(plain["parentThumbItemId"]);
        Assert.Null(plain["parentThumbImageTag"]);

        show.ImageInfos = [new ItemImageInfo { Type = ImageType.Primary, Path = "/" }, new ItemImageInfo { Type = ImageType.Thumb, Path = "/" }, new ItemImageInfo { Type = ImageType.Backdrop, Path = "/" }];
        var card = await Card();
        Assert.Equal("ShowPrimary", (string?)card["seriesPrimary"]);
        Assert.Equal(show.Id.ToString("N"), (string?)card["parentThumbItemId"]);
        Assert.Equal("ShowThumb", (string?)card["parentThumbImageTag"]);
        Assert.Equal("ShowBackdrop", (string?)card["backdrop"]);
    }

    private sealed class Show : Series
    {
        public override bool IsVisibleStandalone(User user) => true;
    }

    private sealed class Part : Episode
    {
        public override bool IsVisibleStandalone(User user) => true;
    }

    private sealed class Root(Folder folder) : UserRootFolder
    {
        public override IReadOnlyList<BaseItem> GetChildren(User user, bool includeLinkedChildren, InternalItemsQuery query) => [folder];
    }

    private sealed class Film : Movie
    {
        public Guid VisibleTo { get; set; }

        public override bool IsVisibleStandalone(User user) => VisibleTo == user.Id;
    }
}
