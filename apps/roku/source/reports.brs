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
    ' What plays goes on while a server is away, and so does what another one has to hear.
    at = firstDue(queue, now, delivery.closing = true)
    if at < 0 then return invalid
    delivery.sending = true
    delivery.active = queue[at]
    queue.delete(at)
    return delivery.active
end function

' The first that has to wait for nothing. The steps for one server stay in their order, and whatever is noted anew of a title comes
' after those about it.
function firstDue(queue as object, now as double, isClosing as boolean) as integer
    waiting = {}
    for at = 0 to queue.count() - 1
        one = queue[at]
        if one.server = invalid
            if isMap(one.body) and one.body.itemId <> invalid and waiting["item "+one.body.itemId] = true then continue for
            return at
        end if
        if waiting[one.server] = invalid and (isClosing or one.dueAt = invalid or now >= one.dueAt) then return at
        waiting[one.server] = true
        waiting["item "+one.item] = true
    end for
    return -1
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
        for each other in delivery.reports
            ' It is noted again, and that comes after this.
            if request.follows <> true and other.path <> "/Marks" and isMap(other.body) and other.body.itemId = request.item then return true
        end for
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

' The server may be away for a while. It is told as soon as it is back, for about an hour, because each try against one that
' is gone for good holds up what comes after it. Says when to try next, in milliseconds, or that it is over.
function nextStepIn(one as object, status as integer) as integer
    if status > 0 and status <> 408 and status <> 429 and status < 500 then return -1
    tried = 0
    if one.attempt <> invalid then tried = one.attempt
    if tried >= 360 then return -1
    one.attempt = tried + 1
    if tried >= 6 then return 10000
    return 200 * 2 ^ tried
end function

' Whoever wants a title noted again needs nothing taken back that the server has not heard of yet. Once it has forgotten a title,
' it still has to hear what it knew before.
function stepsWithout(steps as object, item as dynamic) as object
    tried = false
    isWhole = false
    kept = []
    for each one in steps
        if one.path <> "/Marks" or one.item <> item
            kept.push(one)
            continue for
        end if
        if one.attempt <> invalid then tried = true
        if one.follows = true and not isWhole then kept.push(one)
        isWhole = one.method = "DELETE"
    end for
    if tried then return kept
    return steps
end function
