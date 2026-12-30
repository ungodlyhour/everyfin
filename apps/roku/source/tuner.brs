' A playback answer is a counted claim on a tuner, even if no picture was
' requested. Its owner lives on the message port, beyond the lifetime of a page.
function openedStream(answer as dynamic) as dynamic
    if type(answer) <> "roAssociativeArray" or type(answer.mediaSources) <> "roArray" then return invalid
    for each source in answer.mediaSources
        if isMap(source) and usableText(source.liveStreamId) then return source
    end for
    return invalid
end function

sub tunerMessage(d as object, request as object)
    lease = d.tuner
    if request.kind = "liveOpen"
        d.wanted = request
        if lease <> invalid then lease.left = true
    else if request.kind = "liveLeave"
        if d.wanted <> invalid and d.wanted.index = request.index then d.wanted = invalid
        if lease <> invalid and lease.index = request.index then lease.left = true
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
        return invalid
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
        if lease.heard <> invalid and lease.endAt = invalid and not lease.returned and (now-lease.heard >= 50 or now < lease.heard)
            if not lease.left then d.expired = {kind:"liveStart",turn:lease.turn,index:lease.index,status:408}
            lease.expired = true
            lease.left = true
            d.waitUntil = lease.heard+120
        end if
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
            busy:true,listing:false,ending:false,returned:false,left:false,stage:"opening",retries:0}
        return request
    end if
    if lease.busy then return invalid
    if lease.stage = "claim" then return reportClaim(lease,true)
    if lease.stage = "handover" then return reportClaim(lease,false)
    if lease.start <> invalid
        request = lease.start
        lease.start = invalid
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

' The result says whether the page that issued the request still needs a reply.
function tunerAnswer(d as object, call as object, status as integer, data as dynamic, now as double) as boolean
    lease = d.tuner
    if lease = invalid or lease.index <> call.index then return false
    kind = call.kind
    ok = status >= 200 and status < 300
    if kind = "endConversion" or kind = "lateEnd"
        lease.ending = false
        if kind = "endConversion" then lease.endFailed = not ok
        if kind = "lateEnd" and not ok then d.waitUntil = now+120
        return false
    end if
    if kind = "liveList"
        lease.listing = false
        if lease.left and (lease.returned or lease.endAt <> invalid or lease.releasing = true) and call.sent and lease.expired <> true then lease.late = true
        return not lease.left
    end if
    lease.busy = false
    if kind = "liveOpen"
        source = openedStream(data)
        if source <> invalid
            lease.stream = source.liveStreamId
            lease.session = data.playSessionId
            lease.shared = usableText(source.path) and instr(1,source.path,"/LiveTv/LiveStreamFiles/") > 0
        end if
        if not ok or source = invalid or not usableText(lease.session) or not usableText(source.id) or not usableText(source.transcodingUrl) or left(source.transcodingUrl,1) <> "/"
            call.failed = true
        else
            lease.stage = "claim"
        end if
    else if kind = "claim" or kind = "handover"
        if kind = "claim" then lease.claimed = call.sent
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
        if not call.sent and lease.retries < 2
            lease.retries++
            return false
        end if
        lease.returned = true
        if not ok then d.waitUntil = now+120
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

' A master can contain a signed query. Only follow a path on this server.
function liveList(text as string, url as string) as object
    result = {length:0,first:0}
    if left(text,7) <> "#EXTM3U" then return result
    master = false
    for each line in text.split(chr(10))
        line = line.trim()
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
