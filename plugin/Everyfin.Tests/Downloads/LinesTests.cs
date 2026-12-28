using Jellyfin.Plugin.Everyfin.Downloads;
using MediaBrowser.Model.Entities;
using Xunit;

namespace Jellyfin.Plugin.Everyfin.Tests.Downloads;

/// <summary>What Jellyfin's own code makes of a wish. Whether its ffmpeg takes that is tried by tool/plugin_tests/downloads.py.</summary>
public sealed class LinesTests : IDisposable
{
    private readonly Studio _jellyfin = new();

    public void Dispose() => _jellyfin.Dispose();

    [Fact]
    public void It_makes_what_Jellyfin_is_allowed_to_and_can()
    {
        Assert.Equal(["h264", "hevc", "av1"], _jellyfin.NewLines().GetCodecs());

        _jellyfin.Options.AllowAv1Encoding = false;
        _jellyfin.Encoders.Remove("libx265");

        Assert.Equal(["h264"], _jellyfin.NewLines().GetCodecs());
    }

    // With few bits, Jellyfin makes the picture smaller than it was asked for. This film has 25 pictures a second, which need fewer than 30.
    [Theory]
    [InlineData("h264", 3_000_000, null, null, 1920, 800)]
    [InlineData("h264", 2_500_000, null, null, 1280, 532)]
    [InlineData("av1", 8_000_000, null, null, 1920, 800)]
    [InlineData("av1", 8_000_000, 1280, 720, 1280, 532)]
    [InlineData("av1", 8_000_000, 3840, 2160, 1920, 800)]
    [InlineData("h264", 900_000, 1920, 1080, 960, 400)]
    public void The_picture_becomes_as_large_as_it_may(string codec, int bitrate, int? width, int? height, int expectedWidth, int expectedHeight)
    {
        var recipe = _jellyfin.Plan(_jellyfin.AddFilm(), wish => wish with { Codec = codec, Bitrate = bitrate, Width = width, Height = height });

        Assert.Equal((codec, expectedWidth, expectedHeight, Studio.Seconds), (recipe.Codec, recipe.Width, recipe.Height, recipe.Seconds));
        Assert.Equal(expectedWidth < 1920, recipe.MaxWidth is not null);
    }

    [Fact]
    public void A_picture_that_was_filmed_upright_stays_so()
    {
        var film = _jellyfin.AddFilm();
        film.File.VideoStream.Rotation = -90;

        var recipe = _jellyfin.Plan(film, wish => wish with { Bitrate = 8_000_000, Width = 720, Height = 1280 });

        Assert.Equal((532, 1280), (recipe.Width, recipe.Height));
    }

    [Theory]
    [InlineData(4_000_000, 4_000_000)]
    [InlineData(1_000_000_000, 12_000_000 + 128_000)]
    public void The_picture_and_the_sound_have_no_more_bits_than_somebody_wants_or_there_are(int wished, int most)
    {
        var recipe = _jellyfin.Plan(_jellyfin.AddFilm(), wish => wish with { Bitrate = wished, Codec = "hevc" });

        Assert.Equal((most, most / 8L * Studio.Seconds), (recipe.TotalBitrate, recipe.Bytes));
    }

    // With so few there is no room for both.
    [Theory]
    [InlineData(64_000, false, 64_000)]
    [InlineData(64_000, true, null)]
    [InlineData(191_999, true, null)]
    [InlineData(192_000, true, 192_000)]
    public void Few_bits_have_to_be_enough_for_the_picture_and_the_sound(int wished, bool hasSound, int? expected)
    {
        var film = _jellyfin.AddFilm();
        film.File.MediaStreams = hasSound ? film.File.MediaStreams : [film.File.VideoStream];

        Assert.Equal(expected, _jellyfin.TryPlan(film, wish => wish with { Bitrate = wished, Sound = null })?.TotalBitrate);
    }

