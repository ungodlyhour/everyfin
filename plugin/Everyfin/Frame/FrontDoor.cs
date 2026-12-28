using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Configuration;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// The one step that the plugin puts before those of Jellyfin. Jellyfin leads whoever opens the server's bare address on to its own page, and
/// while <see cref="Entrance"/> says so, a browser is led to Everyfin instead. Only that answer is changed, once Jellyfin has given it: what
/// it does not lead there stays as it is. Like <see cref="RequestFilter"/> it stands in every request to the server, so it needs nothing.
/// </summary>
public sealed class FrontDoor(Features features, IConfiguration configuration) : IStartupFilter
{
    /// <summary>Jellyfin's own name for where it leads people, which is "web/", or the list of its addresses where it runs without a page.</summary>
    private const string JellyfinsPage = "DefaultRedirectPath";

    /// <summary>Every browser has one of these in its name. An app on an iPhone that shows a page has neither.</summary>
    private static readonly string[] Browsers = ["Safari/", "Firefox/"];

    /// <summary>What apps on Android and on an Xbox have there when they show a page. Jellyfin's own open this address, and need its page.</summary>
    private static readonly string[] Apps = ["; wv)", "WebView2", "Jellyfin"];

    public Action<IApplicationBuilder> Configure(Action<IApplicationBuilder> next) => app =>
    {
        app.Use(Answer);
        next(app);
    };

    private Task Answer(HttpContext context, RequestDelegate next) =>
        features.LeadsHere && HttpMethods.IsGet(context.Request.Method) && IsBrowser(context.Request.Headers.UserAgent.ToString())
            ? LeadHere(context, next)
            : next(context);

    private async Task LeadHere(HttpContext context, RequestDelegate next)
    {
        var (path, answer) = (context.Request.Path.ToUriComponent(), context.Response);
        await next(context);
        if (!answer.HasStarted && Find(path, answer.Headers.Location.ToString()) is { } here && WebFolder.IsWhole)
        {
            answer.Headers.Location = here;
            // Tomorrow this may lead elsewhere again.
            answer.Headers.CacheControl = "no-store";
        }
    }

    /// <summary>
    /// Where Everyfin is, as seen from the path, when that is the server's own address and Jellyfin leads from there to its page. It leads there
    /// from everything outside of its folder as well, if it has one, and says each time how one gets there from the path.
    /// </summary>
    private string? Find(string path, string target)
    {
        if (configuration[JellyfinsPage] is not { Length: > 0 } page || !target.EndsWith(page, StringComparison.Ordinal))
        {
            return null;
        }

        var folder = target[..^page.Length];
        var isBare = path is "" or "/" || $"{path}/".EndsWith($"/{folder}", StringComparison.OrdinalIgnoreCase);
        return isBare ? $"{folder}everyfin/" : null;
    }

    private static bool IsBrowser(string name) =>
        Browsers.Any(one => name.Contains(one, StringComparison.Ordinal)) && !Apps.Any(one => name.Contains(one, StringComparison.Ordinal));
}
