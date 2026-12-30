' Audio outlives the search page, but belongs to one signed-in person.
sub listenToSong(item as object, playKey as boolean)
    if m.song <> invalid and m.song.item.id = item.id
        if playKey then controlSong("toggle") else songMenu()
        return
    end if
    stopSong()
    content = CreateObject("roSGNode","ContentNode")
    content.title = item.name
    content.url = songStream(m.server,item.id,m.boot.device)
    content.streamFormat = "mp3"
    audio = m.top.createChild("Audio")
    useServer(audio)
    audio.content = content
    audio.observeField("state","songState")
    m.song = {node:audio,item:item}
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
    audio.unobserveField("state")
    audio.control = "stop"
    m.top.removeChild(audio)
    m.song = invalid
    if m.menu <> invalid and m.menu.song = true then closeMenu()
end sub

sub songState(event as object)
    if m.song = invalid or not event.getRoSGNode().isSameNode(m.song.node) then return
    state = m.song.node.state
    if state = "finished" or state = "stopped" or state = "error"
        stopSong()
        if state = "error" and m.pageName = "search" then openMenu(m.words.player_error_unplayable,[])
    end if
end sub
