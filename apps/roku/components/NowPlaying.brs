sub songSign()
    s = m.s
    sign = picture(m.top,0,0,s.songSign,s.corner,"music-sign-"+m.density)
    m.song.sign = sign
    inset = (s.corner-s.songThumb)/2
    cover = picture(sign,inset,inset,s.songThumb,s.songThumb)
    loadPicture(cover,pictureOf(m.song.item))
    leftEdge = s.corner+s.smallGap
    title = label(sign,m.song.item.name,leftEdge,inset,s.songSign-leftEdge-s.titleTop,m.t.small)
    artists = label(sign,itemsOf(m.song.item.artists).join(", "),leftEdge,s.corner/2,s.songSign-leftEdge-s.titleTop,m.t.detail)
    m.song.words = [title,artists]
    m.song.indicator = label(sign,chr(m.icons.playing),s.songSign-s.titleTop,(s.corner-s.icon)/2,s.icon,m.t.icon)
    placeSign()
end sub

sub hideSong()
    if m.nowPlaying = invalid then return
    m.top.removeChild(m.nowPlaying.root)
    if m.lit <> invalid and m.lit.ofSong = true then m.lit = m.nowPlaying.behind
    m.nowPlaying = invalid
    placeSign()
    ' More has other choices while something plays.
    if m.pageName = "title" and recordPage(m.item) then drawActions()
end sub

' The colours of a cover behind a whole page. The server does the blurring.
sub coverGlow(parent as object, item as object)
    s = m.s
    path = pictureOf(item)
    if path = "" or not m.smooth or setting(m.current,"backdrops") = "off" then return
    wall = picture(parent,0,0,s.canvas.w,s.canvas.h)
    wall.loadDisplayMode = "scaleToZoom"
    wall.loadWidth = s.glowWidth
    wall.loadHeight = s.glowWidth
    wall.uri = m.server+path+"format=Jpg&maxWidth="+s.glowWidth.toStr()+"&blur="+s.glowBlur.toStr()
    wall.opacity = val(mid(m.c.coverShade,2,2),16)/255
end sub

sub showSong()
    if m.nowPlaying <> invalid then return
    song = m.song
    s = m.s
    song.sign.visible = false
    root = panel(m.top,0,0,s.canvas.w,s.canvas.h)
    root.color = m.c.background
    coverGlow(root,song.item)
    view = {root:root,asks:false,button:4,last:4,behind:m.lit,buttons:[],side:"",lines:[],follows:true,watch:CreateObject("roTimespan")}
    m.nowPlaying = view
    frame = "Group"
    if m.smooth then frame = "MaskGroup"
    view.frame = root.createChild(frame)
    view.cover = picture(view.frame,0,0,s.songCover,s.songCover)
    x = s.gutter+s.songBeside+s.lyricSpace+s.lyricInset
    for i = 0 to 9
        view.lines.push(label(root,"",x,0,s.canvas.w-s.gutter-x,m.t.verse,2))
    end for
    middle = s.canvas.h-s.songBottom-s.songLabel-s.songNameGap-s.songMain/2
    height = m.t.label.fontSize*m.t.label.height
    y = middle-s.songMain/2-s.songLineGap-height/2
    x = (s.canvas.w-s.songTimeline)/2
    view.floor = y-height/2-s.songStageGap
    view.before = label(root,"",x,y-height/2,s.songBefore,m.t.label)
    view.after = label(root,"",s.canvas.w-x-s.songAfter,y-height/2,s.songAfter,m.t.label)
    view.after.horizAlign = "right"
    x += s.songBefore+s.songTimeGap
    view.track = {x:x,y:y,width:s.canvas.w-x-(s.canvas.w-s.songTimeline)/2-s.songAfter-s.songTimeGap}
    view.rail = newRail(root)
    view.dot = picture(root,0,0,s.songKnob,s.songKnob,"songKnob-"+m.density)
    y = middle
    view.note = label(root,"",0,y+s.songMain/2+s.songNameGap,s.songName,m.t.small)
    view.note.horizAlign = "center"
    view.note.color = m.c.text
    for i = 0 to 8
        width = s.songButton
        file = "songButton"
        style = m.t.songIcon
        x = s.canvas.w/2+(i-4)*(s.songButton+s.songGap)
        if i = 4
            width = s.songMain
            file = "songMain"
            style = m.t.songMainIcon
        else if i < 4
            x -= (s.songMain-s.songButton)/2
        else
            x += (s.songMain-s.songButton)/2
        end if
        ring = picture(root,x-width/2,y-width/2,width,width,file+"-"+m.density)
        icon = label(root,"",x-width/2,y-style.fontSize/2,width,style)
        icon.horizAlign = "center"
        view.buttons.push({ring:ring,icon:icon,nameAt:x-s.songName/2})
    end for
    songSide(openSide())
