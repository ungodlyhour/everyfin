function playbackRequest(facts as object, user as string, ticks as longinteger, sourceId = invalid as dynamic, converting = false as boolean) as object
    profile = deviceProfile(facts, converting)
    request = {
        UserId: user, DeviceProfile: profile, MaxStreamingBitrate: profile.maxStreamingBitrate, StartTimeTicks: ticks
        EnableDirectPlay: true, EnableDirectStream: true, EnableTranscoding: true
        AllowVideoStreamCopy: true, AllowAudioStreamCopy: true
    }
    if sourceId <> invalid then request.MediaSourceId = sourceId
    return request
end function

function textTracks(source as object, base as string, plan = invalid as dynamic) as object
    tracks = []
    if type(source.mediaStreams) <> "roArray" then return tracks
    for each stream in source.mediaStreams
        if stream.type = "Subtitle" and stream.isTextSubtitleStream = true and stream.index <> invalid
            language = stream.language
            if language = invalid then language = "und"
            name = stream.displayTitle
            if name = invalid then name = language
            path = base + "/" + source.id + "/Subtitles/" + stream.index.toStr() + "/0/Stream.srt"
            if plan <> invalid and source.defaultSubtitleStreamIndex = stream.index then plan.subtitle = path
            tracks.push({Language: language, Description: name, TrackName: path})
        end if
    end for
    return tracks
end function

function streamPlan(answer as dynamic, server as string, id as string, selected = invalid as dynamic) as dynamic
    if not isMap(answer) or type(answer.mediaSources) <> "roArray" then return invalid
    base = server + "/Videos/" + id
    for each source in answer.mediaSources
        if source.id <> invalid and (selected = invalid or sameSource(source.id, selected))
            plan = {source: source.id, session: answer.playSessionId}
            plan.tracks = textTracks(source,base,plan)
            if source.supportsDirectPlay = true
                plan.method = "DirectPlay"
                plan.format = "mp4"
                if source.container = "mkv" then plan.format = "mkv"
                plan.url = base + "/stream." + plan.format + "?static=true&mediaSourceId=" + source.id
                if plan.session <> invalid then plan.url += "&playSessionId=" + plan.session
                return plan
            end if
            path = source.transcodingUrl
            if path <> invalid and left(path, 1) = "/"
                plan.method = "Transcode"
                if source.supportsDirectStream = true then plan.method = "DirectStream"
                plan.url = server + streamPath(path)
                plan.format = "hls"
                return plan
            end if
        end if
    end for
    return invalid
end function

function positionTicks(seconds as double) as longinteger
    return seconds * 10000000#
end function

function progressBody(plan as object, id as string, seconds as double, paused as boolean) as object
    return {
        ItemId: id, MediaSourceId: plan.source, PlaySessionId: plan.session, PlayMethod: plan.method
        PositionTicks: positionTicks(seconds), IsPaused: paused, CanSeek: true
    }
end function

function sameSource(a as string, b as string) as boolean
    return lcase(a.replace("-", "")) = lcase(b.replace("-", ""))
end function

function streamPath(path as string) as string
    start = instr(1, path, "?")
    if start = 0 then return path
    kept = []
    for each pair in mid(path, start + 1).split("&")
        if pair = "" then continue for
        key = lcase(pair.split("=")[0]).replace("_", "").replace("-", "")
        if key <> "apikey" and key <> "accesstoken" and key <> "token" and key <> "xembytoken" and key <> "xmediabrowsertoken" then kept.push(pair)
    end for
    if kept.count() = 0 then return left(path, start - 1)
    return left(path, start) + kept.join("&")
end function

sub chooseVersion(item as object, version as object)
    if not isMap(version.userData) or version.userData.lastPlayedDate = invalid then return
    if isMap(item.userData) and item.userData.lastPlayedDate <> invalid and item.userData.lastPlayedDate >= version.userData.lastPlayedDate then return
    item.sourceId = version.id
    favorite = isMap(item.userData) and item.userData.isFavorite = true
    item.userData = editableTitle(version).userData
    item.userData.isFavorite = favorite
    item.runTimeTicks = version.runTimeTicks
end sub

function keepPaused(method as string, state as string) as boolean
    return state = "paused" and method <> "DirectPlay"
end function
