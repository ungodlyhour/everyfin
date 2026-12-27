using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Entities;
using MediaBrowser.Controller.Configuration;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Session;
using MediaBrowser.Model.Configuration;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.Entities;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Picks;

/// <summary>
/// A Jellyfin with films and series, and with what people may see and have seen of them. It answers as the real one does where that matters: a
/// question for a person knows of what they may not see, and one for a title by its ID does not.
/// </summary>
internal sealed class Household : IPlace, IDisposable
{
    private readonly ILibraryManager _library;
    private readonly IUserDataManager _data;
    private readonly IMediaSourceManager _sources;
    private readonly IServerConfigurationManager _settings;
    private readonly Dictionary<Guid, Guid[]> _versions = [];

    public Household()
    {
        var root = new Root();
        _library = JellyfinStub.Create<ILibraryManager>(
            ("GetItemIds", given => Find((InternalItemsQuery)given[0]!).Select(title => title.Id).ToArray()),
            ("GetItemList", given => Find((InternalItemsQuery)given[0]!).ToArray()),
            ("RetrieveItem", given => Retrieve((Guid)given[0]!)),
            ("GetItemById", given => Titles.Find(title => title.Id.Equals(given[0]))),
            ("GetUserRootFolder", _ => root),
            ("GetNextUpSeriesKeys", given => FindBegun((InternalItemsQuery)given[0]!, (IReadOnlyCollection<BaseItem>)given[1]!)));
        _data = JellyfinStub.Create<IUserDataManager>(("GetUserData", given => GetData(((User)given[0]!).Id, (BaseItem)given[1]!)));
        _sources = JellyfinStub.Create<IMediaSourceManager>(("GetStaticMediaSources", given =>
            GetVersions((BaseItem)given[0]!).Select(id => new MediaSourceInfo { Id = $"{id:N}" }).ToArray()));
        _settings = JellyfinStub.Create<IServerConfigurationManager>(("get_Configuration", _ => Settings));
    }

    public Inside Jellyfin { get; } = new();

    public List<BaseItem> Titles { get; } = [];

    public ServerConfiguration Settings { get; } = new();

    /// <summary>Jellyfin 12 lists a film once, and 10.11 each of its versions.</summary>
    public bool ListsVersions { get; set; } = true;

    /// <summary>What happens whenever something is asked of the library.</summary>
    public Action? Asking { get; set; }

    /// <summary>What was asked of the library.</summary>
    public List<InternalItemsQuery> Asked { get; } = [];

    /// <summary>Which titles were asked for by themselves.</summary>
    public List<Guid> Read { get; } = [];

    /// <summary>What the next titles are known by. Any ID when there is none.</summary>
    public Queue<Guid> Ids { get; } = [];

    /// <summary>What happens before a title is noted for somebody.</summary>
    public Action<User>? Marking { get; set; }

    /// <summary>What Jellyfin has noted about each title and person.</summary>
    private Dictionary<(Guid Person, Guid Title), UserItemData> Data { get; } = [];

    private HashSet<(Guid Person, Guid Title)> Hidden { get; } = [];

    public void AddTo(IServiceCollection services) =>
        services.AddSingleton(_library).AddSingleton(_data).AddSingleton(_sources).AddSingleton(_settings).AddSingleton<ISessionManager>(Jellyfin.SessionManager);

    public void Dispose() => Jellyfin.Dispose();

    public BaseItem AddFilm(string name, float? rating = null, int? minutes = 100, params string[] genres) =>
        Add(new Film(this), name, rating, minutes, genres);

    /// <summary>Another file of a film, beside it or put together with it by hand.</summary>
    public BaseItem AddVersion(BaseItem film, string name, int? minutes = 100, bool isBeside = true)
    {
        var version = Add(film is Part part ? NewPart(part.SeriesPresentationUniqueKey, part.ParentIndexNumber, part.IndexNumber) : new Film(this) as BaseItem, name, null, minutes, []);
        version.PresentationUniqueKey = film.PresentationUniqueKey;
        Guid[] all = [film.Id, .. Titles.Where(title => title != film && title.PresentationUniqueKey == film.PresentationUniqueKey).Select(title => title.Id)];
        foreach (var one in all)
        {
            _versions[one] = all;
        }

        if (isBeside)
        {
            ((Video)film).LocalAlternateVersions = [.. ((Video)film).LocalAlternateVersions, $"{name}.mkv"];
        }
        else
        {
            ((Video)film).LinkedAlternateVersions = [.. ((Video)film).LinkedAlternateVersions, new() { ItemId = version.Id }];
        }

        return version;
    }

    public BaseItem AddSeries(string name, float? rating = null, params string[] genres)
    {
        var series = Add(new Show(this), name, rating, null, genres);
        series.PresentationUniqueKey = $"tvdb-{name}-en";
        return series;
    }

    public BaseItem AddEpisode(BaseItem series, int? season, int? number, int? minutes = 45) =>
        Add(NewPart(series.PresentationUniqueKey, season, number), $"{series.Name} {season}x{number}", null, minutes, []);

    public void Hide(BaseItem title, string from) => Hidden.Add((Guid.Parse(from), title.Id));

