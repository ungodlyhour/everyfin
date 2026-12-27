using System.Collections.Concurrent;
using System.Collections.Immutable;
using System.Net;
using MediaBrowser.Controller.Session;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.MediaInfo;
using Microsoft.AspNetCore.Http;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// Whose a film is that goes out. Jellyfin gives one to anybody who has its address, so what says it best goes first: the sign-in, the number
/// that Jellyfin gave the playback, who has asked for this title from the same address, and who is signed in there.
/// </summary>
public sealed class Viewers(ISessionManager sessions, TimeProvider clock)
{
    /// <summary>For so long somebody may leave a film paused and go on with it.</summary>
    private static readonly TimeSpan Memory = TimeSpan.FromDays(1);

    private readonly ConcurrentDictionary<string, ImmutableDictionary<Guid, long>> _known = new();
    private long _lastTidied = clock.GetTimestamp();

    /// <summary>Remembers who has asked how to play a title, and the numbers that Jellyfin has given out for that.</summary>
    internal void Note(Person person, Guid title, HttpContext http, object? answer)
    {
        var place = title == Guid.Empty ? null : GetPlace(title, http);
        var (playback, sources) = answer switch
        {
            PlaybackInfoResponse said => (said.PlaySessionId, said.MediaSources),
            LiveStreamResponse said => (null, [said.MediaSource]),
            _ => (null, []),
        };
        foreach (var clue in sources.SelectMany(GetNumbers).Append(playback).Append(place).OfType<string>())
        {
            Note(person, clue);
        }

        Tidy();
    }

    /// <summary>Everybody it could be. One person when that is certain, and nobody when nothing is known.</summary>
    internal IReadOnlyCollection<Guid> Find(Film film, HttpContext http)
    {
        if (http.User.Identity?.IsAuthenticated == true)
        {
            // A key is nobody.
            return Person.Find(http.User) is { } person ? [person.Id] : [];
        }

        foreach (var clue in new[] { film.Playback, film.Channel, GetPlace(film.Title, http) })
        {
            if (clue is not null && Recall(clue) is { Length: > 0 } known)
            {
                return known;
            }
        }

        var address = GetAddress(http);
        return [.. sessions.Sessions.Where(session => session.RemoteEndPoint == address && session.UserId != Guid.Empty).Select(session => session.UserId).Distinct()];
    }

    private static string GetPlace(Guid title, HttpContext http) => $"{title:N} {GetAddress(http)}";

    /// <summary>As Jellyfin writes it for the devices that are signed in.</summary>
    private static string GetAddress(HttpContext http)
    {
        var address = http.Connection.RemoteIpAddress ?? IPAddress.Loopback;
        return $"{(address.IsIPv4MappedToIPv6 ? address.MapToIPv4() : address)}";
    }

    /// <summary>An opened channel has a second one in its address, by which it can be had as a file.</summary>
    private static IEnumerable<string?> GetNumbers(MediaSourceInfo source) =>
        [source.LiveStreamId, source.Path?.Split("/LiveStreamFiles/") is [_, var file] ? file.Split('/')[0] : null];

    private void Note(Person person, string clue) => _known.AddOrUpdate(
        clue,
        _ => ImmutableDictionary<Guid, long>.Empty.Add(person.Id, clock.GetTimestamp()),
        (_, known) => known.SetItem(person.Id, clock.GetTimestamp()));

    private Guid[] Recall(string clue) =>
        _known.TryGetValue(clue, out var known) ? [.. known.Where(one => IsRecent(one.Value)).Select(one => one.Key)] : [];

    private bool IsRecent(long noted) => clock.GetElapsedTime(noted) < Memory;

    private void Tidy()
    {
        if (clock.GetElapsedTime(Interlocked.Read(ref _lastTidied)) < Memory)
        {
            return;
        }

        Interlocked.Exchange(ref _lastTidied, clock.GetTimestamp());
        foreach (var known in _known.Where(known => !known.Value.Values.Any(IsRecent)))
        {
            _known.TryRemove(known);
        }
    }
}
