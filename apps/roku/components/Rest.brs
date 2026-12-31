' The screensaver of the app: screensaver.dart, music_rest.dart and screensaver_host.dart in the client. It keeps the screen
' changing while nobody is there, so that nothing burns in.
sub watchRest()
    m.seen = CreateObject("roTimespan")
    m.idle = m.top.createChild("Timer")
    m.idle.observeField("fire","checkRest")
    waitForRest(30000)
end sub

' What plays can end at any time, so this looks again after half a minute at most.
sub waitForRest(left as integer)
    m.idle.control = "stop"
    if left < 0 or left > 30000 then left = 30000
    m.idle.duration = (left+100)/1000
    m.idle.control = "start"
end sub

sub checkRest()
    if m.rest <> invalid then return
    if isWatched() then m.seen.mark()
    durations = m.look.durations
    left = restLeft(m.here,m.seen.totalMilliseconds(),songPlays(),durations.musicRestDelay,readingTime())
    if left = 0 then beginRest() else waitForRest(left)
end sub

' How long what is on the screen may take to read. Nothing for most of it.
function readingTime() as integer
    durations = m.look.durations
    if m.nowPlaying <> invalid
        if m.nowPlaying.side = "lyrics" then return durations.musicRestDelay
        return 0
    end if
    if m.menu <> invalid and m.menu.lines <> invalid then return durations.readingLimit
    if m.pageName = "code" then return durations.readingLimit
    if m.pageName = "servers" and usableText(m.choose.code) then return durations.readingLimit
    return 0
end function

' Whatever comes while it is on belongs behind it.
sub keepRestInFront()
    if m.rest <> invalid then m.top.appendChild(m.rest.root)
end sub

' A paused film does not hold it back, because that is when a picture burns in.
function isWatched() as boolean
    if m.tv <> invalid and m.tv.player <> invalid and m.tv.player.video <> invalid then return m.tv.player.paused <> true
    if m.pageName <> "video" or m.video = invalid then return false
    return m.video.state = "playing" or m.video.state = "buffering"
end function

' Whether there is a sound, or will be in a moment.
function songPlays() as boolean
    return m.song <> invalid and m.song.paused <> true
end function

sub beginRest()
    if m.rest <> invalid then return
    s = m.s
    kind = hereSetting(m.here,"screensaver")
    root = panel(m.top,0,0,s.canvas.w,s.canvas.h)
    root.color = m.c.black
    m.rest = {root:root,sheet:place(root,"Group",0,0),kind:kind,serial:m.turn,count:0,failures:0,titles:[],since:CreateObject("roTimespan"),next:0}
    jot("Screensaver "+kind)
    if kind <> "black"
        shade = panel(root,0,0,s.canvas.w,s.canvas.h)
        shade.color = m.c.black
        shade.opacity = 1-val(hereSetting(m.here,"screensaver_brightness"),10)/100
    end if
    m.rest.tick = root.createChild("Timer")
    m.rest.tick.repeat = true
    m.rest.tick.duration = 1
    m.rest.tick.observeField("fire","restTick")
    m.rest.tick.control = "start"
    restTick()
end sub

sub endRest()
    if m.rest = invalid then return
    m.rest.tick.control = "stop"
    m.top.removeChild(m.rest.root)
    m.rest = invalid
    m.seen.mark()
    waitForRest(30000)
end sub

' The press that ends it does nothing else, and letting go of it neither. The keys for what plays need no look at the screen.
function wakes(key as string, press as boolean) as boolean
    if not press
        if m.waking = invalid or m.waking <> key then return false
        m.waking = invalid
        return true
    end if
    m.waking = invalid
    m.seen.mark()
    if m.rest = invalid then return false
    endRest()
    if m.pageName = "typing" and m.song <> invalid
        ' Nobody has seen the keyboard for a while, so none of these is meant for it.
        if key = "play" then controlSong("toggle")
    else if (key = "play" or key = "fastforward" or key = "rewind" or key = "replay") and (m.song <> invalid or m.pageName = "video" or (m.tv <> invalid and m.tv.player <> invalid))
        return false
    end if
    m.waking = key
    return true
end function

