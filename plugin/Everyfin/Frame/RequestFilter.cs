using Microsoft.AspNetCore.Mvc.Filters;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// The one filter that Jellyfin gets from the plugin. It stands in every request to the server, so it needs nothing, and what a feature
/// throws in it is over before it comes here.
/// </summary>
public sealed class RequestFilter(Features features) : IAsyncResourceFilter
{
    public async Task OnResourceExecutionAsync(ResourceExecutingContext context, ResourceExecutionDelegate next)
    {
        var after = features.Look(context);
        var done = context.Result is null ? await next() : null;
        foreach (var one in after)
        {
            await one(done);
        }
    }
}
