using System.Collections.Immutable;
using Jellyfin.Plugin.Everyfin.Frame;

namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>
/// Who has ordered what, and what is made of it. Two who want the same get the same film, and neither hears of the other. What a person has
/// ordered is noted with that person.
/// </summary>
public sealed class Orders
{
    private const string Name = DownloadsFeature.Name;

    /// <summary>For one person. Nobody has so many downloads on the way.</summary>
    public const int Most = 500;

    /// <summary>So long a film waits for its device, and an order for its film.</summary>
    private static readonly TimeSpan TimeToFetch = TimeSpan.FromDays(14);
    private static readonly TimeSpan TimeToMake = TimeSpan.FromDays(30);

    private readonly Kept _kept;
    private readonly People _people;
    private readonly TimeProvider _clock;
    private readonly Lock _turn = new();
    private readonly Dictionary<Guid, PersonNote> _persons = [];
    private volatile FilmsNote _note;

    public Orders(Kept kept, People people, TimeProvider clock)
    {
        (_kept, _people, _clock) = (kept, people, clock);
        _note = kept.GetNote<FilmsNote>(Name) ?? new([], null);
    }

    /// <summary>Somebody has ordered something new.</summary>
    public event Action? Added;

    /// <summary>What was ordered, made or not.</summary>
    public IReadOnlyList<Film> Films => _note.Films;

    /// <summary>How many points a second the last film was made with. Null before the first.</summary>
    public double? Pace => _note.Pace;

    public void SetPace(double pace)
    {
        lock (_turn)
        {
            Note(_note with { Pace = pace });
        }
    }

    /// <summary>Returns null when somebody has ordered enough. A device that orders the same again gets the order it has.</summary>
    public Ordered? Add(Person person, string device, Recipe recipe)
    {
        lock (_turn)
        {
            var now = _clock.GetUtcNow();
            var all = Load(person.Id);
            var film = _note.Films.Find(film => film.Recipe == recipe) ?? new(NewId(), recipe, now);
            var order = all.Orders.Find(order => order.Film == film.Id && order.Device == device);
            if (order is null && all.Orders.Count == Most)
            {
                return null;
            }

            // Whoever orders what has failed wants it to be tried again.
            film = film.HasFailed ? film with { HasFailed = false, FailedAt = null, Since = now } : film;
            Note(_note with { Films = _note.Films.RemoveAll(one => one.Id == film.Id).Add(film) });
            if (order is null)
            {
                order = new(NewId(), film.Id, device, now);
                Note(person.Id, all with { Orders = all.Orders.Add(order) });
            }

            Added?.Invoke();
            return new(order, film);
        }
    }

    /// <summary>The device has it, or nobody wants it any more.</summary>
    public void Remove(Person person, string device, string id)
    {
        lock (_turn)
        {
            var all = Load(person.Id);
            Note(person.Id, all with { Orders = all.Orders.RemoveAll(order => order.Id == id && order.Device == device) });
            ForgetFilms();
        }
    }

    public void Clear()
    {
        lock (_turn)
        {
            LoadAll();
            foreach (var person in _persons.Where(person => !person.Value.Orders.IsEmpty).Select(person => person.Key).ToArray())
            {
                Note(person, new([], null));
            }

            ForgetFilms();
        }
    }

    /// <summary>What one device of somebody has ordered, the first one first.</summary>
    public IReadOnlyList<Ordered> GetOf(Person person, string device)
    {
        lock (_turn)
        {
            return [.. Load(person.Id).Orders.Where(order => order.Device == device).Select(order => (order, Film: Find(order))).Where(one => one.Film is not null).Select(one => new Ordered(one.order, one.Film!))];
        }
    }

    /// <summary>Who has ordered it, and on which device.</summary>
    public IReadOnlyList<(Guid Person, string Device)> GetDevices(Film film)
    {
        lock (_turn)
        {
            return [.. _persons.SelectMany(person => person.Value.Orders.Where(order => order.Film == film.Id).Select(order => (person.Key, order.Device)))];
        }
    }

    /// <summary>
    /// What is still to be made, the next one first. What was begun goes on. Otherwise people take turns with a film each, so that nobody waits
    /// for the whole series of somebody else.
    /// </summary>
    public IReadOnlyList<Film> GetTurns()
    {
        lock (_turn)
        {
            var films = _note.Films.Where(film => film is { MadeAt: null, HasFailed: false }).ToDictionary(film => film.Id);
            return
            [
                .. _persons.Values
                    .SelectMany(person => person.Orders.Where(order => films.ContainsKey(order.Film)).Select((order, turn) => (Film: films[order.Film], turn, person.Served, order.At)))
                    .OrderBy(one => one.Film.Folder is null).ThenBy(one => one.turn).ThenBy(one => one.Served).ThenBy(one => one.At)
                    .Select(one => one.Film).DistinctBy(film => film.Id),
            ];
        }
    }

