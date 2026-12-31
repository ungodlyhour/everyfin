' Where somebody new begins: on which server. As ConnectScreen in the client, and it looks for those at home while it is there.
sub showServers(message = "" as string)
    if m.choose = invalid then m.choose = {index:0, found:[], serial:0, letters:0}
    m.choose.message = message
    m.choose.connecting = false
    m.choose.moved = false
    m.entry = invalid
    lookForServers()
    m.choose.byPage = false
    waitForPhone()
    drawServers()
end sub

' Each letter of a phone takes a code of its own.
sub waitForPhone()
    m.choose.letters++
    m.choose.code = invalid
    m.choose.number = ""
    m.top.request = {kind:"letters", turn:m.turn, index:m.choose.letters, device:m.boot.device, again:m.choose.byPage = true}
    m.choose.byPage = false
end sub

sub lookForServers()
    m.choose.serial++
    m.choose.looking = true
    m.top.request = {kind:"look", turn:m.turn, index:m.choose.serial}
end sub

sub drawServers()
    newPage("servers")
    s = m.s
    row = "serverRow"
    x = (s.canvas.w - s.serverRow) / 2
    y = s.serversTop
    gap = s.serversGap
    ' Until it is known that no phone can come here, there is room for the code.
    if m.choose.code = invalid or m.choose.code <> ""
        row = "serverSide"
        x = s.entryLeft
        gap = s.entryTop
    end if
    label(m.page, m.words.connect_title, x, y - s.smallGap, s.serverRow, m.t.display)
    y += m.t.display.height * m.t.display.fontSize + gap
    if row = "serverSide"
        drawEntry(x, y)
        x = s.canvas.w - s.entryLeft - s.serverSide
    end if
    m.choose.status = label(m.page, "", x, y, s[row], m.t.body)
    y += s.serverStatus + s.serverSpace
    m.choose.list = newOptions(m.page, x, y, row, s[row], s.optionHeight)
    paintServers()
end sub

' With it a phone brings the server and the people.
sub drawEntry(x as float, y as float)
    s = m.s
    width = s.canvas.w - 2 * s.entryLeft - s.entrySpace - s.serverSide
    label(m.page, m.words.entry_title, x, y, width, m.t.heading)
    y += m.t.heading.fontSize * m.t.heading.height + s.entryGap
    if m.choose.code = invalid then return
    drawQr(m.page, x, y, "entryCode", m.choose.code)
    offset = s.entryCode + s.entryInset
    ' Of a phone that has read it. The code is still good for another one.
    if m.choose.number <> ""
        drawCode(m.choose.number, x + offset, y)
        advice = m.words.entry_compare
        if m.choose.isSure then advice = m.words.entry_go_on
        drawParagraphs(m.page, [advice], x + offset, y + m.t.code.fontSize * m.t.code.height + s.pairGap, width - offset, m.t.body, m.c.text)
        return
    end if
    help = m.words.entry_help
    if not m.choose.canMeet then help = m.words.entry_help_at_home
    drawParagraphs(m.page, [help.replace("{app}", "Everyfin")], x + offset, y, width - offset)
end sub

sub paintServers()
    c = m.choose
    before = invalid
    if c.rows <> invalid and c.moved then before = c.rows[c.index]
    c.rows = serverRows(m.people, c.found, m.words)
    ' What comes in above leaves the highlight on what somebody has chosen.
    if before <> invalid
        for i = 0 to c.rows.count() - 1
            if c.rows[i].name = before.name and c.rows[i].detail = before.detail then c.index = i
        end for
    else
        c.index = 0
    end if
    c.status.color = m.c.textMuted
    c.status.height = m.s.serverStatus * m.scale
    c.status.text = ""
    if c.connecting
        c.status.text = m.words.connecting + "…"
    else if c.message <> ""
        c.status.text = c.message
        c.status.color = m.c.accent
        c.status.height = m.t.body.fontSize * m.t.body.height * m.scale
    else if c.looking
        if c.found.count() = 0 then c.status.text = m.words.connect_searching + "…"
    else if c.found.count() = 0
        c.status.text = m.words.connect_none_found
    end if
    paintOptions(c.list, c.rows, c.index)
    isBusy = c.connecting or (c.message = "" and c.looking)
    if not isBusy
        endFins()
    else if m.fins = invalid
        drawFins(c.status, 0, (m.s.serverStatus - m.s.statusFins) / 2, "statusFins")
    end if
    if isBusy
        offset = 0
        if c.status.text <> "" then offset = textWidth(c.status.text, m.t.body)
        m.fins.root.translation = [(offset + m.s.statusGap) * m.scale, m.fins.root.translation[1]]
    end if
