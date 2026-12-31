' A playback answer is a counted claim on a tuner, even if no picture was
' requested. Its owner lives on the message port, beyond the lifetime of a page.
sub tunerMessage(d as object, request as object)
    lease = d.tuner
    if request.kind = "liveQuiet"
        quietTuner(d,request)
        return
    end if
    if (request.kind = "liveStart" or request.kind = "livePulse") and request.quiet <> true and isMap(request.body)
        steps = stepsWithout(itemsOf(d.steps),request.body.itemId)
        if steps.count() < itemsOf(d.steps).count() then d.owed = request.body.itemId
        d.steps = steps
        hurrySteps(d)
    end if
    ' The end of a recording names it as well.
    if (request.kind = "liveOpen" or request.kind = "liveLeave") and lease <> invalid and lease.recording <> invalid then hurrySteps(d)
    if request.kind = "liveOpen"
        d.wanted = request
        if lease <> invalid then lease.left = true
    else if request.kind = "liveLeave"
        if d.wanted <> invalid and d.wanted.index = request.index then d.wanted = invalid
        if lease <> invalid and lease.index = request.index
            lease.left = true
            if lease.recording <> invalid and lease.report <> invalid and request.finalReport <> invalid
                lease.report = request.finalReport
                lease.atEnd = request.atEnd
            end if
        end if
    else if lease <> invalid and lease.index = request.index and not lease.left
        if request.kind = "liveList"
            lease.playlist = request
        else if request.kind = "liveStart"
            lease.start = request
        else
            lease.pulse = request
        end if
    end if
end sub

' What the server still has to put back comes before whatever is noted anew. It is there again, or that would not be heard either.
sub hurrySteps(d as object)
    if d.tuner = invalid then return
    for each one in itemsOf(d.steps)
        if one.server = d.tuner.server then one.dueAt = invalid
    end for
end sub

' Nobody is to know any more what is on. The server may know it from the last time it was opened, too.
sub quietTuner(d as object, request as object)
    lease = d.tuner
    ' What was left out the last time counts as well, when the server has heard nothing new since.
    told = request.told = true or (d.owed <> invalid and d.owed = request.item)
    d.owed = invalid
    if lease <> invalid and lease.item = request.item
        if lease.start <> invalid then lease.start.quiet = true
        if lease.told = true then told = true
        keepQuiet(lease)
    end if
    if d.steps = invalid then d.steps = []
    if told then d.steps.append(request.steps)
end sub

' One after the other, also when nothing is open any more, and before anything else opens.
function nextStep(d as object, now as double) as dynamic
    steps = itemsOf(d.steps)
    at = firstDue(steps,now,d.closing = true)
    if at < 0 then return invalid
    d.stepping = steps[at]
    d.steps.delete(at)
    d.stepping.kind = "liveStep"
    d.stepping.index = 0
    return d.stepping
end function

function isNamedAgain(lease as dynamic, item as string) as boolean
    if lease = invalid or lease.item <> item then return false
    for each one in [lease.start,lease.pulse]
        if one <> invalid and one.quiet <> true and isMap(one.body) and one.body.itemId = item then return true
    end for
    return isMap(lease.report) and lease.report.itemId = item
end function

function tunerIdle(d as object) as boolean
    return d.tuner = invalid and d.stepping = invalid and itemsOf(d.steps).count() = 0
end function

' Nothing names what is on, not even the end of it. The pings go on.
sub keepQuiet(lease as object)
    lease.quiet = true
    lease.told = false
    lease.checkPlayed = false
    lease.pulse = invalid
    if lease.recording <> invalid then lease.report = {PlaySessionId:lease.session,Failed:true}
end sub

sub closeTuner(d as object)
    d.wanted = invalid
    d.closing = true
    if d.tuner <> invalid then d.tuner.left = true
end sub

function tunerPost(lease as object, kind as string, path as string, body as object) as object
    lease.busy = true
    return {kind:kind, index:lease.index, turn:lease.turn, auth:lease.auth, url:lease.server+path, body:body}
end function

function reportClaim(lease as object, attach as boolean) as object
    body = {IsPaused:true}
    if attach
        body.liveStreamId = lease.stream
        body.playSessionId = lease.session
    end if
    return tunerPost(lease,lease.stage,"/Sessions/Playing/Progress",body)
end function

function endEncoding(lease as object, kind as string) as object
    lease.ending = true
    if not lease.shared
        return {kind:kind,index:lease.index,auth:lease.auth,url:lease.server+"/Sessions/Playing/Stopped",
            body:{PlaySessionId:lease.session,Failed:true}}
    end if
    return {kind:kind, index:lease.index, auth:lease.auth, method:"DELETE", body:{},
        url:lease.server+"/Videos/ActiveEncodings?deviceId="+lease.device+"&playSessionId=",tag:lease.session}
end function

