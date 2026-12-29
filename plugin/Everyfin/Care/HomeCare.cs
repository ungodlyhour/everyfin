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
        var settings = _settings;
        var all = All();
        return all.Values.OrderBy(user => user.Username, StringComparer.OrdinalIgnoreCase)
            .Select(user => Show(user, Named(settings, user.Id).Where(all.ContainsKey)));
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
            var named = _settings.People.Where(pair => all.ContainsKey(pair.Key))
                .ToDictionary(pair => pair.Key, pair => pair.Value.Where(all.ContainsKey).ToHashSet());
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

                var before = named.GetValueOrDefault(whom) ?? [];
                if (Show(person, before).Rev != choice.Rev)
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

                named[whom] = helpers;
                saved = Show(person, helpers);
            }

            if (saved is not null)
            {
                var next = new Settings(named.Where(pair => pair.Value.Count > 0).ToDictionary());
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

    private static Account Show(User user, IEnumerable<Guid> helpers) =>
        new(user.Id.ToString("N"), user.Username, IsDisabled(user), [.. helpers.Select(id => id.ToString("N")).Order(StringComparer.Ordinal)]);

    private sealed record Settings(Dictionary<Guid, HashSet<Guid>> People);
}

internal enum Problem
{
    Invalid,
    Gone,
    Changed,
}

internal sealed record Account(string Id, string Name, bool Disabled, string[] Helpers)
{
    public string Rev => string.Join('.', Helpers);
}

public sealed record Choice(string? Rev, string[]? Helpers);
