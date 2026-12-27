using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;

namespace Jellyfin.Plugin.Everyfin.Front;

/// <summary>Has whoever opens the server's own address get Everyfin, once an administrator wants that. No app has to know of it.</summary>
[Feature("front", 1)]
public sealed class FrontFeature : Feature
{
    private const string Name = "front";

    private readonly Kept _kept;
    private readonly Entrance _entrance;

    public FrontFeature(Kept kept, Entrance entrance)
    {
        (_kept, _entrance) = (kept, entrance);
        _entrance.IsOurs = (kept.GetSettings<FrontSettings>(Name) ?? new(false)).IsOn;
    }

    public override JsonObject Describe(Person person) => new() { ["on"] = _entrance.IsOurs };

    /// <summary>When everything is deleted, Jellyfin goes on without it at once.</summary>
    public override Task Run(CancellationToken stop)
    {
        stop.Register(() => _entrance.IsOurs = false);
        return Task.CompletedTask;
    }

    public override object GetSettings() => new FrontSettings(_entrance.IsOurs);

    public override Task<string?> SaveSettings(JsonElement settings)
    {
        var changed = settings.Deserialize<FrontSettings>(JsonSerializerOptions.Web)!;
        _kept.SetSettings(Name, changed);
        _entrance.IsOurs = changed.IsOn;
        return Task.FromResult<string?>(null);
    }
}

public sealed record FrontSettings(bool IsOn);
