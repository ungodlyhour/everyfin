using System.Text.Json;
using System.Text.Json.Nodes;
using Jellyfin.Plugin.Everyfin.Frame;

namespace Jellyfin.Plugin.Everyfin.Subtitles;

/// <summary>
/// Has subtitles ready before somebody asks for them. Jellyfin reads a whole film for that otherwise, while they wait. It is on until somebody
/// turns it off. An app only hears whether it is on: it asks Jellyfin for subtitles as always.
/// </summary>
[Feature("subtitles", 1)]
public sealed class SubtitlesFeature : Feature
{
    /// <summary>Under which its settings and notes are kept, too.</summary>
    public const string Name = "subtitles";

    private const long Gigabyte = 1_000_000_000;
    private const long Megabyte = 1_000_000;

    private readonly Kept _kept;
    private readonly Preparation _preparation;
    private readonly NextEpisode _next;
    private readonly Shelf _shelf;
    private readonly Quiet _quiet;
    private readonly Workshop _workshop;

    public SubtitlesFeature(Kept kept, Preparation preparation, NextEpisode next, Shelf shelf, Quiet quiet, Workshop workshop)
    {
        (_kept, _preparation, _next, _shelf, _quiet, _workshop) = (kept, preparation, next, shelf, quiet, workshop);
        _preparation.IsOn = (kept.GetSettings<SubtitlesSettings>(Name) ?? new(true)).IsOn;
    }

    public override JsonObject Describe(Person person) => new() { ["on"] = _preparation.IsOn };

    public override Task Run(CancellationToken stop) => Task.WhenAll(_workshop.Run(_preparation, stop), _workshop.Run(_next, stop));

    public override object GetSettings() => new SubtitlesSettings(_preparation.IsOn);

    public override Task<string?> SaveSettings(JsonElement settings)
    {
        var changed = settings.Deserialize<SubtitlesSettings>(JsonSerializerOptions.Web)!;
        _kept.SetSettings(Name, changed);
        _preparation.IsOn = changed.IsOn;
        return Task.FromResult<string?>(null);
    }

    public override string GetState()
    {
        var ready = _shelf.Count switch
        {
            0 => "Nothing is ready yet.",
            1 => $"Ready: 1 title, {DescribeRoom(_shelf.Bytes)}.",
            _ => $"Ready: {_shelf.Count} titles, {DescribeRoom(_shelf.Bytes)}.",
        };
        return _quiet.HasRoom || !_preparation.IsOn ? ready : $"{ready} It goes on once {Quiet.LeastRoomInGigabytes} GB are free.";
    }

    /// <summary>A few subtitles are small, but not nothing.</summary>
    private static string DescribeRoom(long bytes) => bytes switch
    {
        < Gigabyte => $"{Math.Max(1, bytes / Megabyte)} MB",
        _ => $"{Math.Round((double)bytes / Gigabyte)} GB",
    };
}

public sealed record SubtitlesSettings(bool IsOn);