end sub

' The next song has a page of its own. The remote and the queue stay where they were on this one.
sub resumeSong(before as dynamic)
    v = m.nowPlaying
    if before = invalid or v = invalid then return
    v.button = before.button
    v.last = before.last
    if before.side = "queue" then songSide("queue")
    if before.browsing and before.side = "queue"
        v.browsing = true
        v.queue.held = before.queue.held
        v.queue.list.index = before.queue.list.index
        v.queue.list.carried = before.queue.list.carried
    else if before.browsing
        v.button = v.last
    end if
    paintSong()
end sub

' The lyrics are there from the start for whoever wants them.
function openSide() as string
    if m.song.lines.count() > 0 and setting(m.current,"lyrics") = "on" then return "lyrics"
    return ""
end function

sub songSide(side as string)
    v = m.nowPlaying
    v.side = side
    v.browsing = false
    s = m.s
    wide = side = ""
    for each line in v.lines
        line.visible = false
    end for
    if v.queue <> invalid then v.root.removeChild(v.queue.root)
    v.queue = invalid
    if side = "queue" then newSongQueue()
    if wide
        w = s.songCover
        x = (s.canvas.w-s.songWidth-w-s.songSpace)/2
        y = (s.songTop+v.floor-w)/2
        drawSongWords(x+w+s.songSpace,s.songWidth,invalid)
    else
        w = s.songSide
        x = s.gutter
        y = s.songTop
        drawSongWords(x,s.songBeside,y+w+s.songUnderCover)
        v.line = sungLine(m.song.lines,m.song.position)
    end if
    v.frame.translation = [x*m.scale,y*m.scale]
    if m.smooth
        mask = "songCover"
        if not wide then mask = "songSide"
        cutAs(v.frame,w,w,mask)
    end if
    v.cover.width = w*m.scale
    v.cover.height = w*m.scale
    loadPicture(v.cover,pictureOf(m.song.item))
    if v.card <> invalid then v.root.appendChild(v.card.root)
    paintSong()
end sub

' Below a small cover, or large beside a big one and in the middle of what is there.
sub drawSongWords(x as float, width as float, top as dynamic)
    v = m.nowPlaying
    s = m.s
    item = m.song.item
    record = []
    if usableText(item.album) then record.push(item.album)
    if item.productionYear <> invalid then record.push(item.productionYear.toStr())
    sound = "MP3   "+m.words.roku_rate.replace("{rate}",int(val(m.song.rate)/1000).toStr())+"   "+m.words.music_converted
    gap = s.songWordsSmall
    apart = s.songSoundSmall
    parts = [{text:item.name,style:m.t.songTitle,lines:1},{text:artistLine(item),style:m.t.heading,lines:1},{text:record.join(" · "),style:m.t.label,lines:1,faint:true}]
    if top = invalid
        gap = s.songWordsBig
        apart = s.songSoundBig
        parts = [{text:item.name,style:m.t.display,lines:3},{text:artistLine(item),style:m.t.title,lines:1},{text:record.join(" · "),style:m.t.heading,lines:1,faint:true}]
    end if
    height = apart+m.t.small.fontSize*m.t.small.height
    for each part in parts
        part.shown = storyLines(part.text,width,part.lines,part.style)
        if part.shown.count() > 0 then height += gap+part.shown.count()*part.style.fontSize*part.style.height
    end for
    y = top
    if y = invalid then y = (s.songTop+v.floor-height)/2
    if v.about <> invalid then v.root.removeChild(v.about)
    v.about = place(v.root,"Group",0,0)
    for each part in parts
        for each line in part.shown
            node = label(v.about,line,x,y,width,part.style)
            if part.faint = true then node.color = m.c.textMuted
            y += part.style.fontSize*part.style.height
        end for
        if part.shown.count() > 0 then y += gap
    end for
    y += apart
    v.sound = label(v.about,sound,x,y,width,m.t.small)
    y += (m.t.small.fontSize*m.t.small.height-s.icon)/2
    v.unnoted = unnotedSign(v.about,x+textWidth(sound,m.t.small)+s.songNoteGap,y)
