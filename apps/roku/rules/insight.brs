' What is played and what the server does to it, for people who want to know why: describePlayback in playback_info.dart. Whatever
' is unknown is left out. The answer about the sessions says how far the server is with this one.
function conversionOf(answer as dynamic) as dynamic
    for each running in itemsOf(answer)
        if isMap(running) and isMap(running.transcodingInfo) then return running.transcodingInfo
    end for
    return invalid
end function

' The bitrates of a file are what the server knows or, of a channel, guesses. What was counted takes their place.
function playbackFacts(plan as object, conversion as dynamic, words as object, languages = [] as object, needed = invalid as dynamic) as object
    file = plan.file
    video = streamOf(file, "Video")
    if video = invalid then video = {}
    sound = streamOf(file, "Audio", plan.heard)
    if sound = invalid or plan.heard = invalid then sound = {}
    facts = []
    fileRate = file.bitrate
    pictureRate = video.bitRate
    sentRate = needed
    if needed <> invalid
        fileRate = invalid
        if conversion = invalid or conversion.isVideoDirect = true then pictureRate = needed
    else if conversion <> invalid
        sentRate = conversion.bitrate
    end if
    tellFact(facts, words.info_delivery, [deliveryText(plan, conversion, words)])
    tellFact(facts, words.info_file, [containerText(file), sizeKnown(file.size), rateKnown(fileRate)])
    tellFact(facts, words.info_picture, [codecKnown(video.codec), extentText(video.width, video.height), rangeText(video), framesText(video), rateKnown(pictureRate)])
    tellFact(facts, words.audio, [codecKnown(sound.codec), sound.channelLayout, hertzText(sound.sampleRate), rateKnown(sound.bitRate)])
    tellFact(facts, words.subtitles, subtitleFacts(plan, words, languages))
    if conversion = invalid then return facts
    tellFact(facts, words.info_sent_as, [codecKnown(conversion.videoCodec), extentText(conversion.width, conversion.height), codecKnown(conversion.audioCodec), rateKnown(sentRate)])
    reasons = []
    told = plan.reasons
    if told = invalid then told = conversion.transcodeReasons
    for each reason in itemsOf(told)
        reasons.push(reasonText(reason, words))
    end for
    tellFact(facts, words.info_reason, reasons)
    if conversion.completionPercentage <> invalid then tellFact(facts, words.info_done, [int(conversion.completionPercentage + .5).toStr() + " %"])
    return facts
end function

sub tellFact(facts as object, name as string, parts as object)
    known = []
    for each part in parts
        ' A number stays in one line with its unit.
        if usableText(part) then known.push(part)
    end for
    if known.count() > 0 then facts.push({name:name, text:known.join("  ·  ")})
end sub

function deliveryText(plan as object, conversion as dynamic, words as object) as string
    if plan.method = "DirectPlay" then return words.info_original
    if conversion = invalid then return ""
    if conversion.isVideoDirect <> true then return words.info_picture_converted
    if conversion.isAudioDirect = true then return words.info_repackaged
    return words.info_audio_converted
end function

function containerText(file as object) as string
    if not usableText(file.container) then return ""
    return ucase(file.container)
end function

function codecKnown(codec as dynamic) as string
    if not usableText(codec) then return ""
    return codecName(codec)
end function

function sizeKnown(bytes as dynamic) as string
    if bytes = invalid or bytes <= 0 then return ""
    return sizeText(bytes)
end function

function rateKnown(bits as dynamic) as string
    if bits = invalid or bits <= 0 then return ""
    return rateText(bits)
end function

function extentText(width as dynamic, height as dynamic) as string
    if width = invalid or height = invalid then return ""
    return width.toStr() + " × " + height.toStr()
end function

function rangeText(video as object) as string
    kind = video.videoRangeType
    if not usableText(kind) then return ""
    layers = {DOVIWithHDR10:"HDR10", DOVIWithEL:"HDR10", DOVIWithHDR10Plus:"HDR10+", DOVIWithELHDR10Plus:"HDR10+", DOVIWithHLG:"HLG", DOVIWithSDR:"SDR"}
    if layers.lookupCI(kind) <> invalid then return "Dolby Vision (" + layers.lookupCI(kind) + ")"
    known = coloursOf(video)
    if known <> "" then return known
    if kind = "DOVIInvalid" or kind = "Unknown" then return ""
    return kind
