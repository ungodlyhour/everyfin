using Jellyfin.Data;
using Jellyfin.Database.Implementations.Entities;
using Jellyfin.Database.Implementations.Enums;
using Jellyfin.Plugin.Everyfin.Frame;
using MediaBrowser.Controller.Entities;
using MediaBrowser.Controller.Library;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.Entities;
using MediaBrowser.Model.MediaInfo;

namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>What Jellyfin says about a file, and about who may have it converted. It is asked each time.</summary>
public sealed class Versions(ILibraryManager library, IUserManager users, IMediaSourceManager sources, TakingAlong taking)
{
    public bool IsAdministrator(Guid person) => users.GetUserById(person)?.HasPermission(PermissionKind.IsAdministrator) ?? false;

    /// <summary>Whether somebody has every right that an app needs today to have a smaller film on this device.</summary>
    public bool MayConvert(Guid person, string? device) => FindWhoMay(person, device) is not null;

    /// <summary>Why somebody may not have this, as an app reads it. Null when they may.</summary>
    public string? Refuse(Guid person, string? device, Recipe recipe)
    {
        if (RefuseSource(person, device, recipe.Source) is { } refusal)
        {
            return refusal;
        }

        if (recipe.Sound is { IsKept: false } && !users.GetUserById(person)!.HasPermission(PermissionKind.EnableAudioPlaybackTranscoding))
        {
            return State.NotForYou;
        }

        return IsThere(recipe) ? null : State.Changed;
    }

    /// <summary>The same for a file of which nobody knows yet what it is to become.</summary>
    public string? RefuseSource(Guid person, string? device, Guid source)
    {
        if (FindWhoMay(person, device) is not { } user)
        {
            return State.NotForYou;
        }

        // One that is not there and one that is not for them are the same to them.
        if (FindVersion(source) is not { } version || !version.IsVisibleStandalone(user))
        {
            return State.Gone;
        }

        return version.CanDownload(user) ? null : State.NotForYou;
    }

    /// <summary>Whether it is still the file that was ordered.</summary>
    public bool IsThere(Recipe recipe) => FindVersion(recipe.Source) is { } version && Describe(version) == recipe.Of;

    /// <summary>Whether the file has changed since Jellyfin looked at it, so that nobody knows what is in there.</summary>
    public bool IsUnseen(Guid source) => FindVersion(source)?.RequiresRefresh() ?? false;

    /// <summary>The file with all that Jellyfin knows of it, and which one it is by now. Null when it cannot be converted beforehand.</summary>
    public (MediaSourceInfo File, string Of)? Find(Guid source) =>
        FindVersion(source) is { } version
        && sources.GetStaticMediaSources(version, false).FirstOrDefault(file => Guid.TryParse(file.Id, out var id) && id == source) is
        {
            // What is recorded right now, lies on another server or is a disc in a folder is left to Jellyfin.
            Protocol: MediaProtocol.File, VideoType: VideoType.VideoFile, IsRemote: false, RunTimeTicks: > 0, VideoStream: { Width: > 0, Height: > 0 },
        } file
            ? (file, Describe(version))
            : null;

    // Jellyfin throws when it is asked for nothing.
    private Video? FindVersion(Guid source) => source == Guid.Empty ? null : library.GetItemById(source) as Video;

    private static string Describe(Video version) => $"{version.Size}-{version.DateModified.Ticks}";

    private User? FindWhoMay(Guid person, string? device) => users.GetUserById(person) is { } user
        && taking.IsAllowed(user.Id, device)
        && !user.HasPermission(PermissionKind.IsDisabled)
        && user.HasPermission(PermissionKind.EnableContentDownloading)
        && user.HasPermission(PermissionKind.EnablePlaybackRemuxing)
        && user.HasPermission(PermissionKind.EnableVideoPlaybackTranscoding)
            ? user
            : null;
}
