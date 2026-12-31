sub songSign()
    s = m.s
    sign = picture(m.top,s.canvas.w-s.songSign-s.gutter,s.canvas.h-s.corner-s.gap,s.songSign,s.corner,"music-sign-"+m.density)
    m.song.sign = sign
    inset = (s.corner-s.songThumb)/2
    cover = picture(sign,inset,inset,s.songThumb,s.songThumb)
    loadPicture(cover,pictureOf(m.song.item))
    leftEdge = s.corner+s.smallGap
    title = label(sign,m.song.item.name,leftEdge,inset,s.songSign-leftEdge-s.titleTop,m.t.small)
    title.color = m.c.text
    label(sign,itemsOf(m.song.item.artists).join(", "),leftEdge,s.corner/2,s.songSign-leftEdge-s.titleTop,m.t.detail)
    m.song.indicator = label(sign,chr(m.icons.playing),s.songSign-s.titleTop,(s.corner-s.icon)/2,s.icon,m.t.icon)
end sub

sub hideSong()
    if m.nowPlaying = invalid then return
    m.top.removeChild(m.nowPlaying.root)
    if m.lit <> invalid and m.lit.ofSong = true then m.lit = m.nowPlaying.behind
    m.nowPlaying = invalid
    m.song.sign.visible = true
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
    view = {root:root,asks:false,button:4,last:4,behind:m.lit,buttons:[],side:"",lines:[],watch:CreateObject("roTimespan")}
    m.nowPlaying = view
    frame = "Group"
    if m.smooth then frame = "MaskGroup"
    view.frame = root.createChild(frame)
    view.cover = picture(view.frame,0,0,s.songCover,s.songCover)
    view.title = label(root,song.item.name,0,0,s.songWidth,m.t.display)
    view.small = label(root,song.item.name,0,0,s.songBeside,m.t.songTitle)
    view.artist = label(root,itemsOf(song.item.artists).join(", "),0,0,s.songWidth,m.t.title)
    view.byline = label(root,view.artist.text,0,0,s.songBeside,m.t.heading)
    album = song.item.album
    if not usableText(album) then album = ""
    if song.item.productionYear <> invalid then album += " · "+song.item.productionYear.toStr()
    view.album = label(root,album,0,0,s.songWidth,m.t.heading)
    view.album.color = m.c.textMuted
    view.record = label(root,album,0,0,s.songBeside,m.t.label)
    view.record.color = m.c.textMuted
    sound = "MP3   "+m.words.roku_rate.replace("{rate}",int(val(song.rate)/1000).toStr())+"   "+m.words.music_converted
    view.sound = label(root,sound,0,0,s.songWidth,m.t.small)
    view.unnoted = unnotedSign(root,0,0)
    x = s.gutter+s.songBeside+s.lyricSpace+s.lyricInset
    for i = 0 to 9
        view.lines.push(label(root,"",x,0,s.canvas.w-s.gutter-x,m.t.verse,2))
    end for
    y = s.canvas.h-s.playerBottom-s.songMain-s.songMain/2-s.smallGap
    x = (s.canvas.w-s.songTimeline)/2
    view.floor = y-m.t.label.fontSize*m.t.label.height/2-s.songStageGap
    view.before = label(root,"",x,y-s.factHeight/2,s.navWidth,m.t.label)
    view.after = label(root,"",s.canvas.w-x-s.navWidth,y-s.factHeight/2,s.navWidth,m.t.label)
    view.after.horizAlign = "right"
    view.width = s.songTimeline-2*s.navWidth
    view.base = panel(root,x+s.navWidth,y,view.width,s.smallGap)
    view.base.color = m.c.ahead
    view.fill = panel(root,x+s.navWidth,y,view.width,s.smallGap)
    view.fill.color = m.c.accent
    view.dot = picture(root,0,0,s.playerDot*2,s.playerDot*2,"dot-"+m.density)
    y = s.canvas.h-s.playerBottom-s.songMain/2-s.playerTitleGap-s.smallGap
    view.note = label(root,"",0,y+s.songMain/2+s.songNameGap,s.songName,m.t.small)
    view.note.horizAlign = "center"
    view.note.color = m.c.text
    for i = 0 to 8
        width = s.songButton
        file = "songButton"
        x = s.canvas.w/2+(i-4)*(s.songButton+s.songGap)
        if i = 4
            width = s.songMain
            file = "songMain"
        else if i < 4
            x -= (s.songMain-s.songButton)/2
        else
            x += (s.songMain-s.songButton)/2
        end if
        ring = picture(root,x-width/2,y-width/2,width,width,file+"-"+m.density)
        icon = label(root,"",x-width/2,y-s.playerIcon/2,width,m.t.playerIcon)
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
    v.asked = before.card <> invalid and not before.asks
    if before.side = "queue" then songSide("queue")
    if before.browsing and before.side = "queue"
        v.browsing = true
        v.queue.held = before.queue.held
        v.queue.list.index = before.queue.list.index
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
    v.title.visible = wide
    v.artist.visible = wide
    v.small.visible = not wide
    v.byline.visible = not wide
    v.album.visible = wide
    v.record.visible = not wide
    for each line in v.lines
        line.visible = false
    end for
    if v.queue <> invalid then v.root.removeChild(v.queue.root)
    v.queue = invalid
    if side = "queue" then newSongQueue()
    if wide
        w = s.songCover
        x = (s.canvas.w-s.songWidth-w-s.songSpace)/2
        usual = m.look.sizes
        y = s.songTop+s.songMain/2+(s.canvas.h-usual.canvas.h+usual.songCover-w)/2
        leftEdge = x+w+s.songSpace
        base = y+w/2-s.icon
        v.title.translation = [leftEdge*m.scale,(base-s.menuRow-s.gap)*m.scale]
        v.artist.translation = [leftEdge*m.scale,base*m.scale]
        v.album.translation = [leftEdge*m.scale,(base+s.buttonHeight)*m.scale]
        v.sound.translation = [leftEdge*m.scale,(base+s.navWidth+s.smallGap)*m.scale]
        v.album.width = s.songWidth*m.scale
        v.sound.width = v.album.width
    else
        w = s.songSide
        x = s.gutter
        y = s.songTop
        base = y+w+s.actionInset
        v.small.translation = [x*m.scale,base*m.scale]
        v.byline.translation = [x*m.scale,(base+s.titleTop)*m.scale]
        v.record.translation = [x*m.scale,(base+s.songMain-s.smallGap)*m.scale]
        v.sound.translation = [x*m.scale,(base+s.songMain+s.factHeight-s.smallGap)*m.scale]
        v.sound.width = s.songBeside*m.scale
        v.line = sungLine(m.song.lines,m.song.position)
    end if
    beside = textWidth(v.sound.text,m.t.small)+s.songNoteGap
    v.unnoted.translation = [v.sound.translation[0]+beside*m.scale,v.sound.translation[1]+(m.t.small.fontSize*m.t.small.height-s.icon)/2*m.scale]
    v.frame.translation = [x*m.scale,y*m.scale]
    if m.smooth
        mask = "songCover"
        if not wide then mask = "songSide"
        cutAs(v.frame,w,w,mask)
    end if
    v.cover.width = w*m.scale
    v.cover.height = w*m.scale
    loadPicture(v.cover,pictureOf(m.song.item))
    paintSong()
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
    if mix.original <> invalid then labels[2] = words.shuffle_on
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
        control.ring.visible = i = v.button and not v.browsing and not v.asks
        control.icon.color = m.c.text
        if (i = 0 and song.lines.count() = 0) or (i = 5 and nextSongIndex(mix,1) < 0) then control.icon.color = m.c.nothing
        if (i = 0 and v.side = "lyrics") or (i = 1 and v.side = "queue") or (i = 2 and mix.original <> invalid) or (i = 6 and mix.loop <> 0) or (i = 7 and isLoved) then control.icon.color = m.c.accent
        if control.ring.visible then control.icon.color = m.c.onFocus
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
    v.fill.width = fraction*v.width*m.scale
    v.dot.visible = v.button = -1 and not v.browsing and not v.asks
    v.dot.translation = [v.fill.translation[0]+v.fill.width-s.playerDot*m.scale,v.fill.translation[1]-s.playerDot*m.scale]
    if v.side = "queue"
        paintSongQueue()
    else if v.side = "lyrics"
        paintLyrics()
    end if