sub restTick()
    r = m.rest
    if r = invalid then return
    if isWatched()
        endRest()
        return
    end if
    isSong = songPlays()
    if isSong <> r.isSong
        ' Whoever has music on wants to know what it is.
        r.isSong = isSong
        r.next = 0
        r.item = invalid
    end if
    if r.kind = "black"
        clearRest(r)
    else if isSong
        restSong(r)
    else if r.kind = "pictures" and m.current <> invalid and r.failures < 3
        restPicture(r)
    else
        restClock(r)
        ' The server may have something later on.
        if r.kind = "pictures" and m.current <> invalid and r.since.totalMilliseconds() >= r.next then restPicture(r)
    end if
    if r.time <> invalid then r.time.text = clockTime()
    if r.timeShadow <> invalid then r.timeShadow.text = clockTime()
end sub

sub clearRest(r as object)
    if r.shown <> invalid then r.sheet.removeChild(r.shown)
    r.shown = invalid
    r.time = invalid
    r.timeShadow = invalid
end sub

' What comes next, over what is there. Words go away while others come somewhere else. A picture stays until the next one covers it.
sub fadeRest(r as object, node as object, stays = false as boolean)
    if r.leaving <> invalid then r.sheet.removeChild(r.leaving)
    r.leaving = r.shown
    r.shown = node
    if not m.smooth
        if r.leaving <> invalid then r.sheet.removeChild(r.leaving)
        r.leaving = invalid
        return
    end if
    if r.fade <> invalid then r.sheet.removeChild(r.fade)
    r.fades = nextSerial(r.fades)
    fade = r.sheet.createChild("Animation")
    fade.duration = m.look.durations.screensaverFade/1000
    fade.observeField("state","restFaded")
    r.fade = fade
    node.id = "rest"+r.fades.toStr()
    node.opacity = 0
    comes = fade.createChild("FloatFieldInterpolator")
    comes.key = [0,1]
    comes.keyValue = [0,1]
    comes.fieldToInterp = node.id+".opacity"
    if r.leaving <> invalid and not stays
        goes = fade.createChild("FloatFieldInterpolator")
        goes.key = [0,1]
        goes.keyValue = [1,0]
        goes.fieldToInterp = r.leaving.id+".opacity"
    end if
    fade.control = "start"
end sub

' Pictures as large as the screen are too big to keep.
sub restFaded()
    r = m.rest
    if r = invalid or r.fade = invalid or r.fade.state <> "stopped" then return
    if r.leaving <> invalid then r.sheet.removeChild(r.leaving)
    r.leaving = invalid
end sub

' The time on black, somewhere else every minute.
sub restClock(r as object)
    now = clockTime()
    if r.minute = now and r.item = "clock" then return
    r.minute = now
    r.item = "clock"
    group = place(r.sheet,"Group",0,0)
    day = CreateObject("roDateTime")
    day.toLocalTime()
    today = dayText(day.getDayOfWeek(),day.getDayOfMonth(),day.getMonth(),m.words)
    line = m.t.clock.height*m.t.clock.fontSize
    wide = textWidth(today,m.t.heading)
    if textWidth(now,m.t.clock) > wide then wide = textWidth(now,m.t.clock)
    r.time = label(group,now,0,0,wide+m.s.gap,m.t.clock)
    r.timeShadow = invalid
    label(group,today,0,line,wide+m.s.gap,m.t.heading).color = m.c.textMuted
    putAnywhere(group,wide,line+m.t.heading.height*m.t.heading.fontSize)
    fadeRest(r,group)
end sub

sub putAnywhere(node as object, wide as float, high as float)
    node.translation = [placeAnywhere(m.s.canvas.w,wide,rnd(0))*m.scale,placeAnywhere(m.s.canvas.h,high,rnd(0))*m.scale]
end sub

' One title after another, with its name in a corner that keeps changing.
sub restPicture(r as object)
    if r.coming <> invalid or r.asks = true or r.since.totalMilliseconds() < r.next then return
    if r.titles.count() = 0
        r.asks = true
        ask("show",showPath(m.user,hereSetting(m.here,"screensaver_all_ages") = "on"),invalid,r.serial)
        return
    end if
    item = r.titles.pop()
    group = place(r.sheet,"Group",0,0)
    group.opacity = 0
    wall = picture(group,0,0,m.s.canvas.w,m.s.canvas.h)
    r.coming = {node:group,wall:wall,item:item}
    wall.observeField("loadStatus","restLoaded")
    loadPicture(wall,backdropOf(item))
end sub

sub showReplied(reply as object, ok as boolean)
    r = m.rest
    if r = invalid or reply.index <> r.serial then return
    r.asks = false
    if ok then r.titles = shownTitles(itemsOf(reply.data.items),hereSetting(m.here,"screensaver_all_ages") = "on")
    if r.titles.count() = 0 then pictureFailed(r) else restTick()
