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
    if registry.exists("declined") then boot.declined = parseJson(registry.read("declined"))
    if registry.exists("suggested") then boot.suggested = parseJson(registry.read("suggested"))
    if registry.exists("here") then boot.here = parseJson(registry.read("here"))
    '@trial boot.elapsed = clock.totalMilliseconds()
    scene.boot = boot

    pending = {}
    delivery = {documents:[], sending:false, reports:[], clock:CreateObject("roTimespan")}
    closing = invalid
    while true
        timeout = 0
        if delivery.look <> invalid or delivery.post <> invalid or delivery.parting <> invalid or pending.count() > 0 or closing <> invalid or delivery.reports.count() > 0 or not tunerIdle(delivery) or delivery.wanted <> invalid or delivery.speed <> invalid or (delivery.page <> invalid and delivery.page.tries > 0) then timeout = 100
        event = wait(timeout, port)
        if type(event) = "roSGScreenEvent" and event.isScreenClosed()
            closing = CreateObject("roTimespan")
            scene = invalid
        end if
        if type(event) = "roSGNodeEvent"
            request = event.getData()
            if request.kind = "exit"
                closing = CreateObject("roTimespan")
                screen.close()
                scene = invalid
            else if request.kind = "liveOpen" or request.kind = "liveStart" or request.kind = "livePulse" or request.kind = "liveLeave" or request.kind = "liveQuiet" or request.kind = "liveList"
                if closing = invalid then tunerMessage(delivery,request)
            else if request.kind = "snapshot" or request.kind = "progress"
                rememberPlayback(delivery, request)
            else if request.kind = "takeBack"
                takeBackPlayback(delivery, request)
            else if request.kind = "document"
                delivery.documents.push(request)
            else if request.kind = "speed"
                beginSpeed(delivery, request, port)
            else if request.kind = "look"
                lookAround(delivery, request, port)
            else if request.kind = "lookEnd"
                endLook(delivery)
                endLetters(delivery)
            else if request.kind = "letters"
                waitForLetters(delivery, request, port)
            else if request.kind = "lead"
                tellPage(delivery, pageWord("link", request.link))
            else if request.kind = "declined"
                if registry.write("declined", formatJson(request.declined)) then registry.flush()
            else if request.kind = "keepSuggested"
                if registry.write("suggested", formatJson(request.suggested)) then registry.flush()
            else if request.kind = "here"
                if registry.write("here", formatJson(request.settings)) then registry.flush()
            else if request.kind = "preferences"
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
        else if type(event) = "roSocketEvent"
            if delivery.look <> invalid
                heard = heardNeighbour(delivery.look, event.getSocketID())
                if heard <> invalid and scene <> invalid then scene.reply = heard
            end if
            if delivery.post <> invalid
                bringLetter(scene, delivery, heardLine(delivery.post, event.getSocketID(), delivery.post.clock.totalMilliseconds()))
            end if
        else if type(event) = "roWebSocketEvent"
            if delivery.post <> invalid
                bringLetter(scene, delivery, heardMeeting(delivery.post, event.getSocketId(), event.getType(), event.getInfo(), delivery.post.clock.totalMilliseconds()))
            end if
        else if type(event) = "roUrlEvent"
            key = event.getSourceIdentity().toStr()
            if delivery.page <> invalid and delivery.page.transfer <> invalid and delivery.page.transfer.getIdentity().toStr() = key then pageHeard(delivery, event.getResponseCode(), delivery.page.clock.totalMilliseconds())
            if delivery.speed <> invalid and delivery.speed.transfer.getIdentity().toStr() = key then bringSpeed(scene, delivery, speedPart(delivery.speed, event.getResponseCode()))
            call = pending[key]
            if call <> invalid
                pending.delete(key)
                answer = invalid
                status = event.getResponseCode()
                if status > 0 then noteAlive(pending, call.server)
                if status = 200 and event.getString() <> ""
                    if call.kind = "liveList"
                        answer = liveList(event.getString(),call.url)
                    else if call.kind = "captions"
                        answer = timedTexts(parseJson(event.getString()))
                    else
                        answer = parseJson(event.getString())
                    end if
                end if
                if call.kind = "ownPassword" and status = 403 then call.wrong = instr(1,event.getString(),"Invalid user or password entered.") > 0
                ' With the same number a server says that nobody is signed in any more.
                if call.kind = "ownApprove" and status = 401 then call.off = instr(1,lcase(event.getString()),"quick connect is disabled") > 0
                deliver(scene, delivery, call, status, answer)
            end if
        end if
        if delivery.look <> invalid
            heard = askNeighbours(delivery.look, delivery.look.clock.totalMilliseconds())
            if heard <> invalid
                endLook(delivery)
                if scene <> invalid then scene.reply = heard
            end if
        end if
        if delivery.speed <> invalid then bringSpeed(scene, delivery, speedLate(delivery.speed))
        endParting(delivery)
        if delivery.post <> invalid then bringLetter(scene, delivery, tendLetters(delivery.post, delivery.post.clock.totalMilliseconds()))
        if delivery.page <> invalid then tendPage(delivery, delivery.page.clock.totalMilliseconds())
        if closing <> invalid
            delivery.page = invalid
            endLook(delivery)
            endLetters(delivery)
            endSpeed(delivery)
            closePlayback(delivery)
            closeTuner(delivery)
        end if
        for each key in pending.keys()
            call = pending[key]
            if closing <> invalid and (call.kind = "progress" or call.kind = "liveStep") then call.timeout = 500
            if closing <> invalid then call.isAlive = false
            if transferExpired(call,call.clock.totalMilliseconds())
                call.transfer.asyncCancel()
                pending.delete(key)
                deliver(scene, delivery, call, 0, invalid)
            else if closing = invalid and isDoubted(pending,call,call.clock.totalMilliseconds())
                sendRequest({kind:"alive", server:call.server, url:call.server + "/System/Info/Public"}, port, pending, scene, delivery)
            end if
        end for
        if not tunerIdle(delivery) or delivery.wanted <> invalid
            now = tunerNow()
            while true
                task = nextTuner(delivery,now)
                if task = invalid then exit while
                task.sentAt = now
                sendRequest(task,port,pending,scene,delivery)
            end while
            if delivery.said <> invalid and scene <> invalid then scene.reply = delivery.said
            delivery.said = invalid
        end if
        if delivery.recording <> invalid
            sendRequest(delivery.recording,port,pending,scene,delivery)
            delivery.recording = invalid
        end if
        while true
            task = nextDocument(delivery)
            if task = invalid then exit while
            sendRequest(task,port,pending,scene,delivery)
        end while
        report = nextReport(delivery, delivery.clock.totalMilliseconds())
        if report <> invalid then sendRequest(report, port, pending, scene, delivery)
        if closing <> invalid and tunerIdle(delivery) and not waitingForChanges(pending) and mayLeave(delivery, closing.totalMilliseconds()) then return
    end while
end sub

sub bringSpeed(scene as dynamic, delivery as object, answer as dynamic)
    if answer = invalid then return
    endSpeed(delivery)
    if scene <> invalid then scene.reply = answer
end sub
