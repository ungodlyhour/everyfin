sub startFilm(fromStart as boolean, target = invalid as dynamic, queue = invalid as dynamic)
    if m.song <> invalid then stopSong()
    first = m.stepping <> true
    m.stepping = false
    dropWaiting()
    m.storyAt = invalid
    m.opening = invalid
    m.queue = queue
    m.playItem = m.item
    m.ofPage = target = invalid
    if target <> invalid then m.playItem = editableTitle(target)
    m.playItem.likeVersion = m.versionBefore
    m.versionBefore = invalid
    followVersion(m.playItem)
    if queue = invalid then m.earliest = m.playItem.id
    m.marks = serverMarks(m.playItem)
    m.told = false
    m.offers = invalid
    m.resumePaused = false
    m.learning = invalid
    if first
        for each page in pagesBehind()
            page.before = invalid
        end for
    end if
    if first and m.film = invalid
        rememberPicks(m.playItem)
        m.loop = "off"
        forgetPast()
    end if
    if m.touched = invalid then touch()
    waiting()
    m.turn++
    m.decoders = decodersHere()
    ticks = resumeTicks(playAt(m.playItem, fromStart),setting(m.current,"resume_step_back"))
    m.position = ticks / 10000000#
    m.way = invalid
    m.found = invalid
    m.delivery = "original"
    if m.refused = invalid then m.refused = {}
    '@trial trialStarting()
    jot("Open " + m.playItem.type + " " + m.playItem.id + " at " + int(m.position).toStr() + " s")
    if first and m.film = invalid and hasIntros(m.playItem, ticks, m.current)
        ' Both at once, so that a film without any does not wait longer.
        askIntros()
    end if
    if waitsForLine() then m.awaiting = m.turn else askStream()
end sub

' How many bits a second they may have here at the most. When the server converts nothing for them, less would be nothing at all.
function bitsHere() as dynamic
    if m.converts = false then return invalid
    return bitsAllowed(hereSetting(m.here, qualityKey(m.away)), m.away, m.line)
end function

' What the line to a server elsewhere carries has to be known before it is asked for a video.
function isLineMissing() as boolean
    if m.converts = false or m.away <> true or hereSetting(m.here, "max_bitrate_away") <> "automatic" then return false
    return not lineKnown(m.line, m.look.durations)
end function

function waitsForLine() as boolean
    if not isLineMissing() then return false
    if m.testing <> invalid then return true
    m.tested = nextSerial(m.tested)
    m.testing = m.tested
    m.top.request = {kind:"speed", turn:m.turn, index:m.testing, url:m.server + "/Playback/BitrateTest?size=", auth:authorization()}
    return true
end function

' Without an answer the video comes as it is, and the next question waits for a while.
sub speedReply(reply as object, ok as boolean)
    if m.testing = invalid or reply.index <> m.testing then return
    m.testing = invalid
    m.line = {tooMuch:not ok, since:CreateObject("roTimespan")}
    if ok then m.line.bits = int(reply.data.bits * m.look.limits.usableSpeed)
    if m.awaiting = m.turn then askStream()
    m.awaiting = invalid
end sub

sub askIntros()
    m.opening = {}
    ask("intros", "/Items/" + m.playItem.id + "/Intros?userId=" + m.user)
end sub

' What the server plays before a film. Those that cannot be played are passed over.
sub introsReply(ok as boolean, data as dynamic)
    if m.opening = invalid then return
    answer = m.opening.answer
    m.opening = invalid
    intros = []
    if ok
        for each item in itemsOf(data)
            if validCard(item) then intros.push(item)
        end for
    end if
    if intros.count() = 0
        if answer <> invalid then beginVideo(answer)
        return
    end if
    m.film = {item:m.playItem, queue:m.queue, ofPage:m.ofPage}
    m.queue = intros
    nextIntro()
end sub

sub nextIntro()
    if m.queue.count() > 0
        startFilm(true, m.queue.shift(), m.queue)
        return
    end if
    film = m.film
    m.film = invalid
    m.stepping = true
    ' The page of the film has to learn where it was left.
    item = film.item
    if film.ofPage = true then item = invalid
    startFilm(true, item, film.queue)
end sub

' "made" is for a picture that the server cannot take over as it is. An episode from a list only has a codec in the answer.
sub askStream(made = false as boolean, own = invalid as dynamic)
    file = fileOf(m.playItem)
    sound = streamOf(file, "Audio", heardTrack(m.playItem, file))
    if own = invalid then own = ownPicture(file)
    m.decoders.own = own
    if own <> invalid and m.decoders.video[own] <> true then made = true
    m.decoders.most = bitsHere()
    if m.found <> invalid and (m.decoders.most = invalid or m.found < m.decoders.most) then m.decoders.most = m.found
    m.decoders.isStereo = sound <> invalid and sound.channels <> invalid and sound.channels <= 2
    if m.way <> invalid
        m.delivery = m.way
    else if m.delivery = "original" and usableText(file.id) and m.refused[file.id] <> invalid
        m.delivery = m.refused[file.id]
    end if
    m.made = made or m.delivery = "converted" or sentPictures(m.decoders, false).join(",") = sentPictures(m.decoders, true).join(",")
    ask("stream", "/Items/" + m.playItem.id + "/PlaybackInfo", playbackRequest(m.decoders, m.user, positionTicks(m.position), m.playItem, m.delivery, made))
