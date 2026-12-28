namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Stretches of time, by one clock. No moment is in there twice.</summary>
internal sealed class Times
{
    // Apart from each other, in any order.
    private readonly List<Stretch> _all = [];

    public IReadOnlyList<Stretch> Stretches => _all;

    public TimeSpan Length { get; private set; }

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
        var added = whole.To - whole.From - known;
        Length += added;
        return added;
    }

    /// <summary>Returns how much of the others is new.</summary>
    public TimeSpan Add(Times others) => others._all.Aggregate(TimeSpan.Zero, (sum, one) => sum + Add(one.From, one.To));

    public void ForgetBefore(TimeSpan time)
    {
        if (_all.RemoveAll(one => one.To < time) > 0)
        {
            Length = _all.Aggregate(TimeSpan.Zero, (sum, one) => sum + (one.To - one.From));
        }
    }

    internal readonly record struct Stretch(TimeSpan From, TimeSpan To);
}
