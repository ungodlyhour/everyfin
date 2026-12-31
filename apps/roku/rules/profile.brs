function condition(property as string, value as string, comparison = "LessThanEqual" as string) as object
    return {Property: property, Condition: comparison, Value: value, IsRequired: false}
end function

function deviceProfile(facts as object, converting = false as boolean) as object
    rates = {h264: 10000000, hevc: 40000000}
    maximum = rates.h264
    if facts.video.hevc and not converting then maximum = rates.hevc
    audio = []
    video = []
    limits = []
    for each codec in facts.audio
        channels = facts.audio[codec]
        if channels > 0
            audio.push(codec)
            limits.push({Type: "VideoAudio", Codec: codec, Conditions: [condition("AudioChannels", channels.toStr())]})
        end if
    end for
    for each codec in ["h264", "hevc"]
        if facts.video[codec]
            video.push(codec)
            ranges = ["SDR"]
            width = "1920"
            height = "1080"
            depth = "8"
            if codec = "hevc" and facts.main10 then depth = "10"
            if codec = "hevc" and facts.uhd
                width = "3840"
                height = "2160"
                if facts.main10 and facts.hdr10 then ranges.push("HDR10")
                if facts.main10 and facts.hlg then ranges.push("HLG")
            end if
            checks = [condition("Width", width), condition("Height", height), condition("VideoBitDepth", depth)]
            checks.push(condition("VideoRangeType", ranges.join("|"), "EqualsAny"))
            if codec = "h264" then checks.push(condition("VideoLevel", "41"))
            checks.push(condition("VideoBitrate", rates[codec].toStr()))
            limits.push({Type: "Video", Codec: codec, Conditions: checks})
        end if
    end for
    direct = []
    if audio.count() > 0 and video.count() > 0
        direct.push({Type: "Video", Container: "mp4,m4v,mov,mkv", VideoCodec: video.join(","), AudioCodec: audio.join(",")})
    else
        direct.push({Type: "Video", Container: "none"})
    end if
    ' The baseline on Roku is H.264 with stereo AAC in TS segments.
    hls = {
        Type: "Video", Context: "Streaming", Protocol: "hls", Container: "ts"
        VideoCodec: "h264", AudioCodec: "aac", MaxAudioChannels: "2", BreakOnNonKeyFrames: false
    }
    return {
        Name: "Everyfin Roku", MaxStreamingBitrate: maximum, MaxStaticBitrate: maximum
        DirectPlayProfiles: direct, CodecProfiles: limits, TranscodingProfiles: [hls]
        SubtitleProfiles: subtitleProfiles(facts.drawn)
    }
end function

' What the server draws into the picture. The app writes the rest itself.
function subtitleProfiles(drawn as dynamic) as object
    written = ["vtt", "ass", "ssa"]
    inPicture = ["dvdsub", "dvbsub", "xsub", "dvd_subtitle", "dvb_subtitle", "pgssub", "hdmv_pgs_subtitle"]
    if drawn = "styled"
        written = ["vtt"]
        inPicture.append(["ass", "ssa"])
    else if drawn = "all"
        written = []
        inPicture.append(["ass", "ssa", "subrip", "srt", "vtt", "webvtt", "mov_text", "text", "ttml"])
    end if
    profiles = []
    for each codec in written
        profiles.push({Format: codec, Method: "External"})
    end for
    for each codec in inPicture
        profiles.push({Format: codec, Method: "Encode"})
    end for
    return profiles
end function
