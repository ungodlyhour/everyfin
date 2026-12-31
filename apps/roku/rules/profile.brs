function condition(property as string, value as string, comparison = "LessThanEqual" as string) as object
    return {Property: property, Condition: comparison, Value: value, IsRequired: false}
end function

' What the TV says it can play. For a picture that the server has to make anew, "made" asks for the safest of all: H.264 in pieces of
' TS. Otherwise the picture may only change its packaging, and HEVC needs pieces of MP4 for that.
function deviceProfile(facts as object, made = false as boolean) as object
    maximum = mostBits(facts, made)
    if facts.most <> invalid and facts.most < maximum then maximum = facts.most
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
            size = largestPicture(facts, codec)
            checks = [condition("Width", size.w.toStr()), condition("Height", size.h.toStr()), condition("VideoBitDepth", deepest(facts, codec).toStr())]
            checks.push(condition("VideoRangeType", shownRanges(facts, codec).join("|"), "EqualsAny"))
            if codec = "h264" then checks.push(condition("VideoLevel", "41"))
            checks.push(condition("VideoBitrate", mostBits(facts, codec = "h264").toStr()))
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
    if facts.video.hevc and not made
        hls.container = "mp4"
        hls.videoCodec = "h264,hevc"
    end if
    ' A receiver gets all of its channels only as Dolby. The first of them is what the server makes of anything else.
    if facts.audio.ac3 <> invalid and facts.audio.ac3 > 2 and facts.isStereo <> true
        hls.audioCodec = "ac3,aac"
        if facts.audio.eac3 <> invalid and facts.audio.eac3 > 2 then hls.audioCodec = "ac3,eac3,aac"
        hls.maxAudioChannels = "6"
    end if
    return {
        Name: "Everyfin Roku", MaxStreamingBitrate: maximum, MaxStaticBitrate: maximum
        DirectPlayProfiles: direct, CodecProfiles: limits, TranscodingProfiles: [hls]
        SubtitleProfiles: subtitleProfiles(facts.drawn)
    }
end function

' How many bits a second at the most, as Roku says about its players: the first of H.264.
function mostBits(facts as object, first as boolean) as integer
    if facts.video.hevc and not first then return 40000000
    return 10000000
end function

function largestPicture(facts as object, codec as string) as object
    if codec = "hevc" and facts.uhd then return {w:3840, h:2160}
    return {w:1920, h:1080}
end function

function deepest(facts as object, codec as string) as integer
    if codec = "hevc" and facts.main10 then return 10
    return 8
end function

' What carries more for a better TV is shown as what it is without that.
function shownRanges(facts as object, codec as string) as object
    if codec <> "hevc" then return ["SDR"]
    ranges = ["SDR", "DOVIWithSDR"]
    if not facts.main10 or not facts.uhd then return ranges
    if facts.hdr10 then ranges.append(["HDR10", "HDR10Plus", "DOVIWithHDR10", "DOVIWithHDR10Plus", "DOVIWithEL", "DOVIWithELHDR10Plus"])
    if facts.hlg then ranges.append(["HLG", "DOVIWithHLG"])
    if facts.dolbyVision = true then ranges.push("DOVI")
    return ranges
end function

function streamOf(file as object, kind as string, index = invalid as dynamic) as dynamic
    for each track in itemsOf(file.mediaStreams)
        if isMap(track) and track.type = kind and (index = invalid or track.index = index) then return track
    end for
    return invalid
end function

' Whether the server takes over the picture as it is. Its address says how many bits it hands out and what it draws in, but not
' that: conversion_address.dart.
function keepsPicture(address as string, file as object, facts as object) as boolean
    video = streamOf(file, "Video")
    if video = invalid then return true
    if not usableText(video.codec) or video.bitRate = invalid then return false
    codec = lcase(video.codec)
    if codec <> "h264" and (codec <> "hevc" or not facts.video.hevc) then return false
    asked = {}
    parts = address.split("?")
    if parts.count() > 1
        for each pair in parts[1].split("&")
            sides = pair.split("=")
            if sides.count() = 2 then asked[lcase(sides[0])] = sides[1]
        end for
    end if
    if asked.subtitleMethod = "Encode" or asked.allowVideoStreamCopy = "false" then return false
    if asked.videoBitrate <> invalid and video.bitRate > val(asked.videoBitrate, 10) then return false
    size = largestPicture(facts, codec)
    if (video.width <> invalid and video.width > size.w) or (video.height <> invalid and video.height > size.h) then return false
    if video.bitDepth <> invalid and video.bitDepth > deepest(facts, codec) then return false
    if not usableText(video.videoRangeType) then return true
    for each shown in shownRanges(facts, codec)
        if shown = video.videoRangeType then return true
    end for
    return false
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
