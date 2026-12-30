sub queueReport(queue as object, request as object)
    if queue.count() > 0 and queue.peek().path = "/Progress" then queue.pop()
    queue.push(request)
end sub

sub rememberPlayback(delivery as object, request as object)
    if request.kind = "snapshot"
        delivery.lastStop = request
        return
    end if
    queueReport(delivery.reports, request)
    delivery.lastStop = invalid
    if request.path <> "/Stopped"
        delivery.lastStop = {kind:"progress", body:request.body, auth:request.auth}
        delivery.lastStop.url = left(request.url, len(request.url) - len(request.path)) + "/Stopped"
    end if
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
    if delivery.sending or delivery.reports.count() = 0 then return invalid
    if delivery.retryAt <> invalid and now < delivery.retryAt then return invalid
    delivery.sending = true
    delivery.active = delivery.reports.shift()
    return delivery.active
end function

' Keep the same stop in front of any new play. A permanent refusal cannot improve by waiting.
function reportSettled(delivery as object, status as integer, now as integer) as boolean
    request = delivery.active
    delivery.sending = false
    delivery.active = invalid
    delivery.retryAt = invalid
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
