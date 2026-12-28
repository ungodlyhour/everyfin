using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Database.Implementations.Enums;
using MediaBrowser.Controller.Dto;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.TV;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.Entities;
using MediaBrowser.Model.MediaInfo;
using MediaBrowser.Model.Querying;
using LoneViewer = Jellyfin.Plugin.Everyfin.Frame.LoneViewer;
using People = Jellyfin.Plugin.Everyfin.Frame.People;

namespace Jellyfin.Plugin.Everyfin.Subtitles;

/// <summary>Finds what people are likely to watch soon.</summary>
public sealed class Titles(
    ILibraryManager library, ITVSeriesManager series, IUserManager users, IUserDataManager data, IMediaSourceManager sources, People people, TimeProvider clock)
{
    private const int MostSeries = 20;
    private const int MostBegun = 20;
    private const int MostNew = 200;
    private const int EpisodesAhead = 3;

    /// <summary>Whoever has not watched for so long has nothing made ready.</summary>
    private static readonly TimeSpan RecentlyWatched = TimeSpan.FromDays(30);
    private static readonly TimeSpan RecentlyAdded = TimeSpan.FromDays(14);

    /// <summary>What comes first is likely to be watched first: what somebody goes on with, the episodes after that, and then what is new.</summary>
    public IReadOnlyList<Title> FindWanted(CancellationToken stop)
    {
        List<BaseItem> soon = [], later = [];
        foreach (var id in people.GetIds())
        {
            stop.ThrowIfCancellationRequested();
            if (users.GetUserById(id) is { } person && HasWatched(person))
            {
                soon.AddRange(FindBegun(person));
                foreach (var episode in FindNextUp(person))
                {
                    stop.ThrowIfCancellationRequested();
                    soon.Add(episode);
                    later.AddRange(FindAfter(person, episode, EpisodesAhead - 1, isPlayed: false));
                }
            }
        }

        List<Title> wanted = [];
        foreach (var item in soon.Concat(later).Concat(FindNew()).DistinctBy(item => item.Id))
        {
            stop.ThrowIfCancellationRequested();
            wanted.AddRange(GetTitles(item));
        }

        return [.. wanted.DistinctBy(title => title.Id)];
    }

    /// <summary>
    /// What comes after the episode that somebody watches: what their player goes on with, or else the next one of the series. A player can name
    /// anything, so only what they may see counts, and of several files only those.
    /// </summary>
    internal IReadOnlyList<Title> FindNext(LoneViewer viewer)
    {
        // Jellyfin throws when it is asked for nobody, as which a script with a key watches.
        if (viewer.Person == Guid.Empty || users.GetUserById(viewer.Person) is not { } person)
        {
            return [];
        }

        var next = viewer.Next is { } known
            ? library.GetItemById(known)
            : library.GetItemById(viewer.Title) is { } now ? FindAfter(person, now, 1).FirstOrDefault() : null;
        return next is null ? [] : [.. GetTitles(next).Where(title => library.GetItemById(Guid.Parse(title.Id))?.IsVisibleStandalone(person) == true)];
    }

    /// <summary>The file, or null when it is gone, another one by now, or on a disk that is away.</summary>
    public MediaSourceInfo? FindFile(Title title) => library.GetItemById(title.Item) is { } item
        ? GetFiles(item).FirstOrDefault(file => file.Id == title.Id && Describe(file) == title.Of && File.Exists(file.Path))
        : null;

    /// <summary>A film or an episode has one for each of its files.</summary>
    public IEnumerable<Title> GetTitles(BaseItem item) => GetFiles(item).Select(file => new Title(item.Id, file.Id, Describe(file)));

    private static string Describe(MediaSourceInfo file) =>
        $"{file.Size}-{file.ETag}-{string.Join('.', Extraction.GetTracks(file).Select(track => track.Index))}";

    // What is recorded right now, lies on another server or is a disc in a folder is left to Jellyfin.
    private IEnumerable<MediaSourceInfo> GetFiles(BaseItem item) => item is not Video
        ? []
        : sources.GetStaticMediaSources(item, false).Where(file =>
            file is { Protocol: MediaProtocol.File, VideoType: VideoType.VideoFile, IsRemote: false }
            && file.Type != MediaSourceType.Placeholder
            && Guid.TryParse(file.Id, out _)
            && Extraction.GetTracks(file).Length > 0);

    private bool HasWatched(User person)
    {
        var since = clock.GetUtcNow().UtcDateTime - RecentlyWatched;

        // Who was not even here needs no look at the library.
        return !(person.LastActivityDate < since)
            && Find(new(person) { MediaTypes = [MediaType.Video], OrderBy = [(ItemSortBy.DatePlayed, SortOrder.Descending)], Limit = 1 })
                .Any(last => data.GetUserData(person, last)?.LastPlayedDate >= since);
    }

    private IReadOnlyList<BaseItem> FindBegun(User person) =>
        Find(new(person) { IsResumable = true, MediaTypes = [MediaType.Video], OrderBy = [(ItemSortBy.DatePlayed, SortOrder.Descending)], Limit = MostBegun });

    private IReadOnlyList<BaseItem> FindNextUp(User person) =>
        series.GetNextUp(new NextUpQuery { User = person, Limit = MostSeries, EnableTotalRecordCount = false }, new DtoOptions(false)).Items;

    private IEnumerable<BaseItem> FindAfter(User person, BaseItem now, int most, bool? isPlayed = null) => now is not Episode { ParentIndexNumber: { } season, IndexNumber: { } number } episode
        ? []
        : Find(new(person)
        {
            AncestorIds = [episode.SeriesId],
            IncludeItemTypes = [BaseItemKind.Episode],
            IsPlayed = isPlayed,
            MinParentAndIndexNumber = (season, number + 1),
            OrderBy = [(ItemSortBy.ParentIndexNumber, SortOrder.Ascending), (ItemSortBy.IndexNumber, SortOrder.Ascending)],
            Limit = most,
        });

    private IReadOnlyList<BaseItem> FindNew() => Find(new()
    {
        IncludeItemTypes = [BaseItemKind.Movie, BaseItemKind.Episode],
        HasSubtitles = true,
        MinDateCreated = clock.GetUtcNow().UtcDateTime - RecentlyAdded,
        OrderBy = [(ItemSortBy.DateCreated, SortOrder.Descending)],
        Limit = MostNew,
    });

    private IReadOnlyList<BaseItem> Find(InternalItemsQuery query)
    {
        query.Recursive = true;
        query.IsVirtualItem = false;
        query.EnableTotalRecordCount = false;
        query.DtoOptions = new(false);
        return library.GetItemList(query);
    }
}
