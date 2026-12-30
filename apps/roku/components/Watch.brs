sub chooseStation(station as object, playKey as boolean, delayed = false as boolean)
    if m.song <> invalid then stopSong()
    tv = m.tv
    tv.lookup = false
    tv.card = invalid
    hideListing()
    if tv.filter and stationIndex(tv.channels,station.id) < 0 then clearChannelFilter()
    tv.row = stationIndex(tv.channels,station.id)
    if tv.player = invalid
        m.top.backgroundColor = m.c.clear
        tv.player = {button:-1,attempt:0,played:false,paused:false,position:0,behind:0,edge:0}
        buildStrip()
    end if
    p = tv.player
    if p.station <> invalid and p.station.id = station.id and p.error <> true
        if playKey then toggleStation()
        showStrip()
        return
    end if
    if p.tuned <> invalid and p.tuned.id <> station.id then p.previous = p.tuned
    p.active = false
    p.station = station
    p.button = -1
    p.error = false
    p.message = ""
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
    if p.video <> invalid
        m.top.setFocus(true)
        p.video.unobserveField("state")
        p.video.control = "stop"
        m.page.removeChild(p.video)
        p.video = invalid
    end if
    if p.ticket <> invalid
        m.top.request = {kind:"liveLeave",index:p.ticket}
        p.ticket = invalid
    end if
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
    detachStation()
    hideListing()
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
        updateStrip()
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
    m.top.request = {kind:"liveOpen",index:p.ticket,turn:m.turn,server:m.server,device:m.boot.device,auth:authorization(),
        url:m.server + "/Items/" + p.station.id + "/PlaybackInfo?userId=" + m.user,
        body:channelRequest(tv.codecs,m.user,p.attempt >= 3)}
    showStrip()
end sub

sub tuneFailed()
    tv = m.tv
    p = tv.player
    detachStation()
    if p.pending then return
    if p.attempt >= 3 or tv.watch.totalMilliseconds()-p.changed >= 180000
        p.error = true
        p.message = m.words.player_error_channel
    else
        p.attempt++
        p.retry = tv.watch.totalMilliseconds()+1500*p.attempt
    end if
    showStrip()
end sub

sub liveReport(first as boolean)
    p = m.tv.player
    body = progressBody(p.plan,p.tuned.id,p.position,p.paused)
    kind = "livePulse"
    path = "/Sessions/Playing/Progress"
    if first
        kind = "liveStart"
        path = "/Sessions/Playing"
    end if
    m.top.request = {kind:kind,index:p.ticket,turn:m.turn,auth:authorization(),url:m.server+path,body:body}
    p.last = m.tv.watch.totalMilliseconds()
end sub

sub watchReply(reply as object, ok as boolean)
    tv = m.tv
    p = tv.player
    if p = invalid or p.ticket = invalid or reply.index <> p.ticket or p.pending then return
    if reply.kind = "liveOpen"
        info = reply.data
        if ok and isMap(info)
            for each source in itemsOf(info.mediaSources)
                if source.liveStreamId = invalid then continue for
                path = source.transcodingUrl
                if source.id = invalid or path = invalid or left(path,1) <> "/" then exit for
                p.plan = {session:info.playSessionId,source:source.id,method:"Transcode",url:m.server+liveAddress(path,p.attempt >= 3)}
                liveReport(true)
                return
            end for
        end if
        tuneFailed()
    else if reply.kind = "liveStart"
        if not ok
            tuneFailed()
        else
            readPlaylist(p.plan.url)
        end if
    else if reply.kind = "liveList"
        p.probing = false
        info = reply.data
        if not ok or info = invalid
            if p.video = invalid
                tuneFailed()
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
            p.edge = info.length
            p.first = info.first
            p.lastList = tv.watch.totalMilliseconds()
            if p.video = invalid then playStation()
            if p.wantLive = true then goLive()
        else if p.video = invalid
            tuneFailed()
        end if
    end if
end sub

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
    content.live = true
    video = CreateObject("roSGNode","Video")
    m.page.insertChild(video,0)
    p.video = video
    video.enableUI = false
    video.enableTrickPlay = false
    video.notificationInterval = .25
    useServer(video)
    video.content = content
    video.observeField("state","stationState")
    video.setFocus(true)
    video.control = "play"
end sub

sub stationState(event as object)
    if m.tv = invalid or m.tv.player = invalid then return
    p = m.tv.player
    if p.video = invalid or not event.getRoSGNode().isSameNode(p.video) then return
    state = p.video.state
    if state = "error" or state = "finished" or (state = "stopped" and p.played)
        tuneFailed()
    else if state = "playing" or state = "paused"
        if not p.played
            p.attempt = 0
            p.changed = m.tv.watch.totalMilliseconds()
            p.firstPlay = p.changed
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
    return tv.now-int(p.behind)
end function

sub toggleStation()
    p = m.tv.player
    if p.error or p.sleeping = true
        p.error = false
        p.sleeping = false
        p.attempt = 0
        p.changed = m.tv.watch.totalMilliseconds()
        p.message = ""
        tuneStation()
    else if p.video <> invalid
        if p.paused then p.video.control = "resume" else p.video.control = "pause"
    end if
end sub

sub windStation(by as integer)
    p = m.tv.player
    if not p.played or p.pending then return
    p.wantLive = false
    from = p.position
    if p.landing <> invalid then from = p.requested
    if p.seek <> invalid then from = p.seek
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
        if p.ticket <> invalid and now-p.changed >= 180000 then tuneFailed()
        return
    end if
    if p.paused and now-p.pauseAt >= 3600000
        detachStation()
        p.sleeping = true
        p.message = m.words.pause
        showStrip()
        return
    end if
    if p.seek <> invalid and now >= p.seekAt
        p.requested = p.seek
        p.video.seek = p.seek
        p.seek = invalid
        p.landing = now+2000
        p.giveUp = now+8000
    end if
    if now-p.last >= 10000 then liveReport(false)
    if p.hide <> invalid and now >= p.hide and not p.paused and tv.side = invalid and tv.list = invalid and tv.dial = invalid then hideStrip()
    if p.drawn <> invalid and now-p.drawn < 500 then return
    p.drawn = now
    p.position = p.video.position
    if p.video.duration > p.edge then p.edge = p.video.duration
    if p.seek = invalid and (p.landing = invalid or now >= p.landing)
        if p.landing <> invalid
            if abs(p.position-p.requested) > 8
                if now < p.giveUp
                    p.video.seek = p.requested
                    p.landing = now+2000
                    return
                end if
                p.message = m.words.live_cannot_wind
            end if
            p.landing = invalid
        end if
        p.behind = intAtLeast(int(p.edge-p.position-3),0)
    end if
    if not p.probing and (p.paused or p.video.duration <= 0) and now-p.lastList > 10000
        p.lastList = now
        readPlaylist(p.media)
    end if
    if p.bar.root.visible then updateStrip()
end sub