end sub

sub neighbourReply(reply as object)
    c = m.choose
    if m.pageName <> "servers" or c = invalid or reply.index <> c.serial then return
    if reply.kind = "neighbour"
        for each server in c.found
            if server.id = reply.data.id then return
        end for
        c.found.push(reply.data)
    else
        c.looking = false
        ' A server or the network may still be on its way.
        if c.found.count() = 0
            m.top.request = {kind:"look", turn:m.turn, index:c.serial}
        end if
    end if
    paintServers()
end sub

function serversKey(key as string) as boolean
    c = m.choose
    if m.menu <> invalid
        moveKey(key)
        return true
    end if
    ' What a phone has begun can only be left.
    if m.entry <> invalid and key <> "back" then return true
    if key = "back"
        if m.entry <> invalid then leaveGuests(m.entry.people,m.entry.asked <> invalid)
        m.entry = invalid
        m.turn++
        if m.cameFrom <> invalid
            stayHere()
        else if m.people.count() > 0
            showPeople()
        else
            m.top.request = {kind:"exit"}
        end if
    else if key = "up" or key = "down"
        by = 1
        if key = "up" then by = -1
        if c.index + by < 0 or c.index + by >= c.rows.count() then return true
        c.index += by
        c.moved = true
        paintOptions(c.list, c.rows, c.index)
    else if key = "OK"
        row = c.rows[c.index]
        c.moved = true
        if row.key = "typed"
            m.turn++
            askFor({key:"address", title:m.words.server_address, text:c.typed, shortcuts:addressShortcuts()})
        else
            c.byPage = false
            connectTo(row.address)
            if row.moved <> invalid then m.moved = row
        end if
    end if
    return true
end function

' A server that somebody here is on was heard at another address, and does not answer at the one that is known.
sub moveKey(key as string)
    if questionKey(key) and m.menu <> invalid then return
    menu = m.menu
    closeMenu()
    drawServers()
    if menu = invalid or menu.index <> 0 then return
    connectTo(menu.cell.moved)
    m.movedFrom = menu.cell
end sub

' Everybody on it moves along.
sub movePeople(serverId as string, before as string, address as string)
    for each person in m.people
        if person.serverId = serverId and person.server = before then person.server = address
    end for
    m.top.request = {kind:"preferences", turn:m.turn, people:m.people}
end sub

function addressShortcuts() as object
    return ["https://","192.168.",".com",".net",".org",":8096"]
end function

' What somebody types may mean several addresses. Whoever begins asks them all at once.
sub beginProbes(address as string)
    m.candidates = addressCandidates(address)
    m.probes = {}
    m.problem = m.words.connect_error_unreachable
end sub

' The server at the first address that has one, or else the problem, once enough of them have answered.
function probeResult(reply as object) as dynamic
    data = reply.data
    problem = serverProblem(reply.status, data, m.words)
    said = {}
    if problem = ""
        said.server = {address:m.candidates[reply.index], name:data.serverName, id:data.id}
    else if problem <> m.words.connect_error_unreachable
        m.problem = problem
    end if
    m.probes[reply.index.toStr()] = said
    for i = 0 to m.candidates.count() - 1
        said = m.probes[i.toStr()]
        if said = invalid or said.server <> invalid then return said
    end for
    return {problem:m.problem}
end function

sub connectTo(address as string)
    m.address = address
    m.moved = invalid
    m.movedFrom = invalid
    m.turn++
    beginProbes(address)
    if m.candidates.count() = 0
        connectFailed(m.words.connect_error_invalid_address)
        return
    end if
    m.choose.connecting = true
    m.choose.message = ""
    paintServers()
    for i = 0 to m.candidates.count() - 1
        ask("probe", "/System/Info/Public", invalid, i)
    end for
end sub

sub connectFailed(message as string)
    m.choose.connecting = false
    m.choose.message = message
    if m.choose.code = invalid then waitForPhone()
    drawServers()
    if m.moved = invalid then return
    title = m.words.server_moved.replace("{server}",m.moved.name)
    askQuestion(title,m.words.server_moved_detail.replace("{address}",m.moved.moved),[m.words.server_moved_use,m.words.cancel],"moved",m.moved)
    m.moved = invalid
