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
    if menu.index = 1 and menu.track <> invalid
        removeFile(menu)
        return true
    end if
    if menu.index = 1 then changeCard("cardGone","/Items/" + menu.card.id,invalid,{card:menu.card,page:aboutHere()},{method:"DELETE",key:"deleted"})
    return true
end function

sub titleGone(card as object, page as string)
    notify(m.words.deleted.replace("{name}",wholeName(card)))
    dropCards(m.rows,card.id)
    m.row = lesser(m.row,intAtLeast(m.rows.count() - 1,0))
    foundWithout(m.find,card)
    for each rows in rowsInLive()
        dropCards(rows,card.id)
    end for
    m.trail = trailWithout(m.trail,card)
    grid = m.grid
    while grid <> invalid
        if grid.rows <> invalid
            dropCards(grid.rows,card.id)
            if grid.row <> invalid then grid.row = lesser(grid.row,intAtLeast(grid.rows.count() - 1,0))
        end if
        foundWithout(grid.find,card)
        if grid.over <> invalid then grid.over = trailWithout(grid.over,card)
        grid = grid.parent
    end while
    if m.tv <> invalid
        layoutLive()
    else if m.pageName = "home"
        drawHome()
    else if m.pageName = "search"
        showSearch()
    else if m.pageName = "favorites"
        m.grid.row = 0
        paintFavorites()
    else if m.pageName = "title" and page = m.item.id
        titleLost(card)
    end if
end sub

sub foundWithout(find as dynamic, card as object)
    if find = invalid then return
    dropCards(find.rows,card.id)
    find.selected = lesser(find.selected,intAtLeast(find.rows.count() - 1,0))
    if find.rows.count() = 0 and find.focus = "results" then find.focus = "keys"
end sub

' Whether the page of this title went with the card.
function isGoneWith(item as object, card as object) as boolean
    return item.id = card.id or item.seriesId = card.id or item.seasonId = card.id
end function

' The pages that Back leads to. What each of them shows is asked for again where the server knows better.
function trailWithout(trail as object, card as object) as object
    kept = []
    for each previous in trail
        if previous.item = invalid
            kept.push(previous)
            continue for
        end if
        if isGoneWith(previous.item,card) then continue for
        page = previous.details
        if page = invalid
            kept.push(previous)
            continue for
        end if
        dropCards(page.rows,card.id)
        page.section = lesser(page.section,page.rows.count())
        page.stale = true
        page.lost = page.seriesId <> invalid and page.seriesId = card.seriesId
        kept.push(previous)
    end for
    return kept
end function

' The page it was deleted from.
sub titleLost(card as object)
    if isGoneWith(m.item,card)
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