end sub

' While a song loads, the fins stand on the button in the middle.
sub paintLoading(lit as boolean)
    v = m.nowPlaying
    s = m.s
    song = m.song
    waits = not song.paused and (song.started <> true or song.node.state = "buffering")
    tones = "colours"
    if lit then tones = "inked"
    due = false
    if v.fins <> invalid and (not waits or v.fins.tones <> tones)
        due = v.fins.root.visible
        stopFins(v.fins)
        v.fins = invalid
    end if
    if waits and v.fins = invalid
        x = (s.canvas.w-s.songMainIcon)/2
        y = s.canvas.h-s.songBottom-s.songLabel-s.songNameGap-(s.songMain+s.songMainIcon)/2
        v.fins = newFins(v.root,x,y,"songMainIcon",tones)
        if due then turnFins(v.fins)
    end if
    v.buttons[4].icon.visible = not waits or not v.fins.root.visible
end sub

sub paintSong()
    v = m.nowPlaying
    if v = invalid then return
    song = m.song
    s = m.s
    icons = m.icons
    words = m.words
    mix = m.mix
    labels = [words.lyrics,words.queue,words.shuffle_off,words.previous_song,words.pause,words.next_song,words.repeat_off,words.favorite_add,words.more]
    glyphs = [icons.lyrics,icons.queue,icons.shuffle,icons.previous,icons.pause,icons.next,icons.repeat,icons.favoriteBorder,icons.more]
    if song.paused
        labels[4] = words.play
        glyphs[4] = icons.play
    end if
    isMixed = mix.original <> invalid or mix.shuffling = true
    if isMixed then labels[2] = words.shuffle_on
    if mix.loop = 1 then labels[6] = words.repeat_all
    if mix.loop = 2
        labels[6] = words.repeat_song
        glyphs[6] = icons.repeatOne
    end if
    isLoved = isMap(song.item.userData) and song.item.userData.isFavorite = true
    if isLoved
        labels[7] = words.favorite_remove
        glyphs[7] = icons.favorite
    end if
    if song.lines.count() = 0 then labels[0] = words.lyrics_none
    for i = 0 to 8
        control = v.buttons[i]
        control.icon.text = chr(glyphs[i])
        lit = i = v.button and not v.browsing and not v.asks
        control.ring.visible = lit or i = 4
        control.icon.color = m.c.text
        if (i = 0 and song.lines.count() = 0) or (i = 5 and nextSongIndex(mix,1) < 0) then control.icon.color = m.c.nothing
        if (i = 0 and v.side = "lyrics") or (i = 1 and v.side = "queue") or (i = 2 and isMixed) or (i = 6 and mix.loop <> 0) or (i = 7 and isLoved) then control.icon.color = m.c.accent
        if lit then control.icon.color = m.c.onFocus
        if i = 4
            control.ring.blendColor = m.c.songMain
            if lit then control.ring.blendColor = m.c.focus
            paintLoading(lit)
        end if
    end for
    v.note.text = ""
    if v.button >= 0 and not v.browsing and not v.asks
        v.note.text = labels[v.button]
        v.note.translation = [v.buttons[v.button].nameAt*m.scale,v.note.translation[1]]
    end if
    v.before.text = clockLabel(int(song.position))
    v.after.text = "-"+clockLabel(intAtLeast(int(song.length-song.position),0))
    fraction = 0
    if song.length > 0 then fraction = song.position/song.length
    if fraction > 1 then fraction = 1
    lit = v.button = -1 and not v.browsing and not v.asks
    ink = m.c.textMuted
    if lit then ink = m.c.text
    v.before.color = ink
    v.after.color = ink
    paintSongLine(fraction,lit)
    if v.side = "queue"
        paintSongQueue()
    else if v.side = "lyrics"
        paintLyrics()
    end if
