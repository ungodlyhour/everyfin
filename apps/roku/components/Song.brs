' The audio node and its controls belong to the signed-in person, not a page.
sub listenToSong(item as object)
    if m.song <> invalid and m.song.item.id = item.id
        controlSong("toggle")
    else
        startQueue(musicCards([item],true),0,false)
    end if
end sub

' Songs from the server that play now, as they are or mixed, or that join what plays.
sub gather(path as string, way as string)
    m.gatherSerial = nextSerial(m.gatherSerial)
    m.gathering = {serial:m.gatherSerial,way:way}
    ask("gather",path,invalid,m.gatherSerial)
end sub

sub gathered(reply as object, ok as boolean)
    if m.gathering = invalid or m.gathering.serial <> reply.index then return
    way = m.gathering.way
    m.gathering = invalid
    songs = musicCards(reply.data,true)
    if songs.count() = 0
        if ok then notify(m.words.nothing_to_play) else sayRefused(reply.status)
    else if way = "mixed"
        startMixed(songs)
    else if way = ""
        startQueue(songs,0,true)
    else
        joinSongs(songs,way)
    end if
end sub

sub startMixed(songs as object)
    queue = songQueue(songs,rnd(songs.count())-1)
    shuffleSongs(queue)
    before = m.nowPlaying
    stopSong()
    forgetPast()
    m.mix = queue
    playSong(0,true)
    resumeSong(before)
end sub

sub joinSongs(songs as object, way as string)
    if m.mix = invalid
        startQueue(songs,0,false)
        return
    end if
    joinQueue(m.mix,songs,way = "next")
    message = m.words.notice_queued
    if way = "next" then message = m.words.notice_plays_next
    notify(message)
    if m.nowPlaying <> invalid then paintSong()
end sub

sub startQueue(items as object, index as integer, open = true as boolean, source = invalid as dynamic)
    before = m.nowPlaying
    stopSong()
    dropWaiting()
    forgetPast()
    m.mix = songQueue(items,index,source)
    playSong(index,open)
    resumeSong(before)
end sub

sub askQueue(limit as integer)
    m.queueSerial = nextSerial(m.queueSerial)
    m.mix.serial = m.queueSerial
    m.mix.source.asked = true
    ask("queue",partOf(m.mix.source.path,m.mix.source.next,limit),invalid,m.mix.serial)
end sub

function nextSerial(before as dynamic) as integer
    if before = invalid then return 1
    return before+1
end function

sub queueReply(reply as object, ok as boolean)
    if m.mix = invalid or m.mix.serial <> reply.index then return
    if ok
        lifted = invalid
        if m.nowPlaying <> invalid and m.nowPlaying.queue <> invalid then lifted = m.nowPlaying.queue.list.carried
        extendQueue(m.mix,musicCards(reply.data,true),itemsOf(reply.data).count(),lifted)
    else
        m.mix.source.asked = false
    end if
    if m.mix.savedAs <> invalid
        if ok then keepQueue(m.mix) else writeQueue(m.mix)
    end if
    if m.mix.shuffling = true
        m.mix.shuffling = false
        if ok then mixSongs() else shuffleSongs(m.mix)
    end if
    paintSong()
end sub

' Of a long list, three hundred songs are mixed.
sub mixSongs()
    if m.mix.shuffling = true
        m.mix.shuffling = false
    else if queueComes(m.mix)
        m.mix.shuffling = true
    else
        shuffleSongs(m.mix)
    end if
end sub

' Whether something is still missing from as much of it as a queue holds. That is asked for.
function queueComes(queue as object) as boolean
    if queue.over = true or queue.original <> invalid or queue.source = invalid then return false
    if queue.source.asked = true then return true
    if queue.items.count() >= 300 or not queueHasMore(queue) then return false
    askQueue(300-queue.items.count())
    return true
end function

' It comes while somebody types the name.
sub saveQueue()
    queueComes(m.mix)
    askListName("Playlist",[],m.mix)
end sub

sub keepQueue(queue as object)
    if not queueComes(queue) then writeQueue(queue)
end sub

sub writeQueue(queue as dynamic)
    if queue = invalid or queue.savedAs = invalid then return
    ids = []
    for each entry in queue.items
        ids.push(entry.id)
    end for
    createPlaylist(queue.savedAs,ids)
    queue.savedAs = invalid
end sub

' As on every music player, first to the beginning.
sub skipSong(by as integer)
    index = nextSongIndex(m.mix,by)
    if by < 0 and m.song.length > 0 and (m.song.position > 5 or index < 0)
        songSeek(0)
    else if index >= 0
        playSong(index,m.nowPlaying <> invalid)
    end if
end sub

