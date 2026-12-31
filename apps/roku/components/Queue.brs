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
    if list.carried <> invalid
        at = nearestEntry(mix.items,q.held,list.carried.last)
        list.carried.append({first:at,last:at})
        if at < 0 then list.carried = invalid else list.index = at
    else if v.browsing
        found = nearestEntry(mix.items,q.held,list.index)
        if found >= 0 then list.index = found
    else if state <> q.state
        list.index = mix.index
    end if
    q.state = state
    q.note.text = queuePlace({number:mix.index+1,count:mix.items.count()},m.words)
    if list.carried <> invalid then q.note.text = m.words.move_help_on_tv
    paintAgenda(list,v.browsing and not v.asks)
    q.held = agendaEntry(list,list.index).serial
end sub

function inSongQueue() as boolean
    return m.nowPlaying <> invalid and m.nowPlaying.queue <> invalid and m.nowPlaying.browsing
end function

function queueKey(key as string) as boolean
    v = m.nowPlaying
    list = v.queue.list
    if list.carried <> invalid
        if key = "OK" or key = "left" or key = "right"
            list.carried = invalid
        else if moveAgenda(list,key)
            carrySong(list.index)
        end if
    else if key = "OK"
        holdOK()
        return true
    else if key = "options"
        openQueuedSong()
        return true
    else if key = "left"
        v.browsing = false
        v.button = v.last
    else if moveAgenda(list,key)
        v.queue.held = invalid
    else if key = "down"
        v.browsing = false
    end if
    if queueRunsOut(m.mix) then askQueue(50)
    paintSong()
    return true
end function

' Each step counts at once, because what plays can end meanwhile.
sub carrySong(target as integer)
    list = m.nowPlaying.queue.list
    moveSong(m.mix,list.carried.last,target)
    list.carried.append({first:target,last:target})
    list.index = target
end sub

sub openQueuedSong()
    list = m.nowPlaying.queue.list
    song = m.mix.items[list.index]
    openCardMenu(song,song.id,songEntryWays(m.mix,list.index,m.words))
end sub

' The next song can have begun since the menu was opened, and the queue have become longer.
sub useQueuedSong(choice as object)
    v = m.nowPlaying
    mix = m.mix
    at = nearestEntry(mix.items,choice.serial,choice.at)
    if at < 0 then return
    way = choice.way
    if way = "play"
        playSong(at,true)
    else if way = "next" and at <> mix.index
        after = mix.index+1
        if at < mix.index then after = mix.index
        moveSong(mix,at,after)
    else if way = "take"
        dropSong(mix,at)
        if v.queue <> invalid
            ' The same song can stand somewhere else as well.
            v.queue.held = invalid
            v.queue.list.index = at
        end if
    else if way = "like"
        likeSong(mix.items[at])
    else if way = "move" and v.queue <> invalid
        v.queue.held = choice.serial
        v.queue.list.index = at
        v.queue.list.carried = liftedSong(mix,at)
        v.browsing = true
    end if
    if queueRunsOut(mix) then askQueue(50)
    paintSong()
end sub

' It shows at once. A song can be in the queue, on an album and in a list at the same time.
sub likeSong(song as object)
    change = markRequest(song,"favorite")
    m.likes.serial = nextSerial(m.likes.serial)
    m.likes[m.likes.serial.toStr()] = song
    song.liking = m.likes.serial
    ask("songMark",change.path+"?userId="+m.user,{},m.likes.serial,change)
    turnLike(song)
end sub

sub songLiked(reply as object, ok as boolean)
    song = m.likes[reply.index.toStr()]
    m.likes.delete(reply.index.toStr())
    if song = invalid or ok or song.liking <> reply.index then return
    turnLike(song)
    sayRefused(reply.status)
end sub

sub turnLike(song as object)
    if not isMap(song.userData) then song.userData = {}
    liked = song.userData.isFavorite <> true
    queue = invalid
    if m.nowPlaying <> invalid then queue = m.nowPlaying.queue
    alike = [song]
    if m.song <> invalid then alike.push(m.song.item)
    if m.mix <> invalid then alike.append(m.mix.items)
    for each other in alike
        if other.id = song.id
            if not isMap(other.userData) then other.userData = {}
            other.userData.isFavorite = liked
            before = other.serial
            numberEntry(other)
            if before = invalid then continue for
            if queue <> invalid and queue.held <> invalid and queue.held = before then queue.held = other.serial
            if m.menu = invalid then continue for
            for each choice in m.menu.choices
                if choice.serial <> invalid and choice.serial = before then choice.serial = other.serial
            end for
        end if
    end for
    if m.nowPlaying <> invalid then paintSong()
    paintSongs()
