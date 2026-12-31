' The suggestions on Home come once the rest is there, and stay the same for the day: HomeSuggestions in packages/core. These
' answers count on every page.
sub fetchSuggested()
    if setting(m.current, "home_suggestions") <> "on"
        m.suggested = invalid
        return
    end if
    ' Which libraries have a part in them is in the profile. It comes later at first.
    if m.configuration = invalid then return
    leftOut = leftOutOfHome(m.configuration)
    basis = suggestionBasis(CreateObject("roDateTime").asSeconds(), m.libraries, leftOut)
    advice = m.suggested
    if advice = invalid or advice.user <> m.user then advice = {user:m.user, rows:[], parts:[], waiting:0}
    m.suggested = advice
    if advice.basis = basis and advice.waiting > 0 then return
    ' Goes on from one person to the next, whose answers must not be taken for each other's.
    if m.adviceSerial = invalid then m.adviceSerial = 0
    m.adviceSerial++
    advice.serial = m.adviceSerial
    advice.lost = false
    if advice.basis <> basis
        advice.basis = basis
        advice.leftOut = leftOut
        advice.chosen = invalid
        before = m.boot.suggested
        if isMap(before) and before.user = m.user and before.basis = basis then advice.chosen = before.chosen
    end if
    if advice.chosen <> invalid
        loadSuggested()
        return
    end if
    advice.parts = []
    advice.known = {}
    advice.failed = false
    advice.isAlike = false
    advice.waiting = 0
    askAdvice([{kind:"views", path:"/UserViews?includeHidden=true&userId=" + m.user}])
end sub

sub askAdvice(parts as object)
    advice = m.suggested
    for each part in parts
        advice.waiting++
        ask("advice", part.path, invalid, advice.serial * 100 + advice.parts.count())
        advice.parts.push(part)
    end for
end sub

sub loadSuggested()
    advice = m.suggested
    advice.waiting = 0
    if advice.chosen.count() = 0
        advice.rows = []
        placePinned()
        return
    end if
    advice.waiting = 1
    ask("suggested", suggestedPath(advice.chosen, m.user), invalid, advice.serial * 100)
end sub

sub adviceReply(reply as object, ok as boolean)
    advice = m.suggested
    if advice = invalid or advice.user <> m.user or int(reply.index / 100) <> advice.serial then return
    advice.waiting--
    if isAway(reply.status) then advice.lost = true
    tryLater(reply.status)
    if reply.kind = "suggested"
        if not ok then return
        advice.rows = suggestedRows(advice.chosen, reply.data)
        placePinned()
        return
    end if
    part = advice.parts[reply.index mod 100]
    if part = invalid then return
    part.rows = []
    part.last = []
    if not ok
        advice.failed = true
    else if part.kind = "views"
        askAdvice(suggestionParts(reply.data, advice.leftOut, m.user))
    else if part.kind = "advice"
        part.rows = adviceRows(reply.data, m.words)
    else if part.kind = "watched"
        found = lastSeries(reply.data)
        part.last = found.last
        advice.known.append(found.known)
    else if part.kind = "others"
        for each series in itemsOf(reply.data)
            advice.known[series.id] = true
        end for
    else
        part.rows = [titleRow("like", part.title, "poster", shelfCards("like", reply.data))]
    end if
    if advice.waiting > 0 then return
    if not advice.isAlike and not advice.failed
        advice.isAlike = true
        askAdvice(similarParts(advice.parts, m.user, m.words))
        if advice.waiting > 0 then return
    end if
    parts = advice.parts
    advice.parts = []
    if advice.failed
        ' The next time may do better.
        advice.basis = invalid
        return
    end if
    advice.chosen = chosenSuggestions(parts, advice.known)
    ' Somebody new has nothing to base any on until they watch something, which can be today.
    if advice.chosen.count() > 0
        m.boot.suggested = {user:m.user, basis:advice.basis, chosen:advice.chosen}
        m.top.request = {kind:"keepSuggested", suggested:m.boot.suggested}
    end if
    loadSuggested()
end sub
