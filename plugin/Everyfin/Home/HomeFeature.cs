using System.Text.Json.Serialization;
using System.Text.Json;
using Jellyfin.Data.Enums;
using Jellyfin.Data;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.ContinueWatching;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Drawing;
using MediaBrowser.Controller.Dto;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.LiveTv;
using MediaBrowser.Controller.TV;
using MediaBrowser.Controller;
using MediaBrowser.Model.Entities;
using MediaBrowser.Model.Library;
using MediaBrowser.Model.Querying;
using Microsoft.AspNetCore.Http;
using User = Jellyfin.Database.Implementations.Entities.User;

namespace Jellyfin.Plugin.Everyfin.Home;

/// <summary>The cards of the first page in one answer. The app asks Jellyfin for the details only when a title is opened.</summary>
[Feature("home", 1)]
internal sealed class HomeFeature(IUserManager users, ILibraryManager library, ITVSeriesManager series, Removals removed,
    IUserDataManager marks, IDisplayPreferencesManager settings, IUserViewManager views, IImageProcessor pictures) : Feature
{
    private const int Limit = 20;
    private const int LongestLook = 3650;

    // Jellyfin's stable item ID for /DisplayPreferences/usersettings (the UTF-16 name as a Jellyfin GUID).
    private static readonly Guid UserSettings = new("3ce5b65d-e116-d731-65d1-efc4a30ec35c");

    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web) { DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull };
    private static readonly HomeSectionType[] Defaults = [HomeSectionType.None, HomeSectionType.Resume, HomeSectionType.ResumeAudio, HomeSectionType.ResumeBook,
        HomeSectionType.LiveTv, HomeSectionType.NextUp, HomeSectionType.LatestMedia, HomeSectionType.None, HomeSectionType.None, HomeSectionType.None];

    internal static IEnumerable<HomeSectionType> Order(IEnumerable<Jellyfin.Database.Implementations.Entities.HomeSection> choices)
    {
        var slots = Defaults.ToArray();
        foreach (var choice in choices.Where(choice => choice.Order >= 0 && choice.Order < slots.Length))
        {
            slots[choice.Order] = choice.Type;
        }

        return slots.Distinct().Where(section => section is HomeSectionType.Resume or HomeSectionType.LiveTv or HomeSectionType.NextUp or HomeSectionType.LatestMedia);
    }

    internal static bool ShowPlace(string? kind, User user) => kind?.ToLowerInvariant() switch
    {
        "movies" or "tvshows" or "music" or "boxsets" or "playlists" or "" or "unknown" => true,
        "livetv" => user.HasPermission(PermissionKind.EnableLiveTvAccess),
        _ => false,
    };

    private object Describe(BaseItem item, User user, int count, BaseItem file)
    {
        string? Tag(ImageType kind) => item.GetImageInfo(kind, 0) is { } image ? pictures.GetImageCacheTag(item, image) : null;
        var episode = item as Episode;
        var programme = item as LiveTvProgram;
        var station = programme is not null && library.GetItemById(programme.ChannelId) is LiveTvChannel channel && channel.IsVisibleStandalone(user) ? channel : null;
        var parent = episode is not null && library.GetItemById(episode.SeriesId) is Series show && show.IsVisibleStandalone(user) ? show : null;
        var parentImage = parent?.GetImageInfo(ImageType.Backdrop, 0);
        var seriesImage = parent?.GetImageInfo(ImageType.Primary, 0);
        var seriesThumb = parent?.GetImageInfo(ImageType.Thumb, 0);
        var mark = programme is null ? marks.GetUserData(user, file) : null;
        var summary = item.Overview;
        if (summary?.Length > 200)
        {
            summary = summary[..(char.IsHighSurrogate(summary[199]) ? 199 : 200)] + "…";
        }

        return new
        {
            id = item.Id.ToString("N"),
            type = programme is not null ? "Program" : episode is null ? "Movie" : "Episode",
            item.Name,
            seriesName = episode?.SeriesName,
            item.IndexNumber,
            item.ParentIndexNumber,
            item.ProductionYear,
            file.RunTimeTicks,
            item.OfficialRating,
            item.CommunityRating,
            width = item.Width > 0 ? (int?)item.Width : null,
            height = item.Height > 0 ? (int?)item.Height : null,
            overview = summary,
            primary = Tag(ImageType.Primary),
            thumb = Tag(ImageType.Thumb),
            backdrop = parentImage is null ? Tag(ImageType.Backdrop) : pictures.GetImageCacheTag(parent!, parentImage),
            parentBackdropItemId = parentImage is null ? null : parent!.Id.ToString("N"),
            seriesPrimary = seriesImage is null ? null : pictures.GetImageCacheTag(parent!, seriesImage),
            parentThumbItemId = seriesThumb is null ? null : parent!.Id.ToString("N"),
            parentThumbImageTag = seriesThumb is null ? null : pictures.GetImageCacheTag(parent!, seriesThumb),
            seriesId = parent?.Id.ToString("N"),
            count = count > 1 ? (int?)count : null,
            userData = mark is null ? null : new { mark.PlaybackPositionTicks, mark.Played },
            channelId = station?.Id.ToString("N"),
            startDate = programme?.StartDate,
            endDate = programme?.EndDate,
            channelName = station?.Name,
        };
    }

    public override void Map(Addresses addresses) => addresses.Get("1", Read);

    internal static IReadOnlyList<BaseItem> Next(ITVSeriesManager series, User user, IEnumerable<Guid> recent, bool isRewatching = false)
    {
        var results = new List<BaseItem>(Limit);
        foreach (var id in recent.Where(id => id != Guid.Empty).Distinct().Take(Limit))
        {
            var next = series.GetNextUp(new NextUpQuery
            {
                User = user,
                SeriesId = id,
                Limit = 1,
                EnableRewatching = isRewatching,
                EnableTotalRecordCount = false,
            }, new DtoOptions(false)).Items;
            if (next is [Episode episode, ..])
            {
                results.Add(episode);
            }
        }

        return results;
    }

    private IResult Read(Frame.Person person, int? nextUpDays, bool? rewatching)
    {
        if (users.GetUserById(person.Id) is not { } user || user.HasPermission(PermissionKind.IsDisabled))
        {
            return Results.NotFound();
        }

        var rows = new List<object>();
        var places = views.GetUserViews(new UserViewQuery { User = user }).ToArray();
        var libraries = places.Select(place => new
        {
            id = place.Id.ToString("N"),
            place.Name,
            collectionType = place switch
            {
                CollectionFolder folder => folder.CollectionType.ToString(),
                UserView group => group.CollectionType.ToString(),
                _ => null
            }
        }).Where(place => ShowPlace(place.collectionType, user));
        var leftOut = removed.LeftOut(user.Id);
        var excluded = user.GetPreferenceValues<Guid>(PreferenceKind.LatestItemExcludes);
        var grouped = user.GetPreferenceValues<Guid>(PreferenceKind.GroupedFolders);
        var roots = library.GetUserRootFolder().GetChildren(user, true).OfType<Folder>().Where(folder => !excluded.Contains(folder.Id)).ToArray();
        var folders = roots.Select(folder => folder.Id).ToArray();

        IReadOnlyList<BaseItem> Find(InternalItemsQuery query, int limit = Limit)
        {
            if (folders.Length == 0 && query.IsAiring != true)
            {
                return [];
            }

            if (query.IsAiring != true && query.AncestorIds.Length == 0)
            {
                query.AncestorIds = folders;
            }

            query.Recursive = true;
            query.IsVirtualItem = false;
            query.Limit = limit;
            query.EnableTotalRecordCount = false;
            query.DtoOptions = new(false);
            return library.GetItemList(query);
        }

        void Add(string kind, IEnumerable<BaseItem> files, string? libraryName = null)
        {
            var visible = new List<(BaseItem Item, BaseItem File)>(Limit);
            foreach (var file in files)
            {
                var item = file;
                if (kind == "continue_watching" && file is Video video && VideoVersions.Main(video) is Guid main)
                {
                    if (leftOut.Contains(file.Id) || !file.IsVisibleStandalone(user) || library.GetItemById(main) is not Video title)
                    {
                        continue;
                    }

                    item = title;
                }

                if (kind is "continue_watching" or "next_up" && (leftOut.Contains(item.Id) || (item is Episode part && leftOut.Contains(part.SeriesId))))
                {
                    continue;
                }

                if ((item is Movie or Episode && item is Video { IsPlaceHolder: false, IsVirtualItem: false } || item is LiveTvProgram)
                    && item.IsVisibleStandalone(user))
                {
                    visible.Add((item, file));
                }
            }

            var cards = visible
                .GroupBy(pair => kind == "latest_in" && pair.Item is Episode episode && episode.SeriesId != Guid.Empty ? episode.SeriesId : pair.Item.Id)
                .Take(Limit).Select(group => Describe(group.First().Item, user, kind == "latest_in" ? group.Count() : 1, group.First().File)).ToArray();
            if (cards.Length > 0)
            {
                rows.Add(new { kind, library = libraryName, items = cards });
            }
        }

        foreach (var section in Order(settings.GetDisplayPreferences(user.Id, UserSettings, "emby").HomeSections))
        {
            switch (section)
            {
                case HomeSectionType.Resume:
                    var resume = new InternalItemsQuery(user)
                    {
                        IncludeItemTypes = [BaseItemKind.Movie, BaseItemKind.Episode],
                        IsResumable = true,
                        OrderBy = [(ItemSortBy.DatePlayed, SortOrder.Descending)],
                    };
                    VideoVersions.IncludeCuts(resume);
                    Add("continue_watching", Find(resume));
                    break;
                case HomeSectionType.LiveTv when user.HasPermission(PermissionKind.EnableLiveTvAccess):
                    Add("on_now", Find(new(user) { IncludeItemTypes = [BaseItemKind.LiveTvProgram], IsAiring = true }));
                    break;
                case HomeSectionType.NextUp:
                    var recent = Find(new(user)
                    {
                        IncludeItemTypes = [BaseItemKind.Episode],
                        IsPlayed = true,
                        OrderBy = [(ItemSortBy.DatePlayed, SortOrder.Descending)],
                    }, Limit * 5);
                    // Jellyfin does not look at the day when it is asked about one series.
                    DateTime? since = nextUpDays is > 0 and <= LongestLook ? DateTime.UtcNow.AddDays(-nextUpDays.Value) : null;
                    var begun = recent.OfType<Episode>().DistinctBy(item => item.SeriesId)
                        .TakeWhile(item => since is null || !(marks.GetUserData(user, item)?.LastPlayedDate < since));
                    Add("next_up", Next(series, user, begun.Select(item => item.SeriesId), rewatching == true));
                    break;
                case HomeSectionType.LatestMedia:
                    foreach (var view in places.Where(view => !excluded.Contains(view.Id)))
                    {
                        Guid[] parents = folders.Contains(view.Id) ? [view.Id] : view is UserView group
                            ? [.. roots.OfType<CollectionFolder>().Where(root => grouped.Contains(root.Id) && root.CollectionType == group.CollectionType).Select(root => root.Id)]
                            : [];
                        if (parents.Length == 0)
                        {
                            continue;
                        }

                        Add("latest_in", Find(new(user)
                        {
                            AncestorIds = parents,
                            IncludeItemTypes = [BaseItemKind.Movie, BaseItemKind.Episode],
                            IsPlayed = user.HidePlayedInLatest ? false : null,
                            OrderBy = [(ItemSortBy.DateCreated, SortOrder.Descending)],
                        }), view.Name);
                    }

                    break;
            }
        }

        return Results.Json(new { rows, libraries, allLibraries = true, face = user.ProfileImage is null ? null : pictures.GetImageCacheTag(user) }, Json);
    }
}