end sub

sub beginVideo(answer as object)
    if m.opening <> invalid
        m.opening.answer = answer
        return
    end if
    if recallsOther(answer)
        askStream()
        return
    end if
    m.plan = streamPlan(answer, m.server, m.playItem.id, m.playItem, m.way = "original")
    if m.plan = invalid
        if m.film <> invalid
            nextIntro()
            return
        end if
        videoFailed(answer.errorCode)
        return
    end if
    if m.plan.method <> "DirectPlay"
        own = ownPicture(m.plan.file)
        if m.decoders.own = invalid and own <> invalid
            askStream(false, own)
            return
        end if
        m.plan.reasons = m.reasons
        m.reasons = invalid
        m.plan.kept = m.delivery <> "converted" and keepsPicture(m.plan.url, m.plan.file, m.decoders)
        if not m.plan.kept and not m.made and m.converts <> false
            ' The next answer no longer says what was wrong with the file.
            m.reasons = reasonsIn(m.plan.url)
            askStream(true)
            return
        end if
        if not m.plan.kept then m.plan.url = withinWidth(m.plan.url, m.plan.file, m.decoders.choices)
    end if
    ' What was chosen for another episode may be a picture here.
    if placeIn(secondChoices(m.plan.file, m.plan.shown, m.decoders.drawn, m.words), m.plan.second) < 0 then m.plan.second = invalid
    m.retry = invalid
    m.outage = invalid
    jot(m.plan.method + ": " + describeFile(m.plan))
    newPage("video")
    content = CreateObject("roSGNode", "ContentNode")
    content.title = titleOf(m.playItem)
    content.url = m.plan.url
    content.streamFormat = m.plan.format
    m.top.backgroundColor = m.c.clear
    m.video = m.page.createChild("Video")
    m.video.enableUI = false
    m.video.enableTrickPlay = false
    ' The app draws its own, so those of the TV would be there twice.
    m.video.suppressCaptions = true
    m.video.notificationInterval = .25
    useServer(m.video)
    countVideo(m.video)
    m.video.content = content
    m.video.observeField("state", "onVideoState")
    m.video.observeField("position", "onPosition")
    m.pulse = m.page.createChild("Timer")
    m.pulse.duration = 25
    m.pulse.repeat = true
    m.pulse.observeField("fire", "pausedProgress")
    m.drought = m.page.createChild("Timer")
    m.drought.observeField("fire", "lineTooSlow")
    m.playing = false
    m.lastSent = m.position
    openCaptions()
    drawControls()
    openInsight()
    loadCaptions()
    startVideo()
    if m.storyAt <> invalid
        ' More, which it was opened from, is the last one.
        focusLine(m.controls.buttons.count() - 1)
        tellAbout(m.storyAt)
        m.storyAt = invalid
    end if
    ask("segments", "/MediaSegments/" + m.plan.source)
    path = followingPath(m.playItem, m.user)
    if path = invalid or m.film <> invalid then return
    if m.queue = invalid then ask("following", path)
    if m.earliest <> invalid and m.earliest = m.playItem.id and m.earlier.count() = 0 then ask("earlier", earlierPath(m.playItem, m.user))
end sub

' An episode from a list only says here which sounds and subtitles it has. Whether the server has to be told about others, because
' those were chosen for the series.
function recallsOther(answer as object) as boolean
    item = m.playItem
    if item.picked <> invalid or item.mediaSources <> invalid or type(answer.mediaSources) <> "roArray" or answer.mediaSources.count() = 0 then return false
    item.mediaSources = answer.mediaSources
    followVersion(item)
    recallTracks(item, {}, chosenFor(item))
    if item.picked = invalid then return false
    source = fileOf(item)
    return heardTrack(item, source) <> source.defaultAudioStreamIndex or shownTrack(item, source) <> shownTrack({}, source)
end function

sub startVideo()
    ' Roku's Options overlay follows focus even with the native bar off.
    m.video.setFocus(true)
    if m.position > 0 then m.video.seek = m.position
    m.video.control = "play"
end sub

