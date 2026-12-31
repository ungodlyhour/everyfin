' The subtitles that are on, drawn by the app as everywhere: video_subtitles.dart and subtitle_view.dart in the client, and what
' playback.dart does to have each line there on time. What cannot be written the server draws into the picture.
sub openCaptions()
    m.captions = {group:m.page.createChild("Group"), timer:m.page.createChild("Timer"), clock:CreateObject("roTimespan"), at:m.position, runs:false, key:"", moved:0, other:{}}
    m.captions.timer.observeField("fire", "turnCaption")
end sub

sub closeCaptions()
    if m.captions = invalid then return
    m.captions.timer.control = "stop"
    m.captions.timer.unobserveField("fire")
    m.captions = invalid
end sub

sub loadCaptions()
    c = m.captions
    c.long = false
    c.moved = shiftOf(m.here, shiftKey(m.plan.file, m.plan.shown)) / 1000
    paintWait()
    fetchWords(c, m.plan.shown)
    fetchWords(c.other, m.plan.second)
    followCaptions(m.position)
end sub

' Two can be on at once. What goes for the first of them stands in "captions" itself.
sub fetchWords(track as object, index as dynamic)
    track.cues = invalid
    track.wanted = invalid
    if index = invalid or index < 0 or isDrawn(m.plan.file, index, m.decoders.drawn) then return
    track.wanted = index
    track.since = CreateObject("roTimespan")
    askCaptions(track)
end sub

sub askCaptions(track as object)
    track.asked = CreateObject("roTimespan")
    ask("captions", "/Videos/" + m.playItem.id + "/" + m.plan.source + "/Subtitles/" + track.wanted.toStr() + "/0/Stream.js", invalid, track.wanted)
end sub

' The first time, the server reads the whole file for them, which can take longer than anything waits for an answer.
sub captionsReply(ok as boolean, data as dynamic, index as dynamic)
    c = m.captions
    if c = invalid then return
    track = c
    if c.other.wanted <> invalid and c.other.wanted = index then track = c.other
    if track.wanted = invalid or track.wanted <> index then return
    if not ok
        if track.asked.totalSeconds() >= 20 and track.since.totalSeconds() < 1500
            askCaptions(track)
        else
            track.wanted = invalid
            c.long = false
            notify(m.words.player_notice_subtitles)
            paintWait()
        end if
        return
    end if
    track.wanted = invalid
    c.long = false
    track.cues = data
    paintWait()
    followCaptions(m.position)
end sub

' The position is known only a few times a second, which is too rarely for speech. So the next line is planned, and one that was
' shown on time does not flicker because the clock of the player runs in steps.
sub followCaptions(at as double)
    c = m.captions
    if c = invalid then return
    if c.at > at and c.at - at < 1 then at = c.at
    showCaptions(at)
    for each track in [c, c.other]
        if track.wanted <> invalid and not c.long and track.since.totalMilliseconds() >= m.look.durations.subtitlePatience
            c.long = true
            paintWait()
        end if
    end for
end sub

sub showCaptions(at as double)
    c = m.captions
    c.timer.control = "stop"
    c.at = at
    c.clock.mark()
    c.following = invalid
    after = invalid
    shown = []
    for each track in [c, c.other]
        lines = []
        if track.cues <> invalid and m.controls.line.place = invalid then lines = linesAt(track.cues, at + c.moved)
        shown.push(lines)
        if track.cues = invalid then continue for
        change = changeAfter(track.cues, at + c.moved)
        if change <> invalid and (after = invalid or change < after) then after = change
    end for
    drawCaptions(shown[0], shown[1])
    if after = invalid or m.video.state <> "playing" or m.controls.jump <> invalid then return
    after -= c.moved
    if after - m.position >= 1 then return
    c.following = after
    c.timer.duration = after - at
    if after - at < .01 then c.timer.duration = .01
    c.timer.control = "start"
end sub

sub turnCaption()
    if m.captions <> invalid and m.captions.following <> invalid then showCaptions(m.captions.following)
end sub

' Above whatever else is at the bottom, and beside a menu.
sub drawCaptions(lines as object, others as object)
    c = m.captions
    bar = m.controls
    s = m.s
    room = {bottom:0, beside:m.menu <> invalid}
    if bar.root.visible then room.bottom = s.controlsHeight
    if offerShown() and bar.offer.kind <> "skip"
        if room.bottom = 0 then room.bottom = s.gutter
        room.bottom += bar.card.height
    end if
    key = ""
    for each line in lines
        key += line.toStr() + ","
    end for
    for each line in others
        key += "+" + line.toStr()
    end for
    if key <> "" then key += room.bottom.toStr() + room.beside.toStr()
    if key = c.key then return
    c.key = key
    if c.group.getChildCount() > 0 then c.group.removeChildrenIndex(c.group.getChildCount(), 0)
    if key = "" then return
    said = {main:[], top:[]}
    if lines.count() > 0 then said = wordsAt(c.cues, lines)
    if others.count() > 0
        second = wordsAt(c.other.cues, others)
        said.second = joinWords([second.main, second.top])
    end if
    drawSubtitles(c.group, said, subtitleLook(m.current, m.look), room)
end sub

' What was already on screen moves when something comes or goes around it.
sub moveCaptions()
    c = m.captions
    if c = invalid then return
    showCaptions(captionTime())
end sub

' How far the words are. While the picture stands still, no time passes for them.
function captionTime() as double
    c = m.captions
    if not c.runs then return c.at
    return c.at + c.clock.totalMilliseconds() / 1000
end function

sub runCaptions(runs as boolean)
    c = m.captions
    if c = invalid or c.runs = runs then return
    c.at = captionTime()
    c.clock.mark()
    c.runs = runs
    if not runs then c.timer.control = "stop"
end sub

' That they are on their way stands above the controls and comes and goes with them.
sub paintWait()
    c = m.captions
    bar = m.controls
    if c = invalid or bar = invalid then return
    if c.note = invalid
        if not c.long then return
        style = m.t.small
        c.note = label(bar.root, m.words.player_subtitles_wait, m.s.gutter, bar.top - m.s.noteGap - style.height * style.fontSize, m.s.titleWidth, style)
        c.note.color = m.c.text
    end if
    c.note.visible = c.long
end sub
