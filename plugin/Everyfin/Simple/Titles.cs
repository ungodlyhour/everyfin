using Jellyfin.Data;
using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.ContinueWatching;
using MediaBrowser.Controller.Dto;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Audio;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.LiveTv;
using MediaBrowser.Controller.Playlists;
using MediaBrowser.Controller.TV;
using MediaBrowser.Model.Entities;
using MediaBrowser.Model.Querying;

namespace Jellyfin.Plugin.Everyfin.Simple;

internal sealed record Playback(string Id, long PositionTicks, bool Played, long? RunTimeTicks);

internal sealed record Beginning(string Start, Playback? Version = null);

/// <summary>Check both people's access before giving out an ID. Only the owner gets the ID of what comes next.</summary>
internal sealed class Titles(ILibraryManager library, ITVSeriesManager series, IUserDataManager data, Removals removed, TimeProvider clock, IMediaSourceManager sources)
{
    // Jellyfin 12 keeps progress separately and normally hides alternate versions from /Items.
    private static readonly System.Reflection.PropertyInfo? Owned = typeof(InternalItemsQuery).GetProperty("IncludeOwnedItems");
    private static readonly System.Reflection.PropertyInfo Primary = typeof(Video).GetProperty(nameof(Video.PrimaryVersionId))!;

    public BaseItem? Find(Guid id, User owner, User caller)
    {
        if (id == Guid.Empty || library.GetItemById(id) is not { } item || !Exists(item)
            || !(item is Video or Series or MusicAlbum or Playlist or PhotoAlbum or Book or LiveTvChannel || HasPictures(owner, item)))
        {
            return null;
        }

        if (!Visible(item, owner) || (owner.Id != caller.Id && !Visible(item, caller)))
        {
            return null;
        }

        if (Owned is not null && item is Video video && Primary.GetValue(video) is Guid main)
        {
            return library.GetItemById(main) is Video film && Exists(film) && Visible(film, owner) && Visible(film, caller) ? film : null;
        }

        return item;
    }

    // Jellyfin also puts photos in ordinary folders in a mixed library.
    private bool HasPictures(User owner, BaseItem item) => item.GetType() == typeof(Folder) && library.GetItemList(new(owner)
    {
        AncestorIds = [item.Id],
        IncludeItemTypes = [BaseItemKind.Photo],
        IsVirtualItem = false,
        Limit = 1,
        EnableTotalRecordCount = false,
        DtoOptions = new(false),
    }).Count > 0;

    public static bool MayOpen(User owner, BaseItem item) =>
        item is Book or PhotoAlbum || item.GetType() == typeof(Folder) || owner.HasPermission(PermissionKind.EnableMediaPlayback);

    public bool CanStart(User owner, BaseItem item) => MayOpen(owner, item) && (item is not Series || Next(owner, item) is not null);

    public Beginning? Start(User owner, BaseItem item)
    {
        var start = item is Series ? Next(owner, item) : item;
        if (start is null)
        {
            return null;
        }

        return Owned is not null && start is Video video ? Latest(owner, video) : new(start.Id.ToString("N"));
    }

    internal Beginning? Latest(User owner, Video video)
    {
        var main = Primary.GetValue(video) as Guid? ?? video.Id;
        if (library.RetrieveItem(main) is not Video film || !Exists(film) || !Visible(film, owner))
        {
            return null;
        }

        var versions = sources.GetStaticMediaSources(film, false);
        if (versions.Count < 2)
        {
            return new(main.ToString("N"));
        }

        var latest = data.GetUserData(owner, film)?.LastPlayedDate;
        Playback? playback = null;
        foreach (var source in versions)
        {
            if (Guid.TryParse(source.Id, out var id) && id != main && library.RetrieveItem(id) is Video other
                && Exists(other) && Visible(other, owner) && data.GetUserData(owner, other) is { LastPlayedDate: { } date } mark
                && (latest is null || date > latest))
            {
                latest = date;
                playback = new(id.ToString("N"), mark.PlaybackPositionTicks, mark.Played, other.RunTimeTicks);
            }
        }

        return new(main.ToString("N"), playback);
    }

