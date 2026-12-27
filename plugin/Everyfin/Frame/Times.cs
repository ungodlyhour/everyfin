namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Stretches of time, by a clock that only runs. No moment is in there twice.</summary>
internal sealed class Times
{
    // Apart from each other, in any order.
    private readonly List<Stretch> _all = [];

    public TimeSpan Length => GetLengthAfter(TimeSpan.MinValue);

    /// <summary>Returns how much of it is new.</summary>
    public TimeSpan Add(TimeSpan from, TimeSpan to)
    {
        if (from >= to)
        {
            return TimeSpan.Zero;
        }

        var (whole, known) = (new Stretch(from, to), TimeSpan.Zero);
        for (var at = _all.Count - 1; at >= 0; at--)
        {
            var one = _all[at];
            if (one.To < from || to < one.From)
            {
                continue;
            }

            _all.RemoveAt(at);
            known += one.To - one.From;
            whole = new(one.From < whole.From ? one.From : whole.From, one.To > whole.To ? one.To : whole.To);
        }

        _all.Add(whole);
        return whole.To - whole.From - known;
    }

    /// <summary>Returns how much of the others is new.</summary>
    public TimeSpan Add(Times others) => others._all.Aggregate(TimeSpan.Zero, (sum, one) => sum + Add(one.From, one.To));

    public TimeSpan GetLengthAfter(TimeSpan time) => GetAfter(time).Aggregate(TimeSpan.Zero, (sum, one) => sum + one.To - one.From);

    /// <summary>Has these instead of its own from then on.</summary>
    public void ReplaceAfter(TimeSpan time, Times others)
    {
        var (before, after) = (_all.Where(one => one.From < time).Select(one => one with { To = one.To < time ? one.To : time }).ToArray(), others.GetAfter(time).ToArray());
        _all.Clear();
        foreach (var (from, to) in before.Concat(after))
        {
            Add(from, to);
        }
    }

    public void ForgetBefore(TimeSpan time) => _all.RemoveAll(one => one.To < time);

    private IEnumerable<Stretch> GetAfter(TimeSpan time) => _all.Where(one => one.To > time).Select(one => one with { From = one.From > time ? one.From : time });

    private readonly record struct Stretch(TimeSpan From, TimeSpan To);
}
