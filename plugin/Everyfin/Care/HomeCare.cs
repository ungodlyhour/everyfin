using System.Globalization;
using Jellyfin.Data;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Library;
using User = Jellyfin.Database.Implementations.Entities.User;

namespace Jellyfin.Plugin.Everyfin.Care;

/// <summary>Only the choices are kept. Jellyfin says each time who is still there and who is an administrator.</summary>
internal sealed class HomeCare(Kept kept, People people, IUserManager users)
{
    private const string Name = "care";
    private static readonly Settings Closed = new([]);
    private readonly Lock _turn = new();
    private volatile Settings _settings = kept.GetSettings<Settings>(Name) ?? new([]);

    public bool MayLookAfter(Guid who, Guid whom) =>
        Active(who) is { } user && Active(whom) is not null && (IsAdministrator(user) || IsNamed(_settings, who, whom));

    public User? Active(Guid id) =>
        !ReferenceEquals(_settings, Closed) && id != Guid.Empty && users.GetUserById(id) is { } user && !IsDisabled(user) ? user : null;

    public static bool IsAdministrator(User user) => user.HasPermission(PermissionKind.IsAdministrator);

    public IEnumerable<User> LookedAfterBy(User who)
    {
        var settings = _settings;
        var ids = IsAdministrator(who) ? people.GetIds() : settings.People.Keys.Where(id => IsNamed(settings, who.Id, id));
        return ids.Where(id => id != who.Id).Select(Active).OfType<User>();
    }

    public IEnumerable<User> HelpersOf(Guid whom) =>
        Named(_settings, whom).Where(id => id != whom).Select(Active).OfType<User>();

    public IEnumerable<Account> Accounts()
    {
        var all = All();
        var settings = Current(all);
        return all.Values.OrderBy(user => user.Username, StringComparer.OrdinalIgnoreCase)
            .Select(user => Show(user, settings));
    }

    /// <summary>The page changes several people at once. If one choice is out of date none of them is saved.</summary>
    public (Problem? Problem, Account? Saved) Change(Dictionary<string, Choice> changes)
    {
        lock (_turn)
        {
            if (ReferenceEquals(_settings, Closed))
            {
                return (Problem.Gone, null);
            }

            var all = All();
            var next = Current(all);
            Account? saved = null;
            foreach (var (id, choice) in changes)
            {
                if (!Guid.TryParse(id, out var whom) || !all.TryGetValue(whom, out var person))
                {
                    return (Problem.Gone, null);
                }

                if (choice is not { Rev: not null, Helpers: not null })
                {
                    return (Problem.Invalid, null);
                }

                var before = next.People.GetValueOrDefault(whom) ?? [];
                if (Show(person, next).Rev != choice.Rev)
                {
                    return (Problem.Changed, null);
                }

                var helpers = new HashSet<Guid>();
                foreach (var value in choice.Helpers)
                {
                    if (!Guid.TryParse(value, out var who) || who == whom || !helpers.Add(who))
                    {
                        return (Problem.Invalid, null);
                    }

                    // An administrator can still take somebody off while either account is disabled.
                    if (!all.TryGetValue(who, out var helper) || (!before.Contains(who) && (IsDisabled(helper) || IsDisabled(person))))
                    {
                        return (Problem.Gone, null);
                    }
                }

                if (!before.SetEquals(helpers))
                {
                    next.Set(whom, helpers);
                }

                saved = Show(person, next);
            }

            if (saved is not null)
            {
                kept.SetSettings(Name, next);
                _settings = next;
            }

            return (null, saved);
        }
    }

    public void Close()
    {
        lock (_turn)
        {
            _settings = Closed;
        }
    }

    private static bool IsDisabled(User user) => user.HasPermission(PermissionKind.IsDisabled);

    private static IEnumerable<Guid> Named(Settings settings, Guid whom) => settings.People.GetValueOrDefault(whom) ?? Enumerable.Empty<Guid>();

    private static bool IsNamed(Settings settings, Guid who, Guid whom) => who != whom && Named(settings, whom).Contains(who);

    private Dictionary<Guid, User> All() => people.GetIds().Select(users.GetUserById).OfType<User>().ToDictionary(user => user.Id);

    private Settings Current(Dictionary<Guid, User> all)
    {
        var saved = _settings;
        var next = new Settings([]) { Revisions = saved.Revisions.Where(pair => all.ContainsKey(pair.Key)).ToDictionary() };
        foreach (var (id, helpers) in saved.People.Where(pair => all.ContainsKey(pair.Key)))
        {
            if (helpers.All(all.ContainsKey))
            {
                next.People[id] = helpers;
            }
            else
            {
                next.Set(id, helpers.Where(all.ContainsKey).ToHashSet());
            }
        }

        return next;
    }

    private static Account Show(User user, Settings settings)
    {
        var helpers = Named(settings, user.Id).Select(id => id.ToString("N")).Order(StringComparer.Ordinal).ToArray();
        var rev = settings.Revisions.TryGetValue(user.Id, out var count) ? count.ToString(CultureInfo.InvariantCulture) : string.Join('.', helpers);
        return new(user.Id.ToString("N"), user.Username, IsDisabled(user), helpers, rev);
    }

    private sealed record Settings(Dictionary<Guid, HashSet<Guid>> People)
    {
        public Dictionary<Guid, long> Revisions { get; init; } = [];

        public void Set(Guid id, HashSet<Guid> helpers)
        {
            Revisions[id] = Revisions.GetValueOrDefault(id) + 1;
            if (helpers.Count == 0)
            {
                People.Remove(id);
            }
            else
            {
                People[id] = helpers;
            }
        }
    }
}

internal enum Problem
{
    Invalid,
    Gone,
    Changed,
}

internal sealed record Account(string Id, string Name, bool Disabled, string[] Helpers, string Rev);

public sealed record Choice(string? Rev, string[]? Helpers);
