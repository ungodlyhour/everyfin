using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Database.Implementations.Enums;
using MediaBrowser.Controller.Configuration;
using MediaBrowser.Controller.Dto;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Library;
using MediaBrowser.Model.Entities;

namespace Jellyfin.Plugin.Everyfin.Picks;

/// <summary>What somebody may see and has not seen, and what they like.</summary>
internal sealed record Reader(IReadOnlySet<Guid> Titles, Taste Taste);

/// <summary>Who chooses what together, how long it may be, and which series one of them has begun by now.</summary>
internal sealed record Group(IReadOnlyList<User> People, Kind Kind, TimeSpan? Longest, IReadOnlySet<string> Begun);

/// <summary>A title that suits all of them: which of its files all of them may see, and the one of them that begins.</summary>
internal sealed record Offer(Guid Id, Guid Start, IReadOnlyList<Version> Versions);

/// <summary>One file of a title, and from where on it counts as seen to its end. Null when nobody knows how long it is.</summary>
internal sealed record Version(Guid Id, TimeSpan? End);

/// <summary>What people can choose from, asked of Jellyfin.</summary>
internal sealed class Titles(ILibraryManager library, IUserDataManager data, IMediaSourceManager sources, IServerConfigurationManager settings, TimeProvider clock)
{
    /// <summary>So many of what somebody saw last say what they like.</summary>
    private const int LastFilms = 60;
    private const int LastSeries = 20;

    /// <summary>Everything of a kind for one person. What they have begun is still among it.</summary>
    public Reader Read(User person, Kind kind)
    {
        if (kind == Kind.Film)
        {
            var films = library.GetItemIds(Prepare(new(person) { IncludeItemTypes = [BaseItemKind.Movie], IsPlayed = false, GroupByPresentationUniqueKey = false }));
            return new(films.ToHashSet(), new([.. FindLastFilms(person).Select(film => film.Genres)]));
        }

        // Jellyfin 10.11 needs seconds to say which of them somebody has not seen, so it is not asked for that.
        var series = library.GetItemList(Prepare(new(person) { IncludeItemTypes = [BaseItemKind.Series], GroupByPresentationUniqueKey = false }));
        var last = FindBegun(person).Take(LastSeries).ToHashSet();
        return new(
            series.Select(one => one.Id).ToHashSet(),
            new([.. series.Where(one => last.Contains(one.GetPresentationUniqueKey())).DistinctBy(one => one.GetPresentationUniqueKey()).Select(one => one.Genres)]));
    }

    /// <summary>The series that somebody has begun, by their keys, what they watched last first.</summary>
    public IReadOnlyList<string> FindBegun(User person)
    {
        BaseItem[] libraries = [.. library.GetUserRootFolder().GetChildren(person, true).Where(one => one is Folder)];
        return library.GetNextUpSeriesKeys(new(person), libraries, DateTime.MinValue);
    }

    /// <summary>Which of these are worth a closer look. Whether they suit everybody is only sure once <see cref="Check"/> says so.</summary>
    public IEnumerable<Candidate> Look(Guid[] titles, Group group) =>
        Load(titles)
            .Where(title => title.HasImage(ImageType.Primary) && !group.Begun.Contains(title.GetPresentationUniqueKey()))
            .Where(title => group.Kind == Kind.Series || Fits(title, group) || HasVersions(title))
            .Select(title => new Candidate(title.Id, title.GetPresentationUniqueKey(), title.Genres, title.CommunityRating));

    /// <summary>Asks Jellyfin once more whether a title suits everybody, and what of it begins. Null when it does not.</summary>
    public Offer? Check(Guid title, Group group)
    {
        if (Read(title) is not { } found || group.Begun.Contains(found.GetPresentationUniqueKey()) || !IsForAll(found, group))
        {
            return null;
        }

        var begins = group.Kind == Kind.Film ? found : FindFirstEpisode(found);
        if (begins is null || !IsForAll(begins, group))
        {
            return null;
        }

        // Whoever has seen one version has seen the film, and Jellyfin 10.11 notes that with this one alone.
        var versions = GetVersions(begins);
        BaseItem[] suited = [.. versions.Where(version => IsForAll(version, group) && Fits(version, group))];
        if (suited.Length == 0 || !versions.All(version => IsNew(version, group)))
        {
            return null;
        }

        var start = Array.Find(suited, version => version.Id == begins.Id) ?? suited[0];
        return new(found.Id, start.Id, [.. suited.Select(version => new Version(version.Id, FindEnd(version)))]);
    }

