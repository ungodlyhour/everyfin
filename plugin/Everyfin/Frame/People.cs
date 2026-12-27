using System.Reflection;
using MediaBrowser.Controller.Library;

namespace Jellyfin.Plugin.Everyfin.Frame;

/// <summary>Everybody with an account. Jellyfin has renamed that within 10.11, so it is looked up while the server runs.</summary>
public sealed class People(IUserManager users)
{
    private readonly MethodInfo _ids = typeof(IUserManager).GetMethod("GetUsersIds")
        ?? typeof(IUserManager).GetMethod("get_UsersIds")
        ?? throw new MissingMethodException(nameof(IUserManager), "GetUsersIds");

    public IReadOnlySet<Guid> GetIds() => ((IEnumerable<Guid>)_ids.Invoke(users, null)!).ToHashSet();
}
