' What changes a title on the server itself. Whoever may not do it is not offered it.
sub askToDelete(card as object)
    title = m.words.delete_question.replace("{name}",wholeName(card))
    ' The remote starts on the first one, and this cannot be undone.
    askQuestion(title,lossWords(card,m.words),[m.words.keep,m.words.delete])
    m.menu.card = card
end sub

function deleteKey(key as string) as boolean
    if questionKey(key) then return true
    menu = m.menu
    closeMenu()
    if menu.index = 1 then changeCard("cardGone","/Items/" + menu.card.id,invalid,{card:menu.card,page:aboutHere()},{method:"DELETE",key:"deleted"})
    return true
end function

sub titleGone(card as object, page as string)
    notify(m.words.deleted.replace("{name}",wholeName(card)))
    dropped = [m.rows]
    if m.find <> invalid then dropped.push(m.find.rows)
    grid = m.grid
    while grid <> invalid
        if grid.rows <> invalid then dropped.push(grid.rows)
        grid = grid.parent
    end while
    for each previous in m.trail
        dropped.push(previous.details.rows)
        previous.details.stale = true
    end for
    for each rows in dropped
        dropCards(rows,card.id)
    end for
    m.row = lesser(m.row,intAtLeast(m.rows.count() - 1,0))
    if m.pageName = "home"
        drawHome()
    else if m.pageName = "search"
        m.find.selected = 0
        if m.find.rows.count() = 0 then m.find.focus = "keys"
        showSearch()
    else if m.pageName = "favorites"
        m.grid.row = 0
        paintFavorites()
    else if m.pageName = "title" and page = m.item.id
        titleLost(card)
    end if
end sub

' The page it was deleted from.
sub titleLost(card as object)
    if card.id = m.item.id
        leaveTitle()
    else if collectionPage(m.item)
        m.details.stale = true
        renewContents()
    else if entryList(m.item)
        renewEntries(m.details)
    else if seriesTitle(m.item) or m.item.type = "Episode"
        openTitle(m.item.id,false,true)
    else
        dropCards(m.details.rows,card.id)
        m.details.section = lesser(m.details.section,m.details.rows.count())
        showTitle()
    end if
end sub

sub offerRefresh(card as object)
    openMenu(m.words.refresh,refreshChoices(m.words))
    m.menu.card = card
end sub

' The server answers at once and does the work later.
sub refreshTitle(card as object, choice as object)
    changeCard("cardRefresh","/Items/" + card.id + "/Refresh?" + choice.how,invalid,{},{method:"POST"})
end sub
