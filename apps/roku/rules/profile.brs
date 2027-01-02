function condition(property as string, value as string, comparison = "LessThanEqual" as string) as object
    return {Property: property, Condition: comparison, Value: value, IsRequired: false}
end function

' What the TV says it can play. For a picture that the server has to make anew, "made" asks for the safest of all: H.264 in pieces of
' TS. Otherwise the picture may only change its packaging, and HEVC needs pieces of MP4 for that. "own" in the facts is the codec of
' the picture as it is, once that is known.
function deviceProfile(facts as object, made = false as boolean) as object
    pictures = sentPictures(facts, made)
    maximum = mostSent(facts, made)
    if facts.most <> invalid and facts.most < maximum then maximum = facts.most
    wish = facts.choices
    if wish = invalid then wish = {}
    audio = []
    video = []
    limits = []
    for each codec in facts.audio
        channels = mostChannels(facts, codec)
        if channels > 0
            audio.push(codec)
            limits.push({Type: "VideoAudio", Codec: codec, Conditions: [condition("AudioChannels", channels.toStr())]})
        end if
    end for
    for each codec in ["h264", "hevc"]
        if facts.video[codec] then video.push(codec)
        ' Of all pictures it may send, the server goes by the lowest limits, whichever it then sends. So it only hears of the one that
        ' counts.
        if facts.video[codec] and (codec = pictures[0] or (not made and facts.own = invalid))
            size = largestPicture(facts, codec)
            if wish.widthForAll = true and wish.width <> invalid and wish.width < size.w then size = {w:wish.width, h:size.h}
            checks = [condition("Width", size.w.toStr()), condition("Height", size.h.toStr()), condition("VideoBitDepth", deepest(facts, codec).toStr())]
            checks.push(condition("VideoRangeType", shownRanges(facts, codec).join("|"), "EqualsAny"))
            if codec = "h264" then checks.push(condition("VideoLevel", highestLevel().toStr()))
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
    sounds = madeSounds(facts)
    surround = sounds.count() > 1 and facts.isStereo <> true
    if surround
        sounds.push(sounds.shift())
    else
        sounds = ["aac"]
    end if
    channels = 2
    if surround then channels = 6
    if wish.channels <> invalid and wish.channels < channels then channels = wish.channels
    hls = {
        Type: "Video", Context: "Streaming", Protocol: "hls", Container: "ts"
        VideoCodec: pictures.join(","), AudioCodec: preferred(sounds, wish.audio).join(",")
        MaxAudioChannels: channels.toStr(), BreakOnNonKeyFrames: false
    }
    if pictures.count() > 1 or pictures[0] = "hevc" then hls.container = "mp4"
    return {
        Name: "Everyfin Roku", MaxStreamingBitrate: maximum, MaxStaticBitrate: maximum
        DirectPlayProfiles: direct, CodecProfiles: limits, TranscodingProfiles: [hls]
        SubtitleProfiles: subtitleProfiles(facts.drawn)
    }
end function

' How many channels of a sound the TV plays as they are, or is meant to. None of one that it does not know.
function mostChannels(facts as object, codec as string) as integer
    most = facts.audio[lcase(codec)]
    if most = invalid then return 0
    wish = facts.choices
    if most > 0 and wish <> invalid and wish.channelsForAll = true and wish.channels <> invalid and wish.channels < most then return wish.channels
    return most
end function

' Whether the TV plays a sound without help, by the same rules as above: canPlaySound in device_profile.dart.
function playsSound(track as object, facts as object) as boolean
    if not usableText(track.codec) then return false
    most = mostChannels(facts, track.codec)
    return most > 0 and (track.channels = invalid or track.channels <= most)
end function

' The pictures that the server may send, the one it should make first. One that stays as it is can only be what it is.
function sentPictures(facts as object, made as boolean) as object
    if not made and facts.own <> invalid then return [facts.own]
    wish = facts.choices
    if wish = invalid then wish = {}
    if facts.video.hevc and (not made or wish.video = "hevc") then return preferred(["h264", "hevc"], wish.video)
    return ["h264"]
end function

' The codec of the picture in a file, or nothing before the server has said it.
function ownPicture(file as object) as dynamic
    video = streamOf(file, "Video")
    if video = invalid or not usableText(video.codec) then return invalid
    return lcase(video.codec)
