using System.Text.Json.Nodes;
using Microsoft.AspNetCore.Http;

namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>
/// What an app may ask Seerr, and what stays of the answer. Seerr itself tells everybody the names of all people and who asked for what, so
/// nothing is handed on that is not in here. What comes from TMDB stays as it is. What Seerr says about this server and its people is cut down
/// to what is named here.
/// </summary>
internal static class Questions
{
    private const string MediaInfo = "mediaInfo";
    private const string Asker = "requestedBy";
    private const int Refused = 3;

    /// <summary>A 0 stands for any number.</summary>
    private static readonly Dictionary<string, Action<JsonNode?, SeerrPerson>> All = new(StringComparer.Ordinal)
    {
        ["settings/public"] = Keep(
            "initialized", "mediaServerType", "applicationTitle", "locale", "movie4kEnabled", "series4kEnabled", "partialRequestsEnabled",
            "enableSpecialEpisodes", "hideAvailable", "hideRequested"),
        ["settings/discover"] = Keep("id", "type", "order", "isBuiltIn", "enabled", "title", "data"),
        ["auth/me"] = Keep("id", "displayName", "jellyfinUserId", "permissions"),
        ["user/0/settings/main"] = Keep("locale"),
        ["user/0/quota"] = KeepAll,
        ["user/0/requests"] = TidyRequests,
        ["request"] = TidyRequests,
        ["request/count"] = KeepAll,
        ["service/sonarr/lookup/0"] = Keep("tvdbId", "title", "year", "overview"),
        ["search"] = TidyTitles,
        ["discover/trending"] = TidyTitles,
        ["discover/movies"] = TidyTitles,
        ["discover/movies/upcoming"] = TidyTitles,
        ["discover/movies/genre/0"] = TidyTitles,
        ["discover/movies/studio/0"] = TidyTitles,
        ["discover/tv"] = TidyTitles,
        ["discover/tv/upcoming"] = TidyTitles,
        ["discover/tv/genre/0"] = TidyTitles,
        ["discover/tv/network/0"] = TidyTitles,
        ["genres/movie"] = KeepAll,
        ["genres/tv"] = KeepAll,
        ["movie/0"] = TidyTitles,
        ["movie/0/recommendations"] = TidyTitles,
        ["tv/0"] = TidyTitles,
        ["tv/0/recommendations"] = TidyTitles,
        ["collection/0"] = TidyTitles,
        ["person/0"] = TidyTitles,
        ["person/0/combined_credits"] = TidyTitles,
    };

    private static readonly HashSet<string> Parameters = new(StringComparer.Ordinal)
    {
        "language", "page", "query", "genre", "keywords", "watchRegion", "watchProviders", "take", "skip", "filter", "sort",
    };

    private static readonly Action<JsonNode?, SeerrPerson> KeepWords = Keep("message", "error");
    private static readonly Action<JsonNode?, SeerrPerson> KeepNumber = Keep("id");
    private static readonly Action<JsonNode?, SeerrPerson> KeepRights = Keep("id", "permissions");
    private static readonly Action<JsonNode?, SeerrPerson> KeepName = Keep("id", "displayName");
    private static readonly Action<JsonNode?, SeerrPerson> KeepAccount = Keep("id", "displayName", "email");
    private static readonly Action<JsonNode?, SeerrPerson> KeepRequest = Keep("id", "status", "type", "is4k", "createdAt", "updatedAt", "seasons", "media", Asker);
    private static readonly Action<JsonNode?, SeerrPerson> KeepSeason = Keep("seasonNumber", "status", "status4k");
    private static readonly Action<JsonNode?, SeerrPerson> KeepDownload = Keep("status", "size", "sizeLeft", "timeLeft", "downloadId", "episode");
    private static readonly Action<JsonNode?, SeerrPerson> KeepMedia = Keep(
        "id", "mediaType", "tmdbId", "tvdbId", "status", "status4k", "jellyfinMediaId", "jellyfinMediaId4k", "lastSeasonChange", "seasons",
        "downloadStatus", "downloadStatus4k", "requests");

    /// <summary>Whether an app may ask this.</summary>
    public static bool IsKnown(string path) => All.ContainsKey(ReplaceNumbers(path));

    /// <summary>The parameters that an app needs, written as they came.</summary>
    public static string PickParameters(QueryString query)
    {
        var picked = query.ToString().TrimStart('?').Split('&').Where(one => Parameters.Contains(one.Split('=')[0]));
        return string.Join('&', picked) is { Length: > 0 } some ? $"?{some}" : "";
    }

