using Jellyfin.Data.Enums;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.Movies;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Library;
using MediaBrowser.Model.Querying;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>The copies at one quality. Two files of the same episode count only once.</summary>
internal sealed class Copy
{
    public Guid? Id { get; set; }

    public Dictionary<int, HashSet<int>> Episodes { get; } = [];

    public void Add(Guid series, int season, int first, int last)
    {
        if (season != 0)
        {
            Id ??= series;
        }

        if (!Episodes.TryGetValue(season, out var numbers))
        {
            Episodes[season] = numbers = [];
        }

        numbers.Add(first);
        while (first < last)
        {
            numbers.Add(++first);
        }
    }
}

internal sealed record Copies(Copy Ordinary, Copy Wide)
{
    public Copy At(bool wide) => wide ? Wide : Ordinary;
}

/// <summary>Only for a Seerr with another library. Readers share the first read and keep the last whole one during a refresh.</summary>
internal sealed class LocalLibrary(ILibraryManager library, TimeProvider clock, ILogger logger)
{
    private static readonly TimeSpan BetweenReads = TimeSpan.FromMinutes(1);
    private static readonly Snapshot Empty = new([]);

    // A string on 10.11, a nullable Guid on 12.
    private static readonly System.Reflection.PropertyInfo Primary = typeof(Video).GetProperty(nameof(Video.PrimaryVersionId))!;

    private readonly Lock _turn = new();
    private Task<Snapshot>? _current;
    private DateTimeOffset _next;
    private volatile bool _old;
    private bool _reading;
    private bool _ended;

    public Task<Snapshot> Prepare()
    {
        lock (_turn)
        {
            if (_ended)
            {
                return Task.FromResult(Empty);
            }

            if (_current is null)
            {
                library.ItemAdded += Changed;
                library.ItemUpdated += Changed;
                library.ItemRemoved += Changed;
            }

            if (_current is null || (_old && !_reading && clock.GetUtcNow() >= _next))
            {
                // A change from now on needs another read, even if it comes before this one finishes.
                _old = false;
                _reading = true;
                var reading = Task.Run(Read);
                _current ??= reading;
            }

            return _current;
        }
    }

    private void Changed(object? sender, ItemChangeEventArgs change) => _old = true;

    public void End()
    {
        lock (_turn)
        {
            _ended = true;
            if (_current is not null)
            {
                library.ItemAdded -= Changed;
                library.ItemUpdated -= Changed;
                library.ItemRemoved -= Changed;
                _current = null;
            }
        }
    }

    private Snapshot Read()
    {
        Snapshot? found = null;
        Exception? failure = null;
        try
        {
            var query = new InternalItemsQuery
            {
                IncludeItemTypes = [BaseItemKind.Movie, BaseItemKind.Series, BaseItemKind.Episode, BaseItemKind.Video],
                Recursive = true,
                GroupByPresentationUniqueKey = false,
                IsVirtualItem = false,
                EnableTotalRecordCount = false,
                DtoOptions = new(false) { Fields = [ItemFields.ProviderIds], EnableImages = false, EnableUserData = false },
            };
            // 12 hides both local and merged versions by default. 10.11 includes them and has no such switch.
            typeof(InternalItemsQuery).GetProperty("IncludeOwnedItems")?.SetValue(query, true);
            found = new(library.GetItemList(query));
        }
        catch (Exception e)
        {
            _old = true;
            failure = e;
        }

        lock (_turn)
        {
            _reading = false;
            if (_ended)
            {
                return Empty;
            }

            _next = clock.GetUtcNow() + BetweenReads;
            if (found is not null)
            {
                _current = Task.FromResult(found);
                return found;
            }
        }

        logger.LogError(failure, "Everyfin could not read the library for the requests");
        return Empty;
    }

    /// <summary>Only IDs, numbers and qualities. A page uses the same snapshot for every card.</summary>
    internal sealed class Snapshot
    {
        private readonly ILookup<(string Kind, int Number), Entry> _titles;
        private readonly ILookup<Guid, Entry> _files;

        public Snapshot(IReadOnlyList<BaseItem> items)
        {
            // On 10.11 an alternate and the second part of a film both have just an owner.
            var versions = items.OfType<Video>().SelectMany(video => video.LocalAlternateVersions).ToHashSet(StringComparer.Ordinal);
            var entries = items.Select(item => Describe(item, versions)).OfType<Entry>().ToArray();
            // Index a series by TVDB only when it has no TMDB number. The groups are then disjoint and cannot disagree.
            _titles = entries.Where(item => item.Tmdb > 0 || item.Tvdb > 0).DistinctBy(item => item.Id)
                .ToLookup(item => item.Tmdb > 0 ? (item.Kind, item.Tmdb) : ("tvdb", item.Tvdb));
            _files = entries.Where(item => item.Parent != Guid.Empty).ToLookup(item => item.Parent);
        }

        public Copies Find(string kind, int tmdb, int tvdb, bool separate)
        {
            var found = new Copies(new(), new());
            var titles = _titles[(kind, tmdb)];
            if (kind == "tv" && tvdb > 0)
            {
                titles = titles.Concat(_titles[("tvdb", tvdb)]);
            }

            foreach (var title in titles)
            {
                if (kind == "movie")
                {
                    found.At(separate && title.Wide).Id ??= title.Id;
                    foreach (var version in _files[title.Id])
                    {
                        found.At(separate && version.Wide).Id ??= version.Id;
                    }

                    continue;
                }

                foreach (var file in _files[title.Id])
                {
                    found.At(separate && file.Wide).Add(title.Id, file.Season, file.First, file.Last);
                    foreach (var version in _files[file.Id])
                    {
                        found.At(separate && version.Wide).Add(title.Id, file.Season, file.First, file.Last);
                    }
                }
            }

            return found;
        }
    }

    private static Entry? Describe(BaseItem item, HashSet<string> versions)
    {
        if (item.IsVirtualItem || item is Video { IsPlaceHolder: true })
        {
            return null;
        }

        int Provider(string name) => int.TryParse(item.ProviderIds.FirstOrDefault(pair => pair.Key.Equals(name, StringComparison.OrdinalIgnoreCase)).Value, out var id) ? id : 0;
        var wide = item.Width > 2000;
        if (item is Series)
        {
            return new(item.Id, "tv", Provider("Tmdb"), Provider("Tvdb"));
        }

        if (item is Episode { ParentIndexNumber: >= 0 and var season, IndexNumber: { } number } episode)
        {
            return new(item.Id, "episode", Parent: episode.SeriesId, Wide: wide, Season: season, First: number, Last: episode.IndexNumberEnd ?? number);
        }

        if (item is Video video && video.ExtraType is null)
        {
            if (!Guid.TryParse(Primary.GetValue(video)?.ToString(), out var primary) && item.OwnerId != Guid.Empty)
            {
                if (!versions.Contains(item.Path))
                {
                    return null;
                }

                primary = item.OwnerId;
            }

            if (item is Movie || primary != Guid.Empty)
            {
                return new(item.Id, "movie", item is Movie ? Provider("Tmdb") : 0, Parent: primary, Wide: wide);
            }
        }

        return null;
    }

    private sealed record Entry(Guid Id, string Kind, int Tmdb = 0, int Tvdb = 0, Guid Parent = default,
        bool Wide = false, int Season = 0, int First = 0, int Last = 0);
}
