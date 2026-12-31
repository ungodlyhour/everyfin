' What went wrong and what can be done about it, in the middle of the screen: ErrorPanel in load_view.dart. "odd" is for what
' nobody expected, where a report may help. "video" is for one that cannot be played.
sub trouble(message as string, more = {} as object)
    '@trial trialError(m.pageName)
    newPage("error")
    s = m.s
    actions = [{key:"again", label:m.words.try_again}]
    if more.video = true and m.converts <> false then actions.push({key:"way", label:m.words.play_another_way})
    if more.odd = true and m.token <> "" and m.change = invalid then actions.push({key:"report", label:m.words.report_send})
    if m.change = invalid and m.grid = invalid and canForget(m.token, m.item, m.rows) then actions.push({key:"people", label:m.words.switch_person})
    line = m.t.heading.fontSize * m.t.heading.height
    y = (s.canvas.h - s.errorSign - line - s.buttonHeight - 2 * s.errorGap) / 2
    centred(chr(m.icons.error), y, m.t.error)
    y += s.errorSign + s.errorGap
    centred(message, y, m.t.heading)
    y += line + s.errorGap
    row = place(m.page, "Group", 0, y)
    x = 0
    m.trouble = {buttons:[], index:0, message:message}
    for each action in actions
        b = actionButton(row, action, x, 0)
        m.trouble.buttons.push(b)
        x += b.width + s.actionSpace
    end for
    row.translation = [int((s.canvas.w - x + s.actionSpace) / 2 * m.scale + .5), int(y * m.scale + .5)]
    paintTrouble()
end sub

' What the server says to a page.
sub pageFailed(status as integer)
    trouble(loadWords(status, m.words), {odd:isOdd(status)})
end sub

sub paintTrouble()
    for i = 0 to m.trouble.buttons.count() - 1
        focusAction(m.trouble.buttons[i], i = m.trouble.index)
    end for
end sub

' Whether it used the key.
function troubleKey(key as string) as boolean
    if m.menu <> invalid then return menuKey(key)
    page = m.trouble
    if key = "left" and page.index > 0
        page.index--
    else if key = "right" and page.index + 1 < page.buttons.count()
        page.index++
    else if key = "OK"
        chosen = page.buttons[page.index].key
        if chosen = "way"
            rows = deliveryChoices({}, m.words)
            lit = 0
            if m.way <> invalid then lit = placeIn(rows, m.way)
            openMenu(m.words.how_played, rows, lit)
        else if chosen = "report"
            ask("software", "/System/Info/Public")
        else if chosen = "people"
            showPeople()
        else
            tryAgain()
        end if
        return true
    else
        return false
    end if
    paintTrouble()
    return true
end function

sub tryAgain()
    if m.playItem <> invalid
        ' What was wrong may have gone by.
        chooseWay(m.way)
        m.turn++
        waiting()
        if m.opening <> invalid then askIntros()
        if waitsForLine() then m.awaiting = m.turn else askStream()
    else if m.retry <> invalid
        m.turn++
        waiting()
        ask(m.retry.kind, m.retry.path, m.retry.body)
    else if m.token = ""
        signIn()
    else if m.item <> invalid
        returnToTitle()
    else
        loadHome()
    end if
end sub

' The video that did not come, in another way and from the same place.
sub tryWay(way as string)
    chooseWay(way)
    tryAgain()
end sub