end sub

sub pictureFailed(r as object)
    r.failures++
    r.next = r.since.totalMilliseconds()+untilNextPicture(m.here,r.failures,m.look.durations)
end sub

sub restLoaded()
    r = m.rest
    if r = invalid or r.coming = invalid then return
    coming = r.coming
    if coming.wall.loadStatus = "failed"
        r.sheet.removeChild(coming.node)
        r.coming = invalid
        pictureFailed(r)
    else if coming.wall.loadStatus = "ready"
        r.coming = invalid
        r.failures = 0
        r.count++
        r.item = "picture"
        r.next = r.since.totalMilliseconds()+untilNextPicture(m.here,0,m.look.durations)
        restCaption(r,coming.node,coming.item)
        coming.node.opacity = 1
        fadeRest(r,coming.node,true)
    end if
end sub

sub restCaption(r as object, parent as object, item as object)
    s = m.s
    style = {}
    style.append(m.t.overPicture)
    small = {}
    small.append(style)
    small.fontSize = s.restName
    text = item.name
    if item.productionYear <> invalid then text += " · "+item.productionYear.toStr()
    lines = storyLines(text,s.restCaption,2,small)
    corner = captionCorner(r.count)
    x = s.gutter
    if corner.right then x = s.canvas.w-s.gutter-s.restCaption
    line = style.height*style.fontSize
    y = s.gutter
    if corner.foot then y = s.canvas.h-s.gutter-line-lines.count()*small.height*small.fontSize
    r.timeShadow = overPicture(parent,clockTime(),x,y+2,style,corner.right,m.c.black)
    r.time = overPicture(parent,clockTime(),x,y,style,corner.right,m.c.text)
    y += line
    for each words_ in lines
        overPicture(parent,words_,x,y+2,small,corner.right,m.c.black)
        overPicture(parent,words_,x,y,small,corner.right,m.c.text)
        y += small.height*small.fontSize
    end for
end sub

function overPicture(parent as object, text as string, x as float, y as float, style as object, isRight as boolean, tone as dynamic) as object
    node = label(parent,text,x,y,m.s.restCaption,style)
    if isRight then node.horizAlign = "right"
    node.color = tone
    return node
end function

' What is playing, small on black and somewhere else every half minute. Whoever sings along still sees the words.
sub restSong(r as object)
    song = m.song
    s = m.s
    if r.item <> m.trackSerial or r.since.totalMilliseconds() >= r.next
        r.item = m.trackSerial
        r.next = r.since.totalMilliseconds()+m.look.durations.restStep
        r.time = invalid
        r.timeShadow = invalid
        group = place(r.sheet,"Group",0,0)
        path = pictureOf(song.item)
        if path = ""
            panel(group,0,0,s.restCover,s.restCover).color = m.c.surfaceRaised
            sign = label(group,chr(m.icons.album),0,(s.restCover-m.t.cover.fontSize)/2,s.restCover,m.t.cover)
            sign.horizAlign = "center"
        else
            loadPicture(picture(group,0,0,s.restCover,s.restCover),path)
        end if
        x = s.restCover+s.restGap
        wide = s.restSong-x
        titles = storyLines(song.item.name,wide,3,m.t.title)
        artists = storyLines(artistLine(song.item),wide,2,m.t.heading)
        title = m.t.title.height*m.t.title.fontSize
        heading = m.t.heading.height*m.t.heading.fontSize
        y = (s.restCover-titles.count()*title-artists.count()*heading-s.restLines)/2
        for each part in titles
            label(group,part,x,y,wide+s.gap,m.t.title)
            y += title
        end for
        y += s.restLines
        for each part in artists
            label(group,part,x,y,wide+s.gap,m.t.heading).color = m.c.textMuted
            y += heading
        end for
        high = s.restCover
        r.verse = invalid
        ' There is room for the words before they have come.
        if setting(m.current,"lyrics") = "on"
            r.verse = label(group,"",0,high+s.restGap,s.restSong,m.t.title,2)
            high += s.restGap+s.restVerse
        end if
        putAnywhere(group,s.restSong,high)
        fadeRest(r,group)
    end if
    if r.verse <> invalid and isTimed(song.lines)
        line = sungLine(song.lines,songPoint(song))
        text = song.lines[line].text
        if song.lines[line].at > songPoint(song) then text = ""
        write(r.verse,text)
    end if
end sub