end sub

sub paintSongLine(fraction as double, lit as boolean)
    v = m.nowPlaying
    s = m.s
    shape = "songLine"
    if lit then shape = "songLineLit"
    paintRail(v.rail,v.track,shape,fraction)
    v.dot.visible = lit
    v.dot.translation = [(v.track.x+(v.track.width-s.songKnob)*fraction)*m.scale,(v.track.y-s.songKnob/2)*m.scale]
end sub

' A line with round ends, which says how far something is.
function newRail(parent as object) as object
    rail = {root:place(parent,"Group",0,0)}
    rail.ahead = panel(rail.root,0,0,1,1)
    rail.ahead.color = m.c.ahead
    rail.over = panel(rail.root,0,0,1,1)
    rail.over.color = m.c.accent
    rail.first = picture(rail.root,0,0,1,1)
    rail.last = picture(rail.root,0,0,1,1)
    return rail
end function

' In whole pixels, because its round ends would show where they meet what is between them.
sub paintRail(rail as object, track as object, shape as string, fraction as double)
    height = int(m.s[shape]*m.scale+.5)
    line = roundLine(int(track.width*m.scale+.5),height,fraction)
    x = int(track.x*m.scale+.5)
    y = int(track.y*m.scale-height/2+.5)
    for each part in [[rail.ahead,line.cap+line.over,line.ahead],[rail.over,line.cap,line.over],[rail.first,0,line.cap],[rail.last,line.cap+line.over+line.ahead,line.cap]]
        part[0].translation = [x+part[1],y]
        part[0].width = part[2]
        part[0].height = height
    end for
    rail.first.uri = "pkg:/images/"+shape+"-left-"+m.density+".png"
    rail.last.uri = "pkg:/images/"+shape+"-right-"+m.density+".png"
    rail.first.blendColor = m.c[line.first]
    rail.last.blendColor = m.c[line.last]
end sub

sub paintLyrics()
    v = m.nowPlaying
    song = m.song
    s = m.s
    timed = song.lines.count() > 0 and song.lines[0].at <> invalid
    if not v.browsing or v.follows or (timed and v.watch.totalMilliseconds() >= 8000) then v.line = sungLine(song.lines,song.position)
    height = m.t.verse.fontSize*m.t.verse.height
    advance = height+2*s.lyricGap
    start = intAtLeast(v.line-3,0)
    y = s.songTop
    if timed then y = s.songTop+s.songSide/2+s.lyricGap-(v.line-start)*advance
    for i = 0 to v.lines.count()-1
        line = v.lines[i]
        index = start+i
        write(line, "")
        line.opacity = 1
        line.color = m.c.text
        if index < song.lines.count() then write(line, song.lines[index].text)
        line.visible = line.text <> "" and y+height < s.canvas.h-m.look.sizes.songSide/2
        if not line.visible then continue for
        line.translation = [line.translation[0],y*m.scale]
        line.height = height*m.scale
        if textWidth(line.text,m.t.verse)*m.scale > line.width then line.height = height*2*m.scale
        if index = v.line
            if v.browsing then line.color = m.c.accent
        else if timed
            line.opacity = .62-.13*abs(index-v.line)
            if line.opacity < .25 then line.opacity = .25
        end if
        y += line.height/m.scale+2*s.lyricGap
    end for
