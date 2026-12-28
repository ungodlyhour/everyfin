using System.Globalization;
using MediaBrowser.Common.Configuration;
using MediaBrowser.Controller.Configuration;
using MediaBrowser.Controller.MediaEncoding;
using MediaBrowser.Model.Configuration;
using MediaBrowser.Model.Dlna;
using MediaBrowser.Model.Dto;
using MediaBrowser.Model.Entities;

namespace Jellyfin.Plugin.Everyfin.Downloads;

/// <summary>
/// Has Jellyfin say what it would make of a file, and write the lines for its ffmpeg: with the graphics and all else that is set there. So
/// what is made at night is what an app gets that has it converted at once. Its settings are read each time.
/// </summary>
public sealed class Lines(EncodingHelper helper, IMediaEncoder encoder, IServerConfigurationManager jellyfin)
{
    private const string Mp4 = "mp4";
    private const string Aac = "aac";
    private const string Copy = "copy";
    private const string Quietly = "-nostdin -nostats -loglevel level+warning";

    /// <summary>What Jellyfin sets by itself for a film that somebody waits for.</summary>
    private const EncoderPreset Preset = EncoderPreset.veryfast;

    private const int LeastBitrate = 64_000;
    private const int SecondsToKeyFrame = 5;
    private const int Runway = 10;
    private const int UsualFrameRate = 25;

    /// <summary>Of what an app gets, the sound has at most so much, as Jellyfin shares it out.</summary>
    private static readonly (int UpTo, int Sound)[] Shares =
    [
        (640_000, 128_000), (2_000_000, 384_000), (3_000_000, 448_000), (4_000_000, 640_000), (5_000_000, 768_000), (10_000_000, 1_536_000),
        (15_000_000, 2_304_000), (20_000_000, 3_584_000), (int.MaxValue, 7_168_000),
    ];

    private static readonly string[] All = ["h264", "hevc", "av1"];

    /// <summary>What can stay as it is in an MP4.</summary>
    private static readonly string[] SoundInMp4 = [Aac, "ac3", "eac3", "mp3", "flac", "alac", "opus"];

    /// <summary>Of the ffmpeg that they are for.</summary>
    public string EncoderVersion => $"{encoder.EncoderVersion}";

    /// <summary>The codecs that this server makes a picture in, the simplest first.</summary>
    public IReadOnlyList<string> GetCodecs()
    {
        var options = jellyfin.GetEncodingOptions();
        return [.. All.Where(codec => IsAllowed(codec, options) && encoder.SupportsEncoder(helper.GetVideoEncoder(new(TranscodingJobType.Hls) { OutputVideoCodec = codec }, options)))];
    }

    /// <summary>What comes of a wish. Null when nothing does.</summary>
    public Recipe? Plan(Guid source, string of, MediaSourceInfo file, Wish wish)
    {
        var sound = file.GetDefaultAudioStream(wish.Sound ?? file.DefaultAudioStreamIndex);
        if (wish.Codec is not { } codec || !GetCodecs().Contains(codec) || wish.Bitrate < LeastBitrate || wish is { Width: < 2 } or { Height: < 2 } || (wish.Sound is { } wished && sound?.Index != wished))
        {
            return null;
        }

        var kept = sound is null ? null : PlanSound(file, sound, wish);
        var left = wish.Bitrate - (kept?.Bitrate ?? 0);
        if (left < LeastBitrate)
        {
            return null;
        }

        var job = NewJob(file, codec, left, wish.Width, wish.Height);
        var picture = job.VideoStream;
        var bitrate = helper.GetVideoBitrateParamValue(job.BaseRequest, picture, codec);

        // With few bits, Jellyfin makes a picture smaller than somebody has asked for.
        var most = ResolutionNormalizer.Normalize(
            picture.BitRate, bitrate, EncodingHelper.ScaleBitrate(bitrate, codec, "h264"), wish.Width ?? picture.Width, wish.Height ?? picture.Height, picture.ReferenceFrameRate);
        var isTurned = Math.Abs(picture.Rotation ?? 0) == 90;
        var (wide, high) = isTurned ? (picture.Height, picture.Width) : (picture.Width, picture.Height);
        var (width, height) = EncodingHelper.GetFixedOutputSize(wide, high, null, null, most.MaxWidth, most.MaxHeight);
        var isSmaller = width < wide - 1 || height < high - 1;
        return new(
            source, of, codec, bitrate, width!.Value, height!.Value, isSmaller ? most.MaxWidth : null, isSmaller ? most.MaxHeight : null, kept,
            TimeSpan.FromTicks(file.RunTimeTicks!.Value).TotalSeconds);
    }

