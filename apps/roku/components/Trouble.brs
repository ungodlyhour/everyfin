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
    m.trouble = drawMessage(m.page, {x:s.gutter, y:0, w:s.canvas.w - 2 * s.gutter, h:s.canvas.h}, message, "error", actions)
    paintTrouble()
end sub

' A few words in the middle of a room, below a sign and above what can be done about it: MessagePanel in the client.
function drawMessage(parent as object, room as object, message as string, sign as string, actions as object) as object
    s = m.s
    root = place(parent, "Group", room.x, room.y)
    nodes = []
    said = {root:root, buttons:[], index:0, message:message}
    y = 0
    if sign <> ""
        nodes.push(label(root, chr(m.icons[sign]), 0, y, room.w, m.t.error))
        y += s.errorSign + s.errorGap
    end if
    for each line in storyLines(message, room.w, 6, m.t.heading)
        nodes.push(label(root, line, 0, y, room.w, m.t.heading))
        y += m.t.heading.fontSize * m.t.heading.height
    end for
    for each node in nodes
        node.horizAlign = "center"
    end for
    if actions.count() > 0
        y += s.errorGap
        row = place(root, "Group", 0, y)
        x = 0
        for each action in actions
            b = actionButton(row, action, x, 0)
            said.buttons.push(b)
            x += b.width + s.actionSpace
        end for
        row.translation = [int((room.w - x + s.actionSpace) / 2 * m.scale + .5), int(y * m.scale + .5)]
        y += s.buttonHeight
    end if
    root.translation = [root.translation[0], int((room.y + (room.h - y) / 2) * m.scale + .5)]
    return said
end function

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
