' The tabs of a library that have rows in place of a list: suggestions, what is expected and genres.
' Those that are only renewed stay until all of the new ones are here.
sub askRows()
    g = m.grid
    if g.parts <> invalid or (g.changes <> invalid and g.changes.count() > 0) then return
    if g.rows <> invalid and g.stale <> true then return
    g.stale = false
    g.failed = 0
    g.lost = invalid
    g.parts = []
    g.waiting = 0
    addParts(rowParts(g.sections[g.section].key,g.view,m.user,m.words))
end sub

sub addParts(parts as object)
    g = m.grid
    for each part in parts
        g.waiting++
        ask("shelf",part.path,invalid,g.parts.count())
        g.parts.push(part)
    end for
end sub

' Only the rows that did not come, while the others stay.
sub askRowsAgain(g as object)
    if g.rows = invalid or g.parts <> invalid then return
    if g.lost <> invalid
        g.parts = g.lost
        g.waiting = 0
        for i = 0 to g.parts.count()-1
            part = g.parts[i]
            if part.status = invalid or not isAway(part.status) then continue for
            g.waiting++
            ask("shelf",part.path,invalid,i)
        end for
    end if
    for i = 0 to g.rows.count()-1
        if g.rows[i].lost <> true then continue for
        g.rows[i].lost = false
        ask("genreRow",g.rows[i].path,invalid,i)
    end for
end sub

sub partReply(reply as object, ok as boolean)
    g = m.grid
    if g.parts = invalid then return
    part = g.parts[reply.index]
    g.waiting--
    part.rows = []
    part.status = invalid
    if not ok
        part.status = reply.status
        tryLater(reply.status)
    else if part.kind = "genres"
        part.rows = genreRows(reply.data,g.view,m.user,m.words)
    else if part.kind = "upcoming"
        part.rows = dayRows(reply.data)
        for each row in part.rows
            row.title = dayName(guideTime(row.items[0].premiereDate))
        end for
    else if part.kind = "advice"
        part.rows = adviceRows(reply.data,m.words)
    else if part.kind = "watched"
        found = lastSeries(reply.data)
        g.known = found.known
        similar = []
        for each series in found.last
            similar.push({kind:"like",title:m.words.because_watched.replace("{name}",series.name),shape:"poster",path:pictured("/Items/"+series.id+"/Similar?limit=20",m.user)})
        end for
        addParts(similar)
    else
        cards = shelfCards(part.kind,reply.data)
        part.rows = [titleRow(part.kind,part.title,part.shape,cards)]
    end if
    if g.waiting > 0 then return
    rows = []
    others = []
    g.failed = 0
    g.lost = invalid
    for each part in g.parts
        if part.status <> invalid
            g.failed++
            g.status = part.status
            if isAway(part.status) then g.lost = g.parts
        end if
        for each row in part.rows
            if part.kind = "like"
                others.push(row)
            else if row.items.count() > 0
                rows.push(row)
            end if
        end for
    end for
    if others.count() > 0 then rows.append(siftRows(others,g.known))
    before = g.rows
    if before = invalid then before = []
    g.row = keepSelection(before,g.row,rows)
    g.rows = rows
    if g.failed < g.parts.count() then g.failed = 0
    g.parts = invalid
    if rows.count() = 0 and g.failed = 0 and g.focus = "cards" then g.focus = "tabs"
    refreshLibrary()
    beginLaunchClock()
end sub

function shelfCards(kind as string, data as dynamic) as object
    if kind = "music" then return musicCards(data)
    cards = []
    for each item in itemsOf(data)
        if validCard(item) and (playable(item) or seriesTitle(item)) then cards.push(item)
    end for
    return cards
end function

' The few titles of a genre have come.
sub genreReply(reply as object, ok as boolean)
    g = m.grid
    if g.rows = invalid or g.rows[reply.index] = invalid then return
    row = g.rows[reply.index]
    row.lost = not ok and isAway(reply.status)
    tryLater(reply.status)
    if not row.lost then row.path = invalid
    if ok then row.items.append(shelfCards("genre",reply.data))
    paintRows()
end sub

sub paintRows()
    g = m.grid
    s = m.s
    shelf = m.catalog
    message = ""
    if g.rows = invalid
        message = m.words.connecting
    else if g.rows.count() = 0
        message = m.words.library_empty
        key = g.sections[g.section].key
        if key = "suggestions" then message = m.words.suggestions_empty
        if key = "upcoming" then message = m.words.upcoming_empty
    end if
    if g.rows <> invalid and g.rows.count() = 0 and g.failed > 0 then quietFailure(shelf,g.status) else quietMessage(shelf,message,"")
    lightMessage(shelf,g.focus = "cards")
    count = 0
    if g.rows <> invalid then count = g.rows.count()
    y = shelf.y
    ' The highlighted one is at the top, also the last.
    first = g.row
    for i = 0 to shelf.shelves.count()-1
        view = shelf.shelves[i]
        index = first+i
        view.area.visible = index < count and y < s.canvas.h
        if view.area.visible
            row = g.rows[index]
            if row.path <> invalid and row.asked <> m.turn
                row.asked = m.turn
                ask("genreRow",row.path,invalid,index)
            end if
            layoutShelf(view,row,index,y,g.focus = "cards" and index = g.row)
            y += s[row.shape].h+s.rowExtra
        else if view.index <> invalid
            clearShelf(view)
            view.index = invalid
        end if
    end for
end sub

function rowsKey(key as string) as boolean
    g = m.grid
    if g.rows = invalid then return true
    if g.rows.count() = 0
        if key = "up" then g.focus = "tabs"
        if key = "OK" and g.failed > 0 then g.rows = invalid
        refreshLibrary()
        return true
    end if
    row = g.rows[g.row]
    if key = "up"
        if g.row > 0 then g.row-- else g.focus = "tabs"
    else if key = "down"
        if g.row+1 < g.rows.count() then g.row++
    else if key = "left" and row.column > 0
        row.column--
    else if key = "right" and row.column+1 < row.items.count()
        row.column++
    else if key = "OK" or key = "play"
        item = row.items[row.column]
        openLibraryCard(item,key = "play")
        return true
    end if
    refreshLibrary()
    return true
end function