    [Theory]
    [InlineData("eac3", 6, 640_000, 4_000_000, "aac,eac3", 6, true, 640_000, 6)]
    [InlineData("eac3", 6, 640_000, 4_000_000, "aac", 6, false, 640_000, 6)]
    [InlineData("eac3", 6, 640_000, 4_000_000, "aac,eac3", 2, false, 256_000, 2)]
    [InlineData("eac3", 6, 640_000, 2_000_000, "aac,eac3", 6, false, 384_000, 6)]
    // In an MP4 no device looks for these.
    [InlineData("truehd", 8, 4_000_000, 20_000_000, "aac,truehd", 8, false, 640_000, 6)]
    [InlineData("vorbis", 2, 192_000, 4_000_000, "vorbis", null, false, 256_000, 2)]
    public void Sound_stays_where_the_device_plays_it_and_there_are_bits_for_it(
        string codec, int channels, int bitrate, int most, string plays, int? playedChannels, bool isKept, int expectedBitrate, int expectedChannels)
    {
        var film = _jellyfin.AddFilm(new MediaStream { Type = MediaStreamType.Audio, Codec = codec, Channels = channels, BitRate = bitrate });

        var recipe = _jellyfin.Plan(film, wish => wish with { Bitrate = most, Sound = 2, SoundCodecs = plays.Split(','), Channels = playedChannels });

        Assert.Equal(new Sound(null, 2, isKept, expectedBitrate, expectedChannels), recipe.Sound);
    }

    [Fact]
    public void Without_a_wish_it_is_the_sound_that_Jellyfin_plays()
    {
        var film = _jellyfin.AddFilm(new MediaStream { Type = MediaStreamType.Audio, Codec = "aac", Channels = 2 });
        Assert.Equal(1, _jellyfin.Plan(film, wish => wish with { Sound = null }).Sound!.Place);

        film.File.DefaultAudioStreamIndex = 2;

        Assert.Equal(2, _jellyfin.Plan(film, wish => wish with { Sound = null }).Sound!.Place);
    }

    [Fact]
    public void What_makes_no_sense_is_not_made()
    {
        var film = _jellyfin.AddFilm();

        Assert.All<Func<Wish, Wish>>(
            [
                wish => wish with { Codec = null }, wish => wish with { Codec = "vp9" }, wish => wish with { Codec = "h264 -y" }, wish => wish with { Bitrate = 0 }, wish => wish with { Bitrate = -1 },
                wish => wish with { Width = 0 }, wish => wish with { Height = -720 }, wish => wish with { Sound = 0 }, wish => wish with { Sound = 9 },
            ],
            change => Assert.Null(_jellyfin.TryPlan(film, change)));
        _jellyfin.Options.AllowAv1Encoding = false;
        Assert.Null(_jellyfin.TryPlan(film, wish => wish with { Codec = "av1" }));
    }

    [Fact]
    public void The_picture_is_made_alone_and_in_pieces()
    {
        var film = _jellyfin.AddFilm();

        var line = _jellyfin.NewLines().WritePicture(film.File, _jellyfin.Plan(film), 0, 0);

        Assert.Contains($"-i file:\"{film.Path}\" ", line, StringComparison.Ordinal);
        Assert.Contains("-map 0:0 -map -0:a -map -0:s ", line, StringComparison.Ordinal);
        Assert.Contains("-codec:v:0 libx264 ", line, StringComparison.Ordinal);
        Assert.Contains("-maxrate 3872000 ", line, StringComparison.Ordinal);
        Assert.Contains("expr:gte(t,0.000+n_forced*5)", line, StringComparison.Ordinal);
        Assert.Contains(" -start_number 0 ", line, StringComparison.Ordinal);
        Assert.DoesNotContain(" -ss ", line, StringComparison.Ordinal);
        Assert.DoesNotContain("hvc1", line, StringComparison.Ordinal);
    }

    // It reads from ten seconds earlier, and begins with the picture that is shown at that moment or up to half of one before.
    [Fact]
    public void It_goes_on_where_it_was_broken_off()
    {
        var film = _jellyfin.AddFilm();

        var line = _jellyfin.NewLines().WritePicture(film.File, _jellyfin.Plan(film, wish => wish with { Codec = "hevc" }), 2, 120.5);

        Assert.True(line.IndexOf("-ss 00:01:50.500 ", StringComparison.Ordinal) < line.IndexOf(" -i ", StringComparison.Ordinal));
        Assert.Contains(" -codec:v:0 libx265 -tag:v:0 hvc1 ", line, StringComparison.Ordinal);
        Assert.Contains("expr:gte(t,120.500+n_forced*5)", line, StringComparison.Ordinal);
        Assert.EndsWith(" -ss 120.480 " + Pieces.WriteOutput(2), line, StringComparison.Ordinal);
    }

