using System.Buffers.Binary;

namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>Looks whether a file is there to its end. ffmpeg calls it done also when the disk had no more room for it.</summary>
internal static class Mp4
{
    /// <summary>Goes from box to box, each of which says how long it is.</summary>
    public static bool IsWhole(string path)
    {
        if (new FileInfo(path) is not { Exists: true, Length: > 0 })
        {
            return false;
        }

        using var file = File.OpenRead(path);
        Span<byte> head = stackalloc byte[16];
        while (file.Position < file.Length)
        {
            var start = file.Position;
            var read = file.ReadAtLeast(head, 8, throwOnEndOfStream: false);
            if (read < 8)
            {
                return false;
            }

            // What does not fit into 32 bits comes behind the name.
            long size = BinaryPrimitives.ReadUInt32BigEndian(head);
            size = size == 1 && read == 16 ? BinaryPrimitives.ReadInt64BigEndian(head[8..]) : size;
            if (size < 8 || size > file.Length - start)
            {
                return false;
            }

            file.Position = start + size;
        }

        return true;
    }
}
