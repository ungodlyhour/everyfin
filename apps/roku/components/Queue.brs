' The queue of songs beside their cover, as QueuePanel in the client.
sub newSongQueue()
    v = m.nowPlaying
    s = m.s
    area = s.queueList
    root = place(v.root,"Group",0,0)
    x = area.x+s.songInset
    label(root,m.words.queue,x,s.songTop,s.songBeside,m.t.heading)
    line = m.t.heading.fontSize*m.t.heading.height
    x += textWidth(m.words.queue,m.t.heading)+s.queueCount
    y = s.songTop+(line-m.t.small.fontSize*m.t.small.height)/2
    note = label(root,"",x,y,area.x+area.w-s.songInset-x,m.t.small)
    y = s.songTop+line+s.queueTop
    list = newSongs(root,"queueList",y,0,m.mix.items,{height:v.floor-y,below:s.queueEnd,numbered:false,artists:true,albums:false,headings:[]})
    list.index = m.mix.index
    list.ofSong = true
    v.queue = {root:root,note:note,list:list}
end sub

' While the remote is elsewhere, the highlight goes with the music. In the list it stays on its song.
sub paintSongQueue()
    v = m.nowPlaying
    mix = m.mix
    q = v.queue
    list = q.list
    list.entries = mix.items
    list.playing = mix.index
    state = mix.index.toStr()+" "+mix.items.count().toStr()+" "+(mix.original <> invalid).toStr()
    if v.browsing
        found = nearestEntry(mix.items,q.held,list.index)
        if found >= 0 then list.index = found
    else if state <> q.state
        list.index = mix.index
    end if
    q.state = state
    q.note.text = queuePlace({number:mix.index+1,count:mix.items.count()},m.words)
    paintAgenda(list,v.browsing and not v.asks)
    q.held = agendaEntry(list,list.index).serial
end sub

function queueKey(key as string) as boolean
    v = m.nowPlaying
    list = v.queue.list
    if key = "OK"
        playSong(list.index,true)
        return true
    else if key = "left"
        v.browsing = false
        v.button = v.last
    else if moveAgenda(list,key)
        v.queue.held = invalid
    else if key = "down"
        v.browsing = false
    end if
    paintSong()
    return true
end function
