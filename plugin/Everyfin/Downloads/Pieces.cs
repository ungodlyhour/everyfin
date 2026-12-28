using System.Globalization;

namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>
/// The picture of a film in pieces of a minute, in a folder of their own. Whoever was broken off goes on after the last whole one. ffmpeg
/// gives a piece its name once it is written, and lists it after that.
/// </summary>
internal sealed class Pieces
{
    public const string Whole = "whole.mp4";
    private const string All = "all.m3u8";
    private const string Lists = "list-";
    private const string Length = "#EXTINF:";
    private const string End = "#EXT-X-ENDLIST";
    private const int Seconds = 60;

    /// <summary>Stands behind that once ffmpeg has said that all is well.</summary>
    private const string Confirmed = "#EVERYFIN-CONFIRMED";

    /// <summary>What a film may lack at its end, as many a file says that it is a bit longer than its picture.</summary>
    private const double Tolerance = 0.01;
    private const double TolerableSeconds = 10;

    /// <summary>With less than that left it would have nothing to make, or next to nothing.</summary>
    private const int LeastRest = 1;

    private readonly string _folder;
    private readonly List<double> _lengths = [];

    /// <param name="film">How many seconds there are in the end.</param>
    public Pieces(string folder, double film)
    {
        _folder = folder;
        var (lengths, last) = ReadLists();
        while (lengths.TryGetValue(_lengths.Count, out var length) && Mp4.IsWhole(GetPlace(_lengths.Count)))
        {
            _lengths.Add(length);
        }

        var (isEnd, isConfirmed) = (_lengths.Count > 0 && _lengths.Count == lengths.Count && last.Contains(End), last.Contains(Confirmed));
        IsAll = isEnd && isConfirmed && Made >= film - Math.Max(film * Tolerance, TolerableSeconds);
        if (isEnd && !isConfirmed)
        {
            // ffmpeg ends its list also when somebody ends it, such as the system together with the server. So this one may be cut off anywhere.
            _lengths.RemoveAt(_lengths.Count - 1);
        }

        while (!IsAll && Made > 0 && film - Made < LeastRest)
        {
            _lengths.RemoveAt(_lengths.Count - 1);
        }
    }

    /// <summary>For ffmpeg, which finds all of them with that.</summary>
    public static string Input => $"-allowed_extensions ALL -i {All}";

    public int Count => _lengths.Count;

    /// <summary>How many seconds are there.</summary>
    public double Made => _lengths.Sum();

    /// <summary>Whether the picture is there to its end, and that is the one of the film.</summary>
    public bool IsAll { get; }

    public long Bytes => Enumerable.Range(0, Count).Sum(at => new FileInfo(GetPlace(at)).Length);

    /// <summary>What ffmpeg is to do with the picture. Each piece says by itself when it is shown, so that those of several tries fit together.</summary>
    /// <param name="first">The number of the first piece that is missing.</param>
    public static string WriteOutput(int first) => string.Create(
        CultureInfo.InvariantCulture,
        $"-f hls -hls_time {Seconds} -hls_segment_type fmp4 -hls_segment_options movflags=+frag_discont+skip_sidx -hls_fmp4_init_filename head-{first}.mp4 -start_number {first} -hls_segment_filename %d.mp4 -hls_playlist_type event -hls_list_size 0 -hls_flags temp_file -y {GetList(first)}");

    /// <summary>Notes that ffmpeg has ended by itself and without a fault.</summary>
    /// <param name="first">What it has begun with.</param>
    public static void Confirm(string folder, int first) => File.AppendAllLines(Path.Combine(folder, GetList(first)), [Confirmed]);

    /// <summary>Lists all that is there.</summary>
    public void WriteList() => File.WriteAllLines(
        Path.Combine(_folder, All),
        [
            "#EXTM3U", "#EXT-X-VERSION:7", $"#EXT-X-TARGETDURATION:{2 * Seconds}", "#EXT-X-PLAYLIST-TYPE:VOD", "#EXT-X-MAP:URI=\"head-0.mp4\"",
            .. _lengths.SelectMany((length, at) => new[] { string.Create(CultureInfo.InvariantCulture, $"{Length}{length:F6},"), $"{at}.mp4" }),
            End,
        ]);

    /// <summary>Whether it was being written when it was broken off.</summary>
    public static bool IsHalf(FileInfo file) => file.Name == Whole || file.Extension == ".tmp";

    private static string GetList(int first) => string.Create(CultureInfo.InvariantCulture, $"{Lists}{first}.m3u8");

    private string GetPlace(int at) => Path.Combine(_folder, string.Create(CultureInfo.InvariantCulture, $"{at}.mp4"));

    /// <summary>The length of each piece by its number, and the list of the last try. Each try has one of its own.</summary>
    private (SortedDictionary<int, double> Lengths, string[] Last) ReadLists()
    {
        var (lengths, last) = (new SortedDictionary<int, double>(), Array.Empty<string>());
        var lists = Directory.EnumerateFiles(_folder, $"{Lists}*.m3u8").Select(list => (File: list, First: int.Parse(Path.GetFileNameWithoutExtension(list)[Lists.Length..], CultureInfo.InvariantCulture)));
        foreach (var (file, first) in lists.OrderBy(list => list.First))
        {
            // What an earlier one had after that was made anew.
            foreach (var later in lengths.Keys.Where(at => at >= first).ToArray())
            {
                lengths.Remove(later);
            }

            var at = first;
            last = File.ReadAllLines(file);
            foreach (var line in last.Where(line => line.StartsWith(Length, StringComparison.Ordinal)))
            {
                lengths[at++] = double.Parse(line.AsSpan(Length.Length).TrimEnd(','), CultureInfo.InvariantCulture);
            }
        }

        return (lengths, last);
    }
}