    /// <summary>Leaves what the reader may see. Returns whether the answer can contain titles to look up here.</summary>
    public static bool Tidy(string path, SeerrAnswer answer)
    {
        var keep = answer.Reader.IsMatched && path == "auth/me" ? KeepRights : All[ReplaceNumbers(path)];
        Tidy(answer, keep);
        // Earlier apps check for a Jellyfin even when they connect through this plugin.
        if (answer.Reader.IsMatched && path == "settings/public" && answer.Status == StatusCodes.Status200OK && answer.Says is JsonObject facts)
        {
            facts["mediaServerType"] = 2;
        }

        return answer.Reader.IsMatched && (keep == TidyTitles || keep == TidyRequests);
    }

    /// <summary>The same with what Seerr says when a request was made or changed.</summary>
    public static void TidyChange(SeerrAnswer answer) => Tidy(answer, TidyRequest);

    private static void Tidy(SeerrAnswer answer, Action<JsonNode?, SeerrPerson> tidy)
    {
        var isRefusal = answer.Status is StatusCodes.Status202Accepted or >= StatusCodes.Status300MultipleChoices;
        (isRefusal ? KeepWords : tidy)(answer.Says, answer.Reader);
    }

    private static string ReplaceNumbers(string path) => string.Join('/', path.Split('/').Select(part => IsNumber(part) ? "0" : part));

    private static bool IsNumber(string part) => part.Length is > 0 and < 11 && part.All(char.IsAsciiDigit);

    private static Action<JsonNode?, SeerrPerson> Keep(params string[] names)
    {
        var kept = names.ToHashSet(StringComparer.Ordinal);
        return (says, _) =>
        {
            foreach (var thing in Each(says))
            {
                foreach (var (name, _) in thing.Where(field => !kept.Contains(field.Key)).ToArray())
                {
                    thing.Remove(name);
                }
            }
        };
    }

    private static void KeepAll(JsonNode? says, SeerrPerson reader)
    {
    }

    /// <summary>Titles are in all kinds of lists. How this server stands with one always has the same name.</summary>
    private static void TidyTitles(JsonNode? says, SeerrPerson reader)
    {
        foreach (var part in says is JsonArray list ? list : [])
        {
            TidyTitles(part, reader);
        }

        foreach (var (name, part) in says as JsonObject ?? [])
        {
            (name == MediaInfo ? TidyMedia : (Action<JsonNode?, SeerrPerson>)TidyTitles)(part, reader);
        }
    }

    private static void TidyMedia(JsonNode? says, SeerrPerson reader)
    {
        KeepMedia(says, reader);
        foreach (var media in Each(says))
        {
            KeepSeason(media["seasons"], reader);
            KeepDownload(media["downloadStatus"], reader);
            KeepDownload(media["downloadStatus4k"], reader);
            // That somebody else was refused is nothing that others hear.
            if (media["requests"] is JsonArray requests)
            {
                var hidden = requests.Where(request => IsRefused(request) && !reader.SeesOthers && !IsFrom(reader, request));
                hidden.ToList().ForEach(request => requests.Remove(request));
            }

            TidyRequest(media["requests"], reader);
        }
    }

    private static void TidyRequests(JsonNode? says, SeerrPerson reader)
    {
        Keep("pageInfo", "results")(says, reader);
        TidyRequest(says?["results"], reader);
    }

    /// <summary>One request or several. What they ask for stays, because it says how a title stands. Who did is only for whoever may see that, and whoever decides sees their account as in Seerr.</summary>
    private static void TidyRequest(JsonNode? says, SeerrPerson reader)
    {
        KeepRequest(says, reader);
        foreach (var request in Each(says))
        {
            if (!reader.SeesOthers && !IsFrom(reader, request))
            {
                request.Remove(Asker);
            }

            // Several people can share an account of Plex, whose name is then not theirs.
            var keep = reader switch
            {
                { Decides: true } => KeepAccount,
                { SeesOthers: false, IsMatched: true } => KeepNumber,
                _ => KeepName,
            };
            keep(request[Asker], reader);
            KeepSeason(request["seasons"], reader);
            TidyMedia(request["media"], reader);
        }
    }

    private static bool IsFrom(SeerrPerson reader, JsonNode? request) => Seerr.Read<int>((request as JsonObject)?[Asker], "id") == reader.Number;

    private static bool IsRefused(JsonNode? request) => Seerr.Read<int>(request, "status") == Refused;

    private static IEnumerable<JsonObject> Each(JsonNode? says) => says switch
    {
        JsonObject one => [one],
        JsonArray several => several.OfType<JsonObject>(),
        _ => [],
    };
}
