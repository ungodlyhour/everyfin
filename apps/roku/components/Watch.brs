sub chooseStation(station as object, playKey as boolean, delayed = false as boolean, recording = invalid as dynamic)
    if m.song <> invalid then stopSong()
    tv = m.tv
    tv.lookup = false
    tv.card = invalid
    hideListing()
    if tv.filter and stationIndex(tv.channels,station.id) < 0 then clearChannelFilter()
    tv.row = stationIndex(tv.channels,station.id)
    if tv.player = invalid
        m.top.backgroundColor = m.c.clear
        dropWaiting()
        forgetPast()
        tv.player = {button:-1,attempt:0,played:false,paused:false,position:0,behind:0,edge:0}
        buildStrip()
    end if
    p = tv.player
    if p.recording = invalid and recording = invalid and p.station <> invalid and p.station.id = station.id and p.error <> true
        if playKey then toggleStation()
        showStrip()
        return
    end if
    if p.pending <> true then p.before = {way:p.way, picked:p.picked, sounds:p.sounds, subtitles:p.subtitles, previous:p.previous, fresh:false}
    if p.tuned <> invalid and p.tuned.id <> station.id then p.previous = p.tuned
    if p.recording <> invalid or recording <> invalid
        p.fresh = true
        detachStation()
        p.tuned = invalid
        p.recording = recording
        p.complete = false
        p.resumeAt = 0
        p.resumePaused = false
        p.catchUp = false
    end if
    p.active = false
    p.way = invalid
    p.picked = {}
    p.sounds = []
    p.subtitles = []
    p.station = station
    p.fresh = true
    p.refusedAsSent = false
    p.button = -1
    settleStation()
    p.attempt = 0
    p.changed = tv.watch.totalMilliseconds()
    p.sleeping = false
    p.pending = true
    p.retry = invalid
    planGuide()
    showStrip()
    if not delayed then tuneStation()
end sub

sub detachStation()
    p = m.tv.player
    closeInsight()
    if p.video <> invalid
        m.top.setFocus(true)
        p.video.unobserveField("state")
        p.video.control = "stop"
        m.page.removeChild(p.video)
        p.video = invalid
    end if
    if p.ticket <> invalid
        request = {kind:"liveLeave",index:p.ticket}
        if p.recording <> invalid and p.plan <> invalid and not m.unnoted
            request.finalReport = progressBody(p.plan,p.recording.id,p.position,p.paused)
            request.atEnd = p.complete and p.edge > 0 and p.position >= .9*p.edge
            if not request.atEnd then request.finalReport.failed = true
        end if
        m.top.request = request
        p.ticket = invalid
        if p.note <> invalid and p.note.begun
            if p.played then stampWatched(p.note.item,CreateObject("roDateTime").toISOString())
            p.note.begun = false
            p.note.before = true
        end if
    end if
    if p.fresh = true then p.note = invalid
    p.played = false
    p.paused = false
    p.plan = invalid
    p.edge = 0
    p.position = 0
    p.behind = 0
    p.seek = invalid
    p.media = invalid
    p.wantLive = false
    p.landing = invalid
    p.probing = false
    p.lastList = 0
end sub

sub leaveWatch()
    tv = m.tv
    if tv.player = invalid then return
    ' Nothing that was over it may take the keys of what comes now, or tune in again.
    closeMenu()
    closeNumber()
    tv.arrival = invalid
    m.finding = invalid
    endSilence()
    detachStation()
    hideListing()
    tv.player.bar.offer = invalid
    drawOffer()
    m.page.removeChild(tv.player.bar.root)
    tv.player = invalid
    m.top.backgroundColor = m.c.background
end sub

sub stopStation()
    tv = m.tv
    if tv.place = 0
        exitLive()
        return
    end if
    tv.row = intAtLeast(stationIndex(tv.channels,tv.player.station.id),0)
    leaveWatch()
    liveNow(tv)
    tv.focus = "cells"
    showListing()
end sub

