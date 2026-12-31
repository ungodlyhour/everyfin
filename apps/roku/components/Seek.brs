' Where the server of whoever is watching answers now, as find_server.dart in the client. Routers hand out new addresses, so
' everybody on it moves along once somebody agrees. Anything on the network can say that it is this server, so no sign-in goes
' there before.
sub seekServer()
    person = m.current
    m.trouble.asking = false
    m.seek = {id:person.serverId, name:serverName(person.serverName,person.server), address:person.server}
    lookThere()
end sub

' Another server may be where this one was.
sub lookThere()
    m.seek.part = "known"
    m.turn++
    lookLater()
    holdPage(seekWords(m.words.server_looking))
    m.menu.seeks = true
    probeFor(m.seek.address)
end sub

function seekWords(text as string, facts = {} as object) as string
    known = {server:m.seek.name, address:m.seek.address}
    known.append(facts)
    text = onThisTv(text,m.words)
    for each fact in known
        text = text.replace("{" + fact + "}",known[fact])
    end for
    return text
end function

' Whether there is anybody to ask.
function probeFor(address as string) as boolean
    beginProbes(address)
    for i = 0 to m.candidates.count() - 1
        m.top.request = {kind:"seek", turn:m.turn, index:i, url:m.candidates[i] + "/System/Info/Public", auth:authorization("")}
    end for
    return m.candidates.count() > 0
end function

sub seekReply(reply as object)
    seek = m.seek
    if seek = invalid then return
    result = probeResult(reply)
    if result = invalid then return
    server = result.server
    if seek.part = "typed"
        typedReply(result)
    else if server = invalid or (seek.part = "nearby" and (server.id <> seek.id or server.address = seek.address))
        seek.asks = false
        if seek.part = "known"
            lookNearby()
        else if seek.looked = true
            sayNobody()
        end if
    else if server.id <> seek.id
        offerServer(server,m.words.server_replaced,m.words.server_replaced_detail,m.words.server_replaced_use,"replaced")
    else if server.address <> seek.address
        offerServer(server,m.words.server_moved,m.words.server_moved_detail,m.words.server_moved_use,"moved")
    else
        moveTo(server.address)
    end if
end sub

sub lookNearby()
    m.turn++
    m.seek.append({part:"nearby", asks:false, looked:false})
    m.top.request = {kind:"look", turn:m.turn, index:m.turn}
end sub

sub nearbyReply(reply as object)
    seek = m.seek
    if seek = invalid or reply.index <> m.turn then return
    if reply.kind = "looked"
        seek.looked = true
        if not seek.asks then sayNobody()
    else if reply.data.id = seek.id and not seek.asks
        seek.asks = probeFor(reply.data.address)
    end if
end sub

sub offerServer(server as object, title as string, detail as string, use as string, action as string)
    m.seek.server = server
    detail = detail.replace("{other}",serverName(server.name,server.address))
    if action = "moved" then detail = detail.replace("{address}",server.address)
    askSought(seekWords(title),seekWords(detail),[use,m.words.cancel],action)
end sub

sub sayNobody()
    askSought(seekWords(m.words.server_silent),seekWords(m.words.server_silent_detail),[m.words.try_again,m.words.server_change_address,m.words.cancel],"silent")
end sub

' What else is on its way comes too late.
sub askSought(title as string, detail as string, answers as object, action as string)
    endSeek()
    askQuestion(title,detail,answers,action)
    m.menu.seeks = true
end sub

sub endSeek()
    m.turn++
    m.top.request = {kind:"lookEnd"}
    endHold()
end sub

function seekKey(key as string) as boolean
    menu = m.menu
    if key = "back"
        ' One that somebody has typed answers soon.
        if menu.answers = invalid and m.seek.part = "typed" then return true
        endSeek()
        m.seek = invalid
        return true
    end if
    if menu.answers = invalid or questionKey(key) then return true
    closeMenu()
    if menu.action = "silent" and menu.index = 0
        lookThere()
    else if menu.action = "silent" and menu.index = 1
        askWhere(m.seek.address,"")
    else if menu.action = "moved" and menu.index = 0
        moveTo(m.seek.server.address)
    else if menu.action = "replaced" and menu.index = 0
        address = m.seek.server.address
        m.seek = invalid
        addPerson()
        connectTo(address)
    else
        m.seek = invalid
    end if
    return true
end function

' Until the same server answers there.
sub askWhere(address as string, problem as string)
    m.seek.part = "typed"
    askFor({key:"where", title:m.words.server_address, detail:problem, text:address, shortcuts:addressShortcuts()})
end sub

sub whereTyped(address as string)
    m.turn++
    m.seek.typed = address
    if not probeFor(address)
        askWhere(address,m.words.connect_error_invalid_address)
        return
    end if
    holdPage("")
    m.menu.seeks = true
end sub

sub typedReply(result as object)
    ' Somebody may type again before the other addresses have answered.
    m.turn++
    endHold()
    server = result.server
    if server = invalid
        askWhere(m.seek.typed,result.problem)
    else if server.id <> m.seek.id
        askWhere(m.seek.typed,seekWords(m.words.server_not_this_one,{other:serverName(server.name,server.address)}))
    else
        moveTo(server.address)
    end if
end sub

' Nobody knows the address, so Home still lacks everything.
sub whereLeft()
    m.seek = invalid
    pageFailed(0)
    for i = 0 to m.trouble.buttons.count() - 1
        if m.trouble.buttons[i].key = "find" then m.trouble.index = i
    end for
    paintTrouble()
end sub

sub moveTo(address as string)
    seek = m.seek
    endSeek()
    m.seek = invalid
    if address <> seek.address
        m.server = address
        m.address = address
        m.current.server = address
        movePeople(seek.id,seek.address,address)
    end if
    tryAgain()
end sub
