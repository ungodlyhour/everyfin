sub main()
    '@trial clock = CreateObject("roTimespan")
    port = CreateObject("roMessagePort")
    screen = CreateObject("roSGScreen")
    screen.setMessagePort(port)
    scene = screen.createScene("Everyfin")
    screen.show()
    scene.observeField("request", port)
    registry = CreateObject("roRegistrySection", "Everyfin")
    device = registry.read("device")
    if device = "" then device = CreateObject("roDeviceInfo").getRandomUUID()
    boot = {device: device, version: CreateObject("roAppInfo").getVersion()}
    if registry.exists("people")
        boot.people = parseJson(registry.read("people"))
    else if registry.exists("account")
        boot.people = [parseJson(registry.read("account"))]
    end if
    '@trial boot.elapsed = clock.totalMilliseconds()
    scene.boot = boot

    pending = {}
    delivery = {sending:false, reports:[], clock:CreateObject("roTimespan")}
    closing = invalid
    while true
        timeout = 0
        if pending.count() > 0 or closing <> invalid or delivery.reports.count() > 0 then timeout = 100
        event = wait(timeout, port)
        if type(event) = "roSGScreenEvent" and event.isScreenClosed()
            closing = CreateObject("roTimespan")
            scene = invalid
        end if
        if type(event) = "roSGNodeEvent"
            request = event.getData()
            if request.kind = "exit"
                closing = CreateObject("roTimespan")
            else if request.kind = "snapshot" or request.kind = "progress"
                rememberPlayback(delivery, request)
            else if request.kind = "searchPreferences"
                if not storePeople(registry, request.people) and scene <> invalid then scene.reply = {kind:"preferencesFailed", turn:request.turn, status:500}
            else if request.kind = "remember"
                status = 500
                if registry.exists("device") or registry.write("device", device)
                    if storePeople(registry, request.people) then status = 204
                end if
                if scene <> invalid then scene.reply = {kind:"remember", turn:request.turn, status:status}
            else if request.kind <> invalid
                sendRequest(request, port, pending, scene, delivery)
            end if
            request = invalid
            event = invalid
        else if type(event) = "roUrlEvent"
            key = event.getSourceIdentity().toStr()
            call = pending[key]
            if call <> invalid
                pending.delete(key)
                answer = invalid
                status = event.getResponseCode()
                if status = 200 and event.getString() <> "" then answer = parseJson(event.getString())
                deliver(scene, delivery, call, status, answer)
            end if
        end if
        if closing <> invalid then closePlayback(delivery)
        for each key in pending.keys()
            call = pending[key]
            if closing <> invalid and call.kind = "progress" then call.timeout = 500
            if call.clock.totalMilliseconds() >= call.timeout
                call.transfer.asyncCancel()
                pending.delete(key)
                deliver(scene, delivery, call, 0, invalid)
            end if
        end for
        report = nextReport(delivery, delivery.clock.totalMilliseconds())
        if report <> invalid then sendRequest(report, port, pending, scene, delivery)
        if closing <> invalid and mayLeave(delivery, closing.totalMilliseconds()) then return
    end while
end sub