' A stop with the stream number counts once. Ending just the encoder cannot
' consume another viewer's share. Wait for any late list before reusing the seat.
function giveBack(lease as object, goodbye as boolean, now as double) as dynamic
    if lease.busy then return invalid
    if lease.returned
        if lease.ending or lease.listing then return invalid
        if lease.late = true
            lease.late = false
            return endEncoding(lease,"lateEnd")
        end if
        ' Jellyfin may mark a file of unknown length played as soon as it
        ' stops. Check the resulting mark before changing it, even on exit.
        if lease.checkPlayed = true
            lease.checkPlayed = false
            lease.busy = true
            return {kind:"readPlayed",index:lease.index,auth:lease.auth,url:lease.server+"/Items/"+lease.recording+"?userId="+lease.user}
        end if
        if lease.setPlayed = true
            lease.setPlayed = false
            request = tunerPost(lease,"setPlayed","/UserPlayedItems/"+lease.recording+"?userId="+lease.user,{})
            if lease.atEnd <> true then request.method = "DELETE"
            return request
        end if
        return invalid
    end if
    ' Growing files have a conversion but never a tuner of their own.
    if lease.recording <> invalid and lease.report <> invalid
        lease.releasing = true
        return tunerPost(lease,"released","/Sessions/Playing/Stopped",lease.report)
    end if
    if lease.stream = invalid or lease.expired = true
        lease.returned = true
        return invalid
    end if
    if lease.claimed <> true
        close = tunerPost(lease,"released","/LiveStreams/Close?liveStreamId=",{})
        close.tag = lease.stream
        return close
    end if
    body = {LiveStreamId:lease.stream,Failed:true}
    if lease.heard <> invalid
        if lease.shared and (not goodbye or lease.endAt <> invalid)
            if lease.endAt = invalid
                lease.endAt = now
                return endEncoding(lease,"endConversion")
            end if
            ' While DELETE runs, lend the stream to the session for at most
            ' two seconds. Dispatch DELETE first, as in PlaybackReporter.
            if lease.endFailed = true then body.playSessionId = lease.session
            if lease.ending
                if lease.stage = "ready"
                    lease.stage = "lend"
                    return reportClaim(lease,true)
                else if lease.stage = "lent" and now-lease.endAt >= 2
                    lease.stage = "withdraw"
                    return reportClaim(lease,false)
                end if
                return invalid
            end if
        else
            body.playSessionId = lease.session
        end if
    end if
    lease.releasing = true
    return tunerPost(lease,"released","/Sessions/Playing/Stopped",body)
end function

' One owner on the message port. A replacement may change while it waits.
' An unresolved PlaybackInfo is itself a possible open tuner.
function nextTuner(d as object, now as double) as dynamic
    lease = d.tuner
    if lease <> invalid
        if lease.recording = invalid and lease.heard <> invalid and lease.expired <> true and lease.endAt = invalid and not lease.returned and (now-lease.heard >= 50 or now < lease.heard)
            if not lease.left then d.said = {kind:"liveStart",turn:lease.turn,index:lease.index,status:408}
            lease.expired = true
            lease.left = true
            d.waitUntil = now+130
        end if
    end if
    if d.stepping <> invalid then return invalid
    if lease = invalid or not lease.busy
        one = nextStep(d,now)
        if one <> invalid then return one
    end if
    if lease <> invalid
        if lease.left
            task = giveBack(lease,d.closing = true,now)
            if task <> invalid then return task
            if not lease.returned or lease.listing or lease.ending then return invalid
            d.tuner = invalid
            lease = invalid
        end if
    end if
    if lease = invalid
        if d.wanted = invalid or (d.waitUntil <> invalid and now < d.waitUntil) then return invalid
        request = d.wanted
        d.wanted = invalid
        d.tuner = {index:request.index,turn:request.turn,server:request.server,auth:request.auth,device:request.device,
            user:request.user,wasPlayed:request.wasPlayed,recording:request.recording,item:request.item,busy:true,listing:false,ending:false,returned:false,left:false,stage:"opening",retries:0}
        return request
    end if
    if lease.busy then return invalid
    if lease.stage = "claim" then return reportClaim(lease,true)
    if lease.stage = "handover" then return reportClaim(lease,false)
    if lease.start <> invalid
        request = lease.start
        lease.start = invalid
        if request.quiet = true
            keepQuiet(lease)
            d.said = {kind:"liveStart",turn:lease.turn,index:lease.index,status:204}
            return invalid
        end if
        if lease.recording <> invalid then lease.report = request.body
        lease.told = true
        lease.busy = true
        return request
    end if
    if lease.playlist <> invalid and not lease.listing
        request = lease.playlist
        lease.playlist = invalid
        lease.listing = true
        if lease.heard = invalid
            lease.heard = now
            lease.lastPing = now
        end if
        return request
    end if
    if lease.pulse <> invalid
        request = lease.pulse
        if lease.recording <> invalid then lease.report = request.body
        lease.told = true
        lease.quiet = false
        lease.pulse = invalid
        lease.busy = true
        return request
    end if
    if lease.heard <> invalid and now-lease.lastPing >= 10
        lease.lastPing = now
        ping = tunerPost(lease,"ping","/Sessions/Playing/Ping?playSessionId=",{})
        ping.tag = lease.session
        return ping
    end if
    return invalid
end function

