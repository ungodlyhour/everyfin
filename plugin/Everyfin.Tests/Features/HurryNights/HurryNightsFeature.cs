using Jellyfin.Plugin.Everyfin.Downloads;
using Jellyfin.Plugin.Everyfin.Frame;

namespace Jellyfin.Plugin.Everyfin.HurryNights;

/// <summary>Has downloads that failed tried again within a second, as "hurry" does with everything else. It is only in the tests.</summary>
[Feature("hurry-nights", 1)]
public sealed class HurryNightsFeature : Feature
{
    public HurryNightsFeature(Conversion conversion) => (conversion.BetweenLooks, conversion.BetweenTries) = (TimeSpan.FromSeconds(1), TimeSpan.FromSeconds(1));
}