sub tuneStation()
    tv = m.tv
    p = tv.player
    if p.tuned <> invalid and p.tuned.id = p.station.id and p.played
        p.pending = false
        p.append(p.before)
        updateStrip()
        return
    end if
    ' With the old one still coming in, the line would seem slow.
    if isLineMissing() then detachStation()
    if waitsForLine()
        p.pending = true
        return
    end if
    detachStation()
    p.pending = false
    p.retry = invalid
    p.tuned = p.station
    p.openedAt = tv.now
    p.started = tv.watch.totalMilliseconds()
    p.last = p.started
    m.tuneNumber++
    p.ticket = m.tuneNumber
    if tv.codecs = invalid then tv.codecs = capabilities(m.info)
    tv.codecs.most = bitsHere()
    tv.codecs.choices = conversionChoices(m.here)
    id = p.station.id
    body = channelRequest(tv.codecs,m.user,isRemade(p),p.picked)
    if p.recording <> invalid
        id = p.recording.id
        body.autoOpenLiveStream = false
    end if
    request = {kind:"liveOpen",index:p.ticket,item:id,turn:m.turn,server:m.server,device:m.boot.device,auth:authorization(),
        url:m.server + "/Items/" + id + "/PlaybackInfo?userId=" + m.user,body:body}
    if p.recording <> invalid
        request.recording = id
        request.user = m.user
        request.wasPlayed = isMap(p.recording.userData) and p.recording.userData.played = true
    end if
    m.top.request = request
    jot("Tune in to " + id + ", attempt " + (p.attempt + 1).toStr())
    showStrip()
end sub

sub tuneFailed(status = invalid as dynamic, isOpen = false as boolean)
    tv = m.tv
    p = tv.player
    jot("Tuning in failed after " + int((tv.watch.totalMilliseconds()-p.changed)/1000).toStr() + " s")
    if p.recording <> invalid and p.played
        if tv.watch.totalMilliseconds()-p.firstPlay >= 10000 then p.attempt = 0
        keepPoint()
    end if
    ' It may be the language, which the channel need not have any more.
    if not p.played then p.picked = {}
    isMade = isRemade(p) or (p.plan <> invalid and p.plan.isMade = true)
    detachStation()
    if p.pending then return
    problem = channelProblem(status, isOpen and p.recording = invalid)
    ' Saying no to what it has to convert can be the server's own trouble.
    if not isMade then p.refusedAsSent = (problem = "silent")
    if problem = "silent" and p.refusedAsSent <> true then problem = "unplayable"
    if problem = "refused" or p.attempt >= 3 or tv.watch.totalMilliseconds()-p.changed >= 180000
        stationFailed(problem)
        return
    end if
    ' A line that was only busy is free after the first rest, which needs no word.
    if problem = "silent" and p.attempt > 0 then tellSilence()
    p.attempt++
    p.retry = tv.watch.totalMilliseconds()+1500*p.attempt
    showStrip()
end sub

sub liveReport(first as boolean)
    p = m.tv.player
    if first
        p.fresh = false
        item = tunedItem()
        ' Opened once more, it has the marks from before the first time.
        if p.note = invalid or p.note.item.id <> item.id then p.note = {item:item,marks:serverMarks(item),before:false}
        p.note.begun = not m.unnoted
        sendStation("liveStart","/Sessions/Playing")
    else if m.unnoted
        p.last = m.tv.watch.totalMilliseconds()
    else if p.note.begun
        sendStation("livePulse","/Sessions/Playing/Progress")
    else
        p.note.begun = true
        sendStation("livePulse","/Sessions/Playing")
    end if
end sub

sub sendStation(kind as string, path as string)
    p = m.tv.player
    body = progressBody(p.plan,p.note.item.id,p.position,p.paused)
    m.top.request = {kind:kind,index:p.ticket,turn:m.turn,auth:authorization(),url:m.server+path,body:body,quiet:m.unnoted}
    p.last = m.tv.watch.totalMilliseconds()
end sub

' What the server knows what is on by.
function tunedItem() as dynamic
    p = m.tv.player
    if p.recording <> invalid then return p.recording
    return p.tuned
end function

' Somebody wants it noted, or not any more, while it is on.
sub noteStation()
    p = m.tv.player
    note = p.note
    if note = invalid then return
    if m.unnoted
        m.top.request = {kind:"liveQuiet",item:note.item.id,told:note.before,steps:takingBack(filmWay(),note.item.id,note.marks)}
        putMarksBack(note.item,note.marks)
        note.before = false
        note.begun = false
    else if p.video <> invalid
        liveReport(false)
    end if
end sub

