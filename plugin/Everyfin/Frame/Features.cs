using System.Reflection;
using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>
/// The one service that Jellyfin gets from the plugin. It needs nothing that a Jellyfin could lack, because one that cannot be made ends the
/// server. It makes, runs and ends the features, each behind its <see cref="GuardedFeature"/>.
/// </summary>
public sealed class Features(IServiceProvider jellyfin, ILogger<Features> logger, IEnumerable<Type> types, TimeProvider clock) : IHostedService, IDisposable
{
    private const string Deleted = "Everything was deleted. It begins anew when Jellyfin starts again.";
    private const string CannotForget = "Everyfin cannot forget what it noted for people who are gone";

    private static readonly TimeSpan TimeToStop = TimeSpan.FromSeconds(5);
    private static readonly TimeSpan Day = TimeSpan.FromDays(1);

    private readonly CancellationTokenSource _stop = new();
    private readonly Parts _parts = new(jellyfin, clock);
    private Task _made = Task.CompletedTask;
    private GuardedFeature[] _all = [];
    private Watching? _watching;
    private int _hasWatchingFailed;
    private Entrance? _entrance;

    /// <summary>Whether a browser that opens the server's own address is led to Everyfin.</summary>
    internal bool LeadsHere => _entrance is { IsOurs: true };

    public static IEnumerable<Type> FindAll(Assembly plugin) =>
        plugin.GetTypes().Where(type => type.IsDefined(typeof(FeatureAttribute), inherit: false)).OrderBy(type => type.FullName, StringComparer.Ordinal);

    public Task StartAsync(CancellationToken cancellationToken)
    {
        // The server does not wait for it, but whoever asks for a feature does.
        _made = Task.Run(Make, CancellationToken.None);
        return Task.CompletedTask;
    }

    public async Task StopAsync(CancellationToken cancellationToken)
    {
        Stop();
        await WaitForWork();
    }

    public void Dispose() => _stop.Dispose();

    /// <summary>What an app hears that asks for this person.</summary>
    public async Task<JsonObject> Describe(Person person)
    {
        await _made;
        return new()
        {
            ["plugin"] = typeof(Features).Assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()!.InformationalVersion,
            ["features"] = Collect(feature => feature.Describe(person)),
        };
    }

    /// <summary>What the page of settings shows.</summary>
    public async Task<JsonObject> GetSettings()
    {
        await _made;
        return new() { ["features"] = Collect(feature => feature.GetSettings()) };
    }

    public async Task<(bool IsOn, string? Problem)> SaveSettings(string name, JsonElement settings) =>
        await Find(name) is { } feature ? await feature.SaveSettings(settings) : (false, null);

    /// <summary>
    /// Ends every feature until Jellyfin starts again, and deletes what they have kept. Returns a sentence about what is left, or null.
    /// </summary>
    public async Task<string?> DeleteEverything()
    {
        await _made;
        foreach (var feature in _all)
        {
            feature.End(Deleted);
        }

        await WaitForWork();
        try
        {
            var left = _parts.GetRequiredService<Kept>().DeleteEverything();
            return left.Count == 0 ? null : $"Could not be deleted: {string.Join(", ", left)}";
        }
        catch (Exception e)
        {
            logger.LogWarning(e, "Everyfin cannot delete what it has kept");
            return "Nothing could be deleted. The log says why.";
        }
    }

    internal async Task<GuardedFeature?> Find(string name)
    {
        await _made;
        return _all.FirstOrDefault(feature => feature.Says.Name.Equals(name, StringComparison.OrdinalIgnoreCase));
    }

    /// <summary>Shows a request to every feature, until one refuses it. What this returns wants to know how it ended.</summary>
    internal List<Func<ResourceExecutedContext?, Task>> Look(ResourceExecutingContext request)
    {
        Watch(request);
        var after = new List<Func<ResourceExecutedContext?, Task>>();
        if (request.Result is not null)
        {
            return after;
        }

        foreach (var feature in _all)
        {
            if (feature.Look(request) is { } one)
            {
                after.Add(one);
            }

            if (request.Result is not null)
            {
                break;
            }
        }

        return after;
    }

    internal object BeforeSending(ActionContext request, object answer)
    {
        foreach (var feature in _all)
        {
            answer = feature.BeforeSending(request, answer);
        }

        return answer;
    }

    private void Watch(ResourceExecutingContext request)
    {
        try
        {
            _watching?.Look(request);
        }
        catch (Exception e)
        {
            // The film goes out. Whoever has a limit of time is counted again with the next request, so it stays on, and says so only once.
            request.Result = null;
            if (Interlocked.Exchange(ref _hasWatchingFailed, 1) == 0)
            {
                logger.LogWarning(e, "Everyfin could not see who watches");
            }
        }
    }

    private JsonObject Collect(Func<GuardedFeature, JsonNode> ask) =>
        new(_all.Select(feature => KeyValuePair.Create<string, JsonNode?>(feature.Says.Name, ask(feature))));

    private void Make()
    {
        try
        {
            // Services are told of the end only once every open request is over, which is too late for whoever has something to end.
            jellyfin.GetRequiredService<IHostApplicationLifetime>().ApplicationStopping.Register(Stop);
            var all = types.Select(type => new GuardedFeature(type, logger, _stop.Token)).ToArray();
            foreach (var feature in all)
            {
                feature.Make(_parts, jellyfin);
            }

            _watching = _parts.Find<Watching>();
            _entrance = _parts.Find<Entrance>();
            _all = all;
            _ = ForgetWhoIsGone();
        }
        catch (Exception e)
        {
            logger.LogWarning(e, "Everyfin goes on without its features");
        }
    }

    private async Task ForgetWhoIsGone()
    {
        try
        {
            var (people, kept) = (_parts.GetRequiredService<People>(), _parts.GetRequiredService<Kept>());
            using var timer = new PeriodicTimer(Day, clock);
            do
            {
                Forget(people, kept);
            }
            while (await timer.WaitForNextTickAsync(_stop.Token));
        }
        catch (OperationCanceledException)
        {
            // The server ends.
        }
        catch (Exception e)
        {
            logger.LogWarning(e, CannotForget);
        }
    }

    // What fails today may work tomorrow.
    private void Forget(People people, Kept kept)
    {
        try
        {
            var left = kept.ForgetAllBut(people.GetIds());
            if (left.Count > 0)
            {
                logger.LogWarning(CannotForget + ". Could not be deleted: {Left}", string.Join(", ", left));
            }
        }
        catch (Exception e)
        {
            logger.LogWarning(e, CannotForget);
        }
    }

    private void Stop()
    {
        try
        {
            _stop.Cancel();
        }
        catch (AggregateException e)
        {
            logger.LogWarning(e, "A feature of Everyfin failed when it was told to stop");
        }
    }

    private Task<Task> WaitForWork() => Task.WhenAny(FinishWork(), Task.Delay(TimeToStop));

    // A server can end while they are still being made, and each begins to work as soon as it is.
    private async Task FinishWork()
    {
        await _made;
        await Task.WhenAll(_all.Select(feature => feature.Work));
    }
}
