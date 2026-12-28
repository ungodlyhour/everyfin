using System.Text.Json.Nodes;
using static Jellyfin.Plugin.Everyfin.Requests.Seerr;

namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>For one answer from a Seerr that knows another library. Only Jellyfin can say what is here.</summary>
internal sealed class LocalTitles(LocalLibrary.Snapshot library, SeerrPerson reader)
{
    private const int Unknown = 1;
    private const int Approved = 2;
    private const int Partial = 4;
    private const int Available = 5;
    private const int Blocked = 6;

    public void Apply(string path, JsonObject says)
    {
        if (path == "request" || path.StartsWith("request/", StringComparison.Ordinal) || path.EndsWith("/requests", StringComparison.Ordinal))
        {
            if (says["results"] is JsonArray requests)
            {
                foreach (var request in requests.OfType<JsonObject>())
                {
                    AdaptRequest(request);
                }
            }
            else
            {
                AdaptRequest(says);
            }
        }
        else
        {
            var kind = path.Split('/') is [var type, _] && type is "movie" or "tv" ? type : null;
            AdaptTitle(says, kind);
        }
    }

    private void AdaptTitle(JsonObject title, string? kind = null)
    {
        kind ??= Read<string>(title, "mediaType") ?? Read<string>(title["mediaInfo"], "mediaType");
        if (kind is "movie" or "tv" && Read<int>(title, "id") is > 0 and var number)
        {
            var media = title["mediaInfo"] as JsonObject;
            if (media is not null && ((Read<string>(media, "mediaType") is { } type && type != kind)
                || (Read<int?>(media, "tmdbId") is { } id && id != number)))
            {
                title.Remove("mediaInfo");
                media = null;
            }

            var tvdb = Read<int?>(title["externalIds"], "tvdbId") ?? Read<int>(media, "tvdbId");
            var here = Find(kind, number, tvdb);
            if (media is null && (here.Ordinary.Id is not null || here.Wide.Id is not null))
            {
                media = new() { ["mediaType"] = kind, ["tmdbId"] = number };
                title["mediaInfo"] = media;
            }

            if (media is not null)
            {
                media["mediaType"] ??= kind;
                media["tmdbId"] ??= number;
                AdaptMedia(media, here, title["seasons"]);
            }

            return;
        }

        foreach (var field in new[] { "results", "parts", "cast", "crew", "knownFor" })
        {
            foreach (var card in Each(title[field]))
            {
                AdaptTitle(card);
            }
        }
    }

    private static IEnumerable<JsonObject> Each(JsonNode? nodes) => nodes is JsonArray list ? list.OfType<JsonObject>() : [];

    private Copies Find(string? kind, int tmdb, int tvdb) => kind is "movie" or "tv" && tmdb > 0
        ? library.Find(kind, tmdb, tvdb, kind == "movie" ? reader.Movie4k : reader.Series4k)
        : new(new(), new());

    private void AdaptMedia(JsonObject media, Copies here, JsonNode? seasons = null)
    {
        var series = Read<string>(media, "mediaType") == "tv";
        var counts = new Dictionary<int, int?>();
        var listed = new Dictionary<int, JsonObject>();
        if (series)
        {
            foreach (var season in Each(seasons))
            {
                counts[Read<int>(season, "seasonNumber")] = Read<int?>(season, "episodeCount");
            }

            foreach (var season in Each(media["seasons"]))
            {
                listed[Read<int>(season, "seasonNumber")] = season;
            }

            foreach (var number in here.Ordinary.Episodes.Keys.Concat(here.Wide.Episodes.Keys))
            {
                if (!listed.ContainsKey(number))
                {
                    var season = new JsonObject { ["seasonNumber"] = number, ["status"] = Unknown, ["status4k"] = Unknown };
                    (media["seasons"] ??= new JsonArray()).AsArray().Add(season);
                    listed.Add(number, season);
                }
            }
        }

        // Declining a film can clear its availability in Seerr. Keep what Seerr said for that decision.
        AdaptCopy(here.Ordinary, "status", "seerrStatus", "jellyfinMediaId");
        AdaptCopy(here.Wide, "status4k", "seerrStatus4k", "jellyfinMediaId4k");
        foreach (var request in Each(media["requests"]))
        {
            AdaptRequest(request, here);
        }

        void AdaptCopy(Copy copy, string status, string original, string id)
        {
            if (Read<int?>(media, status) is { } before)
            {
                media[original] = before;
            }

            media.Remove(id);
            var complete = true;
            if (series)
            {
                foreach (var number in counts.Keys.Union(listed.Keys))
                {
                    var season = listed.GetValueOrDefault(number);
                    var count = copy.Episodes.GetValueOrDefault(number)?.Count ?? 0;
                    var full = count > 0 && (counts.GetValueOrDefault(number) is { } expected
                        ? count >= expected
                        : Read<int>(season, status) == Available);
                    if (season is not null)
                    {
                        SetAvailability(season, status, count > 0, full);
                    }

                    if (number > 0 && !full)
                    {
                        complete = false;
                    }
                }
            }

            SetAvailability(media, status, copy.Id is not null, complete);
            if (copy.Id is { } local)
            {
                media[id] = local.ToString("N");
            }
        }
    }

    private static void SetAvailability(JsonObject media, string status, bool present, bool complete)
    {
        if (Read<int>(media, status) == Blocked)
        {
            return;
        }

        if (present)
        {
            media[status] = complete ? Available : Partial;
        }
        else if (Read<int>(media, status) is Partial or Available)
        {
            media[status] = Unknown;
        }
    }

    private void AdaptRequest(JsonObject request, Copies? here = null)
    {
        if (request["media"] is JsonObject media)
        {
            here = Find(Read<string>(media, "mediaType"), Read<int>(media, "tmdbId"), Read<int>(media, "tvdbId"));
            AdaptMedia(media, here);
        }

        // Older apps also take a finished request or one of its seasons to mean it has arrived here.
        var copy = here?.At(Read<bool>(request, "is4k"));
        var arrived = copy?.Id is not null;
        if (Read<string>(request, "type") == "tv" || request["seasons"] is JsonArray { Count: > 0 })
        {
            arrived = request["seasons"] is JsonArray { Count: > 0 };
            foreach (var season in Each(request["seasons"]))
            {
                if (copy?.Episodes.ContainsKey(Read<int>(season, "seasonNumber")) != true)
                {
                    ClearFinished(season);
                    arrived = false;
                }
            }
        }

        if (!arrived)
        {
            ClearFinished(request);
        }
    }

    private static void ClearFinished(JsonObject request)
    {
        if (Read<int>(request, "status") == Available)
        {
            request["status"] = Approved;
        }
    }
}
