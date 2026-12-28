using System.Globalization;

namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>What an administrator has given somebody for one day alone, without what was taken back of it.</summary>
/// <param name="note">What was noted of them, one after another. Null when there were none.</param>
internal sealed class Gifts(string? note = null)
{
    private readonly List<Gift> _all = [.. note?.Split(' ').Select(Gift.Read) ?? []];

    /// <summary>All of them together.</summary>
    public TimeSpan Sum => _all.Aggregate(TimeSpan.Zero, (sum, gift) => sum + gift.Length);

    public string? Note => _all.Count > 0 ? string.Join(' ', _all) : null;

    /// <param name="watched">How long they had watched by then when that was more than they might, such as the end of an episode.</param>
    public void Add(TimeSpan length, TimeSpan watched) => _all.Add(new(length, watched));

    /// <summary>The last one goes first, with what it made up for.</summary>
    public void TakeBack(TimeSpan length)
    {
        while (length > TimeSpan.Zero && _all.Count > 0)
        {
            var last = _all[^1];
            _all.RemoveAt(_all.Count - 1);
            if (last.Length > length)
            {
                _all.Add(last with { Length = last.Length - length });
            }

            length -= last.Length;
        }
    }

    /// <summary>
    /// For all of the day, for whoever may watch so long without them. Each counts from the moment in which it was given: nobody pays with it for
    /// what they had watched too much by then, and with another limit that is as much as it would have been.
    /// </summary>
    public TimeSpan AddTo(TimeSpan whole) => _all.Aggregate(whole, (sum, gift) => (sum > gift.Watched ? sum : gift.Watched) + gift.Length);

    private sealed record Gift(TimeSpan Length, TimeSpan Watched)
    {
        public static Gift Read(string text) => text.Split('@').Select(seconds => TimeSpan.FromSeconds(double.Parse(seconds, CultureInfo.InvariantCulture))).ToArray() switch
        {
            [var length, var watched] => new(length, watched),
            [var length] => new(length, TimeSpan.Zero),
            _ => throw new FormatException("This is no gift"),
        };

        public override string ToString() =>
            string.Create(CultureInfo.InvariantCulture, $"{Length.TotalSeconds}") + (Watched > TimeSpan.Zero ? string.Create(CultureInfo.InvariantCulture, $"@{Watched.TotalSeconds}") : "");
    }
}