' roUrlEvent returns negative curl codes. DNS, connection and TLS setup
' cannot have delivered an HTTP body. A timeout or a lost response could.
function couldHaveArrived(call as object,status as integer) as boolean
    if not call.sent or (status >= -7 and status <= -1) then return false
    return status <> -35 and status <> -51 and status <> -58 and status <> -59 and status <> -60 and status <> -77
end function

' The result says whether the page that issued the request still needs a reply.
function tunerAnswer(d as object, call as object, status as integer, data as dynamic, now as double) as boolean
    kind = call.kind
    if kind = "liveStep"
        one = d.stepping
        d.stepping = invalid
        later = nextStepIn(one,status)
        if later < 0 or d.closing = true then return false
        if one.follows <> true and isNamedAgain(d.tuner,one.item)
            d.owed = one.item
            return false
        end if
        one.dueAt = now+later/1000
        d.steps.unshift(one)
        return false
    end if
    lease = d.tuner
    if lease = invalid or lease.index <> call.index then return false
    ok = status >= 200 and status < 300
    if ok and (kind = "liveStart" or kind = "livePulse") then d.owed = invalid
    if kind = "endConversion" or kind = "lateEnd"
        lease.ending = false
        if kind = "endConversion" then lease.endFailed = not ok
        if kind = "lateEnd" and not ok and lease.recording = invalid then d.waitUntil = now+130
        return false
    end if
    if kind = "liveList"
        lease.listing = false
        if lease.left and (lease.returned or lease.endAt <> invalid or lease.releasing = true) and couldHaveArrived(call,status) and lease.expired <> true then lease.late = true
        return not lease.left
    end if
    lease.busy = false
    if kind = "readPlayed"
        if lease.quiet <> true and ok and isMap(data) and data.id = lease.recording and isMap(data.userData)
            played = data.userData.played
            if type(played) = "Boolean" or type(played) = "roBoolean" then lease.setPlayed = played <> (lease.atEnd = true)
        end if
        return false
    else if kind = "setPlayed"
        return false
    else if kind = "liveOpen" and lease.recording <> invalid
        call.kind = "recordOpen"
        source = recordingSource(data)
        if not ok or source = invalid
            call.failed = true
        else
            lease.session = data.playSessionId
            lease.shared = false
            lease.stage = "ready"
        end if
    else if kind = "liveOpen"
        source = openedStream(data)
        if source <> invalid
            lease.stream = source.liveStreamId
            lease.session = data.playSessionId
            lease.shared = usableText(source.path) and instr(1,source.path,"/LiveTv/LiveStreamFiles/") > 0
        end if
        if not ok or playableLiveSource(data) = invalid
            call.failed = true
        else
            lease.stage = "claim"
        end if
    else if kind = "claim" or kind = "handover"
        if kind = "claim" then lease.claimed = couldHaveArrived(call,status)
        if ok
            if kind = "claim" then lease.stage = "handover" else lease.stage = "ready"
            return false
        end if
        call.kind = "liveStart"
        call.failed = true
    else if kind = "lend" or kind = "withdraw"
        if kind = "lend" then lease.stage = "lent" else lease.stage = "withdrawn"
        return false
    else if kind = "released"
        if not couldHaveArrived(call,status) and lease.retries < 2
            lease.retries++
            return false
        end if
        lease.returned = true
        if lease.recording <> invalid and lease.wasPlayed <> true and lease.quiet <> true and usableText(lease.user) then lease.checkPlayed = true
        if not ok and lease.recording = invalid then d.waitUntil = now+130
        return false
    else if kind = "ping" or kind = "livePulse"
        if ok and lease.heard <> invalid and call.sentAt-lease.heard < 50
            lease.heard = call.sentAt
            lease.lastPing = call.sentAt
        end if
        return false
    end if
    notify = not lease.left
    if call.failed = true or not ok then lease.left = true
    return notify
end function

' What a page hears of a channel that did not come. An answer without a stream may say why.
function openingStatus(status as integer, answer as dynamic) as integer
    if status < 200 or status >= 300 then return status
    if isMap(answer) and usableText(answer.errorCode) and lcase(answer.errorCode) = "notallowed" then return 403
    return 502
end function

' A master can contain a signed query. Only follow a path on this server.
function liveList(text as string, url as string) as object
    result = {length:0,first:0}
    if left(text,7) <> "#EXTM3U" then return result
    master = false
    for each line in text.split(chr(10))
        line = line.trim()
        if line = "#EXT-X-ENDLIST" then result.finished = true
        if left(line,17) = "#EXT-X-STREAM-INF" then master = true
        if left(line,8) = "#EXTINF:" then result.length += val(mid(line,9))
        if master and line <> "" and left(line,1) <> "#"
            if instr(1,line,"://") > 0 or left(line,2) = "//" then return result
            parts = url.split("?")[0].split("/")
            parts.pop()
            if left(line,1) = "/"
                result.child = parts[0]+"//"+parts[2]+line
            else
                result.child = parts.join("/")+"/"+line
            end if
            return result
        end if
    end for
    return result
end function

function tunerNow() as double
    wall = CreateObject("roDateTime")
    return wall.asSeconds()+wall.getMilliseconds()/1000#
end function