end sub

' All of the queue, with the place of what plays beside its name.
sub showQueue(lit = invalid as dynamic)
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
    m.menu.base = m.earlier.count()
    m.menu.index = m.earlier.count()
    if lit <> invalid then m.menu.index = lesser(intAtLeast(lit, 0), rows.count() - 1)
    paintMenu()
    noteInQueue(queuePlace(moreWays(), m.words))
end sub

' Beside the title, over two lines where it needs them.
sub noteInQueue(text as string)
    s = m.s
    menu = m.menu
    if menu.note <> invalid then menu.root.removeChild(menu.note.root)
    x = s.canvas.w - s.channelPanel + s.panelInset + s.optionInset + textWidth(m.words.queue, m.t.title) + s.queueCount
    width = s.canvas.w - s.panelInset - s.optionInset - x
    lead = m.t.small.fontSize * m.t.small.height
    lines = storyLines(text, width, 2, m.t.small)
    y = s.panelTop + (m.t.title.fontSize * m.t.title.height - lines.count() * lead) / 2
    menu.note = {text:text, root:place(menu.root, "Group", x, y)}
    for i = 0 to lines.count() - 1
        label(menu.note.root, lines[i], 0, i * lead, width, m.t.small)
    end for
end sub

' OK acts when it is let go, because holding it opens the menu of an entry. The star belongs to the Roku here.
function queuedKey(key as string, press as boolean) as boolean
    menu = m.menu
    if not press then return letGo(key)
    dropHold()
    if menu.steps <> invalid
        if key <> "back" then return menuKey(key)
        showQueue(m.earlier.count() + menu.steps)
    else if menu.carried <> invalid
        carryVideo(key)
    else if key = "OK"
        holdOK()
    else
        return menuKey(key)
    end if
    return true
end function

sub openQueuedVideo()
    row = m.menu.choices[m.menu.index]
    openMenu(row.name, videoEntryWays(row.value, wholeQueue().count(), m.words))
    m.menu.steps = row.value
end sub

sub useQueuedVideo(way as object)
    all = wholeQueue()
    current = m.earlier.count()
    at = current + way.steps
    if way.value = "play"
        goToEntry(way.steps)
        return
    else if way.value = "next"
        after = current + 1
        if at < current then after = current
        setQueue(carriedTo(all, at, after), placeAfter(current, at, after))
        showQueue(after)
    else if way.value = "take"
        all.delete(at)
        if at < current then current--
        setQueue(all, current)
        showQueue(at)
    else if way.value = "clear"
        setQueue([m.playItem], 0)
        showQueue()
    else
        showQueue(at)
        m.menu.carried = {first:at, last:at}
        noteInQueue(m.words.move_help_on_tv)
        m.menu.choices[at].moved = true
        paintMenu()
    end if
end sub

sub carryVideo(key as string)
    menu = m.menu
    carried = menu.carried
    target = carried.last
    if key = "up" then target--
    if key = "down" then target++
    if key = "back" then target = carried.first
    ' One more can have come in front since the list was opened.
    more = m.earlier.count() - menu.base
    if target <> carried.last and target >= 0 and target < menu.choices.count()
        setQueue(carriedTo(wholeQueue(), carried.last + more, target + more), placeAfter(m.earlier.count(), carried.last + more, target + more))
        menu.base = m.earlier.count() - more
        menu.choices = carriedTo(menu.choices, carried.last, target)
        carried.last = target
        menu.index = target
        paintMenu()
    end if
    if key = "back" or key = "OK" or key = "left" or key = "right" then showQueue(carried.last + more)
end sub

sub setQueue(all as object, current as integer)
    m.earlier = []
    m.queue = []
    for i = 0 to all.count() - 1
        if i < current then m.earlier.push(all[i])
        if i > current then m.queue.push(all[i])
    end for
    m.controls.following = whatFollows()
    refreshTracks()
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