    /// <summary>
    /// Makes the picture, from the end of the last piece on, in the folder that it is started in. The sound follows once all of it is there,
    /// because one that was put together would click where it was broken off.
    /// </summary>
    public string WritePicture(MediaSourceInfo file, Recipe recipe, int first, double start)
    {
        var options = jellyfin.GetEncodingOptions();
        var job = NewJob(file, recipe.Codec, recipe.Bitrate, recipe.MaxWidth, recipe.MaxHeight);

        // Some files, such as recordings, are only opened somewhere near. So it reads from a bit earlier, and leaves out what is there already.
        job.BaseRequest.StartTimeTicks = TimeSpan.FromSeconds(Math.Max(start - Runway, 0)).Ticks;
        job.OutputVideoBitrate = recipe.Bitrate;

        // A picture is shown up to half a one later than it is in the film, and would be missing here. Jellyfin can make two of each half of one.
        var rate = (job.VideoStream.RealFrameRate ?? job.VideoStream.AverageFrameRate ?? UsualFrameRate) * (job.VideoStream.IsInterlaced && options.DeinterlaceDoubleRate ? 2 : 1);
        var half = 0.5 / rate;
        var skipped = first == 0 ? "" : Write($"-ss {start - half:F3} ");
        var codec = helper.GetVideoEncoder(job, options);
        var filters = helper.GetVideoProcessingFilterParam(job, options, codec);

        // It counts from where it begins, and would make one key frame after the other until it has caught up.
        var keyFrames = helper.GetHlsVideoKeyFrameArguments(job, codec, SecondsToKeyFrame, false, first).Replace("n_forced*", Write($"{start:F3}+n_forced*"), StringComparison.Ordinal);
        return string.Join(
            ' ',
            Quietly,
            helper.GetInputModifier(job, options, Mp4),
            helper.GetInputArgument(job, options, Mp4),
            helper.GetMapArgs(job),
            helper.GetNegativeMapArgsByFilters(job, filters),
            $"-map_metadata -1 -map_chapters -1 -threads {EncodingHelper.GetNumberOfThreads(job, options, codec)} -codec:v:0 {codec}{WriteTag(recipe)}",
            helper.GetVideoQualityParam(job, codec, options, Preset),
            keyFrames,
            filters,
            // No picture belongs to the piece before its own, because that one is there already.
            "-flags:v +cgop -copyts -avoid_negative_ts disabled -start_at_zero",
            skipped + Pieces.WriteOutput(first));
    }

    /// <summary>Puts the pieces and the sound into one file.</summary>
    /// <param name="begin">When the first picture is shown, as the sound may begin earlier.</param>
    public string WriteWhole(MediaSourceInfo file, Recipe recipe, double begin) => string.Join(
        ' ',
        Quietly,
        Write($"-itsoffset {begin:F6}"),
        Pieces.Input,
        recipe.Sound is null ? "-map 0:v:0" : WriteSound(file, recipe.Sound),
        $"-codec:v:0 copy{WriteTag(recipe)} -map_metadata -1 -map_chapters -1 -max_muxing_queue_size 4096 -strict -2 -movflags +faststart -f mp4 -y {Pieces.Whole}");

    private static bool IsAllowed(string codec, EncodingOptions options) => codec switch
    {
        "hevc" => options.AllowHevcEncoding,
        "av1" => options.AllowAv1Encoding,
        _ => true,
    };

    private static string Write(FormattableString words) => words.ToString(CultureInfo.InvariantCulture);

    // What players of Apple want to read.
    private static string WriteTag(Recipe recipe) => recipe.Codec == "hevc" ? " -tag:v:0 hvc1" : "";

    private EncodingJobInfo NewJob(MediaSourceInfo file, string codec, int bitrate, int? width, int? height)
    {
        var job = new EncodingJobInfo(TranscodingJobType.Hls)
        {
            BaseRequest = new()
            {
                VideoCodec = codec,
                VideoBitRate = bitrate,
                MaxWidth = width,
                MaxHeight = height,
                AllowVideoStreamCopy = false,
                CopyTimestamps = true,
            },
            SupportedVideoCodecs = [codec],
            IsVideoRequest = true,
            IsInputVideo = true,
            OutputContainer = Mp4,
        };
        helper.AttachMediaSourceInfo(job, jellyfin.GetEncodingOptions(), file, $"x.{Mp4}");
        (job.OutputVideoCodec, job.AudioStream) = (codec, null);
        return job;
    }

    private Sound PlanSound(MediaSourceInfo file, MediaStream track, Wish wish)
    {
        var most = Shares.First(share => wish.Bitrate <= share.UpTo).Sound;
        var kept = (wish.SoundCodecs ?? []).Intersect(SoundInMp4, StringComparer.OrdinalIgnoreCase).ToArray();
        var job = NewSoundJob(file, track, most, wish.Channels);
        var place = EncodingHelper.FindIndex(file.MediaStreams, track);
        var path = track.IsExternal ? track.Path : null;
        if (helper.CanStreamCopyAudio(job, track, kept))
        {
            return new(path, place, true, track.BitRate ?? most, track.Channels ?? 0);
        }

        var channels = helper.GetNumAudioChannelsParam(job, track, Aac) ?? 2;
        return new(path, place, false, helper.GetAudioBitrateParam(most, Aac, track, channels) ?? LeastBitrate, channels);
    }

    private string WriteSound(MediaSourceInfo file, Sound sound)
    {
        var track = file.MediaStreams.First(track =>
            track.Type == MediaStreamType.Audio && (track.IsExternal ? track.Path : null) == sound.Path && EncodingHelper.FindIndex(file.MediaStreams, track) == sound.Place);
        var job = NewSoundJob(file, track, sound.Bitrate, sound.Channels);
        (job.OutputAudioCodec, job.OutputAudioBitrate, job.OutputAudioChannels) = (sound.IsKept ? Copy : Aac, sound.Bitrate, sound.Channels);
        return $"-i {encoder.GetInputPathArgument(sound.Path ?? file.Path, file)} -map 0:v:0 -map 1:{sound.Place} {helper.GetProgressiveVideoAudioArguments(job, jellyfin.GetEncodingOptions())}";
    }

    private static EncodingJobInfo NewSoundJob(MediaSourceInfo file, MediaStream track, int most, int? channels) => new(TranscodingJobType.Hls)
    {
        BaseRequest = new() { AudioCodec = Aac, AudioBitRate = most, TranscodingMaxAudioChannels = channels, MaxAudioChannels = channels, EnableAudioVbrEncoding = true },
        MediaSource = file,
        AudioStream = track,
        VideoStream = file.VideoStream,
        RunTimeTicks = file.RunTimeTicks,
        OutputAudioCodec = Aac,
    };
}
