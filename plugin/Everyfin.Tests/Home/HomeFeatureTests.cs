using System.Net;
using System.Text.Json.Nodes;
using Jellyfin.Data;
using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Home;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller;
using MediaBrowser.Controller.Drawing;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.TV;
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
