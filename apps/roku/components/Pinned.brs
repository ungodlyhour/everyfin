' What somebody has put on Home comes after the other rows, so that it never holds those up. These answers count on every page.
sub fetchPinned()
    rows = pinnedRows(m.current)
    before = m.pins
    m.pins = {rows:rows, answers:{}, missing:[], serial:1}
    if before <> invalid and before.user = m.user
        m.pins.serial = before.serial + 1
        m.pins.sections = before.sections
        for each row in rows
            if before.answers[row.id] <> invalid then m.pins.answers[row.id] = before.answers[row.id]
        end for
    end if
    m.pins.user = m.user
    if rows.count() = 0 then return
    ask("pinSections", "/DisplayPreferences/usersettings?userId=" + m.user + "&client=emby", invalid, m.pins.serial * 100)
    for i = 0 to rows.count() - 1
        ' Asked for what is in something that was deleted, the server answers with everything it has.
        if m.pins.answers[rows[i].id] = invalid or not staysPinned(rows[i]) then askPin(i)
    end for
end sub

sub askPin(index as integer)
    ask("pin", "/Items/" + m.pins.rows[index].id + "?userId=" + m.user, invalid, m.pins.serial * 100 + index)
end sub

' Only those that did not come. What is on its way still counts.
sub askPinsAgain()
    missing = m.pins.missing
    m.pins.missing = []
    for each index in missing
        askPin(index)
    end for
end sub

sub pinReply(reply as object, ok as boolean)
    if m.pins = invalid or m.pins.user <> m.user or int(reply.index / 100) <> m.pins.serial then return
    row = m.pins.rows[reply.index mod 100]
    if reply.kind = "pinSections"
        if ok then m.pins.sections = reply.data
    else if row = invalid
        return
    else if reply.kind = "pin"
        if ok
            if usableText(reply.data.name) and reply.data.name <> row.name
                row.name = reply.data.name
                rows = pinnedRows(m.current)
                at = pinAt(rows, row.id)
                if at >= 0 then rows[at].name = row.name
                savePinned(rows)
            end if
            ask("pinned", pinnedPath(row, m.user), invalid, reply.index)
        else if reply.status = 404
            m.pins.answers.delete(row.id)
            savePinned(unpinned(pinnedRows(m.current), row.id))
        else
            pinLost(reply)
        end if
        return
    else if ok
        m.pins.answers[row.id] = itemsOf(reply.data)
    else
        pinLost(reply)
        return
    end if
    placePinned()
end sub

sub pinLost(reply as object)
    if isAway(reply.status) then m.pins.missing.push(reply.index mod 100)
    tryLater(reply.status)
end sub

' The rows of the server with those that somebody has put there, and the suggestions below all others.
function withOwnRows(rows as object) as object
    result = withPinned(rows, pinnedRows(m.current), m.pins.answers, m.pins.sections)
    if setting(m.current,"home_suggestions") = "on" and m.suggested <> invalid and m.suggested.user = m.user then result.append(m.suggested.rows)
    return result
end function

sub placePinned()
    if m.pins = invalid or m.rows = invalid or m.rows.count() = 0 then return
    rows = withOwnRows(m.rows)
    m.row = keepSelection(m.rows, m.row, rows)
    m.rows = rows
    if m.pageName <> "home" then return
    bindAgain(m.shelves)
    refreshHome()
end sub

sub savePinned(rows as object)
    saveChoice("pinned_rows", formatJson(rows))
end sub

sub togglePin(item as object)
    rows = pinnedRows(m.current)
    if pinAt(rows, item.id) >= 0
        savePinned(unpinned(rows, item.id))
        placePinned()
        return
    end if
    savePinned(pinned(rows, item))
    fetchPinned()
    tellInPanel(item.name, [m.words.home_pinned])
end sub

' From the settings: under another row, or away.
sub movePinned(id as string, under as dynamic)
    rows = pinnedRows(m.current)
    if getInterface(under, "ifString") <> invalid
        savePinned(unpinned(rows, id))
    else
        savePinned(movedPin(rows, id, under))
    end if
    placePinned()
end sub
