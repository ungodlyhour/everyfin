' A channel or a running recording that does not come, told in the middle of the picture: Cover in player_screen.dart. Of a channel
' the strip stays below it, so that whoever goes from one to the next sees which it was.
sub stationFailed(problem as string)
    p = m.tv.player
    s = m.s
    settleStation()
    if m.tv.list = invalid and itemsOf(m.tv.pages).count() = 0
        ' It has to be answered first.
        closeMenu()
        closeNumber()
        closeSide()
    end if
    p.error = true
    p.active = false
    p.button = -1
    height = s.canvas.h
    if p.recording = invalid then height -= s.liveControlsHeight
    said = channelMessage(problem, {growing:p.recording <> invalid, converts:m.converts}, m.words)
    p.failure = drawMessage(p.bar.root, {x:s.gutter, y:0, w:s.canvas.w - 2 * s.gutter, h:height}, said.text, "error", said.actions)
    showStrip()
end sub

' Something else comes, or the same once more.
sub settleStation()
    p = m.tv.player
    endSilence()
    if p.failure <> invalid then p.bar.root.removeChild(p.failure.root)
    p.failure = invalid
    p.error = false
    p.message = ""
end sub

' That nothing comes yet, while the server is asked again: _onNotice in player_screen.dart. It goes as soon as that is over.
sub tellSilence()
    notify(m.words.player_notice_channel_silent)
    m.noticeAbout = "silence"
end sub

sub endSilence()
    if m.noticeAbout = "silence" then endNotice()
end sub

' Whether it used the key. Those that lead to another channel or away from this one do so here as well.
function failureKey(key as string) as boolean
    failure = m.tv.player.failure
    if failure = invalid then return false
    if key <> "left" and key <> "right" and key <> "OK" then return key = "rewind" or key = "fastforward" or key = "replay"
    chosen = saidKey(failure, key)
    if chosen = "again" then tuneAgain()
    if chosen = "way" then openMore("delivery")
    if chosen = "report" then askForReport()
    updateStrip()
    return true
end function

' Without its picture a channel has no buttons and no clock, and its line runs from the beginning of the programme to the end.
' Of a recording nothing is left. Whether there is no more to paint.
function paintFailure(programme as dynamic) as boolean
    p = m.tv.player
    bar = p.bar
    s = m.s
    failed = p.failure <> invalid
    bar.body.visible = not failed or p.recording = invalid
    for each node in [bar.sign, bar.base, bar.fill, bar.row]
        node.visible = not failed
    end for
    bar.plain.root.visible = failed and programme <> invalid
    before = s.gutter
    if not failed then before += s.buttonHeight
    bar.before.translation = [before * m.scale, bar.before.translation[1]]
    if not failed then return false

    lit = p.failure.index
    if m.menu <> invalid or not stationAlone() then lit = -1
    paintButtons(p.failure.buttons, lit)
    bar.available.visible = false
    bar.dot.visible = false
    writeClock(bar, "")
    bar.before.text = ""
    bar.after.text = ""
    bar.after.color = m.c.text
    if programme = invalid then return true
    bar.before.text = slotTime(programme.first)
    bar.after.text = slotTime(programme.last)
    x = s.gutter + textWidth(bar.before.text, m.t.label) + s.plainLineGap
    track = {x:x, y:bar.middle, width:s.canvas.w - s.gutter - textWidth(bar.after.text, m.t.label) - s.plainLineGap - x}
    paintRail(bar.plain, track, "plainLine", (m.tv.now - programme.first) / (programme.last - programme.first))
    return true
end function
