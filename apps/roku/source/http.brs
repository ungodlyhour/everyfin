' Every transfer stays on the main thread until its own event or deadline.
sub sendRequest(request as object, port as object, pending as object, scene as dynamic, delivery as object)
    if request.turn <> invalid and request.kind <> "progress"
        for each key in pending.keys()
            call = pending[key]
            if call.turn <> request.turn and (call.kind = "find" or call.kind = "numbers" or call.kind = "hints")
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
    if request.method = "DELETE" then transfer.setRequest("DELETE")
    if request.auth <> invalid then transfer.addHeader("Authorization", request.auth)
    if request.kind = "liveList"
        transfer.addHeader("Accept", "application/vnd.apple.mpegurl, application/x-mpegURL, */*")
    else
        transfer.addHeader("Accept", "application/json")
    end if
    if request.body = invalid
        started = transfer.asyncGetToString()
    else
        transfer.addHeader("Content-Type", "application/json")
        started = transfer.asyncPostFromString(formatJson(request.body))
    end if
    call = {
        transfer: transfer, clock: CreateObject("roTimespan"), timeout: 8000
        kind: request.kind, turn: request.turn, index: request.index, dial:request.dial
    }
    if request.kind = "probe" then call.timeout = 3500
    if request.kind = "liveList"
        call.url = request.url
        call.timeout = 60000
    end if
    if request.lease <> invalid
        call.lease = request.lease
    end if
    if started
        pending[transfer.getIdentity().toStr()] = call
    else
        deliver(scene, delivery, call, 0, invalid)
    end if
end sub

sub deliver(scene as dynamic, delivery as object, call as object, status as integer, answer as dynamic)
    if call.lease <> invalid
        if not tunerAnswer(call,answer,delivery.port,delivery.pending,delivery) then return
    end if
    if call.kind = "progress"
        if not reportSettled(delivery, status, delivery.clock.totalMilliseconds()) then return
    end if
    if scene = invalid then return
    if call.kind = "numbers" and status = 200 then answer = dialPage(answer,call.dial)
    scene.reply = {busy: delivery.reports.count() > 0, kind: call.kind, turn: call.turn, index: call.index, status: status, data: answer}
end sub
