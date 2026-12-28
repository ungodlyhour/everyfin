using System.Globalization;
using System.Net;
using System.Security.Claims;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc.Controllers;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.AspNetCore.Routing;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>A film, or a part of one, that a request to Jellyfin is about. It keeps nothing of the request, which is another one afterwards.</summary>
internal sealed class Film
{
    /// <summary>Jellyfin makes no longer pieces. Whoever claims so has made up the address.</summary>
    private static readonly TimeSpan LongestPiece = TimeSpan.FromMinutes(1);

    private Film(HttpContext http, RouteValueDictionary route, string controller, string action)
    {
        string? Ask(string name) => http.Request.Query[name] is [{ Length: > 0 } value, ..] ? value : null;

        Title = Guid.TryParse(route["itemId"] as string, out var title) ? title : Guid.Empty;
        Version = Guid.TryParse(Ask("MediaSourceId"), out var version) ? version : Title;
        Channel = route["streamId"] as string ?? Ask("LiveStreamId");
        NamedDevice = Ask("DeviceId");
        Device = NamedDevice ?? (http.User.FindFirstValue("Jellyfin-DeviceId") is { Length: > 0 } signedIn ? signedIn : null);
        SignIn = http.User;
        Playback = Ask("PlaySessionId");
        IsSubtitles = controller == "Subtitle";
        IsList = action == "GetLiveHlsStream" || action.Contains("Playlist", StringComparison.Ordinal);
        IsDownload = controller == "Library" || IsCopyOfOurs(Device, Playback) || (IsList && IsAskedForCopy(http.Request));
        IsWhole = controller == "Videos" && Channel is null && bool.TryParse(Ask("Static"), out var isStatic) && isStatic;
        IsForTheServer = controller == "LiveTv" && http.Connection is { RemoteIpAddress: { } from, LocalIpAddress: var to }
            && (IPAddress.IsLoopback(from) || from.Equals(to));
        Piece = long.TryParse(Ask("ActualSegmentLengthTicks"), CultureInfo.InvariantCulture, out var ticks)
            ? TimeSpan.FromTicks(Math.Clamp(ticks, 0, LongestPiece.Ticks))
            : null;
    }

    /// <summary>What has none, such as a channel that is sent as a file, is one for all.</summary>
    public Guid Title { get; }

    /// <summary>The file, where a title has several.</summary>
    public Guid Version { get; }

    /// <summary>The number of a channel that the server has opened.</summary>
    public string? Channel { get; }

    /// <summary>Some apps do not say which one it is for, nor which playback.</summary>
    public string? Device { get; }

    /// <summary>The device that its address names, for which it certainly is. The sign-in may be that of a phone when a Chromecast plays it.</summary>
    public string? NamedDevice { get; }

    /// <summary>Who has asked, with what Jellyfin knows of that. Nobody has signed in for some of them.</summary>
    public ClaimsPrincipal SignIn { get; }

    /// <summary>The number that the server gave the playback, or that an app has made up.</summary>
    public string? Playback { get; }

    /// <summary>Whoever fetches subtitles waits for them, but they are no film.</summary>
    public bool IsSubtitles { get; }

    /// <summary>Whether it is only the list of the pieces, which a player of a channel asks for again and again.</summary>
    public bool IsList { get; }

    /// <summary>Whether somebody takes it along, as it is or as a copy that Everyfin has made.</summary>
    public bool IsDownload { get; }

    /// <summary>Whether somebody sees it from here, and not only its subtitles or what there is of it.</summary>
    public bool IsPicture => !IsSubtitles && !IsList && !IsDownload;

    /// <summary>Whether the file goes out as it is, so that a part of it is as long as its share of the whole.</summary>
    public bool IsWhole { get; }

    /// <summary>
    /// Whether the server asks itself. It reads a channel by its own address when it converts one, and what comes of that goes out as another
    /// film.
    /// </summary>
    public bool IsForTheServer { get; }

    /// <summary>How long this piece of a converted film is, as its address says. Null for everything else.</summary>
    public TimeSpan? Piece { get; }

    /// <summary>By the names in Jellyfin's code, which tool/plugin_tests holds against real servers.</summary>
    public static Film? Find(ResourceExecutingContext request) =>
        request.ActionDescriptor is ControllerActionDescriptor action && IsFilm(action.ControllerName, action.ActionName)
            ? new(request.HttpContext, request.RouteData.Values, action.ControllerName, action.ActionName)
            : null;

    /// <summary>Whether Everyfin only wants to know what the server would make of a film that somebody takes along.</summary>
    public static bool IsAskedForCopy(HttpRequest request) => request.Query["everyfinCopy"] == "true";

    private static bool IsFilm(string controller, string action) => controller switch
    {
        "Videos" => action.Contains("Stream", StringComparison.Ordinal),
        // An app that ends a conversion asks for that in there, too.
        "DynamicHls" or "HlsSegment" => action.StartsWith("Get", StringComparison.Ordinal) && !action.Contains("Audio", StringComparison.Ordinal),
        "LiveTv" => action is "GetLiveStreamFile" or "GetLiveRecordingFile",
        "Library" => action is "GetFile" or "GetDownload",
        "Subtitle" => action.StartsWith("GetSubtitle", StringComparison.Ordinal),
        _ => false,
    };

    // Everyfin numbers those itself: the device, the time, and which one it is.
    private static bool IsCopyOfOurs(string? device, string? playback) =>
        device is not null
        && playback?.StartsWith($"{device}-", StringComparison.Ordinal) == true
        && playback.Skip(device.Length).All(sign => sign == '-' || char.IsAsciiDigit(sign));
}