end sub

sub paintLyrics()
    v = m.nowPlaying
    song = m.song
    s = m.s
    if not v.browsing or v.watch.totalMilliseconds() >= 8000
        v.line = sungLine(song.lines,song.position)
        v.browsing = false
    end if
    timed = song.lines.count() > 0 and song.lines[0].at <> invalid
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
    if reply.kind = "songMark"
        if ok
            if not isMap(song.item.userData) then song.item.userData = {}
            song.item.userData.isFavorite = song.mark
        end if
        song.mark = invalid
    else if ok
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
    else if index = 7 and song.mark = invalid
        change = markRequest(song.item,"favorite")
        song.mark = change.method <> "DELETE"
        ask("songMark",change.path+"?userId="+m.user,{},m.trackSerial,change)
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
    tv = m.tv
    if tv <> invalid
        behind.live = {place:tv.place,card:tv.card,tab:tv.tab,origin:tv.origin}
        disposeLive()
    else if m.pageName = "settings"
        behind.options = m.options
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
    if m.song = invalid then return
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
        if v.asked <> true
            v.asks = true
            v.browsing = false
        end if
        paintSong()
    else if not warns and v.card <> invalid
        v.root.removeChild(v.card.root)
        v.card = invalid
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
        paintSong()
    else if key <> "up"
        return false
    end if
    warnOverMusic()
    return true
end function

function atTop(view as object) as boolean
    if view.side = "queue" then return view.queue.list.index = 0
    return view.line = 0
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
    if key = "back"
        hideSong()
        return true
    else if key = "up" and v.card <> invalid and ((v.browsing and atTop(v)) or (v.button < 0 and v.side = ""))
        v.browsing = false
        v.asks = true
        warnOverMusic()
    else if v.browsing and v.side = "queue" and key <> "options"
        return queueKey(key)
    else if v.browsing
        v.watch.mark()
        if key = "up" and v.line > 0 then v.line--
        if key = "down"
            if v.line+1 < m.song.lines.count() then v.line++ else v.browsing = false
        end if
        if key = "left"
            v.browsing = false
            v.button = v.last
        end if
        if key = "OK" and m.song.lines[v.line].at <> invalid
            songSeek(m.song.lines[v.line].at)
            v.browsing = false
        end if
    else if key = "up"
        if v.button >= 0
            v.last = v.button
        else if v.side <> ""
            v.browsing = true
            v.watch.mark()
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
