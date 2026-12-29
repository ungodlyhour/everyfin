using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Entities.TV;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Session;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.Querying;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Controllers;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.Extensions.Primitives;
using Video = MediaBrowser.Controller.Entities.Video;

namespace Jellyfin.Plugin.Everyfin.ContinueWatching;

/// <summary>Leaves titles out of Continue watching and Next up in every app, without changing what anybody has watched.</summary>
[Feature("watching", 1)]
internal sealed class WatchingFeature(Kept kept, Removals removed, ILibraryManager library, IUserManager users, ISessionManager sessions) : Feature
{
    internal const string Name = "watching";

    // A distant page must never turn a small request into an arbitrarily large one.
    private const int MostFromStart = 1000;

    private volatile Settings _settings = kept.GetSettings<Settings>(Name) ?? new(true);

    public override JsonObject Describe(Person person) => new() { ["on"] = _settings.IsOn };

    public override void Map(Addresses addresses)
    {
        addresses.Put("1/removed/{title}", (Person person, Guid title) => Change(person, title, true));
        addresses.Delete("1/removed/{title}", (Person person, Guid title) => Change(person, title, false));
    }

    public override Task Run(CancellationToken stop) => removed.Run(sessions, stop);

    public override object GetSettings() => _settings;

    public override Task<string?> SaveSettings(JsonElement settings)
    {
        var changed = settings.Deserialize<Settings>(JsonSerializerOptions.Web)!;
        kept.SetSettings(Name, changed);
        _settings = changed;
        return Task.FromResult<string?>(null);
    }

    public override Func<ResourceExecutedContext?, Task>? Look(ResourceExecutingContext request)
    {
        if (!_settings.IsOn || removed.IsEmpty || request.ActionDescriptor is not ControllerActionDescriptor action)
        {
            return null;
        }

        var http = request.HttpContext.Request;
        if (!IsList(action, http))
        {
            return null;
        }

        // Jellyfin still authorises the list. An administrator may ask for somebody else's.
        var query = http.Query;
        var asked = action.ActionName is "GetResumeItemsLegacy" or "GetItemsByUserIdLegacy"
            ? request.RouteData.Values["userId"]?.ToString() : (string?)query["userId"];
        var person = ReadId(asked) ?? Person.Find(request.HttpContext.User)?.Id;
        if (person is null || removed.For(person.Value) is not { Count: > 0 } titles
            || ReadId(query["seriesId"]) is not null
            || (ReadId(query["parentId"]) is { } parent && library.GetItemById(parent) is Series or Season))
        {
            return null;
        }

        var start = Number(query["startIndex"]) ?? 0;
        var limit = Number(query["limit"]);
        if (start < 0 || limit < 0)
        {
            return null;
        }

        var fromStart = start <= MostFromStart && (limit ?? 0) <= MostFromStart - start && (start > 0 || limit > 0);
        if (fromStart)
        {
            var wider = new Dictionary<string, StringValues>(query, StringComparer.OrdinalIgnoreCase) { ["startIndex"] = "0" };
            if (limit.HasValue)
            {
                wider["limit"] = Math.Min(MostFromStart, (long)start + limit.Value + titles.Count).ToString(CultureInfo.InvariantCulture);
            }

            http.Query = new QueryCollection(wider);
        }

        request.HttpContext.Items[this] = new Page(titles, fromStart ? start : null, limit);
        return null;
    }

    public override object? BeforeSending(ActionContext request, object answer)
    {
        if (request.HttpContext.Items[this] is not Page wanted)
        {
            return null;
        }

        if (answer is not QueryResult<BaseItemDto> page)
        {
            throw new InvalidDataException("Unknown answer to Continue watching or Next up");
        }

        var left = page.Items.Where(item => !wanted.Titles.Contains(item.Id)
            && !(item.SeriesId is { } series && wanted.Titles.Contains(series))).ToList();
        var skipped = page.Items.Count - left.Count;
        if (wanted.Start is { } start)
        {
            return new QueryResult<BaseItemDto>(start, Math.Max(0, page.TotalRecordCount - skipped), [.. left.Skip(start).Take(wanted.Limit ?? int.MaxValue)]);
        }

        return skipped == 0 ? null : new QueryResult<BaseItemDto>(page.StartIndex, Math.Max(0, page.TotalRecordCount - skipped), left);
    }

    private static bool IsList(ControllerActionDescriptor action, HttpRequest request) => action.ControllerName switch
    {
        "Items" when action.ActionName is "GetItems" or "GetItemsByUserIdLegacy" =>
            string.Equals(request.Query["filters"], "IsResumable", StringComparison.OrdinalIgnoreCase)
            && StartsWith(request.Query["sortBy"], "DatePlayed") && StartsWith(request.Query["sortOrder"], "Descending"),
        "Items" => action.ActionName is "GetResumeItems" or "GetResumeItemsLegacy",
        "TvShows" => action.ActionName == "GetNextUp",
        _ => false,
    };

    private static bool StartsWith(string? list, string first) =>
        list is not null && list.Split(',', 2)[0].Equals(first, StringComparison.OrdinalIgnoreCase);

    private static int? Number(string? value) => string.IsNullOrEmpty(value) ? null : int.Parse(value, CultureInfo.InvariantCulture);

    private sealed record Page(IReadOnlySet<Guid> Titles, int? Start, int? Limit);

    private static Guid? ReadId(string? value)
    {
        var id = string.IsNullOrEmpty(value) ? Guid.Empty : Guid.Parse(value);
        return id == Guid.Empty ? null : id;
    }

    private IResult Change(Person person, Guid title, bool remove)
    {
        if (!_settings.IsOn)
        {
            return Results.NotFound();
        }

        if (title == Guid.Empty || users.GetUserById(person.Id) is not { } user || library.GetItemById(title) is not { } item
            || item is not (Video or Series) || !item.IsVisibleStandalone(user))
        {
            return Results.StatusCode(StatusCodes.Status403Forbidden);
        }

        var changed = removed.Change(person.Id, title, remove);
        return Results.Json(new { state = remove ? "removed" : "restored", changed }, JsonSerializerOptions.Web);
    }

    internal sealed record Settings(bool IsOn);
}
