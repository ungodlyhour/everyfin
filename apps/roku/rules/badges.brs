' What a file is, in small labels: packages/core/lib/file_words.dart has the same ones in the same order.
' The lower the weight, the longer a badge stays where there is little room.
function newBadge(text as string, weight as integer, tone = "surface" as string) as object
    return {text:text, weight:weight, tone:tone}
end function

function codecName(codec as string) as string
    names = {dvb_subtitle:"DVB", dvbsub:"DVB", dvd_subtitle:"VobSub", dvdsub:"VobSub", h264:"H.264", hdmv_pgs_subtitle:"PGS", mov_text:"Timed text",
        mpeg1video:"MPEG-1", mpeg2video:"MPEG-2", mpeg4:"MPEG-4", msmpeg4v3:"DivX 3", opus:"Opus", pcm_s16le:"PCM 16 bit", pcm_s24le:"PCM 24 bit",
        pgssub:"PGS", subrip:"SRT", truehd:"TrueHD", vc1:"VC-1", vorbis:"Vorbis", vtt:"WebVTT", webvtt:"WebVTT", wmav2:"WMA", wmv2:"WMV 8", wmv3:"WMV 9"}
    name = names[lcase(codec)]
    if name <> invalid then return name
    return ucase(codec)
end function

function spatialSound(sound as object) as boolean
    return sound.audioSpatialFormat = "DolbyAtmos" or sound.audioSpatialFormat = "DTSX"
end function

function cinemaSound(sound as object) as boolean
    if spatialSound(sound) then return true
    if not usableText(sound.codec) then return false
    codec = lcase(sound.codec)
    return codec = "ac3" or codec = "eac3" or codec = "truehd" or codec = "dts"
end function

function soundTone(sound as object) as string
    if cinemaSound(sound) then return "behindCinemaSound"
    return "surface"
end function

function soundName(sound as object) as string
    if sound.audioSpatialFormat = "DolbyAtmos" then return "Dolby Atmos"
    if sound.audioSpatialFormat = "DTSX" then return "DTS:X"
    if not usableText(sound.codec) then return ""
    codec = lcase(sound.codec)
    if codec = "ac3" then return "Dolby Digital"
    if codec = "eac3" then return "Dolby Digital+"
    if codec = "dts" and usableText(sound.profile) and left(sound.profile, 6) = "DTS-HD" then return sound.profile
    if left(codec, 4) = "pcm_" then return "PCM"
    return codecName(codec)
end function

' Six channels can be 5.1 or 6.0, so that number alone is told as it is.
function soundLayout(sound as object, words as object) as string
    layout = sound.channelLayout
    if not usableText(layout)
        if sound.channels = invalid then return ""
        layout = words.info_channel_count.replace("{count}", sound.channels.toStr())
        if sound.channels = 1 then layout = "mono"
        if sound.channels = 2 then layout = "stereo"
    end if
    if layout = "mono" then layout = words.track_mono
    if layout = "stereo" then layout = words.track_stereo
    return ucase(left(layout, 1)) + mid(layout, 2)
end function

function wholeSound(sound as object, words as object) as string
    name = soundName(sound)
    layout = soundLayout(sound, words)
    if name = "" or layout = "" then return name
    return name + " " + layout
end function

' Nearly every song is in stereo, so only more channels than that are worth a word.
function songSound(sound as object, words as object) as string
    if spatialSound(sound) or (sound.channels <> invalid and sound.channels > 2) then return wholeSound(sound, words)
    return soundName(sound)
end function

function subtitleBadge(count as integer, track as dynamic, words as object) as object
    text = words.subtitle_count_other.replace("{count}", count.toStr())
    if count = 1
        text = words.subtitle_count_one.replace("{count}", "1")
        if usableText(track.localizedLanguage) then text = words.subtitles_in.replace("{language}", track.localizedLanguage)
    end if
    return newBadge(text, 5)
end function

function fileLines(item as object, words as object) as object
    lines = [textsOf(fileBadges(item,words)).join("   ·   ")]
    for each track in itemsOf(fileOf(item).mediaStreams)
        if track.displayTitle <> invalid then lines.push(track.displayTitle)
    end for
    return lines
end function

function fileBadges(item as object, words as object) as object
    file = fileOf(item)
    badges = []
    video = firstVideo(file)
    if video <> invalid
        size = quality(video, words.filter_is_sd)
        if size <> "" then badges.push(newBadge(size, 0))
        if usableText(video.codec) then badges.push(newBadge(codecName(video.codec), 3))
        if coloursOf(video) <> "" then badges.push(newBadge(coloursOf(video), 1, "behindHdr"))
    end if
    sounds = []
    subtitles = []
    heard = invalid
    for each track in itemsOf(file.mediaStreams)
        if not isMap(track) then continue for
        if track.type = "Subtitle" then subtitles.push(track)
        if track.type <> "Audio" then continue for
        sounds.push(track)
        if track.index <> invalid and track.index = heardTrack(item, file) then heard = track
    end for
    if heard = invalid and sounds.count() = 1 then heard = sounds[0]
    if heard <> invalid and soundName(heard) <> "" then badges.push(newBadge(wholeSound(heard, words), 2, soundTone(heard)))
    if subtitles.count() > 0 then badges.push(subtitleBadge(subtitles.count(), subtitles[0], words))
    parts = []
    if usableText(file.container)
        name = ucase(file.container)
        if name = "WEBM" then name = "WebM"
        parts.push(name)
    end if
    if file.bitrate <> invalid and file.bitrate > 0 then parts.push(rateText(file.bitrate))
    if parts.count() > 0 then badges.push(newBadge(parts.join(" · "), 6))
    if usableText(item.video3DFormat) then badges.push(newBadge("3D", 4))
    return badges
end function

' Leaves out what matters least until the rest fits into "room". "widths" has one for each of them.
function fittingBadges(badges as object, widths as object, room as integer, gap as integer) as object
    kept = []
    total = -gap
    for i = 0 to badges.count() - 1
        kept.push(i)
        total += widths[i] + gap
    end for
    while total > room and kept.count() > 0
        least = 0
        for i = 1 to kept.count() - 1
            if badges[kept[i]].weight > badges[kept[least]].weight then least = i
        end for
        total -= widths[kept[least]] + gap
        kept.delete(least)
    end while
    return kept
end function