sub onVideoState()
    if m.video = invalid then return
    state = m.video.state
    jotVideo(m.video, m.position)
    runCaptions(state = "playing")
    stateChanged(state)
    watchLine(state)
    m.pulse.control = "stop"
    if keepPaused(m.plan.method, state) then m.pulse.control = "start"
    '@trial trialState(state)
    if state = "playing" and not m.playing
        m.playing = true
        m.controls.began = m.controls.watch.totalMilliseconds()
        startTracks()
        reportProgress("")
        ' Lists omit chapters and preview sheets. Fetch just those of the title in use.
        if not hasOwnTimeline(m.playItem, m.plan.source)
            ask("timeline", "/Items/" + m.plan.source + "?userId=" + m.user)
        end if
    else if state = "paused" or state = "playing"
        reportProgress("/Progress")
    else if state = "finished"
        endReached()
    else if state = "error" and m.film <> invalid
        closeFilm(false)
        nextIntro()
    else if state = "error" and playsOtherwise()
        return
    else if state = "error"
        noteProgress(false)
        endVideo()
        videoFailed()
    else if state = "stopped"
        stopFilm(false)
    end if
end sub

' A picture that stands still. After a jump it has to, for a moment.
sub watchLine(state as string)
    bar = m.controls
    now = bar.watch.totalMilliseconds()
    if m.droughts = invalid then m.droughts = []
    if state = "buffering" and m.playing
        if bar.dry <> invalid then return
        bar.dry = {at:now, jumped:bar.jump <> invalid}
        m.drought.duration = patienceOf(m.droughts, bar.dry.jumped, m.look) / 1000
        ' Opened again as it is, it only loses what has come.
        if lowerBits() = invalid then m.drought.duration = 2 * m.look.durations.stallLimit / 1000
        m.drought.control = "stop"
        m.drought.control = "start"
    else if bar.dry <> invalid
        m.drought.control = "stop"
        if not bar.dry.jumped and now - bar.dry.at >= m.look.durations.droughtLimit then m.droughts.push(CreateObject("roTimespan"))
        bar.dry = invalid
    end if
end sub

' The next lower quality than what comes in now, or nothing where there is none.
function lowerBits() as dynamic
    if m.converts = false then return invalid
    most = m.look.limits.qualitySteps[0]
    if m.plan.method <> "DirectPlay" then most = mostSent(m.decoders, m.made)
    for each limit in [m.decoders.most, m.plan.file.bitrate]
        if limit <> invalid and limit > 0 and limit < most then most = limit
    end for
    lower = lowerQuality(most, m.look.limits)
    if lower >= most then return invalid
    return lower
end function

' Nothing gets better by waiting, so what comes next needs less of the line. Where there is nothing less, the player may just hang.
sub lineTooSlow()
    if m.video = invalid or m.controls.dry = invalid then return
    lower = lowerBits()
    m.droughts = []
    if lower = invalid
        jot("Stood still, opened again")
        reopenVideo()
        return
    end if
    jot("Stood still, now up to " + rateText(lower))
    m.found = lower
    leaveOriginal()
    reopenVideo()
    if hereSetting(m.here, qualityKey(m.away)) = "automatic"
        ' Whoever follows the line asked for just that.
        if m.away = true then m.line = {bits:lower, tooMuch:true, since:CreateObject("roTimespan")}
    else
        notify(m.words.player_notice_quality)
    end if
end sub

' The file has the quality it has.
sub leaveOriginal()
    if m.way <> "original" then return
    m.way = invalid
    m.delivery = "original"
end sub

sub pausedProgress(event as object)
    if m.video = invalid or not event.getRoSGNode().isSameNode(m.pulse) then return
    if keepPaused(m.plan.method, m.video.state) then reportProgress("/Progress")
end sub

sub onPosition()
    if m.video = invalid or not m.playing then return
    m.position = m.video.position
    learnDelivery()
    turn = m.turn
    videoAdvanced()
    ' That can have been the end of it.
    if m.video = invalid or m.turn <> turn then return
    if abs(m.lastSent - m.position) >= 5
        reportProgress("/Progress")
    else if not m.unnoted
        m.top.request = playbackReport("/Stopped", "snapshot")
    end if
end sub

function playbackReport(path as string, kind as string) as object
    body = progressBody(m.plan, m.playItem.id, m.position, m.video.state = "paused")
    body.RepeatMode = {off:"RepeatNone", one:"RepeatOne", all:"RepeatAll"}[m.loop]
    return {kind: kind, path: path, url: m.server + "/Sessions/Playing" + path, auth: authorization(), body: body}
end function

sub reportProgress(path as string)
    m.lastSent = m.position
    if m.unnoted
        request = namelessReport(filmWay(), m.plan, path)
        if request <> invalid then m.top.request = request
        return
    end if
    m.sending = true
    m.told = true
    request = playbackReport(path, "progress")
    if path = "/Stopped"
        m.lastStop = m.turn
        request.turn = m.lastStop
    end if
    m.top.request = request
