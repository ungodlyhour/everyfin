' A playback answer is a counted claim on a tuner, even if no picture was
' requested. Its owner lives on the message port, beyond the lifetime of a page.
function openedStream(answer as dynamic) as dynamic
    if type(answer) <> "roAssociativeArray" or type(answer.mediaSources) <> "roArray" then return invalid
    for each source in answer.mediaSources
        if source.liveStreamId <> invalid and source.liveStreamId <> "" then return source
    end for
    return invalid
end function

function tunerRelease(lease as object) as dynamic
    if lease.released = true or lease.busy = true or lease.stream = invalid then return invalid
    lease.released = true
    if lease.report = invalid
        return {kind:"released",url:lease.server+"/LiveStreams/Close?liveStreamId=",tag:lease.stream,body:{},auth:lease.auth}
    end if
    return {kind:"released",url:lease.server+"/Sessions/Playing/Stopped",body:lease.report,auth:lease.auth}
end function

sub returnTuner(lease as dynamic, port as object, pending as object, delivery as object)
    if lease = invalid then return
    lease.left = true
    for each key in pending.keys()
        call = pending[key]
        if call.kind = "liveList" and call.index = lease.index
            call.transfer.asyncCancel()
            pending.delete(key)
        end if
    end for
    if delivery.tuner <> invalid and delivery.tuner.index = lease.index then delivery.tuner = invalid
    release = tunerRelease(lease)
    if release <> invalid then sendRequest(release,port,pending,invalid,delivery)
end sub

sub tunerMessage(request as object, port as object, pending as object, scene as dynamic, delivery as object)
    lease = delivery.tuner
    if request.kind = "liveOpen"
        returnTuner(lease,port,pending,delivery)
        lease = {auth:request.auth,server:request.server,index:request.index}
        delivery.tuner = lease
    else if lease = invalid or lease.index <> request.index
        return
    else if request.kind = "liveLeave"
        returnTuner(lease,port,pending,delivery)
        return
    else
        if lease.busy = true or lease.stream = invalid then return
        request.body.liveStreamId = lease.stream
        lease.report = request.body
        lease.busy = true
    end if
    request.lease = lease
    sendRequest(request,port,pending,scene,delivery)
end sub

function tunerAnswer(call as object, answer as dynamic, port as object, pending as object, delivery as object) as boolean
    lease = call.lease
    lease.busy = false
    if call.kind = "liveOpen"
        source = openedStream(answer)
        if source <> invalid then lease.stream = source.liveStreamId
    end if
    if lease.left = true
        returnTuner(lease,port,pending,delivery)
        return false
    end if
    return true
end function

function waitingForTuner(pending as object) as boolean
    for each id in pending
        if pending[id].lease <> invalid or pending[id].kind = "released" then return true
    end for
    return false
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
