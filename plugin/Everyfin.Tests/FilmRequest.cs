using System.Net;
using System.Security.Claims;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Abstractions;
using Microsoft.AspNetCore.Mvc.Controllers;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.AspNetCore.Routing;

namespace Jellyfin.Plugin.Everyfin.Tests;

/// <summary>A request to one of Jellyfin's controllers, as a filter sees it.</summary>
internal static class FilmRequest
{
    public static ResourceExecutingContext New(
        Guid title, string controller, string action, string query = "", Guid? person = null, string? device = null, string address = "192.168.1.20", string? channel = null, string? token = null)
    {
        var route = new RouteData();
        route.Values["itemId"] = title.ToString("N");
        route.Values["streamId"] = channel;
        var about = new ControllerActionDescriptor { ControllerName = controller, ActionName = action };
        var http = new DefaultHttpContext();
        http.Features.Set<IHttpRequestLifetimeFeature>(new Line());
        http.Features.Set<IHttpResponseFeature>(new Answer());
        http.Connection.RemoteIpAddress = IPAddress.Parse(address);
        http.Connection.LocalIpAddress = IPAddress.Parse("192.168.1.2");
        http.Request.QueryString = new(query);
        if (person is not null || device is not null)
        {
            Claim[] claims = [new("Jellyfin-UserId", $"{person:N}"), new("Jellyfin-DeviceId", device ?? ""), new("Jellyfin-Token", token ?? "")];
            http.User = new(new ClaimsIdentity(claims, "test"));
        }

        return new(new ActionContext(http, route, about), Array.Empty<IFilterMetadata>(), []);
    }

    /// <summary>Whether the server has cut the line.</summary>
    public static bool IsCut(this ResourceExecutingContext request) => ((Line)request.HttpContext.Features.Get<IHttpRequestLifetimeFeature>()!).IsCut;

    /// <summary>The answer is out.</summary>
    public static Task End(this ResourceExecutingContext request) => ((Answer)request.HttpContext.Features.Get<IHttpResponseFeature>()!).End();

    public static async Task Send(this ResourceExecutingContext request, int bytes) => await request.HttpContext.Response.Body.WriteAsync(new byte[bytes]);

    private sealed class Line : IHttpRequestLifetimeFeature
    {
        public bool IsCut { get; private set; }

        public CancellationToken RequestAborted { get; set; }

        public void Abort() => IsCut = true;
    }

    private sealed class Answer : HttpResponseFeature
    {
        private readonly List<Func<Task>> _whenOut = [];

        public override void OnCompleted(Func<object, Task> callback, object state) => _whenOut.Add(() => callback(state));

        public Task End() => Task.WhenAll(_whenOut.Select(one => one()));
    }
}
