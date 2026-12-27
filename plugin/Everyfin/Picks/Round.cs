namespace Jellyfin.Plugin.Everyfin.Picks;

/// <summary>People who choose together. Each of them has come in with their own sign-in.</summary>
internal sealed class Round(string id, long now)
{
    private readonly Lock _turn = new();
    private readonly SortedSet<Guid> _people = [];
    private readonly Dictionary<Guid, (Kind Kind, int? Minutes)> _shown = [];

    public string Id => id;

    public long LastUsed { get; set; } = now;

    /// <summary>In the same order every time.</summary>
    public Guid[] People
    {
        get
        {
            lock (_turn)
            {
                return [.. _people];
            }
        }
    }

    /// <summary>What was asked of Jellyfin already, for as long as this round goes on. Only whoever has the turn to ask touches these two.</summary>
    public Dictionary<(Guid Person, Kind Kind), Reader> Readers { get; } = [];

    public Deck? Deck { get; set; }

    public void Add(Guid person)
    {
        lock (_turn)
        {
            _people.Add(person);
        }
    }

    public void Remove(Guid person)
    {
        lock (_turn)
        {
            _people.Remove(person);
        }
    }

    /// <summary>Notes what the app was given, and how long it was to be. Nothing else can be played for all of them.</summary>
    public void Show(IEnumerable<Guid> titles, Kind kind, int? minutes)
    {
        lock (_turn)
        {
            foreach (var title in titles)
            {
                _shown[title] = (kind, minutes);
            }
        }
    }

    public (Kind Kind, int? Minutes)? FindShown(Guid title)
    {
        lock (_turn)
        {
            return _shown.TryGetValue(title, out var asked) ? asked : null;
        }
    }
}
