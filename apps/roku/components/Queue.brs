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

' All of the queue, with the place of what plays beside its name.
sub showQueue()
    s = m.s
    rows = []
    for each entry in wholeQueue()
        code = episodeCode(entry)
        details = []
        if code <> "" then details.push(code)
        if usableText(entry.seriesName) then details.push(entry.seriesName)
        if details.count() = 0 then details = textsOf(cardFacts(entry, m.words))
        ' Counted from what plays, because one more can still come in front of it.
        rows.push({pick:"entry", value:rows.count() - m.earlier.count(), name:entry.name, detail:details.join(" · "), picture:pictureOf(entry, "wide")})
    end for
    rows[m.earlier.count()].playing = true
    openMenu(m.words.queue, rows)
    m.menu.index = m.earlier.count()
    paintMenu()
    x = s.canvas.w - s.channelPanel + s.panelInset + s.optionInset + textWidth(m.words.queue, m.t.title) + s.queueCount
    y = s.panelTop + (m.t.title.fontSize * m.t.title.height - m.t.small.fontSize * m.t.small.height) / 2
    label(m.menu.root, queuePlace(moreWays(), m.words), x, y, s.panelRow, m.t.small)
end sub

function wholeQueue() as object
    all = []
    all.append(m.earlier)
    all.push(m.playItem)
    all.append(itemsOf(m.queue))
    return all
end function

sub goToEntry(steps as integer)
    if steps = 0 then return
    index = m.earlier.count() + steps
    all = wholeQueue()
    following = all[index]
    m.earlier = []
    queue = []
    for i = 0 to all.count() - 1
        if i < index then m.earlier.push(all[i])
        if i > index then queue.push(all[i])
    end for
    stopFilm(false, following, queue)
end sub

' The next one, with the queue as it is from there on. When it goes round, the first comes after the last.
function takeNext() as dynamic
    if itemsOf(m.queue).count() > 0
        m.earlier.push(m.playItem)
        return m.queue.shift()
    end if
    if m.loop <> "all" then return invalid
    m.queue = wholeQueue()
    m.earlier = []
    return m.queue.shift()
end function
