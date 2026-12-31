' Where somebody new begins: on which server. As ConnectScreen in the client, and it looks for those at home while it is there.
sub showServers(message = "" as string)
    if m.choose = invalid then m.choose = {index:0, found:[], serial:0}
    m.choose.message = message
    m.choose.connecting = false
    m.choose.moved = false
    lookForServers()
    drawServers()
end sub

sub lookForServers()
    m.choose.serial++
    m.choose.looking = true
    m.top.request = {kind:"look", turn:m.turn, index:m.choose.serial}
end sub

sub drawServers()
    newPage("servers")
    s = m.s
    x = (s.canvas.w - s.serverRow) / 2
    y = s.serversTop
    label(m.page, m.words.connect_title, x, y - s.smallGap, s.serverRow, m.t.display)
    y += m.t.display.height * m.t.display.fontSize + s.serversGap
    m.choose.status = label(m.page, "", x, y, s.serverRow, m.t.body)
    y += s.serverStatus + s.serverSpace
    m.choose.list = newOptions(m.page, x, y, "serverRow", s.serverRow, s.optionHeight)
    paintServers()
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
    if key = "back"
        m.turn++
        if m.people.count() > 0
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
        if row.key = "typed" then addressPage() else connectTo(row.address)
    end if
    return true
end function

sub connectTo(address as string)
    m.address = address
    m.turn++
    m.candidates = addressCandidates(address)
    m.probes = {}
    m.servers = {}
    m.serverIds = {}
    m.problem = m.words.connect_error_unreachable
    if m.candidates.count() = 0
        connectFailed(m.words.connect_error_invalid_address)
        return
    end if
    if m.pageName = "servers"
        m.choose.connecting = true
        paintServers()
    else
        waiting()
    end if
    for i = 0 to m.candidates.count() - 1
        ask("probe", "/System/Info/Public", invalid, i)
    end for
end sub

' Whoever has typed an address stays with it.
sub connectFailed(message as string)
    if m.pageName = "servers"
        m.choose.connecting = false
        m.choose.message = message
        paintServers()
    else
        addressPage(message)
    end if
end sub

sub chooseServer(reply as object)
    data = reply.data
    problem = serverProblem(reply.status, data, m.words)
    if problem = ""
        m.servers[reply.index.toStr()] = data.serverName
        m.serverIds[reply.index.toStr()] = data.id
    else if problem <> m.words.connect_error_unreachable
        m.problem = problem
    end if
    m.probes[reply.index.toStr()] = problem = ""
    for i = 0 to m.candidates.count() - 1
        answer = m.probes[i.toStr()]
        if answer = invalid then return
        if answer
            m.turn++
            m.server = m.candidates[i]
            m.serverName = m.servers[i.toStr()]
            m.serverId = m.serverIds[i.toStr()]
            startDoor()
            return
        end if
    end for
    connectFailed(m.problem)
end sub