end sub

sub songReply(reply as object, ok as boolean)
    if m.song = invalid or reply.index <> m.trackSerial then return
    song = m.song
    if ok
        song.lines = songLines(reply.data)
        if m.nowPlaying <> invalid and m.nowPlaying.side = "" and openSide() <> "" then songSide("lyrics")
    end if
    paintSong()
end sub

sub songSeek(point as double)
    if point < 0 then point = 0
    if m.song.length <= 0 then return
    if point >= m.song.length then point = m.song.length-1
    m.song.hold = m.song.paused
    openAudio(point)
    if m.song.started = true then reportSong("/Progress")
end sub

sub songButton(index as integer)
    v = m.nowPlaying
    mix = m.mix
    song = m.song
    if index = 0 or index = 1
        side = "queue"
        if index = 0
            if song.lines.count() = 0 then return
            side = "lyrics"
        end if
        if v.side = side then side = ""
        if index = 0
            shown = "off"
            if side = "lyrics" then shown = "on"
            saveChoice("lyrics",shown)
        else if side = ""
            side = openSide()
        end if
        songSide(side)
    else if index = 2
        mixSongs()
    else if index = 3 or index = 5
        skipSong(index-4)
    else if index = 4 or index = -1
        controlSong("toggle")
    else if index = 6
        mix.loop = (mix.loop+1) mod 3
    else if index = 7
        likeSong(song.item)
    else if index = 8
        openCardMenu(song.item,song.item.id,songWays(mix,sleepText(),unnotedChoices(),m.words))
    end if
end sub

sub useSongWay(way as string, song as object)
    if way = "mix"
        gather(mixPath(song,m.user),"")
    else if way = "save"
        saveQueue()
    else if way = "clear"
        writeQueue(m.mix)
        keepOnlyCurrent(m.mix)
        paintSong()
    else if way = "sleep"
        openMore("sleep")
    else if way = "unnoted"
        switchUnnoted()
    else if way = "sound"
        openMusicSettings(leaveSong())
    else if way = "stop"
        stopSong()
    end if
end sub

' For what has a page of its own. Returns the way back to what is behind the song.
function leaveSong() as object
    behind = {page:m.pageName}
    view = m.nowPlaying
    hideSong()
    if m.tv <> invalid
        behind.append(leaveLive())
    else if m.pageName = "settings"
        behind.options = m.options
    else if m.pageName = "approve"
        behind.options = m.options
        behind.guest = m.guest
        m.approval = invalid
        m.guest = invalid
        m.turn++
    else if m.pageName = "loading" and m.asksOwn = m.turn
        ' The settings wait for what goes for this person.
        behind = {page:"settings",options:m.options}
        m.own = invalid
        m.turn++
    else if m.pageName = "loading"
        m.turn++
    else if m.pageName = "typing" and m.naming <> invalid
        behind = m.naming.behind
    else if m.pageName = "typing"
        ' Only a password of one's own is typed while music plays.
        behind = {page:"settings",options:m.options}
        m.own = invalid
    else if m.pageName = "pin"
        behind.page = "home"
        if m.find <> invalid then behind.page = "search"
        m.guard = invalid
    end if
    m.naming = invalid
    m.typing = invalid
    behind.view = view
    return behind
end function

sub backToSong(behind as object)
    showAgain(behind)
    if m.song = invalid or behind.view = invalid then return
    showSong()
    resumeSong(behind.view)
end sub