    /// <summary>Somebody has seen it, or the beginning of it.</summary>
    public void Watch(string person, BaseItem title, bool isSeen = true)
    {
        var data = GetData(Guid.Parse(person), title);
        (data.Played, data.PlaybackPositionTicks, data.LastPlayedDate) = (isSeen, isSeen ? 0 : 1, Jellyfin.Clock.GetUtcNow().UtcDateTime);
        data.PlayCount++;
    }

    /// <summary>How often they have seen it, as far as Jellyfin knows.</summary>
    public int CountSeen(string person, BaseItem title) => GetData(Guid.Parse(person), title) is { Played: true, PlayCount: var count } ? count : 0;

    private static BaseItemKind GetKind(BaseItem title) => title is Series ? BaseItemKind.Series : title is Episode ? BaseItemKind.Episode : BaseItemKind.Movie;

    private Part NewPart(string series, int? season, int? number) => new(this) { SeriesPresentationUniqueKey = series, ParentIndexNumber = season, IndexNumber = number };

    private Guid[] GetVersions(BaseItem title) => _versions.GetValueOrDefault(title.Id, [title.Id]);

    private T Add<T>(T title, string name, float? rating, int? minutes, string[] genres)
        where T : BaseItem
    {
        title.Id = Ids.TryDequeue(out var id) ? id : Guid.NewGuid();
        title.Name = name;
        title.CommunityRating = rating;
        title.RunTimeTicks = minutes is { } known ? TimeSpan.FromMinutes(known).Ticks : null;
        title.Genres = genres;
        title.PresentationUniqueKey = $"{title.Id:N}";
        title.ImageInfos = [new() { Type = ImageType.Primary, Path = "poster.jpg" }];
        Titles.Add(title);
        return title;
    }

    private UserItemData GetData(Guid person, BaseItem title)
    {
        if (!Data.TryGetValue((person, title.Id), out var data))
        {
            Data.Add((person, title.Id), data = new() { Key = "any" });
        }

        return data;
    }

    private BaseItem? Retrieve(Guid id)
    {
        Asking?.Invoke();
        Read.Add(id);
        return Titles.Find(title => title.Id == id);
    }

    private bool IsHidden(Guid person, BaseItem title) => Hidden.Contains((person, title.Id));

    private IEnumerable<BaseItem> Find(InternalItemsQuery query)
    {
        Asking?.Invoke();
        Asked.Add(query);
        Assert.False(query.IsVirtualItem);
        Assert.False(query.IsPlayed is not null && query.IncludeItemTypes.Contains(BaseItemKind.Series), "Jellyfin 10.11 needs seconds for this");
        var found = Titles.Where(title =>
            (query.ItemIds.Length == 0 || query.ItemIds.Contains(title.Id))
            && (query.IncludeItemTypes.Length == 0 || query.IncludeItemTypes.Contains(GetKind(title)))
            && (ListsVersions || title is not Movie || title.PresentationUniqueKey == $"{title.Id:N}")
            && (query.User is null || !IsHidden(query.User.Id, title))
            && (query.IsPlayed is not { } isPlayed || GetData(query.User!.Id, title).Played == isPlayed)
            && (query.SeriesPresentationUniqueKey is not { } key || (title as Episode)?.SeriesPresentationUniqueKey == key)
            && (query.MinParentAndIndexNumber is not var (season, number) || title.ParentIndexNumber > season || (title.ParentIndexNumber == season && title.IndexNumber >= number)));
        if (query.IncludeItemTypes.Contains(BaseItemKind.Episode))
        {
            found = found.OrderBy(title => (title.ParentIndexNumber, title.IndexNumber)).ThenBy(_ => Random.Shared.Next());
        }

        // Nobody may count on the order of what is asked for by its IDs.
        return query.ItemIds.Length > 0 ? found.OrderBy(_ => Random.Shared.Next()) : found.Take(query.Limit ?? int.MaxValue);
    }

    // It looks only into the libraries that it is given.
    private string[] FindBegun(InternalItemsQuery query, IReadOnlyCollection<BaseItem> libraries) => libraries.Count == 0
        ? []
        : [.. Titles.OfType<Part>().Where(part => GetData(query.User!.Id, part).LastPlayedDate is not null).Select(part => part.SeriesPresentationUniqueKey).Distinct()];

    private sealed class Root : UserRootFolder
    {
        public override IReadOnlyList<BaseItem> GetChildren(User user, bool includeLinkedChildren, InternalItemsQuery query) => [new Folder(), new Movie()];
    }

    private sealed class Film(Household household) : Movie
    {
        public override bool IsVisibleStandalone(User user) => !household.IsHidden(user.Id, this);

        public override void MarkPlayed(User user, DateTime? datePlayed, bool resetPosition)
        {
            household.Marking?.Invoke(user);
            Assert.Equal((household.Jellyfin.Clock.GetUtcNow().UtcDateTime, true), (datePlayed, resetPosition));
            household.Watch($"{user.Id}", this);
        }
    }

    private sealed class Show(Household household) : Series
    {
        public override bool IsVisibleStandalone(User user) => !household.IsHidden(user.Id, this);
    }

    private sealed class Part(Household household) : Episode
    {
        public override bool IsVisibleStandalone(User user) => !household.IsHidden(user.Id, this);

        public override void MarkPlayed(User user, DateTime? datePlayed, bool resetPosition) => household.Watch($"{user.Id}", this);
    }
}
