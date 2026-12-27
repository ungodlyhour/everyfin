using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Library;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

// Each of them has a namespace of its own, as one that is not only in the tests has by its folder.
#pragma warning disable IDE0130, SA1403

namespace Jellyfin.Plugin.Everyfin.LostParameter
{
    /// <summary>Its constructor needs what is gone.</summary>
    [Feature("lost-parameter", 1)]
    public sealed class LostParameterFeature(global::Gone.IGone gone) : Feature
    {
        public override string GetState() => $"{gone.Count()}";
    }
}

namespace Jellyfin.Plugin.Everyfin.LostMethod
{
    /// <summary>Only an answer that nobody has asked for yet needs what is gone, in another class of its folder.</summary>
    [Feature("lost-method", 1)]
    public sealed class LostMethodFeature(Counting counting) : Feature
    {
        public override void Map(Addresses addresses) => addresses.Get("1/count", () => counting.Count(this));
    }

    public sealed class Counting
    {
        private int _asked;

        public int Count(object from) => ((global::Gone.IGone)from).Count() + _asked++;
    }
}

namespace Jellyfin.Plugin.Everyfin.LostService
{
    /// <summary>Its type is there, but Jellyfin does not hand it out.</summary>
    [Feature("lost-service", 1)]
    public sealed class LostServiceFeature(IDisposable nowhere) : Feature
    {
        public override string GetState() => $"{nowhere}";
    }
}

namespace Jellyfin.Plugin.Everyfin.LostMember
{
    /// <summary>IUserManager.Users is in Jellyfin 10.11.0, which this is built with, and in no later one.</summary>
    [Feature("lost-member", 1)]
    public sealed class LostMemberFeature(IUserManager users) : Feature
    {
        public override string GetState() => $"{users.Users.Count()} people.";
    }
}

namespace Jellyfin.Plugin.Everyfin.Worker
{
    /// <summary>Its work in the background fails.</summary>
    [Feature("worker", 1)]
    public sealed class WorkerFeature : Feature
    {
        public override async Task Run(CancellationToken stop)
        {
            await Task.Yield();
            stop.ThrowIfCancellationRequested();
            throw new InvalidOperationException("The work has failed");
        }
    }
}

namespace Jellyfin.Plugin.Everyfin.Slow
{
    public interface IStart
    {
        void Wait();
    }

    /// <summary>It takes a while to be made.</summary>
    [Feature("slow", 1)]
    public sealed class SlowFeature : Feature
    {
        public SlowFeature(IStart? start = null) => start?.Wait();
    }
}

namespace Jellyfin.Plugin.Everyfin.Clumsy
{
    /// <summary>It can be made, and then everything that it is asked for fails.</summary>
    [Feature("clumsy", 1, 2)]
    public sealed class ClumsyFeature : Feature
    {
        public override JsonObject Describe(Person person) => throw new InvalidOperationException("No description");

        public override void Map(Addresses addresses)
        {
            addresses.Get("1/fails", string () => throw new InvalidOperationException("No answer"));
            addresses.Get("1/breaks", async (HttpContext context) =>
            {
                await context.Response.WriteAsync("half");
                await context.Response.Body.FlushAsync();
                throw new InvalidOperationException("No more of it");
            });
        }

        public override Func<ResourceExecutedContext?, Task>? Look(ResourceExecutingContext request)
        {
            request.Result = new StatusCodeResult(403);
            return request.HttpContext.Request.Headers.ContainsKey("X-Clumsy-Later")
                ? LookLater(request)
                : throw new InvalidOperationException("Cannot look");
        }

        public override object GetSettings() => throw new InvalidOperationException("No settings");

        public override Task<string?> SaveSettings(JsonElement settings) => throw new InvalidOperationException("No room");

        public override string GetState() => throw new InvalidOperationException("No state");

        private static Func<ResourceExecutedContext?, Task> LookLater(ResourceExecutingContext request)
        {
            request.Result = null;
            return _ => throw new InvalidOperationException("Cannot look at the answer");
        }
    }
}
