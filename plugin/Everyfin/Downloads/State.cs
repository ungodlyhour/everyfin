namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>How it stands, as apps read it.</summary>
internal static class State
{
    public const string On = "on";
    public const string Off = "off";
    public const string NotForYou = "not_for_you";

    /// <summary>The title is not there, or not for this person.</summary>
    public const string Gone = "gone";

    /// <summary>The file is another one than when it was ordered.</summary>
    public const string Changed = "changed";

    /// <summary>The server cannot make this of the file.</summary>
    public const string Impossible = "impossible";
    public const string TooMany = "too_many";

    /// <summary>There is no such order, or none of this device.</summary>
    public const string Unknown = "unknown";
    public const string Waiting = "waiting";
    public const string Making = "making";
    public const string Made = "made";
    public const string NoRoom = "no_room";
    public const string Failed = "failed";
}
