using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Limits;
using Jellyfin.Plugin.Everyfin.Subtitles;

namespace Jellyfin.Plugin.Everyfin.Hurry;

/// <summary>Has what waits for minutes begin at once, so that tool/test_plugin_in_jellyfin.py need not wait, too. It is only in the tests.</summary>
[Feature("hurry", 1)]
internal sealed class HurryFeature : Feature
{
    private readonly Watching _watching;
    private readonly Shelf _shelf;
    private readonly Keeper _keeper;
    private readonly TimeProvider _clock;

    public HurryFeature(Quiet quiet, Watching watching, Workshop workshop, Preparation preparation, Shelf shelf, Keeper keeper, TimeProvider clock)
    {
        (_watching, _shelf, _keeper, _clock) = (watching, shelf, keeper, clock);
        quiet.Head = TimeSpan.Zero;
        watching.Patience = TimeSpan.FromSeconds(3);
        workshop.Pace = TimeSpan.FromSeconds(1);
        preparation.BetweenLooks = TimeSpan.FromSeconds(1);
    }

    public override void Map(Addresses addresses)
    {
        addresses.Get("1/watching", () => new { isSomebody = _watching.IsSomebody }, Who.Administrators);
        addresses.Post("1/most", SetMost, Who.Administrators);
        addresses.Post("1/left", SetLeft, Who.Administrators);
    }

    /// <summary>The room that subtitles may take.</summary>
    private object SetMost(HurryRoom room)
    {
        _shelf.Most = room.Bytes;
        return new { state = "set" };
    }

    /// <summary>Somebody has watched so much today that they have so much left.</summary>
    private object SetLeft(HurryLeft left)
    {
        var allowance = _keeper.Find(left.Person)!;
        var loaded = new Loaded(allowance.Left - TimeSpan.FromSeconds(left.Seconds), new());
        allowance.Count(allowance.Note.Day, _clock.GetElapsedTime(0), TimeSpan.Zero, [], [], [loaded]);
        return new { state = "set" };
    }
}

public sealed record HurryRoom(long Bytes);

public sealed record HurryLeft(Guid Person, double Seconds);
