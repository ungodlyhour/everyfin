sub showFavorites()
    newPage("favorites")
    drawNavigation()
    m.catalog = {root:m.page,y:m.s.topBar,shelves:[]}
    for i = 0 to 2
        m.catalog.shelves.push(newShelf(m.page,i))
    end for
    if m.grid.rows = invalid then m.grid.rows = []
    loadFavorites()
end sub

sub loadFavorites()
    g = m.grid
    if g.changes <> invalid and g.changes.count() > 0
        paintFavorites()
        return
    end if
    m.turn++
    g.parts = favoriteQueries(m.user)
    g.requested = 0
    g.remaining = g.parts.count()
    g.failed = false
    g.lost = invalid
    for i = 0 to 2
        nextFavorite()
    end for
    paintFavorites()
end sub

' Only the kinds that did not come.
sub askFavoritesAgain()
    g = m.grid
    if g.lost = invalid or g.parts <> invalid then return
    g.parts = g.lost
    g.lost = invalid
    g.requested = 0
    g.remaining = 0
    for each part in g.parts
        if part.status = invalid or not isAway(part.status) then continue for
        part.status = invalid
        g.remaining++
    end for
    for i = 0 to 2
        nextFavorite()
    end for
end sub

sub nextFavorite()
    g = m.grid
    while g.requested < g.parts.count() and (g.parts[g.requested].items <> invalid or g.parts[g.requested].status <> invalid)
        g.requested++
    end while
    if g.requested >= g.parts.count() then return
    ask("liked",g.parts[g.requested].path,invalid,g.requested)
    g.requested++
end sub

sub favoriteReply(reply as object, ok as boolean)
    g = m.grid
    if ok then g.parts[reply.index].items = reply.data.items else g.parts[reply.index].status = reply.status
    tryLater(reply.status)
    g.remaining--
    nextFavorite()
    if g.remaining > 0 then return
    rows = resultRows(g.parts,"",m.words,0)
    g.row = keepSelection(g.rows,g.row,rows)
    g.rows = rows
    g.failed = false
    for each part in g.parts
        if part.status = invalid then continue for
        g.failed = true
        g.status = part.status
        if isAway(part.status) then g.lost = g.parts
    end for
    g.parts = invalid
    paintFavorites()
end sub

sub paintFavorites()
    g = m.grid
    active = -1
    if g.focus = "bar" then active = g.place
    focusNavigation(active)
    if g.rows.count() > 0
        quietMessage(m.catalog,"","")
    else if g.remaining <> 0 and not g.failed
        quietMessage(m.catalog,m.words.connecting,"")
    else if g.failed
        quietFailure(m.catalog,g.status)
    else
        quietMessage(m.catalog,m.words.favorites_hint_on_tv,"")
    end if
    lightMessage(m.catalog,active < 0)
    y = m.s.topBar
    for i = 0 to m.catalog.shelves.count()-1
        shelf = m.catalog.shelves[i]
        index = g.row+i
        shelf.area.visible = index < g.rows.count() and y < m.s.canvas.h
        if shelf.area.visible
            row = g.rows[index]
            layoutShelf(shelf,row,index,y,i = 0 and active < 0)
            y += m.s[row.shape].h+m.s.rowExtra
        else if shelf.index <> invalid
            clearShelf(shelf)
            shelf.index = invalid
        end if
    end for
end sub

function favoritesKey(key as string) as boolean
    if m.menu <> invalid then return menuKey(key)
    g = m.grid
    if g.focus = "bar"
        if key = "back" or key = "left" or key = "right"
            index = 1
            if key = "left" then index = g.place-1
            if key = "right" then index = g.place+1
            openLibrary(index)
            return true
        end if
        if key = "down" or key = "OK" then g.focus = "cards"
    else if g.rows.count() = 0
        if key = "up" or key = "back" then g.focus = "bar"
        if key = "OK" and (g.remaining = 0 or g.failed) then loadFavorites()
    else
        row = g.rows[g.row]
        if key = "left" and row.column > 0 then row.column--
        if key = "right" and row.column+1 < row.items.count() then row.column++
        if key = "up"
            if g.row > 0 then g.row-- else g.focus = "bar"
        else if key = "down" and g.row+1 < g.rows.count()
            g.row++
        else if key = "back"
            if row.column > 0 then row.column = 0 else g.focus = "bar"
        else if key = "OK" or key = "play"
            openLibraryCard(row.items[row.column],key = "play")
            return true
        end if
    end if
    paintFavorites()
    return true
end function