    [Fact]
    public void Of_a_recording_with_half_pictures_it_can_make_twice_as_many()
    {
        var film = _jellyfin.AddFilm();
        (film.File.VideoStream.IsInterlaced, _jellyfin.Options.DeinterlaceDoubleRate) = (true, true);

        var line = _jellyfin.NewLines().WritePicture(film.File, _jellyfin.Plan(film), 2, 120.5);

        Assert.Contains(" -ss 120.490 ", line, StringComparison.Ordinal);
    }

    [Fact]
    public void It_uses_the_graphics_that_Jellyfin_is_set_to_use()
    {
        var film = _jellyfin.AddFilm();
        _jellyfin.Encoders.Add("h264_nvenc");
        (_jellyfin.Options.HardwareAccelerationType, _jellyfin.Options.EnableHardwareEncoding, _jellyfin.Options.HardwareDecodingCodecs) = (HardwareAccelerationType.nvenc, true, ["hevc"]);

        var line = _jellyfin.NewLines().WritePicture(film.File, _jellyfin.Plan(film), 0, 0);

        Assert.Contains(" -codec:v:0 h264_nvenc ", line, StringComparison.Ordinal);
        Assert.Contains("-init_hw_device cuda=", line, StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("aac", "-codec:a:0 copy")]
    [InlineData("mp3", "-codec:a:0 libfdk_aac -ac 2 -vbr:a 5")]
    public void The_sound_comes_to_the_pieces_in_the_end(string plays, string expected)
    {
        var film = _jellyfin.AddFilm();
        _jellyfin.Options.EnableAudioVbr = true;

        var line = _jellyfin.NewLines().WriteWhole(film.File, _jellyfin.Plan(film, wish => wish with { SoundCodecs = [plays] }), 0.5);

        Assert.Contains($"-itsoffset 0.500000 {Pieces.Input} -i file:\"{film.Path}\" -map 0:v:0 -map 1:1 {expected}", line, StringComparison.Ordinal);
    }

    [Fact]
    public void Sound_may_lie_beside_the_film()
    {
        var film = _jellyfin.AddFilm(new MediaStream { Type = MediaStreamType.Audio, Codec = "aac", Channels = 2, BitRate = 96_000, IsExternal = true, Path = "/films/other.mka" });
        var recipe = _jellyfin.Plan(film, wish => wish with { Sound = 2 });
        Assert.Equal(new Sound("/films/other.mka", 0, true, 96_000, 2), recipe.Sound);

        // A file with subtitles is laid beside it. Jellyfin puts that first, and all others get another number.
        film.File.MediaStreams = [new() { Type = MediaStreamType.Subtitle, IsExternal = true, Path = "/films/film.srt" }, .. film.File.MediaStreams];
        for (var at = 0; at < film.File.MediaStreams.Count; at++)
        {
            film.File.MediaStreams[at].Index = at;
        }

        Assert.Contains("-i file:\"/films/other.mka\" -map 0:v:0 -map 1:0 -codec:a:0 copy", _jellyfin.NewLines().WriteWhole(film.File, recipe, 0), StringComparison.Ordinal);
        Assert.Contains("-map 0:0 ", _jellyfin.NewLines().WritePicture(film.File, recipe, 0, 0), StringComparison.Ordinal);
    }

    [Fact]
    public void A_film_may_have_no_sound()
    {
        var film = _jellyfin.AddFilm();
        film.File.MediaStreams = [film.File.VideoStream];

        var recipe = _jellyfin.Plan(film, wish => wish with { Sound = null });

        Assert.Null(recipe.Sound);
        Assert.Contains($"{Pieces.Input} -map 0:v:0 -codec:v:0 copy ", _jellyfin.NewLines().WriteWhole(film.File, recipe, 0), StringComparison.Ordinal);
    }
}
