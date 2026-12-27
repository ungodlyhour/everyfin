using System.Collections.Concurrent;
using Jellyfin.Plugin.Everyfin.Frame;
using Jellyfin.Plugin.Everyfin.Picks;

namespace Jellyfin.Plugin.Everyfin.Tests.Picks.Limited;

/// <summary>Stands for the limits of children: it says how long somebody may still watch, and hears who watches together. It also shows the rounds.</summary>
[Feature("limited", 1)]
internal sealed class LimitedFeature : Feature
{
    public LimitedFeature(TimeLeft time, Together together, Rounds rounds)
    {
        time.Of = person => Left.TryGetValue(person, out var left) ? left : null;
        (Together, Rounds) = (together, rounds);
    }

    /// <summary>Of whoever has a limit in a test.</summary>
    public static ConcurrentDictionary<Guid, TimeSpan> Left { get; } = [];

    public static Together? Together { get; private set; }

    public static Rounds? Rounds { get; private set; }
}
