using System.Text.RegularExpressions;
using Microsoft.AspNetCore.StaticFiles;
using Microsoft.Extensions.FileProviders;
using Microsoft.Net.Http.Headers;

namespace Jellyfin.Plugin.Everyfin;

/// <summary>The folder that tool/build_web.sh makes. Nothing of it is read before somebody asks for it, nor kept.</summary>
public static partial class WebFolder
{
    private const string FirstPage = "index.html";

    private static readonly string Root = Path.Combine(Path.GetDirectoryName(typeof(WebFolder).Assembly.Location)!, "web");
    private static readonly (string Encoding, string Ending)[] Packed = [("br", ".br"), ("gzip", ".gz")];
    private static readonly FileExtensionContentTypeProvider Types = new();

    private static volatile bool _isClosed;

    /// <summary>Hands out nothing more until Jellyfin starts again, also when it cannot delete the files.</summary>
    public static void Close() => _isClosed = true;

    /// <summary>
    /// Whether there is a page to lead somebody to, with the script that it begins with. A package has nothing after that one, so it is missing
    /// when Jellyfin could not unpack all of it, as onto a full disk.
    /// </summary>
    public static bool IsWhole
    {
        get
        {
            try
            {
                return Find(null, []) is { } page && FindScript(page.File) is { Length: > 0 } script && Find(script, []) is not null;
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException)
            {
                return false;
            }
        }
    }

    /// <summary>Finds a file, and of what lies there packed the smallest that the browser can unpack.</summary>
    public static WebFile? Find(string? path, IList<StringWithQualityHeaderValue> accepted)
    {
        // Jellyfin goes on asking a plugin that was taken off, or deleted by hand, until the next start.
        if (_isClosed || !Directory.Exists(Root))
        {
            return null;
        }

        var name = string.IsNullOrEmpty(path) ? FirstPage : path;
        // It lets nobody out of the folder, and leaves out what begins with a dot.
        using var folder = new PhysicalFileProvider(Root);
        var file = folder.GetFileInfo(name);
        if (!file.Exists)
        {
            return null;
        }

        var type = Types.TryGetContentType(name, out var known) ? known : "application/octet-stream";
        foreach (var (encoding, ending) in Packed)
        {
            if (Accepts(accepted, encoding) && folder.GetFileInfo(name + ending) is { Exists: true } packed)
            {
                return new(packed, type, encoding, NameOfContent().IsMatch(name));
            }
        }

        return new(file, type, null, NameOfContent().IsMatch(name));
    }

    private static string FindScript(IFileInfo page)
    {
        using var text = new StreamReader(page.CreateReadStream());
        return Script().Match(text.ReadToEnd()).Groups[1].Value;
    }

    private static bool Accepts(IList<StringWithQualityHeaderValue> accepted, string encoding)
    {
        var said = accepted.FirstOrDefault(one => one.Value.Equals(encoding, StringComparison.OrdinalIgnoreCase))
            ?? accepted.FirstOrDefault(one => one.Value == "*");
        return said is not null && said.Quality != 0;
    }

    [GeneratedRegex("<script src=\"([^\"]+)\"")]
    private static partial Regex Script();

    // A file or a folder whose name has the checksum of what is in it.
    [GeneratedRegex("(^|[/._-])[0-9a-f]{8,}([/._-]|$)")]
    private static partial Regex NameOfContent();
}

/// <summary>A file as it goes to the browser.</summary>
/// <param name="File">The file that is sent.</param>
/// <param name="Type">What is in it, once it is unpacked.</param>
/// <param name="Encoding">How it is packed.</param>
/// <param name="IsForEver">Whether there is never anything else under this name.</param>
public sealed record WebFile(IFileInfo File, string Type, string? Encoding, bool IsForEver);
