using Jellyfin.Data;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Library;
using User = Jellyfin.Database.Implementations.Entities.User;

namespace Jellyfin.Plugin.Everyfin.Limits;

/// <summary>Who can have a limit. Administrators cannot, as they could take it away themselves.</summary>
internal sealed class Children(People people, IUserManager users)
{
    /// <summary>Everybody else by their names, for the page of settings.</summary>
    public IReadOnlyList<Child> GetAll() =>
    [
        .. people.GetIds().Select(users.GetUserById).OfType<User>()
            .Where(user => !IsAdministrator(user))
            .Select(user => new Child(user.Id, user.Username))
            .OrderBy(child => child.Name, StringComparer.OrdinalIgnoreCase),
    ];

    public bool IsThere(Guid person) => users.GetUserById(person) is not null;

    public bool IsAdministrator(Guid person) => users.GetUserById(person) is { } user && IsAdministrator(user);

    private static bool IsAdministrator(User user) => user.HasPermission(PermissionKind.IsAdministrator);
}

public sealed record Child(Guid Id, string Name);
