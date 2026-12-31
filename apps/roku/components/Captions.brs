' The subtitles that are on, drawn by the app as everywhere: video_subtitles.dart and subtitle_view.dart in the client, and what
' playback.dart does to have each line there on time. What cannot be written the server draws into the picture.
sub openCaptions()
    m.captions = {group:m.page.createChild("Group"), timer:m.page.createChild("Timer"), clock:CreateObject("roTimespan"), at:m.position, runs:false, key:"", moved:0}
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
    c.cues = invalid
    c.wanted = invalid
    c.long = false
    paintWait()
    if m.plan.shown >= 0 and not isDrawn(m.plan.file, m.plan.shown, m.decoders.drawn)
        c.wanted = m.plan.shown
        c.since = CreateObject("roTimespan")
        askCaptions()
    end if
    followCaptions(m.position)
end sub

sub askCaptions()
    m.captions.asked = CreateObject("roTimespan")
    ask("captions", "/Videos/" + m.playItem.id + "/" + m.plan.source + "/Subtitles/" + m.captions.wanted.toStr() + "/0/Stream.js", invalid, m.captions.wanted)
end sub

' The first time, the server reads the whole file for them, which can take longer than anything waits for an answer.
sub captionsReply(ok as boolean, data as dynamic, index as dynamic)
    c = m.captions
    if c = invalid or c.wanted = invalid or c.wanted <> index then return
    if not ok
        if c.asked.totalSeconds() >= 20 and c.since.totalSeconds() < 1500
            askCaptions()
        else
            c.wanted = invalid
            c.long = false
            notify(m.words.player_notice_subtitles)
            paintWait()
        end if
        return
    end if
    c.wanted = invalid
    c.long = false
    c.cues = data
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
    if c.wanted <> invalid and not c.long and c.since.totalMilliseconds() >= m.look.durations.subtitlePatience
        c.long = true
        paintWait()
    end if
end sub

sub showCaptions(at as double)
    c = m.captions
    c.timer.control = "stop"
    c.at = at
    c.clock.mark()
    c.following = invalid
    lines = []
    if c.cues <> invalid and m.controls.line.place = invalid then lines = linesAt(c.cues, at + c.moved)
    drawCaptions(lines)
    if c.cues = invalid or m.video.state <> "playing" or m.controls.jump <> invalid then return
    after = changeAfter(c.cues, at + c.moved)
    if after = invalid then return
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
sub drawCaptions(lines as object)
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
    if key <> "" then key += room.bottom.toStr() + room.beside.toStr()
    if key = c.key then return
    c.key = key
    if c.group.getChildCount() > 0 then c.group.removeChildrenIndex(c.group.getChildCount(), 0)
    if key <> "" then drawSubtitles(c.group, wordsAt(c.cues, lines), subtitleLook(m.current, m.look), room)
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
