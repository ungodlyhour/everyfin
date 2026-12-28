using System.Reflection;
using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Stands between a feature and the server. What the feature throws ends here.</summary>
internal sealed class GuardedFeature(Type type, ILogger logger, CancellationToken serverStops)
{
    private const string DoesNotFit = "Does not work with this version of Jellyfin. The log says why.";
    private const string CannotBeShown = "Its settings cannot be shown. The log says why.";
    private const string HasStopped = "Stopped because of an error, until Jellyfin starts again. The log says more.";

    /// <summary>So many different ones are in the log until the next start.</summary>
    private const int MostFaults = 50;

    private readonly CancellationTokenSource _stop = CancellationTokenSource.CreateLinkedTokenSource(serverStops);
    private readonly HashSet<string> _said = [];
    private volatile Feature? _feature;
    private Addresses? _addresses;

    public FeatureAttribute Says { get; } = type.GetCustomAttribute<FeatureAttribute>()!;

    /// <summary>Why it is off, for the page. Null while it is on.</summary>
    public string? Problem { get; private set; }

    /// <summary>Its work in the background.</summary>
    public Task Work { get; private set; } = Task.CompletedTask;

    public void Make(Parts parts, IServiceProvider jellyfin)
    {
        try
        {
            var feature = parts.Make(type);
            var addresses = new Addresses(jellyfin);
            feature.Map(addresses);
            _addresses = addresses;
            Problem = null;
            _feature = feature;
            Work = Task.Run(() => Run(feature));
        }
        catch (Exception e)
        {
            TurnOff(e, DoesNotFit);
        }
    }

    /// <summary>Turns it off until Jellyfin starts again.</summary>
    public void End(string why)
    {
        Problem ??= why;
        _feature = null;
        try
        {
            _stop.Cancel();
        }
        catch (AggregateException e)
        {
            Say(e);
        }
    }

    public JsonObject Describe(Person person)
    {
        var described = Try(feature => (JsonObject)feature.Describe(person).DeepClone()) ?? new() { ["on"] = false };
        described["v"] = new JsonArray([.. Says.Versions.Select(version => JsonValue.Create(version))]);
        return described;
    }

    public Address? Find(string method, string path, HttpContext context)
    {
        if (_feature is null || _addresses?.Find(method, path) is not { } found)
        {
            return null;
        }

        context.Request.RouteValues = found.Values;
        return found.Address;
    }

    /// <summary>Has an address answered. Apps take a status above 500 for a server that is away, so a fault of ours is a 424.</summary>
    public async Task Answer(Address address, HttpContext context)
    {
        try
        {
            await address.Answer(context);
        }
        catch (OperationCanceledException) when (context.RequestAborted.IsCancellationRequested)
        {
            // Whoever asked has gone.
        }
        catch (Exception e)
        {
            Say(e);
            if (context.Response.HasStarted)
            {
                context.Abort();
                return;
            }

            context.Response.Clear();
            context.Response.StatusCode = StatusCodes.Status424FailedDependency;
            await context.Response.WriteAsJsonAsync(new { state = "failed" });
        }
    }

    /// <summary>Shows it a request to Jellyfin. When it fails there, the request goes on.</summary>
    public Func<ResourceExecutedContext?, Task>? Look(ResourceExecutingContext request)
    {
        try
        {
            if (_feature?.Look(request) is { } after)
            {
                return done => Finish(after, done);
            }
        }
        catch (Exception e)
        {
            request.Result = null;
            Say(e);
        }

        return null;
    }

    public object BeforeSending(ActionContext request, object answer)
    {
        try
        {
            return _feature?.BeforeSending(request, answer) ?? answer;
        }
        catch (Exception e)
        {
            Say(e);
            return answer;
        }
    }

    /// <summary>What cannot be shown is a problem, too. The page would send empty fields back.</summary>
    public JsonObject GetSettings()
    {
        if (_feature is not { } feature)
        {
            return new() { ["problem"] = Problem };
        }

        try
        {
            var settings = JsonSerializer.SerializeToNode(feature.GetSettings(), JsonSerializerOptions.Web);
            return new() { ["settings"] = settings, ["state"] = Try(one => one.GetState()) };
        }
        catch (Exception e)
        {
            Say(e);
            return new() { ["problem"] = CannotBeShown };
        }
    }

    public async Task<SettingsTest?> TestSettings(JsonElement settings)
    {
        try
        {
            return _feature is { } feature ? await feature.TestSettings(settings) : null;
        }
        catch (Exception e)
        {
            Say(e);
            return new("Could not test these settings. The log says why.");
        }
    }

    /// <summary>Returns what is wrong with them. False when the feature is off.</summary>
    public async Task<(bool IsOn, string? Problem)> SaveSettings(JsonElement settings)
    {
        if (_feature is not { } feature)
        {
            return (false, null);
        }

        try
        {
            return (true, await feature.SaveSettings(settings));
        }
        catch (Exception e)
        {
            Say(e);
            return (true, $"Not saved: {e.Message}");
        }
    }

    private async Task Run(Feature feature)
    {
        try
        {
            await feature.Run(_stop.Token);
        }
        catch (OperationCanceledException) when (_stop.IsCancellationRequested)
        {
            // As it was told to.
        }
        catch (Exception e)
        {
            TurnOff(e, HasStopped);
        }
    }

    private async Task Finish(Func<ResourceExecutedContext?, Task> after, ResourceExecutedContext? done)
    {
        try
        {
            await after(done);
        }
        catch (Exception e)
        {
            Say(e);
        }
    }

    private T? Try<T>(Func<Feature, T> ask)
        where T : class?
    {
        try
        {
            return _feature is { } feature ? ask(feature) : null;
        }
        catch (Exception e)
        {
            Say(e);
            return null;
        }
    }

    private void TurnOff(Exception e, string problem)
    {
        Say(e);
        End(e is InvalidDataException or PlatformNotSupportedException ? e.Message : problem);
    }

    // A fault in every request would fill the log.
    private void Say(Exception e)
    {
        lock (_said)
        {
            if (_said.Count == MostFaults || !_said.Add(e.Message))
            {
                return;
            }
        }

        logger.LogWarning(e, "{Feature} of Everyfin has failed. The server and the rest of Everyfin go on", Says.Name);
    }
}