sub watchReply(reply as object, ok as boolean)
    tv = m.tv
    p = tv.player
    if p = invalid or p.ticket = invalid or reply.index <> p.ticket or p.pending then return
    if reply.kind = "liveOpen" or reply.kind = "recordOpen"
        info = reply.data
        if p.recording <> invalid then source = recordingSource(info) else source = playableLiveSource(info)
        if ok and source <> invalid
            p.plan = {session:info.playSessionId,source:source.id,method:"Transcode",url:m.server+liveAddress(source.transcodingUrl,isRemade(p)),file:source}
            if not keepsPicture(p.plan.url,source,tv.codecs)
                ' What the server does not know yet counts as kept.
                p.plan.isMade = ownPicture(source) <> invalid
                p.plan.url = withinWidth(p.plan.url,source,tv.codecs.choices)
            end if
            keepTracks(source)
            liveReport(true)
            return
        end if
        tuneFailed(reply.status)
    else if reply.kind = "liveStart"
        if not ok
            tuneFailed(reply.status)
        else
            readPlaylist(p.plan.url)
        end if
    else if reply.kind = "liveList"
        p.probing = false
        info = reply.data
        if not ok or info = invalid
            if p.video = invalid
                ' The server has just opened it, so it is there. When it has no list, nothing comes from the channel.
                if reply.status <> invalid and reply.status >= 404 then tuneFailed(reply.status, true) else tuneFailed()
            else if p.wantLive = true
                goLive()
            end if
            return
        end if
        if info.child <> invalid and p.media = invalid
            p.media = streamPath(info.child)
            readPlaylist(p.media)
        else if info.length > 0
            if p.media = invalid then p.media = p.plan.url
            if info.length > p.edge then p.edge = info.length
            if p.recording <> invalid
                p.complete = info.finished = true
                if p.complete then p.catchUp = false
            end if
            p.first = info.first
            p.lastList = tv.watch.totalMilliseconds()
            if p.video = invalid and not isPlaceMissing(p) then playStation()
            if p.catchUp = true and p.played then catchRecording()
            if p.wantLive = true then goLive()
        else if p.video = invalid
            tuneFailed()
        end if
    end if
end sub

' A new version of a running recording begins at its start, and takes a moment to get to where they were. When that takes long, it
' plays from the start until then.
function isPlaceMissing(p as object) as boolean
    if p.recording = invalid or p.complete or p.edge >= p.resumeAt then return false
    return m.tv.watch.totalMilliseconds()-p.started < m.look.durations.convertedSeekLimit
end function

sub readPlaylist(url as string)
    p = m.tv.player
    p.probing = true
    m.top.request = {kind:"liveList",url:url,turn:m.turn,index:p.ticket,auth:authorization()}
end sub

sub playStation()
    p = m.tv.player
    content = CreateObject("roSGNode","ContentNode")
    content.title = p.tuned.name
    content.url = p.media
    content.streamFormat = "hls"
    content.live = p.recording = invalid
    if p.recording <> invalid
        content.title = p.recording.name
        content.playStart = int(p.resumeAt)
        if p.resumeAt >= p.edge then content.playStart = 0
    end if
    video = CreateObject("roSGNode","Video")
    m.page.insertChild(video,0)
    p.video = video
    video.enableUI = false
    video.enableTrickPlay = false
    video.notificationInterval = .25
    useServer(video)
    countVideo(video)
    video.content = content
    video.observeField("state","stationState")
    video.setFocus(true)
    video.control = "play"
    openInsight()
end sub

sub stationState(event as object)
    if m.tv = invalid or m.tv.player = invalid then return
    p = m.tv.player
    if p.video = invalid or not event.getRoSGNode().isSameNode(p.video) then return
    state = p.video.state
    jotVideo(p.video, p.position)
    if state = "error" or state = "finished" or (state = "stopped" and p.played)
        if p.recording <> invalid and p.complete and p.edge > 0 and (state = "finished" or p.position >= p.edge-3)
            p.position = p.edge
            stopStation()
        else
            tuneFailed()
        end if
    else if state = "playing" or state = "paused"
        if not p.played
            if p.recording = invalid then p.attempt = 0
            p.changed = m.tv.watch.totalMilliseconds()
            p.firstPlay = p.changed
            endSilence()
            if p.recording <> invalid
                p.seek = p.resumeAt
                p.seekAt = p.changed
                p.openingSeek = true
                if p.resumePaused = true then p.video.control = "pause"
            end if
            showStrip()
        end if
        p.played = true
        p.paused = state = "paused"
        if p.paused then p.pauseAt = m.tv.watch.totalMilliseconds()
        updateStrip()
    end if
end sub

function shownTime(tv as object) as integer
    p = tv.player
    if p.pending then return tv.now
    if p.recording <> invalid
        span = recordingSpan(p.recording,tv.now,p.edge,p.complete)
        return span.first+int(recordingPoint(p))
    end if
    return tv.now-int(p.behind)