end function

' What the server may make of a picture and of a sound for this TV. A receiver gets all of its channels only as Dolby.
function madePictures(facts as object) as object
    if facts.video.hevc then return ["h264", "hevc"]
    return ["h264"]
end function

function madeSounds(facts as object) as object
    sounds = ["aac"]
    for each codec in ["ac3", "eac3"]
        if facts.audio[codec] <> invalid and facts.audio[codec] > 2 then sounds.push(codec)
    end for
    return sounds
end function

' The server makes the first of them, and leaves the others as they are.
function preferred(codecs as object, wish as dynamic) as object
    sorted = []
    for each codec in codecs
        if codec = wish then sorted.unshift(codec) else sorted.push(codec)
    end for
    return sorted
end function

' How large a new picture may get, for the server to read in the address. It does not put there what the profile says about that.
function withinWidth(address as string, file as object, wish as dynamic) as string
    video = streamOf(file, "Video")
    if wish = invalid or wish.width = invalid or video = invalid then return address
    width = wish.width
    height = int(width * 9 / 16)
    if video.width <> invalid and video.height <> invalid and video.height > video.width
        height = width
        width = int(height * 9 / 16)
    end if
    parts = address.split("?")
    kept = []
    if parts.count() > 1
        for each pair in parts[1].split("&")
            sides = pair.split("=")
            name = lcase(sides[0])
            if name <> "maxwidth" and name <> "maxheight"
                kept.push(pair)
            else if sides.count() > 1
                bound = val(sides[1], 10)
                if name = "maxwidth" and bound > 0 and bound < width then width = bound
                if name = "maxheight" and bound > 0 and bound < height then height = bound
            end if
        end for
    end if
    kept.push("MaxWidth=" + width.toStr())
    kept.push("MaxHeight=" + height.toStr())
    return parts[0] + "?" + kept.join("&")
end function

' How many bits a second the server may send of what it makes, or of anything.
function mostSent(facts as object, made as boolean) as integer
    return mostBits(facts, made and sentPictures(facts, made)[0] = "h264")
end function

' How many bits a second at the most, as Roku says about its players: the first of H.264.
function mostBits(facts as object, first as boolean) as integer
    if facts.video.hevc and not first then return 40000000
    return 10000000
end function

' Of H.264, as the server counts it: 4.1.
function highestLevel() as integer
    return 41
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

' Whether the server takes over the picture as it is. Its address says what it hands out and what it draws in, but not that:
' conversion_address.dart. Of a channel it need not know how many bits it has.
function keepsPicture(address as string, file as object, facts as object) as boolean
    video = streamOf(file, "Video")
    if video = invalid then return true
    codec = ownPicture(file)
    if codec = invalid or (video.bitRate = invalid and file.liveStreamId = invalid) then return false
    if codec <> "h264" and (codec <> "hevc" or not facts.video.hevc) then return false
    asked = {}
    parts = address.split("?")
    if parts.count() > 1
        for each pair in parts[1].split("&")
            sides = pair.split("=")
            if sides.count() = 2 then asked[lcase(sides[0])] = sides[1]
        end for
    end if
    ' With subtitles off, servers write the same method, and no number.
    if asked.subtitleMethod = "Encode" and asked.subtitleStreamIndex <> invalid then return false
    if asked.allowVideoStreamCopy = "false" then return false
    if asked.videoCodec <> invalid and instr(1, asked.videoCodec, codec) = 0 then return false
    for each limit in [{has:video.bitRate, most:asked.videoBitrate}, {has:video.width, most:asked.maxWidth}, {has:video.height, most:asked.maxHeight}]
        if limit.has <> invalid and limit.most <> invalid and limit.has > val(limit.most, 10) then return false
    end for
    if codec = "h264" and video.level <> invalid and video.level > highestLevel() then return false
    size = largestPicture(facts, codec)
    if (video.width <> invalid and video.width > size.w) or (video.height <> invalid and video.height > size.h) then return false
    if video.bitDepth <> invalid and video.bitDepth > deepest(facts, codec) then return false
    if facts.choices <> invalid and facts.choices.widthForAll and facts.choices.width <> invalid and video.width <> invalid and video.width > facts.choices.width then return false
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
