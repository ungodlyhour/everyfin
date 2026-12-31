' Watching without a note, as PlaybackReporter in packages/core does it.
function mayGoUnnoted(policy as dynamic, features as dynamic) as boolean
    if not isMap(policy) or policy.maxParentalRating <> invalid or itemsOf(policy.blockUnratedItems).count() > 0 then return false
    if not isMap(features) or not isMap(features.limits) then return true
    return features.limits.minutes = invalid
end function

' What the server knows about a title before it plays. Of several versions it says that of one only.
function serverMarks(item as object) as dynamic
    if not isMap(item.userData) or itemsOf(item.mediaSources).count() > 1 then return invalid
    data = item.userData
    marks = {PlaybackPositionTicks:0, PlayCount:0, Played:data.played = true}
    if data.playbackPositionTicks <> invalid then marks.PlaybackPositionTicks = data.playbackPositionTicks
    if data.playCount <> invalid then marks.PlayCount = data.playCount
    if usableText(data.lastPlayedDate) then marks.LastPlayedDate = data.lastPlayedDate
    return marks
end function

' For the next time, when it was noted that this has been on.
sub stampWatched(item as object, moment as string)
    if not isMap(item.userData) then return
    if item.userData.playCount = invalid then item.userData.playCount = 0
    item.userData.playCount++
    item.userData.lastPlayedDate = moment
end sub

sub putMarksBack(item as object, marks as dynamic)
    if marks = invalid then return
    item.userData.playbackPositionTicks = marks.playbackPositionTicks
    item.userData.playCount = marks.playCount
    item.userData.played = marks.played
    item.userData.lastPlayedDate = marks.lastPlayedDate
end sub

' Leaves the server as if this had never been played, one step after the other.
function takingBack(way as object, id as string, marks as dynamic) as object
    steps = [{url:way.server + "/Sessions/Playing/Stopped", body:{ItemId:id, Failed:true}}]
    if marks <> invalid
        ' Nothing else makes the server forget the day.
        if marks.LastPlayedDate = invalid then steps.push({url:way.server + "/UserPlayedItems/" + id + "?userId=" + way.user, body:{}, method:"DELETE"})
        steps.push({url:way.server + "/UserItems/" + id + "/UserData?userId=" + way.user, body:marks})
    end if
    for each one in steps
        one.kind = "progress"
        one.path = "/Marks"
        one.auth = way.auth
        one.item = id
    end for
    return steps
end function

' What the server hears instead of a report. Only a conversion needs to be kept going, and ended, and neither names the title.
function namelessReport(way as object, plan as object, path as string) as dynamic
    if plan.method = "DirectPlay" or not usableText(plan.session) then return invalid
    ending = {kind:"progress", path:"/Stopped", auth:way.auth, body:{}, method:"DELETE"}
    ending.url = way.server + "/Videos/ActiveEncodings?deviceId=" + way.device.encodeUriComponent() + "&playSessionId=" + plan.session
    if path = "/Stopped" then return ending
    return {kind:"progress", path:"/Progress", auth:way.auth, body:{}, url:way.server + "/Sessions/Playing/Ping?playSessionId=" + plan.session, last:ending}
end function

' The server may be away for a while. It is told as soon as it is back, for some two minutes. Says when to try next, in
' milliseconds, or that it is over.
function nextStepIn(one as object, status as integer) as integer
    if status > 0 and status <> 408 and status <> 429 and status < 500 then return -1
    tried = 0
    if one.attempt <> invalid then tried = one.attempt
    if tried >= 18 then return -1
    one.attempt = tried + 1
    if tried >= 6 then return 10000
    return 200 * 2 ^ tried
end function

' Whoever wants a title noted again needs nothing taken back that the server has not heard of yet.
function stepsWithout(steps as object, item as dynamic) as object
    tried = false
    kept = []
    for each one in steps
        if one.path <> "/Marks" or one.item <> item
            kept.push(one)
        else if one.attempt <> invalid
            tried = true
        end if
    end for
    if tried then return kept
    return steps
end function
