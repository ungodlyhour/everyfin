using System.Collections.Immutable;
using System.Threading.Channels;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Session;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.ContinueWatching;

/// <summary>Only people with something left out. A list never waits for a file, even while somebody changes it.</summary>
internal sealed class Removals
{
    private readonly Kept _kept;
    private readonly Lock _turn = new();
    private readonly Channel<Guid> _toWrite = Channel.CreateUnbounded<Guid>();
    private readonly ILibraryManager _library;
    private readonly IMediaSourceManager _sources;
    private readonly ILogger<Removals> _logger;
    private bool _reported;
    private volatile ImmutableDictionary<Guid, ImmutableHashSet<Guid>> _all = ImmutableDictionary<Guid, ImmutableHashSet<Guid>>.Empty;

    public Removals(Kept kept, ILogger<Removals> logger, ILibraryManager library, IMediaSourceManager sources)
    {
        _kept = kept;
        _library = library;
        _sources = sources;
        _logger = logger;
        foreach (var person in kept.WithNotes(WatchingFeature.Name))
        {
            var titles = kept.GetNote<ImmutableHashSet<Guid>>(WatchingFeature.Name, person);
            if (titles is null)
            {
                logger.LogWarning("Everyfin could not read a note for Continue watching. This person's lists are unchanged");
            }
            else if (!titles.IsEmpty)
            {
                _all = _all.Add(person.Id, titles);
            }
        }
    }

    public bool IsEmpty => _all.IsEmpty;

    public ImmutableHashSet<Guid> For(Guid person) => _all.GetValueOrDefault(person, ImmutableHashSet<Guid>.Empty);

    public ImmutableHashSet<Guid> LeftOut(Guid person) =>
        _kept.GetSettings<WatchingFeature.Settings>(WatchingFeature.Name) is { IsOn: false } ? [] : For(person);

    public bool Change(Guid person, Guid title, bool remove)
    {
        lock (_turn)
        {
            var before = For(person);
            var after = remove ? before.Add(title) : before.Remove(title);
            if (after == before)
            {
                return false;
            }

            _kept.SetNote(WatchingFeature.Name, after, new(person));
            Remember(person, after);
            return true;
        }
    }

    private void Remember(Guid person, ImmutableHashSet<Guid> after) =>
        _all = after.IsEmpty ? _all.Remove(person) : _all.SetItem(person, after);

    public async Task Run(ISessionManager sessions, CancellationToken stop)
    {
        sessions.PlaybackStart += Played;
        _library.ItemRemoved += Deleted;
        using var end = stop.Register(() => _toWrite.Writer.TryComplete());
        try
        {
            await foreach (var person in _toWrite.Reader.ReadAllAsync(CancellationToken.None))
            {
                lock (_turn)
                {
                    _kept.SetNote(WatchingFeature.Name, For(person), new(person));
                }
            }
        }
        finally
        {
            sessions.PlaybackStart -= Played;
            _library.ItemRemoved -= Deleted;
        }
    }

    private void Played(object? sender, PlaybackProgressEventArgs started)
    {
        if (started.Session?.UserId is not { } player || !_all.ContainsKey(player) || started.Item is not Video item)
        {
            return;
        }

        lock (_turn)
        {
            var left = For(player).Remove(item.Id);
            if (Guid.TryParse(started.MediaSourceId, out var version))
            {
                left = left.Remove(version);
            }

            if (item is Episode episode)
            {
                left = left.Remove(episode.SeriesId);
            }

            if (!left.IsEmpty)
            {
                left = WithoutVersions(item, left);
            }

            WriteLater(player, left);
        }
    }

    private ImmutableHashSet<Guid> WithoutVersions(Video item, ImmutableHashSet<Guid> left)
    {
        try
        {
            // As in Picks, only a fresh copy knows every version on Jellyfin 12.
            foreach (var source in _sources.GetStaticMediaSources(_library.RetrieveItem(item.Id) ?? item, false))
            {
                if (Guid.TryParse(source.Id, out var version))
                {
                    left = left.Remove(version);
                }
            }
        }
        catch (Exception error)
        {
            if (!_reported)
            {
                _reported = true;
                _logger.LogWarning(error, "Everyfin could not find the other versions for Continue watching");
            }
        }

        return left;
    }

    private void Deleted(object? sender, ItemChangeEventArgs deleted)
    {
        if (!IsEmpty && deleted.Item is { } item)
        {
            lock (_turn)
            {
                foreach (var (person, titles) in _all)
                {
                    WriteLater(person, titles.Remove(item.Id));
                }
            }
        }
    }

    // A removal on another device may come before the file is written. Only the person's name goes in the queue.
    private void WriteLater(Guid person, ImmutableHashSet<Guid> after)
    {
        if (after != For(person))
        {
            Remember(person, after);
            _toWrite.Writer.TryWrite(person);
        }
    }
}
