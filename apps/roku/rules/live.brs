function liveSections(words as object, recordings as boolean) as object
    names = [words.guide,words.programmes,words.channels]
    if recordings then names.push(words.recordings)
    return names
end function

function tuneReady(millis as integer) as boolean
    return millis >= 400
end function

function liveTarget(position as double, earliest as double, latest as double, by as double) as double
    target = position + by
    if target > latest - 3
        target = latest - 3
        if position > target then target = position
    end if
    if target < earliest then target = earliest
    return target
end function

function channelRequest(facts as object, user as string, convert as boolean) as object
    body = playbackRequest(facts,user,0,invalid,true)
    body.autoOpenLiveStream = true
    body.enableDirectPlay = false
    body.enableDirectStream = false
    body.allowAudioStreamCopy = false
    body.allowVideoStreamCopy = not convert
    return body
end function

function liveAddress(path as string, convert as boolean) as string
    parts = streamPath(path).split("?")
    kept = []
    if parts.count() > 1
        for each pair in parts[1].split("&")
            key = lcase(pair.split("=")[0])
            if key <> "allowaudiostreamcopy" and key <> "allowvideostreamcopy" then kept.push(pair)
        end for
    end if
    kept.push("AllowAudioStreamCopy=false")
    if convert then kept.push("AllowVideoStreamCopy=false")
    return parts[0] + "?" + kept.join("&")
end function
