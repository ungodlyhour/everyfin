function searchRequest(kind as string) as boolean
    return kind = "find" or kind = "numbers" or kind = "hints"
end function

function supersedesSearch(request as object,call as object) as boolean
    return searchRequest(request.kind) and searchRequest(call.kind) and request.turn > call.turn
end function

' An answer that is only slow gets as long as in the other clients. A server that says nothing at all is away much sooner.
function transferExpired(call as object,elapsed as integer) as boolean
    if call.kind = "liveOpen" and call.recording = invalid then return false
    if call.isAlive = true and elapsed < 30000 then return false
    return elapsed >= call.timeout
end function

' Roku does not say whether anybody is there. So what takes a while leads to a small question beside it, one for all to the same server.
function isDoubted(pending as object,call as object,elapsed as integer) as boolean
    if call.server = invalid or call.isAlive = true or call.isDoubted = true or elapsed < 4000 then return false
    call.isDoubted = true
    for each key in pending
        if pending[key].kind = "alive" and pending[key].server = call.server then return false
    end for
    return true
end function

' It has answered something, whatever that was.
sub noteAlive(pending as object,server as dynamic)
    if server = invalid then return
    for each key in pending
        if pending[key].server = server then pending[key].isAlive = true
    end for
end sub

' One that changes something is not always sent with a body.
function sendingMethod(request as object) as string
    if request.method <> invalid then return request.method
    if request.body <> invalid then return "POST"
    return "GET"
end function

' Every transfer stays on the main thread until its own event or deadline.
sub sendRequest(request as object, port as object, pending as object, scene as dynamic, delivery as object)
    if searchRequest(request.kind)
        for each key in pending.keys()
            call = pending[key]
            if supersedesSearch(request,call)
                call.transfer.asyncCancel()
                pending.delete(key)
            end if
        end for
    end if
    transfer = CreateObject("roUrlTransfer")
    transfer.setMessagePort(port)
    transfer.setCertificatesFile("common:/certs/ca-bundle.crt")
    url = request.url
    if request.secret <> invalid then url += transfer.escape(request.secret)
    if request.tag <> invalid then url += transfer.escape(request.tag)
    transfer.setUrl(url)
    ' With the same status a proxy says that nobody may change a password.
    if request.kind = "ownPassword" or request.kind = "ownApprove" then transfer.retainBodyOnError(true)
    method = sendingMethod(request)
    if method <> "GET" then transfer.setRequest(method)
    if request.auth <> invalid then transfer.addHeader("Authorization", request.auth)
    if request.kind = "liveList"
        transfer.addHeader("Accept", "application/vnd.apple.mpegurl, application/x-mpegURL, */*")
    else
        transfer.addHeader("Accept", "application/json")
    end if
    if method = "GET" or method = "DELETE"
        started = transfer.asyncGetToString()
    else if request.body = invalid
        started = transfer.asyncPostFromString("")
    else if isMap(request.body) or type(request.body) = "roArray"
        transfer.addHeader("Content-Type", "application/json")
        started = transfer.asyncPostFromString(formatJson(request.body))
    else
        transfer.addHeader("Content-Type", "text/plain")
        started = transfer.asyncPostFromString(request.body)
    end if
    call = {
        transfer: transfer, clock: CreateObject("roTimespan"), timeout: 8000
        kind: request.kind, turn: request.turn, index: request.index, dial:request.dial, auth:request.auth, server:request.server
    }
    if request.recording <> invalid then call.recording = request.recording
    if request.kind = "timerDefaults"
        call.timer = request.timer
    end if
    if request.kind = "probe" or request.kind = "seek" or request.kind = "entryServer" or request.kind = "alive" then call.timeout = 3500
    ' It asks others for these, and reads the film again after one is gone.
    if request.kind = "found" or request.kind = "cardFile" or request.kind = "cardFileGone" then call.timeout = 30000
    ' The server may have to read a whole film for them first.
    if request.kind = "captions" then call.timeout = 120000
    if request.kind = "liveList" then call.url = request.url
    call.sent = started
    call.sentAt = request.sentAt
    if started
        pending[transfer.getIdentity().toStr()] = call
    else
        deliver(scene, delivery, call, 0, invalid)
    end if
end sub

function waitingForChanges(pending as object) as boolean
    for each key in pending
        kind = pending[key].kind
        if kind = "timerDefaults" or kind = "timerChange" then return true
        if kind = "recordMark" or kind = "stationMark" or kind = "songMark" or kind = "mark" or kind = "videoMark" then return true
        if kind = "document" or kind = "farewell" or kind = "ownPassword" or kind = "ownPicture" or (left(kind,4) = "card" and kind <> "cardFacts") then return true
    end for
    return false
end function

sub deliver(scene as dynamic, delivery as object, call as object, status as integer, answer as dynamic)
    if call.kind = "document"
        reply = documentAnswer(delivery,status,answer)
        if scene <> invalid and reply <> invalid then scene.reply = reply
        return
    end if
    if call.sentAt <> invalid
        if not tunerAnswer(delivery,call,status,answer,tunerNow()) then return
        if call.failed = true then status = openingStatus(status,answer)
    end if
    if call.kind = "progress"
        if not reportSettled(delivery, status, delivery.clock.totalMilliseconds()) then return
    end if
    ' Record is one action across two requests. The page may already be gone.
    if call.kind = "timerDefaults" and status = 200 and acceptAnswer(call.kind,answer) and answer.programId = call.timer.id
        delivery.recording = {kind:"timerChange",turn:call.turn,index:call.index,url:call.timer.url,auth:call.auth,body:answer}
        return
    end if
    if scene = invalid or call.kind = "alive" then return
    if call.kind = "numbers" and status = 200 then answer = dialPage(answer,call.dial)
    if call.kind = "colours" then answer = coloursIn(answer)
    scene.reply = {busy: delivery.reports.count() > 0, kind: call.kind, turn: call.turn, index: call.index, status: status, data: answer, wrong: call.wrong, off: call.off, auth: call.auth}
end sub
