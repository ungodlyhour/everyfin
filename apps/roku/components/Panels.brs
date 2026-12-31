' A panel whose choices take a request, as LoadView in one: the fins until they are there, or what went wrong and a button to try
' again. The answer comes with the number of the menu, unless the request has one of its own.
sub loadMenu(title as string, request as object)
    openMenu(title, [])
    m.menu.request = request
    requestMenu()
end sub

sub requestMenu()
    menu = m.menu
    s = m.s
    clearMenu()
    menu.fins = newFins(menu.root, s.canvas.w - (s.channelPanel + s.fins) / 2, menu.top + (menuRoom() - s.fins) / 2, "fins", "colours")
    askForMenu()
end sub

' It says that the server is away until there is an answer.
sub askMenuAgain()
    menu = m.menu
    if menu.said <> invalid and menu.request <> invalid and menu.away = true then askForMenu()
end sub

sub askForMenu()
    menu = m.menu
    if menu.asking = true then return
    menu.asking = true
    index = menu.request.index
    if index = invalid then index = menu.serial
    ask(menu.request.kind, menu.request.path, invalid, index)
end sub

' How much of its height is below the title.
function menuRoom() as float
    return m.s.canvas.h - m.s.panelInset - m.menu.top
end function

sub clearMenu()
    menu = m.menu
    if menu.fins <> invalid then stopFins(menu.fins)
    menu.fins = invalid
    if menu.said <> invalid then menu.root.removeChild(menu.said.root)
    menu.said = invalid
end sub

sub fillMenu(choices as object, selected = -1 as integer)
    clearMenu()
    menu = m.menu
    menu.choices = choices
    menu.selected = selected
    menu.index = intAtLeast(selected, 0)
    paintMenu()
end sub

sub sayInMenu(message as string, sign = "" as string, actions = [] as object)
    clearMenu()
    s = m.s
    x = s.canvas.w - s.channelPanel + s.panelInset
    m.menu.said = drawMessage(m.menu.root, {x:x, y:m.menu.top, w:s.panelRow, h:menuRoom()}, message, sign, actions)
    paintButtons(m.menu.said.buttons, 0)
end sub

sub menuFailed(status as integer)
    menu = m.menu
    known = menu.said <> invalid and menu.away = true and isAway(status)
    menu.asking = false
    menu.away = isAway(status)
    tryLater(status)
    if not known then sayInMenu(loadWords(status, m.words), "error", failureActions(status))
end sub

function failureActions(status as integer) as object
    actions = [{key:"again", label:m.words.try_again}]
    if isOdd(status) then actions.push({key:"report", label:m.words.report_send})
    return actions
end function

' In place of what a part of a page should have shown.
function sayFailure(parent as object, room as object, status as integer) as object
    return drawMessage(parent, room, loadWords(status, m.words), "error", failureActions(status))
end function

' Moves among the buttons of a message, and says which one was pressed.
function saidKey(said as object, key as string) as string
    if key = "left" and said.index > 0 then said.index--
    if key = "right" and said.index + 1 < said.buttons.count() then said.index++
    paintButtons(said.buttons, said.index)
    if key = "OK" then return said.buttons[said.index].key
    return ""
end function

sub askForReport()
    ask("software", "/System/Info/Public")
end sub

' Whether it was for a panel without choices. Where Back leads is for whoever has opened it.
function emptyMenuKey(key as string) as boolean
    said = m.menu.said
    if key = "back" or (said = invalid and m.menu.fins = invalid) then return false
    if said = invalid or said.buttons.count() = 0 then return true
    chosen = saidKey(said, key)
    if chosen = "again" then requestMenu()
    if chosen = "report" then askForReport()
    return true
end function
