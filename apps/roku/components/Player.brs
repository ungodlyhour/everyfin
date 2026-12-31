sub startFilm(fromStart as boolean, target = invalid as dynamic, queue = invalid as dynamic)
    if m.song <> invalid then stopSong()
    first = m.stepping <> true
    m.stepping = false
    m.opening = invalid
    m.queue = queue
    if queue = invalid then m.alone = true
    m.playItem = m.item
    if target <> invalid then m.playItem = editableTitle(target)
    if m.touched = invalid then touch()
    waiting()
    m.turn++
    m.decoders = capabilities(m.info)
    m.decoders.drawn = hereSetting(m.here, "drawn_in_subtitles")
    ticks = resumeTicks(playAt(m.playItem, fromStart),setting(m.current,"resume_step_back"))
    m.position = ticks / 10000000#
    m.way = invalid
    m.delivery = "original"
    if m.refused = invalid then m.refused = {}
    '@trial trialStarting()
    jot("Open " + m.playItem.type + " " + m.playItem.id + " at " + int(m.position).toStr() + " s")
    if first and m.film = invalid and hasIntros(m.playItem, ticks, m.current)
        ' Both at once, so that a film without any does not wait longer.
        m.opening = {}
        ask("intros", "/Items/" + m.playItem.id + "/Intros?userId=" + m.user)
    end if
    askStream()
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
    m.film = {item:m.playItem, queue:m.queue}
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
    startFilm(true, film.item, film.queue)
end sub

' "made" is for a picture that the server cannot take over as it is.
sub askStream(made = false as boolean)
    file = fileOf(m.playItem)
    sound = streamOf(file, "Audio", heardTrack(m.playItem, file))
    m.decoders.isStereo = sound <> invalid and sound.channels <> invalid and sound.channels <= 2
    if m.way <> invalid
        m.delivery = m.way
    else if usableText(file.id) and m.refused[file.id] <> invalid
        m.delivery = m.refused[file.id]
    end if
    m.made = made or m.delivery = "converted"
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
        trouble(m.words.player_error_unplayable)
        return
    end if
    if m.plan.method <> "DirectPlay"
        m.plan.kept = m.delivery <> "converted" and keepsPicture(m.plan.url, m.plan.file, m.decoders)
        if not m.plan.kept and not m.made and m.decoders.video.hevc
            askStream(true)
            return
        end if
    end if
    m.retry = invalid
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
    m.playing = false
    m.lastSent = m.position
    openCaptions()
    drawControls()
    loadCaptions()
    startVideo()
    ask("segments", "/MediaSegments/" + m.plan.source)
    path = followingPath(m.playItem, m.user)
    if path = invalid or m.film <> invalid then return
    if m.queue = invalid then ask("following", path)
    if m.alone and m.earlier.count() = 0 then ask("earlier", earlierPath(m.playItem, m.user))
end sub

' An episode from a list only says here which sounds and subtitles it has. Whether the server has to be told about others, because
' those were chosen for the series.
function recallsOther(answer as object) as boolean
    item = m.playItem
    if item.picked <> invalid or item.mediaSources <> invalid or type(answer.mediaSources) <> "roArray" or answer.mediaSources.count() = 0 then return false
    item.mediaSources = answer.mediaSources
    recallTracks(item)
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
    stateChanged(state)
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
    else if state = "stopped" or state = "error"
        stopFilm(false)
        if state = "error" then trouble(m.words.player_error_unplayable)
    end if
end sub

sub pausedProgress(event as object)
    if m.video = invalid or not event.getRoSGNode().isSameNode(m.pulse) then return
    if keepPaused(m.plan.method, m.video.state) then reportProgress("/Progress")
end sub

sub onPosition()
    if m.video = invalid or not m.playing then return
    m.position = m.video.position
    videoAdvanced()
    if abs(m.lastSent - m.position) >= 5
        reportProgress("/Progress")
    else
        m.top.request = playbackReport("/Stopped", "snapshot")
    end if
end sub

function playbackReport(path as string, kind as string) as object
    body = progressBody(m.plan, m.playItem.id, m.position, m.video.state = "paused")
    return {kind: kind, path: path, url: m.server + "/Sessions/Playing" + path, auth: authorization(), body: body}
end function

sub reportProgress(path as string)
    m.lastSent = m.position
    m.sending = true
    request = playbackReport(path, "progress")
    if path = "/Stopped"
        m.lastStop = m.turn
        request.turn = m.lastStop
    end if
    m.top.request = request
end sub

' After a failure the server helps a little more each time. What had played for a while was fine, and gets another try as it was.
function playsOtherwise() as boolean
    if m.playing and m.controls.watch.totalMilliseconds() - m.controls.began > m.look.durations.provenAfter
        jot("Opened again after a failure")
        reopenVideo()
        return true
    end if
    delivery = nextDelivery(m.plan, m.delivery)
    if delivery = invalid then return false
    jot("Refused, now " + delivery)
    m.refused[m.plan.source] = delivery
    m.way = invalid
    m.delivery = delivery
    reopenVideo()
    return true
end function

' Goes on from the same place with what was chosen since.
sub reopenVideo()
    if m.video.position > 0 then m.position = m.video.position
    if m.playing then reportProgress("/Stopped")
    endVideo()
    waiting()
    m.turn++
    askStream()
end sub

sub endVideo()
    m.pulse.control = "stop"
    m.pulse.unobserveField("fire")
    m.video.unobserveField("state")
    m.video.unobserveField("position")
    closeCaptions()
    closeControls()
    m.top.backgroundColor = m.c.background
    m.video.control = "stop"
    m.video = invalid
end sub

sub stopFilm(finished as boolean, following = invalid as dynamic, queue = invalid as dynamic)
    closeFilm(finished)
    if following <> invalid
        m.stepping = true
        startFilm(true, following, queue)
        return
    end if
    returnToTitle()
    '@trial trialStopped()
end sub

sub closeFilm(finished as boolean)
    if m.playing
        if m.video.position > 0 then m.position = m.video.position
        if finished and m.video.duration > 0 then m.position = m.video.duration
        reportProgress("/Stopped")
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
    endVideo()
    m.playItem = invalid
end sub