end function

sub toggleStation()
    p = m.tv.player
    if p.error or p.sleeping = true
        tuneAgain()
    else if p.video <> invalid
        if p.paused then p.video.control = "resume" else p.video.control = "pause"
    end if
end sub

sub windStation(by as integer)
    p = m.tv.player
    if not p.played or p.pending then return
    p.wantLive = false
    p.openingSeek = false
    p.catchUp = false
    from = p.position
    if p.landing <> invalid then from = p.requested
    if p.seek <> invalid then from = p.seek
    if p.recording <> invalid and by > 0 and from+by >= p.edge
        if p.complete
            p.position = p.edge
            stopStation()
            return
        end if
        goLive()
        return
    end if
    p.landing = invalid
    p.seek = liveTarget(from,p.first,p.edge,by)
    p.seekAt = m.tv.watch.totalMilliseconds()+400
    p.message = ""
    if p.edge <= p.first+3
        p.message = m.words.live_cannot_wind
        p.seek = invalid
        showStrip()
        return
    end if
    p.behind = intAtLeast(int(p.edge-p.seek-3),0)
    p.active = true
    showStrip()
end sub

sub goLive()
    p = m.tv.player
    if not p.played then return
    if p.recording <> invalid
        if p.complete then return
        p.landing = invalid
        p.seek = invalid
        p.catchUp = true
        p.openingSeek = false
        catchRecording()
        if not p.probing then readPlaylist(p.media)
        if p.paused then p.video.control = "resume"
        return
    end if
    if p.wantLive <> true and m.tv.watch.totalMilliseconds()-p.lastList > 2000
        p.wantLive = true
        if not p.probing then readPlaylist(p.media)
        return
    end if
    windStation(86400)
    p.seekAt = 0
    if p.paused then p.video.control = "resume"
end sub

sub watchTick(now as integer)
    tv = m.tv
    p = tv.player
    if p.pending
        if tuneReady(now-p.changed) then tuneStation()
        return
    end if
    if p.retry <> invalid
        if now >= p.retry then tuneStation()
        return
    end if
    if not p.played
        if p.ticket <> invalid and now-p.changed >= 180000
            tuneFailed()
        else if p.video = invalid and p.media <> invalid and not p.probing and now-p.lastList >= 2000
            readPlaylist(p.media)
        end if
        return
    end if
    if p.recording = invalid and p.paused and now-p.pauseAt >= 3600000
        detachStation()
        p.sleeping = true
        p.message = m.words.pause
        showStrip()
        return
    end if
    if p.seek <> invalid and now >= p.seekAt and (p.openingSeek <> true or p.complete or p.edge >= p.seek)
        beginPieces()
        p.requested = p.seek
        p.video.seek = p.seek
        p.seek = invalid
        p.landing = now+2000
        p.giveUp = now+8000
    end if
    if now-p.last >= 10000 then liveReport(false)
    if p.hide <> invalid and now >= p.hide and not p.paused and m.menu = invalid and tv.side = invalid and tv.list = invalid and tv.dial = invalid then hideStrip()
    if p.drawn <> invalid and now-p.drawn < 500 then return
    p.drawn = now
    p.position = p.video.position
    if p.recording = invalid and p.video.duration > p.edge then p.edge = p.video.duration
    if p.edge <> p.edgeSeen
        p.edgeSeen = p.edge
        p.edgeAt = now
    end if
    if p.recording <> invalid and not p.complete and not p.probing and now-p.lastList >= 2000
        p.lastList = now
        readPlaylist(p.media)
    end if
    if p.seek = invalid and (p.landing = invalid or now >= p.landing)
        if p.landing <> invalid
            if abs(p.position-p.requested) > 5
                if now < p.giveUp and (p.openingSeek <> true or now < p.giveUp-5000)
                    p.video.seek = p.requested
                    p.landing = now+2000
                    return
                end if
                p.message = m.words.live_cannot_wind
                if p.openingSeek = true then p.message = m.words.player_notice_start
                p.catchUp = false
            end if
            p.landing = invalid
            if p.catchUp = true then catchRecording()
        end if
        p.behind = intAtLeast(int(p.edge-p.position-3),0)
    end if
    if p.recording = invalid and not p.probing and (p.paused or p.video.duration <= 0) and now-p.lastList > 10000
        p.lastList = now
        readPlaylist(p.media)
    end if
    if p.bar.root.visible then updateStrip()
end sub
