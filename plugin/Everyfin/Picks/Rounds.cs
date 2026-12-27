using System.Collections.Concurrent;
using System.Security.Cryptography;

namespace Jellyfin.Plugin.Everyfin.Picks;

/// <summary>Everybody who chooses something right now. That is only in memory, and gone half an hour after they have asked for the last time.</summary>
internal sealed class Rounds(TimeProvider clock)
{
    /// <summary>More than people have a use for. Each takes some megabytes with a large library, so then the oldest goes.</summary>
    internal const int Most = 20;

    internal static readonly TimeSpan Patience = TimeSpan.FromMinutes(30);

    private readonly ConcurrentDictionary<string, Round> _all = new();

    public int Count => _all.Count;

    public Round Open(Guid person)
    {
        Tidy(Most - 1);

        // Nobody can guess it, so whoever knows it was told by the app that has opened it.
        Round round = new(RandomNumberGenerator.GetHexString(32, lowercase: true), clock.GetTimestamp());
        round.Add(person);
        return _all[round.Id] = round;
    }

    public Round? Find(string id)
    {
        if (!_all.TryGetValue(id, out var round) || IsOver(round))
        {
            return null;
        }

        round.LastUsed = clock.GetTimestamp();
        return round;
    }

    /// <summary>Forgets what is over, and the oldest when there are more than so many.</summary>
    public void Tidy(int most = Most)
    {
        foreach (var old in _all.Values.OrderByDescending(round => round.LastUsed).Where((round, at) => at >= most || IsOver(round)))
        {
            _all.TryRemove(old.Id, out _);
        }
    }

    private bool IsOver(Round round) => clock.GetElapsedTime(round.LastUsed) >= Patience;
}