    private BaseItem? Next(User owner, BaseItem item)
    {
        var next = series.GetNextUp(new NextUpQuery
        {
            User = owner,
            SeriesId = item.Id,
            EnableResumable = true,
            EnableTotalRecordCount = false,
            Limit = 1,
        }, new DtoOptions(false)).Items;
        return next is [Episode episode, ..] && Exists(episode) && Visible(episode, owner) ? episode : First(owner, item, 1) ?? First(owner, item, 0);
    }

    public Beginning? CarryOn(User owner)
    {
        var hidden = removed.LeftOut(owner.Id);
        var excluded = owner.GetPreferenceValues<Guid>(PreferenceKind.LatestItemExcludes);
        var query = new InternalItemsQuery(owner)
        {
            Recursive = true,
            IsResumable = true,
            IsVirtualItem = false,
            MediaTypes = [MediaType.Video],
            OrderBy = [(ItemSortBy.DatePlayed, SortOrder.Descending)],
            Limit = 20,
            EnableTotalRecordCount = false,
            DtoOptions = new(false),
        };
        if (excluded.Length > 0)
        {
            query.AncestorIds = [.. library.GetUserRootFolder().GetChildren(owner, true).OfType<Folder>()
                .Select(folder => folder.Id).Except(excluded)];
            if (query.AncestorIds.Length == 0)
            {
                return null;
            }
        }

        Owned?.SetValue(query, true);
        query.StartIndex = 0;
        while (true)
        {
            var recent = library.GetItemList(query);
            foreach (var item in recent.OfType<Video>())
            {
                if (hidden.Contains(item.Id) || (item is Episode episode && hidden.Contains(episode.SeriesId))
                    || !Exists(item) || !Visible(item, owner)
                    || data.GetUserData(owner, item) is not { Played: false, PlaybackPositionTicks: > 0 } mark)
                {
                    continue;
                }

                if (Owned is not null && Primary.GetValue(item) is Guid main)
                {
                    if (hidden.Contains(main) || library.GetItemById(main) is not Video film || !Exists(film) || !Visible(film, owner)
                        || (film is Episode part && hidden.Contains(part.SeriesId)))
                    {
                        continue;
                    }

                    return new(main.ToString("N"), new(item.Id.ToString("N"), mark.PlaybackPositionTicks, false, item.RunTimeTicks));
                }

                return new(item.Id.ToString("N"));
            }

            if (recent.Count < query.Limit)
            {
                return null;
            }

            query.StartIndex += recent.Count;
        }
    }

    public Guid? OnNow(User owner, BaseItem? item)
    {
        if (item is not LiveTvChannel channel)
        {
            return null;
        }

        var now = clock.GetUtcNow().UtcDateTime;
        var programmes = library.GetItemList(new(owner)
        {
            IncludeItemTypes = [BaseItemKind.LiveTvProgram],
            ChannelIds = [channel.Id],
            MaxStartDate = now,
            MinEndDate = now,
            Limit = 2,
            EnableTotalRecordCount = false,
            DtoOptions = new(false),
        });
        return programmes.FirstOrDefault(one => one.EndDate > now && Visible(one, owner))?.Id;
    }

    private static bool Exists(BaseItem item) => !item.IsVirtualItem && item is not Video { IsPlaceHolder: true };

    private static bool Visible(BaseItem item, User person) =>
        (item is not LiveTvChannel || person.HasPermission(PermissionKind.EnableLiveTvAccess)) && item.IsVisibleStandalone(person);

    private BaseItem? First(User owner, BaseItem show, int season) => library.GetItemList(new(owner)
    {
        Recursive = true,
        SeriesPresentationUniqueKey = show.GetPresentationUniqueKey(),
        IncludeItemTypes = [BaseItemKind.Episode],
        IsVirtualItem = false,
        MinParentAndIndexNumber = (season, 0),
        OrderBy = [(ItemSortBy.ParentIndexNumber, SortOrder.Ascending), (ItemSortBy.IndexNumber, SortOrder.Ascending)],
        Limit = 1,
        EnableTotalRecordCount = false,
        DtoOptions = new(false),
    }).FirstOrDefault(item => Exists(item) && Visible(item, owner));
}