    /// <summary>Notes something about a film, if anybody still wants it.</summary>
    public void Change(string id, Func<Film, Film> change)
    {
        lock (_turn)
        {
            if (_note.Films.Find(film => film.Id == id) is { } film)
            {
                Note(_note with { Films = _note.Films.Replace(film, change(film)) });
            }
        }
    }

    public void SetMade(Film film, long size)
    {
        lock (_turn)
        {
            var now = _clock.GetUtcNow();
            Change(film.Id, film => film with { MadeAt = now, Size = size, Folder = null, FailedAt = null });
            foreach (var person in GetDevices(film).Select(one => one.Person).Distinct())
            {
                Note(person, _persons[person] with { Served = now });
            }
        }
    }

    /// <summary>Reads what was noted before the start, and forgets who is gone and what has waited too long.</summary>
    public void Tidy()
    {
        lock (_turn)
        {
            if (!LoadAll())
            {
                return;
            }

            foreach (var (person, all) in _persons.ToArray())
            {
                var left = all.Orders.RemoveAll(HasExpired);
                if (left.Count < all.Orders.Count)
                {
                    Note(person, all with { Orders = left });
                }
            }

            ForgetFilms();
        }
    }

    private static string NewId() => Guid.NewGuid().ToString("N");

    private Film? Find(Order order) => _note.Films.Find(film => film.Id == order.Film);

    private bool HasExpired(Order order)
    {
        var now = _clock.GetUtcNow();
        return Find(order) switch
        {
            null => true,
            { MadeAt: { } made } => now - (made > order.At ? made : order.At) > TimeToFetch,
            _ => now - order.At > TimeToMake,
        };
    }

    /// <summary>Returns false while Jellyfin does not know anybody. That is so when it has only just started.</summary>
    private bool LoadAll()
    {
        var there = _people.GetIds();
        foreach (var gone in there.Count == 0 ? [] : _persons.Keys.Except(there).ToArray())
        {
            _persons.Remove(gone);
        }

        foreach (var person in there)
        {
            Load(person);
        }

        return there.Count > 0;
    }

    private PersonNote Load(Guid person)
    {
        if (!_persons.TryGetValue(person, out var note))
        {
            _persons[person] = note = _kept.GetNote<PersonNote>(Name, new(person)) ?? new([], null);
        }

        return note;
    }

    private void ForgetFilms()
    {
        if (!LoadAll())
        {
            return;
        }

        var wanted = _persons.Values.SelectMany(person => person.Orders).Select(order => order.Film).ToHashSet();
        if (_note.Films.Any(film => !wanted.Contains(film.Id)))
        {
            Note(_note with { Films = _note.Films.RemoveAll(film => !wanted.Contains(film.Id)) });
        }
    }

    private void Note(FilmsNote note)
    {
        _kept.SetNote(Name, note);
        _note = note;
    }

    private void Note(Guid person, PersonNote note)
    {
        _kept.SetNote(Name, note, new(person));
        _persons[person] = note;
    }

    private sealed record FilmsNote(ImmutableList<Film> Films, double? Pace);

    /// <param name="Served">When the last film for this person was made.</param>
    private sealed record PersonNote(ImmutableList<Order> Orders, DateTimeOffset? Served);
}

/// <summary>A film that is made, or is to be.</summary>
/// <param name="Since">Since when it is tried.</param>
public sealed record Film(string Id, Recipe Recipe, DateTimeOffset Since)
{
    /// <summary>Where the pieces of it are. Null before it was begun, and once it is made.</summary>
    public string? Folder { get; init; }

    /// <summary>Where they were before, for as long as any of them are left there.</summary>
    public string? MovedFrom { get; init; }

    public DateTimeOffset? FailedAt { get; init; }

    /// <summary>Whether it is not tried any more.</summary>
    public bool HasFailed { get; init; }

    public DateTimeOffset? MadeAt { get; init; }

    public long Size { get; init; }

    /// <summary>The same with nothing made of it.</summary>
    public Film Empty() => this with { Folder = null, MovedFrom = null, MadeAt = null, Size = 0 };
}

/// <summary>That one device of somebody wants a film.</summary>
public sealed record Order(string Id, string Film, string Device, DateTimeOffset At);

public sealed record Ordered(Order Order, Film Film);
