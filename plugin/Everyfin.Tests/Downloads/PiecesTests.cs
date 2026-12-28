using Jellyfin.Plugin.Everyfin.Downloads;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Downloads;

public sealed class PiecesTests : IDisposable
{
    private static readonly byte[] Box = [0, 0, 0, 16, .. "moof"u8, 1, 2, 3, 4, 5, 6, 7, 8];

    private readonly DirectoryInfo _folder = Directory.CreateTempSubdirectory("everyfin-");

    public static TheoryData<string, byte[], bool> Files => new()
    {
        { "one box", Box, true },
        { "two", [.. Box, .. Box], true },
        { "one with a long size", [0, 0, 0, 1, .. "mdat"u8, 0, 0, 0, 0, 0, 0, 0, 18, 1, 2], true },
        { "nothing", [], false },
        { "the last one cut short", [.. Box, .. Box[..12]], false },
        { "a head cut short", [.. Box, 0, 0, 0], false },
        { "no more than zeros, as after a power cut", new byte[64], false },
    };

    public void Dispose() => _folder.Delete(recursive: true);

    [Theory]
    [MemberData(nameof(Files))]
    public void A_file_is_whole_when_its_boxes_are(string what, byte[] content, bool expected)
    {
        Write("a.mp4", content);

        Assert.True(expected == Mp4.IsWhole(At("a.mp4")), what);
    }

    [Fact]
    public void A_file_that_is_not_there_is_not_whole() => Assert.False(Mp4.IsWhole(At("a.mp4")));

    [Fact]
    public void An_empty_folder_has_none() => Assert.Equal((0, 0.0, false, 0L), Look(180));

    [Fact]
    public void Those_that_are_listed_count()
    {
        Write(0, 1, 2);
        List(0, isEnd: false, 60.06, 59.94);

        Assert.Equal((2, 120.0, false, 32L), Look(180));
    }

    [Fact]
    public void It_is_all_there_with_the_end_of_the_list_once_that_is_confirmed()
    {
        Write(0, 1, 2);
        List(0, isEnd: true, 60, 60, 12.5);
        Assert.Equal((2, 120.0, false, 32L), Look(132.5));

        Pieces.Confirm(_folder.FullName, 0);

        Assert.Equal((3, 132.5, true, 48L), Look(132.5));
    }

    [Theory]
    [InlineData(130, true)]
    [InlineData(131, false)]
    [InlineData(12_000, false)]
    public void Of_a_longer_film_it_is_not_all(double film, bool expected)
    {
        Write(0, 1);
        List(0, isEnd: true, 60, 60);
        Pieces.Confirm(_folder.FullName, 0);

        Assert.Equal((2, 120.0, expected, 32L), Look(film));
    }

    [Fact]
    public void Whoever_goes_on_confirms_the_whole_of_it()
    {
        Write(0, 1);
        List(0, isEnd: true, 60, 60);
        List(1, isEnd: false, 60);
        Pieces.Confirm(_folder.FullName, 0);
        Assert.False(Look(120).IsAll);

        List(1, isEnd: true, 60);
        Pieces.Confirm(_folder.FullName, 1);

        Assert.True(Look(120).IsAll);
    }

    [Fact]
    public void Whoever_goes_on_has_a_list_of_their_own()
    {
        Write(0, 1, 2, 3);
        List(0, isEnd: false, 60, 60, 60);
        List(2, isEnd: true, 61, 9);
        Pieces.Confirm(_folder.FullName, 2);

        Assert.Equal((4, 190.0, true, 64L), Look(190));
    }

    // Of three tries, the second one has got no further than the first.
    [Fact]
    public void The_last_try_counts()
    {
        Write(0, 1);
        List(0, isEnd: true, 60, 60, 60);
        List(1, isEnd: false, 59);

        Assert.Equal((2, 119.0, false, 32L), Look(180));
    }

    [Fact]
    public void Nothing_counts_after_one_that_is_missing_or_not_whole()
    {
        Write(0, 1, 2);
        Write("1.mp4", []);
        List(0, isEnd: true, 60, 60, 60);

        Assert.Equal((1, 60.0, false, 16L), Look(180));
    }

    [Fact]
    public void The_last_one_is_made_again_when_hardly_anything_is_left_after_it()
    {
        Write(0, 1);
        List(0, isEnd: false, 60, 60);

        Assert.Equal((1, 60.0, false, 16L), Look(120.5));
        Assert.Equal((2, 120.0, false, 32L), Look(121.5));
    }

    [Fact]
    public void All_of_them_are_listed_for_ffmpeg()
    {
        Write(0, 1);
        List(0, isEnd: false, 60.06, 59.94);

        new Pieces(_folder.FullName, 180).WriteList();

        Assert.Equal(
            ["#EXTM3U", "#EXT-X-VERSION:7", "#EXT-X-TARGETDURATION:120", "#EXT-X-PLAYLIST-TYPE:VOD", "#EXT-X-MAP:URI=\"head-0.mp4\"", "#EXTINF:60.060000,", "0.mp4", "#EXTINF:59.940000,", "1.mp4", "#EXT-X-ENDLIST"],
            File.ReadAllLines(At("all.m3u8")));
    }

    [Fact]
    public void What_is_half_done_can_be_told()
    {
        Write(0);
        Write("1.mp4.tmp", Box);
        Write("whole.mp4", Box);

        Assert.Equal(["1.mp4.tmp", "whole.mp4"], _folder.GetFiles().Where(Pieces.IsHalf).Select(file => file.Name).Order());
    }

    private string At(string name) => Path.Combine(_folder.FullName, name);

    private void Write(string name, byte[] content) => File.WriteAllBytes(At(name), content);

    private void Write(params int[] pieces) => Array.ForEach(pieces, piece => Write($"{piece}.mp4", Box));

    private void List(int first, bool isEnd, params double[] lengths) => File.WriteAllLines(
        At($"list-{first}.m3u8"), ["#EXTM3U", .. lengths.SelectMany((length, at) => new[] { FormattableString.Invariant($"#EXTINF:{length:F6},"), $"{first + at}.mp4" }), isEnd ? "#EXT-X-ENDLIST" : ""]);

    private (int Count, double Made, bool IsAll, long Bytes) Look(double film)
    {
        var sut = new Pieces(_folder.FullName, film);
        return (sut.Count, sut.Made, sut.IsAll, sut.Bytes);
    }
}