    /// <summary>Notes for somebody that they have seen a title in this version, unless they may not see it any more or had seen it before.</summary>
    public void MarkSeen(Guid title, Guid version, User person)
    {
        if (library.GetItemById(title) is { } found && data.GetUserData(person, found)?.Played != true
            && found.IsVisibleStandalone(person) && library.GetItemById(version)?.IsVisibleStandalone(person) == true)
        {
            found.MarkPlayed(person, clock.GetUtcNow().UtcDateTime, true);
        }
    }

    // What makes a title too long is not known of a series before its first episode is.
    private static bool Fits(BaseItem title, Group group) => group.Longest is not { } longest || title.RunTimeTicks <= longest.Ticks;

    // One of them may be short enough, which only a closer look can tell. Jellyfin 12 does not list them, so the film has to stay for that.
    private static bool HasVersions(BaseItem title) => title is Video { LocalAlternateVersions.Length: > 0 } or Video { LinkedAlternateVersions.Length: > 0 };

    private static bool IsForAll(BaseItem title, Group group) => group.People.All(title.IsVisibleStandalone);

    private static InternalItemsQuery Prepare(InternalItemsQuery query)
    {
        query.Recursive = true;
        query.IsVirtualItem = false;
        query.EnableTotalRecordCount = false;
        query.DtoOptions = new(false);
        return query;
    }

    // Where Jellyfin says so, too. But there a film of less than five minutes is seen wherever somebody stops, and so is one of unknown length.
    private TimeSpan? FindEnd(BaseItem version) =>
        version.RunTimeTicks is { } length ? TimeSpan.FromTicks(Math.Min(length * settings.Configuration.MaxResumePct / 100, length - TimeSpan.TicksPerSecond)) : null;

    private bool IsNew(BaseItem title, Group group) =>
        group.People.All(person => data.GetUserData(person, title) is not ({ Played: true } or { PlaybackPositionTicks: > 0 }));

    private IReadOnlyList<BaseItem> FindLastFilms(User person) => library.GetItemList(Prepare(new(person)
    {
        IncludeItemTypes = [BaseItemKind.Movie],
        IsPlayed = true,
        OrderBy = [(ItemSortBy.DatePlayed, SortOrder.Descending)],
        Limit = LastFilms,
    }));

    private IReadOnlyList<BaseItem> Load(Guid[] titles) => titles.Length == 0 ? [] : library.GetItemList(Prepare(new() { ItemIds = titles }));

    private IEnumerable<BaseItem> GetVersions(BaseItem title) =>
        [.. sources.GetStaticMediaSources(title, false).Select(file => Guid.TryParse(file.Id, out var id) && id != title.Id ? Read(id) : title).OfType<BaseItem>().Distinct()];

    // Anew each time, as Jellyfin 10.11.0 does not say of a title that it holds already who has seen it since. Only this finds every version in 12.
    private BaseItem? Read(Guid title) => library.RetrieveItem(title);

    // From the first season on, because the one before it has the specials. The seasons of a series may lie in several folders, which have the key in common.
    private BaseItem? FindFirstEpisode(BaseItem series)
    {
        var found = library.GetItemList(Prepare(new()
        {
            SeriesPresentationUniqueKey = series.GetPresentationUniqueKey(),
            IncludeItemTypes = [BaseItemKind.Episode],
            MinParentAndIndexNumber = (1, 0),
            OrderBy = [(ItemSortBy.ParentIndexNumber, SortOrder.Ascending), (ItemSortBy.IndexNumber, SortOrder.Ascending)],
            Limit = 10,
        }));

        // Jellyfin 10.11 lists every version as an episode, in any order.
        return found.Where(episode => (episode.ParentIndexNumber, episode.IndexNumber) == (found[0].ParentIndexNumber, found[0].IndexNumber))
            .MinBy(episode => episode.GetPresentationUniqueKey() != $"{episode.Id:N}");
    }
}
