' Audio outlives the search page, but belongs to one signed-in person.
sub listenToSong(item as object, playKey as boolean)
    if m.song <> invalid and m.song.item.id = item.id
        if playKey then controlSong("toggle") else songMenu()
        return
    end if
    stopSong()
    content = CreateObject("roSGNode","ContentNode")
    content.title = item.name
    session = m.info.getRandomUUID().replace("-","")
    rate = "320000"
    if isMap(m.current) and m.current.musicRate <> invalid then rate = m.current.musicRate
    content.url = songStream(m.server,item.id,m.boot.device,rate) + "&playSessionId=" + session
    content.streamFormat = "mp3"
    audio = m.top.createChild("Audio")
    useServer(audio)
    audio.content = content
    audio.observeField("state","songState")
    audio.notificationInterval = 1
    audio.observeField("position","songPosition")
    m.song = {node:audio,item:item,server:m.server,auth:authorization(),plan:{source:item.id,session:session,method:"Transcode"}}
    audio.control = "play"
    if not playKey then songMenu()
end sub

sub songMenu()
    if m.song = invalid then return
    caption = m.words.pause
    if m.song.node.state = "paused" then caption = m.words.play
    openMenu(m.song.item.name,[{name:caption,songAction:"toggle"},{name:m.words.stop,songAction:"stop"}])
    m.menu.song = true
end sub

sub controlSong(action as string)
    if m.song = invalid then return
    if action = "stop"
        stopSong()
    else if m.song.node.state = "paused"
        m.song.node.control = "resume"
    else
        m.song.node.control = "pause"
    end if
end sub

sub stopSong()
    if m.song = invalid then return
    audio = m.song.node
    if m.song.started = true then reportSong("/Stopped")
    audio.unobserveField("position")
    audio.unobserveField("state")
    audio.control = "stop"
    m.top.removeChild(audio)
    m.song = invalid
    if m.menu <> invalid and m.menu.song = true then closeMenu()
end sub

sub songState(event as object)
    if m.song = invalid or not event.getRoSGNode().isSameNode(m.song.node) then return
    state = m.song.node.state
    if state = "playing" and m.song.started <> true
        m.song.started = true
        m.song.paused = false
        m.song.position = 0
        reportSong("")
    else if (state = "playing" or state = "paused") and m.song.started = true
        paused = state = "paused"
        if paused <> m.song.paused
            m.song.paused = paused
            reportSong("/Progress")
        end if
    else if state = "finished" or state = "stopped" or state = "error"
        stopSong()
        if state = "error" and m.pageName = "search" then openMenu(m.words.player_error_unplayable,[])
    end if
end sub

sub songPosition(event as object)
    song = m.song
    if song = invalid or song.started <> true or not event.getRoSGNode().isSameNode(song.node) then return
    if song.node.position <= 0 then return
    if abs(song.node.position-song.lastSent) >= 5
        reportSong("/Progress")
    else
        reportSong("/Stopped",true)
    end if
end sub

sub reportSong(path as string, snapshot = false as boolean)
    song = m.song
    if song.node.position > 0 then song.position = song.node.position
    body = progressBody(song.plan,song.item.id,song.position,song.paused)
    body.canSeek = false
    kind = "progress"
    if snapshot
        kind = "snapshot"
    else
        song.lastSent = song.position
    end if
    m.top.request = {kind:kind,path:path,url:song.server+"/Sessions/Playing"+path,auth:song.auth,body:body}
end sub
