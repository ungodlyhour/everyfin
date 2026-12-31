' How much the line carries, for a video that waits for the answer: Connection._test in the client. Roku says nothing about a
' download until it is over. So it comes in parts, each larger than the last, until one takes long enough to tell. The first of
' them hardly get up to speed, and a part goes to memory, of which a small Roku has little.
sub beginSpeed(delivery as object, request as object, port as object)
    endSpeed(delivery)
    test = {request:request, port:port, clock:CreateObject("roTimespan"), sizes:[262144, 1048576, 4194304, 8388608], best:0}
    test.transfer = CreateObject("roUrlTransfer")
    test.transfer.setMessagePort(port)
    test.transfer.setCertificatesFile("common:/certs/ca-bundle.crt")
    test.transfer.addHeader("Authorization", request.auth)
    delivery.speed = test
    nextSpeedPart(test)
end sub

sub nextSpeedPart(test as object)
    test.size = test.sizes.shift()
    test.transfer.setUrl(test.request.url + test.size.toStr())
    test.part = CreateObject("roTimespan")
    test.started = test.transfer.asyncGetToFile("tmp:/speed")
end sub

' The answer as soon as there is one.
function speedPart(test as object, code as integer) as dynamic
    if code <> 200 then return speedAnswer(test)
    took = test.part.totalMilliseconds()
    if took < 1 then took = 1
    rate = test.size * 8000# / took
    if rate > test.best then test.best = rate
    if took >= 600 or test.sizes.count() = 0 then return speedAnswer(test)
    nextSpeedPart(test)
    if not test.started then return speedAnswer(test)
    return invalid
end function

' Nobody waits any longer than this for a video. What has come of the last part by then says enough.
function speedLate(test as object) as dynamic
    if not test.started then return speedAnswer(test)
    if test.clock.totalMilliseconds() < 2500 then return invalid
    test.transfer.asyncCancel()
    file = CreateObject("roFileSystem").stat("tmp:/speed")
    took = test.part.totalMilliseconds()
    if file <> invalid and file.size <> invalid and took > 0
        rate = file.size * 8000# / took
        if rate > test.best then test.best = rate
    end if
    return speedAnswer(test)
end function

function speedAnswer(test as object) as object
    answer = {kind:"speed", turn:test.request.turn, index:test.request.index, status:200, data:{bits:int(test.best)}}
    if test.best <= 0 then answer.status = 0
    return answer
end function

sub endSpeed(delivery as object)
    if delivery.speed = invalid then return
    delivery.speed.transfer.asyncCancel()
    delivery.speed = invalid
    CreateObject("roFileSystem").delete("tmp:/speed")
end sub