end function

function framesText(video as object) as string
    rate = video.realFrameRate
    if rate = invalid then rate = video.averageFrameRate
    if rate = invalid then return ""
    return shortDecimals(rate, 1000) + " fps"
end function

function hertzText(rate as dynamic) as string
    if rate = invalid then return ""
    return shortDecimals(rate / 1000, 10) + " kHz"
end function

' Without the zeros at the end: 23.976, but 25.
function shortDecimals(value as double, parts as integer) as string
    whole = int(value * parts + .5)
    rest = (whole mod parts).toStr()
    if rest = "0" then return int(whole / parts).toStr()
    while len(rest) < len(parts.toStr()) - 1
        rest = "0" + rest
    end while
    while right(rest, 1) = "0"
        rest = left(rest, len(rest) - 1)
    end while
    return int(whole / parts).toStr() + "." + rest
end function

function subtitleFacts(plan as object, words as object, languages as object) as object
    if plan.shown = invalid or plan.shown < 0 then return []
    for each entry in namedTracks(plan.file, "Subtitle", words, languages)
        if entry.index = plan.shown
            facts = [entry.name, codecKnown(entry.track.codec)]
            if entry.track.isExternal = true then facts.push(words.info_external)
            return facts
        end if
    end for
    return []
end function

' Why the server does not hand out the file, from the address of what it hands out instead.
function reasonsIn(address as string) as dynamic
    for each pair in address.split("?").peek().split("&")
        sides = pair.split("=")
        if lcase(sides[0]) = "transcodereasons" and sides.count() = 2 and sides[1] <> "" then return sides[1].decodeUriComponent().split(",")
    end for
    return invalid
end function

' "ContainerNotSupported" as "Container not supported". The server has no texts of its own for these.
function reasonText(reason as string, words as object) as string
    if reason = "DirectPlayError" then return words.info_reason_asked
    return left(reason, 1) + lcase(CreateObject("roRegex", "([a-z])([A-Z])", "").replaceAll(mid(reason, 2), "\1 \2"))
end function

' How fast it comes, from the pieces of the last while: each has its time in milliseconds and its bytes. A piece only says how
' long the one before it was ago. When the next one is late, it gets less with every moment.
function incomingRate(pieces as object, span as integer, now as integer) as dynamic
    newest = pieces.count() - 1
    if newest < 1 then return invalid
    last = pieces[newest].at
    if now - last > last - pieces[newest - 1].at then last = now
    bytes = 0#
    for i = newest to 1 step -1
        bytes += pieces[i].bytes
        took = last - pieces[i - 1].at
        if took >= span or i = 1
            if took <= 0 then return invalid
            return bytes * 8000 / took
        end if
    end for
    return invalid
end function

' What the video itself takes, from the pieces that say how long they are.
function neededRate(pieces as object) as dynamic
    bytes = 0#
    length = 0#
    for each piece in pieces
        bytes += piece.bytes
        if piece.length <> invalid then length += piece.length
    end for
    if length <= 0 then return invalid
    return bytes * 8 / length
end function

' How much is there beyond what is on screen, in seconds.
function bufferedAhead(reach as dynamic, position as double) as dynamic
    if reach = invalid then return invalid
    if reach < position then return 0#
    return reach - position
end function

' The round number a graph ends at. It gives way at once to a higher value, but goes down again only when there is room to spare.
function graphTop(highest as double, before = invalid as dynamic) as double
    top = roundUp(highest)
    if before = invalid or top > before or roundUp(highest * 1.25) < before then return top
    return before
end function

function roundUp(value as double) as double
    unit = 1#
    while unit * 10 < value
        unit *= 10
    end while
    for each round in [2, 3, 5, 10]
        if unit * round >= value then return unit * round
    end for
    return unit * 10
end function

' Always with one decimal, so that the number does not change its width from one second to the next.
function oneDecimal(value as double) as string
    tenths = int(value * 10 + .5)
    return int(tenths / 10).toStr() + "." + (tenths mod 10).toStr()
end function

function waitText(seconds as double) as string
    if seconds < 60 then return oneDecimal(seconds) + " s"
    return clockLabel(int(seconds))
end function
