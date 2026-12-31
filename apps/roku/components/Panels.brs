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
    actions = [{key:"again", label:m.words.try_again}]
    if isOdd(status) then actions.push({key:"report", label:m.words.report_send})
    sayInMenu(loadWords(status, m.words), "error", actions)
end sub

' Whether it was for a panel without choices. Where Back leads is for whoever has opened it.
function emptyMenuKey(key as string) as boolean
    said = m.menu.said
    if key = "back" or (said = invalid and m.menu.fins = invalid) then return false
    if said = invalid or said.buttons.count() = 0 then return true
    if key = "left" and said.index > 0 then said.index--
    if key = "right" and said.index + 1 < said.buttons.count() then said.index++
    paintButtons(said.buttons, said.index)
    if key <> "OK" then return true
    if said.buttons[said.index].key = "again" then requestMenu() else ask("software", "/System/Info/Public")
    return true
end function
