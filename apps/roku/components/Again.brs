' While the server cannot be reached, what did not come is asked for again by itself, some seconds after it failed, for as
' long as somebody looks at the page: LoadView, PagedList and Shelves in the client. Until it comes, the page stays as it is.
sub tryLater(status as integer)
    if not isAway(status) or m.lacking = true then return
    m.lacking = true
    m.again.control = "start"
end sub

' Somebody may have come back to a page that still lacks something.
sub lookLater()
    if m.lacking <> true then m.again.control = "start"
end sub

' Only the page that is open now is looked after, so nothing goes on once somebody has left.
sub askMissing()
    m.lacking = false
    if isAwaiting() then lookLater()
    if m.menu <> invalid then askMenuAgain()
    if m.tv <> invalid
        askLiveAgain()
    else if m.pageName = "error"
        askPageAgain()
    else if m.pageName = "home"
        askHomeAgain()
    else if m.pageName = "library"
        askListAgain()
    else if m.pageName = "favorites"
        askFavoritesAgain()
    else if m.pageName = "search"
        askSearchAgain()
    else if m.pageName = "title"
        askTitleAgain()
    else if m.pageName = "settings"
        askSettingsAgain()
    end if
end sub

' What is missing is only known once all other answers for the page are here, which can take longer than the pause.
function isAwaiting() as boolean
    if m.tv <> invalid
        page = topPage()
        if page = invalid then page = m.tv.list
        if page = invalid then return false
        for each count in [page.waiting,page.remaining]
            if count <> invalid and count > 0 then return true
        end for
        return false
    end if
    if m.pageName = "loading" then return true
    if m.pageName = "home" then return m.parts <> invalid or (m.suggested <> invalid and m.suggested.waiting > 0)
    if m.pageName = "library" or m.pageName = "favorites" then return m.grid.parts <> invalid
    if m.pageName = "search" then return m.find.asked = m.turn
    page = m.details
    if m.pageName <> "title" or page = invalid then return false
    if personPage(m.item) then return page.parts <> invalid
    if recordPage(m.item) then return page.filled <> true or page.asked = m.turn
    return page.asked = m.turn or (page.missing <> invalid and page.complete <> true)
end function

' The page of a title and what is on it. What is open at the side stays over it.
sub askTitleAgain()
    page = m.details
    if page = invalid then return
    if entryList(m.item)
        for each start in lostPages(page.book)
            askPart(start,page.book.size)
        end for
    else if recordPage(m.item)
        askRecordAgain(page)
    else if personPage(m.item)
        askWorkAgain(page)
    else
        for each row in page.rows
            if row.book = invalid then continue for
            for each start in lostPages(row.book)
                ask("contents",contentsPath(m.item.id,m.user,start,row.book.size),invalid,start)
            end for
        end for
        askSeasonsAgain(page)
        askRelatedAgain(page)
    end if
end sub