end sub

function isProven() as boolean
    return m.controls.began <> invalid and m.controls.watch.totalMilliseconds() - m.controls.began > m.look.durations.provenAfter
end function

' What plays in the end is remembered for this file, and so is that it plays after all once somebody insisted on it.
sub learnDelivery()
    if m.controls.learned = true or not isProven() then return
    m.controls.learned = true
    if m.learning <> invalid then m.refused[m.learning.source] = m.learning.delivery
    if m.way = "original" then m.refused.delete(m.plan.source)
    m.learning = invalid
end sub

' After a failure the server helps a little more each time. What had played for a while was fine, and gets another try as it was.
function playsOtherwise() as boolean
    if isProven()
        jot("Opened again after a failure")
        reopenVideo()
        return true
    end if
    delivery = nextDelivery(m.plan, m.delivery)
    if delivery = invalid or (delivery = "converted" and m.converts = false) then return false
    jot("Refused, now " + delivery)
    ' Whoever chose this way only learns that it does not go.
    m.learning = invalid
    if m.way = invalid then m.learning = {source:m.plan.source, delivery:delivery}
    m.way = invalid
    m.delivery = delivery
    reopenVideo()
    notify(m.words.player_notice_delivery)
    return true
end function

' Goes on from the same place with what was chosen since.
sub reopenVideo()
    putVideoAway()
    openAgain()
end sub

' What was put away stays away, and a video that was paused stays so.
sub putVideoAway()
    noteProgress(false)
    offers = m.controls.offers
    m.resumePaused = m.controls.paused
    if m.controls.wanted <> invalid then m.resumePaused = m.controls.wanted
    endVideo()
    m.offers = offers
end sub

sub openAgain()
    waiting()
    m.turn++
    if waitsForLine() then m.awaiting = m.turn else askStream()
end sub

sub endVideo()
    m.pulse.control = "stop"
    m.pulse.unobserveField("fire")
    m.drought.control = "stop"
    m.drought.unobserveField("fire")
    m.video.unobserveField("state")
    m.video.unobserveField("position")
    closeTiming()
    closeInsight()
    closeCaptions()
    closeControls()
    m.top.backgroundColor = m.c.background
    m.video.control = "stop"
    m.video = invalid
end sub

' An episode from a list only has its versions once the server has answered.
sub followVersion(item as object)
    version = sameVersion(item.likeVersion, itemsOf(item.mediaSources))
    if version = invalid or sameSource(version.id, fileOf(item).id) then return
    ' The numbers of its tracks were for the other file.
    item.append({sourceId:version.id, picked:invalid})
    recallTracks(item, {}, chosenFor(item))
end sub

sub stopFilm(finished as boolean, following = invalid as dynamic, queue = invalid as dynamic)
    m.versionBefore = invalid
    if following <> invalid then m.versionBefore = m.plan.file.name
    closeFilm(finished)
    if following <> invalid
        m.stepping = true
        startFilm(true, following, queue)
        return
    end if
    returnToTitle()
    '@trial trialStopped()
end sub

' It stays what plays, so that it can be tried again from the same place.
sub videoFailed(code = invalid as dynamic)
    m.turn++
    if usableText(code) and lcase(code) = "notallowed"
        trouble(m.words.player_error_not_allowed)
    else
        trouble(m.words.player_error_unplayable, {odd:true, video:true})
    end if
end sub

sub closeFilm(finished as boolean)
    noteProgress(finished)
    endVideo()
    m.playItem = invalid
end sub

sub noteProgress(finished as boolean)
    if m.video.position > 0 then m.position = m.video.position
    ' The picture may never have got to where they went.
    if m.controls.jump <> invalid then m.position = m.controls.jump
    if not m.playing and m.plan.method <> "DirectPlay" and usableText(m.plan.session)
        ' The server only hears of the end of what has begun.
        ask("encodingEnd", "/Videos/ActiveEncodings?deviceId=" + m.boot.device.encodeUriComponent() + "&playSessionId=" + m.plan.session, {}, 0, {method:"DELETE"})
    end if
    if m.playing
        if finished and m.video.duration > 0 then m.position = m.video.duration
        reportProgress("/Stopped")
        ' Nothing on the pages behind it moves on either.
        if m.unnoted then return
        stampWatched(m.playItem, CreateObject("roDateTime").toISOString())
        m.playItem.userData.playbackPositionTicks = positionTicks(m.position)
        if finished
            m.playItem.userData.playbackPositionTicks = 0
            m.playItem.userData.played = true
        end if
        syncCard(m.playItem)
        if m.details <> invalid and m.details.episodes <> invalid
            updateCards(m.details.rows, m.playItem)
            if seriesTitle(m.item) then advanceSeries(m.details, m.playItem, finished)
        end if
    end if
end sub