' In the last minute before the music stops: a card with a question here, and a message on every other page.
sub warnOverMusic()
    v = m.nowPlaying
    warns = sleepWarns()
    if v = invalid
        if warns and m.sleep.said <> true
            m.sleep.said = true
            notify(m.words.sleep_ends.replace("{time}",clockLabel(-int(-sleepLeft()/1000))),m.words.sleep_timer,"sleep")
        end if
        return
    end if
    if warns and v.card = invalid
        m.sleep.said = true
        v.card = {root:place(v.root,"Group",0,0),buttons:[],index:0}
        drawSleep(v.card)
        for each action in v.card.buttons
            action.ofSong = true
        end for
        v.card.root.translation = [(m.s.canvas.w-m.s.gutter-v.card.width)*m.scale,m.s.songTop*m.scale]
        v.asks = true
        v.browsing = false
        dropHold()
        paintSong()
    else if not warns and v.card <> invalid
        v.root.removeChild(v.card.root)
        v.card = invalid
        if v.asks and v.button < 0 then v.button = v.last
        v.asks = false
        paintSong()
    end if
    if v.card = invalid then return
    paintSleep(v.card)
    for i = 0 to v.card.buttons.count()-1
        focusAction(v.card.buttons[i],v.asks and i = v.card.index)
    end for
end sub

' Whoever is half asleep has one key to press.
function sleepKey(key as string) as boolean
    v = m.nowPlaying
    if key = "OK"
        if v.card.index = 0
            sleepLater()
            return true
        end if
        m.sleep.hidden = true
    else if key = "left" or key = "right"
        v.card.index = 0
        if key = "right" then v.card.index = 1
    else if key = "down"
        v.asks = false
        if v.button >= 0 then v.last = v.button
        v.button = -1
        paintSong()
    else if key = "up" and v.side <> ""
        v.asks = false
        v.browsing = true
        v.follows = true
        paintSong()
    else if key <> "up"
        return false
    end if
    warnOverMusic()
    return true
end function

function songKey(key as string) as boolean
    v = m.nowPlaying
    ' There these keys are for the letters.
    if v = invalid and m.pageName = "typing" and (key = "play" or key = "replay" or key = "options") then return false
    if key = "play"
        controlSong("toggle")
        return true
    else if key = "rewind" or key = "fastforward"
        if key = "rewind" then skipSong(-1) else skipSong(1)
        return true
    else if v = invalid
        if key <> "options" and key <> "replay" then return false
        showSong()
        return true
    end if
    if v.asks and sleepKey(key) then return true
    if key = "back" and v.queue <> invalid and v.queue.list.carried <> invalid
        lifted = v.queue.list.carried
        putSongBack(m.mix,lifted)
        v.queue.list.index = lifted.from
        v.queue.list.carried = invalid
    else if key = "back"
        hideSong()
        return true
    else if key = "up" and v.card <> invalid and v.button < 0 and not v.browsing
        v.asks = true
        warnOverMusic()
    else if v.browsing and v.side = "queue"
        return queueKey(key)
    else if v.browsing
        if key = "up" or key = "down"
            v.follows = false
            v.watch.mark()
        end if
        if key = "up" and v.line > 0 then v.line--
        if key = "down"
            if v.line+1 < m.song.lines.count() then v.line++ else key = "left"
        end if
        if key = "left"
            v.browsing = false
            v.button = v.last
        end if
        if key = "OK" and m.song.lines[v.line].at <> invalid
            songSeek(m.song.lines[v.line].at)
            ' It plays from there, also after a pause, and the words go along: _sing in lyrics_panel.dart.
            m.song.hold = false
            v.follows = true
        end if
    else if key = "up"
        if v.button >= 0
            v.last = v.button
        else if v.side <> ""
            v.browsing = true
            v.follows = true
        end if
        v.button = -1
    else if key = "down" and v.button < 0
        v.button = v.last
    else if key = "left" or key = "right"
        by = 1
        if key = "left" then by = -1
        if v.button < 0
            songSeek(m.song.position+10*by)
        else if v.button+by >= 0 and v.button+by < v.buttons.count()
            v.button += by
        end if
    else if key = "OK"
        songButton(v.button)
    else if key = "options"
        songButton(8)
    end if
    paintSong()
    return true
end function
