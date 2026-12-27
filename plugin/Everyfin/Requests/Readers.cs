using Jellyfin.Data;
using Jellyfin.Data.Enums;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Library;
using User = Jellyfin.Database.Implementations.Entities.User;

namespace Jellyfin.Plugin.Everyfin.Requests;

/// <summary>For whom requests are, as far as Jellyfin says so.</summary>
internal sealed class Readers(People people, IUserManager users)
{
    public bool HasAgeLimit(Guid person) => users.GetUserById(person) is not { } user || HasAgeLimit(user);

    public bool IsAdministrator(Guid person) => users.GetUserById(person)?.HasPermission(PermissionKind.IsAdministrator) ?? false;

    /// <summary>Everybody by their names, for the page of settings.</summary>
    public IReadOnlyList<Reader> GetAll() =>
    [
        .. people.GetIds().Select(users.GetUserById).OfType<User>()
            .Select(user => new Reader(user.Id, user.Username, HasAgeLimit(user)))
            .OrderBy(reader => reader.Name, StringComparer.OrdinalIgnoreCase),
    ];

    // Tags are none, because they also keep apart who asked for what.
    private static bool HasAgeLimit(User user) =>
        user.MaxParentalRatingScore is not null || user.GetPreferenceValues<UnratedItem>(PreferenceKind.BlockUnratedItems).Length > 0;
}

public sealed record Reader(Guid Id, string Name, bool HasAgeLimit);
