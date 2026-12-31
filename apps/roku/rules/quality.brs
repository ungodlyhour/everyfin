' How much a video or a song may take, by choice of whoever watches: quality.dart, connection.dart and quality_words.dart in the
' client. It is written as there: "none" is all there is, "automatic" is what the line carries, and a number is so many bits a second.
function qualityBits(wish as string) as dynamic
    bits = val(wish, 10)
    if bits > 0 then return bits
    return invalid
end function

function qualityName(wish as string, words as object) as string
    if wish = "automatic" then return words.quality_automatic
    bits = qualityBits(wish)
    if bits = invalid then return words.best_quality.replace("{device}", "TV")
    return words.quality_up_to.replace("{rate}", rateText(bits))
end function

' Of a file only what is less than it has itself, and the one in force.
function qualityChoices(words as object, bounds as object, current as string, file = invalid as dynamic) as object
    choices = [{value:"none", name:qualityName("none", words)}, {value:"automatic", name:qualityName("automatic", words)}]
    for each bits in bounds
        value = bits.toStr()
        if file = invalid or bits < file or value = current then choices.push({value:value, name:qualityName(value, words)})
    end for
    return choices
end function

' At home the line is never the problem, and a server that does not say where the TV is counts as at home.
function qualityKey(away as dynamic) as string
    if away = true then return "max_bitrate_away"
    return "max_bitrate"
end function

' The most that a video may take now. Invalid for as much as the TV can play.
function bitsAllowed(wish as string, away as dynamic, line as dynamic) as dynamic
    if wish <> "automatic" then return qualityBits(wish)
    if away = true and line <> invalid then return line.bits
    return invalid
end function

' What the line carried lately counts for an hour, and what was too much for it for a few minutes.
function lineKnown(line as dynamic, durations as object) as boolean
    if line = invalid then return false
    if line.tooMuch = true then return line.since.totalMilliseconds() < durations.tooMuchRest
    return line.since.totalMilliseconds() < durations.speedTestLifetime
end function

' How long the picture may stand still. When that has happened again and again, a few seconds are enough.
function patienceOf(droughts as object, jumped as boolean, look as object) as integer
    recent = 0
    for each drought in droughts
        if drought.totalMilliseconds() < look.durations.droughtMemory then recent++
    end for
    if not jumped and recent >= look.limits.mostDroughts then return look.durations.droughtLimit
    return look.durations.stallLimit
end function

' The next one down for a line that could not keep up. A smaller drop would only stall again.
function lowerQuality(current as integer, limits as object) as integer
    for each bits in limits.qualitySteps
        if bits <= current * limits.qualityDrop then return bits
    end for
    return limits.qualitySteps.peek()
end function

' What the owner of the TV wants of videos that the server converts: ConversionChoices in device_profile.dart.
function conversionChoices(kept as dynamic) as object
    return {
        width: qualityBits(hereSetting(kept, "max_converted_width")), widthForAll: hereSetting(kept, "max_width_for_all") = "on"
        channels: qualityBits(hereSetting(kept, "max_audio_channels")), channelsForAll: hereSetting(kept, "max_audio_channels_for_all") = "on"
        video: hereSetting(kept, "converted_video_codec"), audio: hereSetting(kept, "converted_audio_codec")
    }
end function

function convertingRows(facts as object, kept as dynamic, words as object, flags as object) as object
    whole = {value:"", name:words.as_the_file}
    widths = [whole, {value:"3840", name:"4K"}]
    for each width in ["1920", "1280", "854", "640"]
        widths.push({value:width, name:int(val(width, 10) * 9 / 16).toStr() + "p"})
    end for
    channels = [whole, {value:"1", name:words.mono}, {value:"2", name:words.stereo}, {value:"6", name:"5.1"}, {value:"8", name:"7.1"}]
    pictures = [{value:"", name:words.automatic}]
    for each codec in madePictures(facts)
        pictures.push({value:codec, name:codecName(codec)})
    end for
    sounds = [{value:"", name:words.automatic}]
    for each codec in madeSounds(facts)
        sounds.push({value:codec, name:codecName(codec)})
    end for
    rows = []
    addGroup(rows,words.picture,[
        hereRow("max_converted_width", words.max_width, kept, widths)
        hereRow("max_width_for_all", words.max_width_for_all, kept, flags, onThisTv(words.max_width_for_all_about,words))
        hereRow("converted_video_codec", words.converted_video, kept, pictures)
    ])
    addGroup(rows,words.audio,[
        hereRow("max_audio_channels", words.audio_channels, kept, channels)
        hereRow("max_audio_channels_for_all", words.audio_channels_for_all, kept, flags, onThisTv(words.audio_channels_for_all_about,words))
        hereRow("converted_audio_codec", words.converted_audio, kept, sounds)
    ])
    return rows
end function

' What this TV can play without help, for people who wonder why something is converted: device_formats.dart.
function deviceFormats(facts as object, words as object) as object
    videos = []
    for each codec in ["h264", "hevc"]
        if not facts.video[codec] then continue for
        size = largestPicture(facts, codec)
        about = [words.up_to.replace("{size}", size.w.toStr() + " × " + size.h.toStr()), words.info_bits.replace("{count}", deepest(facts, codec).toStr())]
        if shownRanges(facts, codec).count() > 2 then about.push("HDR")
        videos.push({name:codecName(codec), text:about.join("  ·  ")})
    end for
    sounds = []
    for each codec in ["aac", "ac3", "eac3", "mp3"]
        if facts.audio[codec] <> invalid and facts.audio[codec] > 0 then sounds.push(codecName(codec))
    end for
    return {intro:words.device_formats_reported.replace("{device}", "TV").replace("{app}", "Everyfin"), videos:videos, sounds:sounds.join("  ·  ")}
end function
