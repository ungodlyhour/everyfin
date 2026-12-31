' How far the server may go: "original" plays the file, "repackaged" keeps its picture, and "converted" keeps nothing. A picture that
' is made anew is not in the file.
function playbackRequest(facts as object, user as string, ticks as longinteger, item = {} as object, delivery = "original" as string, made = false as boolean) as object
    profile = deviceProfile(facts, made or delivery = "converted")
    file = delivery = "original" and not made
    kept = delivery <> "converted"
    request = {
        UserId: user, DeviceProfile: profile, MaxStreamingBitrate: profile.maxStreamingBitrate, StartTimeTicks: ticks
        EnableDirectPlay: file, EnableDirectStream: file, EnableTranscoding: true
        AllowVideoStreamCopy: kept, AllowAudioStreamCopy: kept
    }
    if item.sourceId <> invalid then request.MediaSourceId = item.sourceId
    picked = pickedOf(item)
    if picked.audio = invalid and picked.subtitle = invalid then return request
    ' The server only listens to these for a file that is named.
    if item.sourceId = invalid then request.MediaSourceId = fileOf(item).id
    if picked.audio <> invalid then request.AudioStreamIndex = picked.audio
    if picked.subtitle <> invalid then request.SubtitleStreamIndex = picked.subtitle
    return request
end function

' What to try after this one was refused. Nothing where the server has already made a new picture.
function nextDelivery(plan as object, delivery as string) as dynamic
    if plan.method = "DirectPlay" then return "repackaged"
    if plan.kept = true and delivery <> "converted" then return "converted"
    return invalid
end function

function streamPlan(answer as dynamic, server as string, id as string, item = {} as object, forced = false as boolean) as dynamic
    if not isMap(answer) or type(answer.mediaSources) <> "roArray" then return invalid
    base = server + "/Videos/" + id
    for each source in answer.mediaSources
        if source.id <> invalid and (item.sourceId = invalid or sameSource(source.id, item.sourceId))
            plan = {source: source.id, session: answer.playSessionId, file: source, heard: heardTrack(item, source), shown: shownTrack(item, source), second: pickedOf(item).second}
            if source.supportsDirectPlay = true or forced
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
    body = {
        ItemId: id, MediaSourceId: plan.source, PlaySessionId: plan.session, PlayMethod: plan.method
        PositionTicks: positionTicks(seconds), IsPaused: paused, CanSeek: true
    }
    ' The server remembers the tracks for the next episode, but only when it is told.
    if plan.heard <> invalid and plan.heard >= 0 then body.AudioStreamIndex = plan.heard
    if plan.shown <> invalid then body.SubtitleStreamIndex = plan.shown
    return body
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
    takeVersion(item, version)
end sub

sub takeVersion(item as object, version as object)
    item.sourceId = version.id
    favorite = isMap(item.userData) and item.userData.isFavorite = true
    item.userData = editableTitle(version).userData
    item.userData.isFavorite = favorite
    item.runTimeTicks = version.runTimeTicks
end sub

function keepPaused(method as string, state as string) as boolean
    return state = "paused" and method <> "DirectPlay"
end function
