using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Subtitles;

namespace Jellyfin.Plugin.Everyfin.Hurry;

/// <summary>Has what waits for minutes begin at once, so that tool/test_plugin_in_jellyfin.py need not wait, too. It is only in the tests.</summary>
[Feature("hurry", 1)]
public sealed class HurryFeature : Feature
{
    private readonly Watching _watching;
    private readonly Shelf _shelf;

    public HurryFeature(Quiet quiet, Watching watching, Workshop workshop, Preparation preparation, Shelf shelf)
    {
        (_watching, _shelf) = (watching, shelf);
        quiet.Head = TimeSpan.Zero;
        watching.Patience = TimeSpan.FromSeconds(3);
        workshop.Pace = TimeSpan.FromSeconds(1);
        preparation.BetweenLooks = TimeSpan.FromSeconds(1);
    }

    public override void Map(Addresses addresses)
    {
        addresses.Get("1/watching", () => new { isSomebody = _watching.IsSomebody }, Who.Administrators);
        addresses.Post("1/most", SetMost, Who.Administrators);
    }

    /// <summary>The room that subtitles may take.</summary>
    private object SetMost(HurryRoom room)
    {
        _shelf.Most = room.Bytes;
        return new { state = "set" };
    }
}

public sealed record HurryRoom(long Bytes);