end sub

sub chooseServer(reply as object)
    result = probeResult(reply)
    if result = invalid then return
    if result.server = invalid
        connectFailed(result.problem)
        return
    end if
    m.turn++
    m.server = result.server.address
    m.serverName = result.server.name
    m.serverId = result.server.id
    from = m.movedFrom
    m.movedFrom = invalid
    if from <> invalid and m.serverId = from.id then movePeople(from.id,from.address,m.server)
    startDoor()
end sub

sub letterReply(reply as object)
    c = m.choose
    if m.pageName <> "servers" or c = invalid or reply.index <> c.letters then return
    if reply.kind = "entryOutdated"
        notify(m.words.entry_outdated_phone.replace("{app}", "Everyfin"))
        return
    end if
    if reply.kind = "entryCode"
        c.code = reply.data.address
        c.canMeet = reply.data.canMeet
        ' Somebody stands before this with a phone, and has to read it.
        if reply.data.number <> "" then m.seen.mark()
        c.number = reply.data.number
        c.isSure = reply.data.isSure
        if m.menu = invalid then drawServers()
        return
    end if
    ' The code was good for that one letter.
    c.code = invalid
    c.number = ""
    closeMenu()
    m.moved = invalid
    m.movedFrom = invalid
    drawServers()
    if reply.data.address <> invalid
        c.typed = reply.data.address
        c.byPage = true
        connectTo(c.typed)
        return
    end if
    m.turn++
    m.candidates = reply.data.addresses
    m.entry = {word:reply.data, left:m.candidates.count(), approved:[], people:[]}
    c.connecting = true
    paintServers()
    for i = 0 to m.candidates.count() - 1
        ask("entryServer", "/System/Info/Public", invalid, i)
    end for
end sub

' As enterWithAnswer in the client: finds the server, then lets in everybody who was chosen on the phone.
sub entryReply(reply as object, ok as boolean)
    entry = m.entry
    if entry = invalid then return
    data = reply.data
    if reply.kind = "entryIn"
        if ok then entry.people.push(newAccount(data, m))
        if ok and reply.index = 0 then entry.watcher = entry.people[0]
        letNextIn()
        return
    end if
    entry.left--
    if reply.kind = "entryState"
        if ok and data.authenticated = true then entry.approved.push(reply.index)
        if entry.left = 0
            entry.approved.sort()
            entry.asked = 0
            letNextIn()
        end if
    else if ok and data.id = entry.word.serverId and serverProblem(reply.status, data, m.words) = ""
        ' What the other addresses say comes too late now.
        m.turn++
        m.server = m.candidates[reply.index]
        m.serverName = data.serverName
        m.serverId = data.id
        entry.left = entry.word.secrets.count()
        if entry.left = 0
            m.entry = invalid
            startDoor()
            return
        end if
        for i = 0 to entry.word.secrets.count() - 1
            ask("entryState", "/QuickConnect/Connect?secret=", invalid, i)
        end for
    else if entry.left = 0
        m.entry = invalid
        connectFailed(m.words.error_server_unreachable)
    end if
end sub

' One after the other, as the server keeps only the last sign-in of somebody who comes twice.
sub letNextIn()
    entry = m.entry
    if entry.asked < entry.approved.count()
        index = entry.approved[entry.asked]
        entry.asked++
        ask("entryIn", "/Users/AuthenticateWithQuickConnect", {Secret:entry.word.secrets[index]}, index)
        return
    end if
    m.entry = invalid
    if entry.people.count() = 0
        connectFailed(m.words.guests_none_in)
        return
    end if
    m.door = {proof:true}
    entry.isComplete = entry.watcher <> invalid and entry.people.count() = entry.approved.count()
    entry.word = invalid
    saveNext(entry)
end sub

sub saveNext(entry as object)
    account = entry.people.shift()
    if account <> invalid
        savePeople({account:account, login:true, entry:entry})
    else if entry.watcher = invalid
        showPeople()
        notify(m.words.sibling_watcher)
    else
        signedIn(m.people[personIndex(m.people, entry.watcher)])
        if not entry.isComplete then notify(m.words.guests_some_in)
    end if
end sub