sub playSong(index as integer, open as boolean)
    if index < 0 or index >= m.mix.items.count()
        stopSong()
        return
    end if
    before = m.nowPlaying
    detachSong()
    m.mix.index = index
    item = m.mix.items[index]
    m.trackSerial = nextSerial(m.trackSerial)
    session = m.info.getRandomUUID().replace("-","")
    rate = songRate(hereSetting(m.here,"max_music_bitrate"))
    m.song = {item:item,server:m.server,auth:authorization(),plan:{source:item.id,session:session,method:"Transcode"},
        marks:serverMarks(item),rate:rate,lines:[],offset:0,position:0,length:0,paused:false}
    if item.runTimeTicks <> invalid then m.song.length = int(item.runTimeTicks/10000000#)
    openAudio(0)
    ask("lyrics","/Audio/"+item.id+"/Lyrics",invalid,m.trackSerial)
    if queueRunsOut(m.mix) then askQueue(50)
    songSign()
    paintSongs()
    if open
        showSong()
        resumeSong(before)
    end if
    if m.menu <> invalid and m.menu.ofSong = true then m.top.appendChild(m.menu.root)
    keepRestInFront()
end sub

' A converted MP3 has no reliable byte range. Keep one play session and ask
' Jellyfin to start a new response at the selected time.
sub openAudio(offset as double)
    song = m.song
    if song.node <> invalid then removeAudio(song.node)
    song.offset = offset
    song.position = offset
    content = CreateObject("roSGNode","ContentNode")
    content.title = song.item.name
    content.url = songAddress(song,m.boot.device)
    content.streamFormat = "mp3"
    audio = m.top.createChild("Audio")
    song.node = audio
    useServer(audio)
    audio.content = content
    audio.observeField("state","songState")
    audio.notificationInterval = 1
    audio.observeField("position","songPosition")
    audio.control = "play"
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
    writeQueue(m.mix)
    if m.mix <> invalid then m.mix.over = true
    m.mix = invalid
    m.gathering = invalid
    if m.menu <> invalid and m.menu.ofSong = true then closeMenu()
    ' Of the page behind it nothing was pressed.
    if m.nowPlaying <> invalid then dropHold()
    detachSong()
    if inCorner() and m.corner.spot = "song" then goToCorner("")
    paintSongs()
end sub

sub detachSong()
    if m.song = invalid then return
    hideSong()
    if m.song.sign <> invalid then m.top.removeChild(m.song.sign)
    audio = m.song.node
    if m.song.started = true
        reportSong("/Stopped")
        if not m.unnoted then stampWatched(m.song.item,CreateObject("roDateTime").toISOString())
    end if
    removeAudio(audio)
    m.song = invalid
end sub

sub removeAudio(audio as object)
    audio.unobserveField("position")
    audio.unobserveField("state")
    audio.control = "stop"
    m.top.removeChild(audio)
end sub

sub songState(event as object)
    if m.song = invalid or not event.getRoSGNode().isSameNode(m.song.node) then return
    state = m.song.node.state
    if state = "playing" and m.song.started <> true
        if m.mix <> invalid then m.mix.failures = 0
        m.song.started = true
        m.song.paused = false
        reportSong("")
    else if (state = "playing" or state = "paused") and m.song.started = true
        if m.song.hold = true and state = "playing"
            m.song.hold = false
            m.song.node.control = "pause"
            return
        end if
        paused = state = "paused"
        if paused <> m.song.paused
            m.song.paused = paused
            reportSong("/Progress")
        end if
    else if state = "finished" or state = "stopped" or state = "error"
        if state = "error" then jotFault("Song " + m.song.item.id + " cannot be played")
        asleep = state = "finished" and sleepsAfterThis()
        if asleep then m.sleep = invalid
        if m.mix <> invalid and state <> "stopped" and not asleep
            if state = "error" then m.mix.failures++
            if m.mix.failures < 3
                index = nextSongIndex(m.mix,1,state = "finished")
                if index >= 0 and (index <> m.mix.index or state = "finished")
                    playSong(index,m.nowPlaying <> invalid)
                    return
                end if
            end if
        end if
        name = m.song.item.name
        stopSong()
        if state = "error" then notify(m.words.music_error_unplayable,name,"error")
        return
    end if
    if m.song.indicator <> invalid
        if m.song.paused then m.song.indicator.text = chr(m.icons.pause) else m.song.indicator.text = chr(m.icons.playing)
    end if
    if m.nowPlaying <> invalid then paintSong()
end sub

sub songPosition(event as object)
    song = m.song
    if song = invalid or song.started <> true or not event.getRoSGNode().isSameNode(song.node) then return
    if song.node.position <= 0 then return
    if abs(songPoint(song)-song.lastSent) >= 5
        reportSong("/Progress")
    else
        reportSong("/Stopped",true)
    end if
    if m.nowPlaying <> invalid then paintSong()
end sub

sub reportSong(path as string, snapshot = false as boolean)
    song = m.song
    if song.node.position > 0 or path <> "/Stopped" or snapshot then song.position = songPoint(song)
    if m.unnoted
        if snapshot then return
        song.lastSent = song.position
        m.top.request = namelessReport(songWay(),song.plan,path)
        return
    end if
    body = progressBody(song.plan,song.item.id,song.position,song.paused)
    body.canSeek = song.length <> invalid and song.length > 0
    kind = "progress"
    if snapshot
        kind = "snapshot"
    else
        song.lastSent = song.position
        song.told = true
    end if
    m.top.request = {kind:kind,path:path,url:song.server+"/Sessions/Playing"+path,auth:song.auth,body:body}
end sub
