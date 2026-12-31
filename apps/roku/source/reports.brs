sub queueReport(queue as object, request as object)
    if queue.count() > 0 and queue.peek().path = "/Progress" then queue.pop()
    queue.push(request)
end sub

sub rememberPlayback(delivery as object, request as object)
    if request.kind = "snapshot"
        delivery.lastStop = request
        return
    end if
    if isMap(request.body) and request.body.itemId <> invalid then delivery.reports = stepsWithout(delivery.reports, request.body.itemId)
    queueReport(delivery.reports, request)
    delivery.lastStop = invalid
    if request.last <> invalid
        delivery.lastStop = request.last
    else if request.path <> "/Stopped"
        delivery.lastStop = {kind:"progress", body:request.body, auth:request.auth}
        delivery.lastStop.url = left(request.url, len(request.url) - len(request.path)) + "/Stopped"
    end if
end sub

' Nobody is to know any more what is on. The steps come after whatever is on its way.
sub takeBackPlayback(delivery as object, request as object)
    queue = delivery.reports
    if queue.count() > 0 and queue.peek().path = "/Progress" then queue.pop()
    queue.append(request.steps)
    delivery.lastStop = request.last
end sub

sub closePlayback(delivery as object)
    if delivery.lastStop = invalid then return
    delivery.lastStop.kind = "progress"
    delivery.lastStop.path = "/Stopped"
    queueReport(delivery.reports, delivery.lastStop)
    delivery.lastStop = invalid
end sub

function mayLeave(delivery as object, elapsedMs as integer) as boolean
    return (not delivery.sending and delivery.reports.count() = 0) or elapsedMs >= 2200
end function

function nextReport(delivery as object, now as integer) as dynamic
    queue = delivery.reports
    if delivery.sending or queue.count() = 0 then return invalid
    if delivery.retryAt <> invalid and now < delivery.retryAt then return invalid
    at = 0
    if queue[0].dueAt <> invalid and now < queue[0].dueAt and delivery.closing <> true
        ' What plays goes on meanwhile.
        while at < queue.count() and queue[at].path = "/Marks"
            at++
        end while
        if at = queue.count() then return invalid
    end if
    delivery.sending = true
    delivery.active = queue[at]
    queue.delete(at)
    return delivery.active
end function

' Keep the same stop in front of any new play. A permanent refusal cannot improve by waiting.
function reportSettled(delivery as object, status as integer, now as integer) as boolean
    request = delivery.active
    delivery.sending = false
    delivery.active = invalid
    delivery.retryAt = invalid
    if request.path = "/Marks"
        later = nextStepIn(request, status)
        ' When the app ends there is no time to ask twice, and what was cut off has most likely been heard.
        if later < 0 or delivery.closing = true then return true
        request.dueAt = now + later
        delivery.reports.unshift(request)
        return false
    end if
    if request.path = "/Stopped" and (status <= 0 or status = 408 or status = 429 or status >= 500)
        if request.attempt = invalid then request.attempt = 0
        if request.attempt < 2
            request.attempt++
            delivery.retryAt = now + 200 * request.attempt
            delivery.reports.unshift(request)
            return false
        end if
    end if
    return true
end function
