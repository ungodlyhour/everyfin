sub leaveTitle()
    m.turn++
    m.item = invalid
    m.details = invalid
    if m.trail.count() = 0
        if m.find <> invalid
            showSearch()
        else if m.grid <> invalid
            showLibrary()
        else
            drawHome()
        end if
    else
        previous = m.trail.pop()
        m.item = previous.item
        m.details = previous.details
        ' What a song led to leads back to that, with the page it was played over.
        behind = previous.behind
        if behind <> invalid and (behind.live <> invalid or behind.page <> "title")
            backToSong(behind)
            return
        end if
        if m.details.lost = true
            ' Something of this series is gone.
            openTitle(m.item.id,false,true)
            return
        end if
        showTitle()
        renewContents()
        if m.details.stale = true and entryList(m.item) then renewEntries(m.details)
        if behind <> invalid and m.song <> invalid
            showSong()
            resumeSong(behind.view)
        end if
    end if
end sub

' Append in reading order, even if the examples arrive before Similar.
sub requestRelated()
    page = m.details
    if page.complete = true or m.item.type = "Episode" then return
    page.missing = {}
    if m.item.type = "Series" and page.tvReady <> true
        askRow("soon")
    else
        page.tvReady = true
    end if
    if page.similarReady <> true then askRow("similar")
    page.groups = sharedQueries(m.item)
    page.nextQuery = 0
    page.remaining = page.groups.count()
    for i = 1 to 4
        nextExample()
    end for
end sub

' Only the rows that did not come. Those that did stay.
sub askRelatedAgain(page as object)
    if page.missing = invalid or page.missing.count() = 0 or page.asked = m.turn or page.complete <> true then return
    page.asked = m.turn
    page.left = 0
    page.remaining = 0
    for each kind in ["soon", "similar"]
        if page.missing[kind] <> true then continue for
        page.left++
        askRow(kind)
    end for
    if page.groups = invalid then return
    for i = 0 to page.groups.count() - 1
        entry = page.groups[i]
        if entry.lost <> true then continue for
        page.left++
        page.remaining++
        ask("example", relatedPath(6, "sortBy=Random&" + entry.query), invalid, i, entry)
    end for
end sub

sub askRow(kind as string)
    if kind = "soon"
        ask(kind, "/LiveTv/Programs?userId=" + m.user + "&librarySeriesId=" + m.item.id + "&hasAired=false&sortBy=StartDate&limit=20")
    else
        ask(kind, "/Items/" + m.item.id + "/Similar?userId=" + m.user + "&limit=20")
    end if
end sub

' In the order of the client, whenever they come. The highlight stays on its row.
sub placeRelated(page as object, row as object)
    ranks = {soon:1, similar:2, shared:3}
    rows = []
    isPlaced = false
    for i = 0 to page.rows.count() - 1
        old = page.rows[i]
        rank = ranks[old.kind]
        if not isPlaced and rank <> invalid and rank >= ranks[row.kind]
            isPlaced = true
            rows.push(row)
            if rank = ranks[row.kind]
                keepColumn(old, row)
                continue for
            end if
            if page.section > i then page.section++
        end if
        rows.push(old)
    end for
    if not isPlaced then rows.push(row)
    page.rows = rows
end sub

function relatedPath(limit as integer, query as string) as string
    return "/Items?recursive=true&includeItemTypes=Movie,Series&userId=" + m.user + "&limit=" + limit.toStr() + "&" + query
end function

sub nextExample()
    page = m.details
    if page.nextQuery >= page.groups.count() then return
    entry = page.groups[page.nextQuery]
    ask("example", relatedPath(6, "sortBy=Random&" + entry.query), invalid, page.nextQuery, entry)
    page.nextQuery++
end sub

sub titleReply(reply as object, ok as boolean)
    request = m.marking
    if reply.kind = "mark" then m.marking = invalid
    if m.pageName <> "title" and not (m.pageName = "library" and reply.kind = "mark") then return
    page = m.details
    if reply.kind = "mark"
        if not ok
            sayRefused(reply.status)
            return
        end if
        applyMark(request.item, request)
        if request.item.type = "Audio"
            numberEntry(request.item)
            paintSongs()
            return
        end if
        if entryList(m.item) then return
        if seriesTitle(m.item) and request.key = "watched"
            markEpisodes(page, m.item)
            if m.item.type = "Season"
                refreshSeason()
            else
                bindAgain(m.detailsView.shelves)
                layoutTitle()
            end if
        end if
        syncCard(m.item, false)
        if collectionPage(m.item) and request.key = "watched"
            page.stale = true
            renewContents()
        end if
        updateEnding()
        drawActions(request.key)
        return
    end if
    tryLater(reply.status)
    if page.asked = m.turn
        page.left--
        if page.left = 0 then page.asked = invalid
    end if
    if reply.kind = "soon" or reply.kind = "similar"
        page.missing.delete(reply.kind)
        if isAway(reply.status) then page.missing[reply.kind] = true
    end if
    if reply.kind = "soon"
        page.tvReady = true
        programmes = []
        for each programme in itemsOf(reply.data)
            if validCard(programme) and programme.type = "Program" and hasAirtime(programme) then programmes.push(programme)
        end for
        if programmes.count() > 0 then placeRelated(page, titleRow("soon", m.words.on_tv, "wide", programmes))
    else if reply.kind = "similar"
        page.similarReady = true
        movies = []
        if ok
            for each item in itemsOf(reply.data)
                if (playable(item) or seriesTitle(item)) and item.id <> m.item.id then movies.push(item)
            end for
        end if
        page.similar = movies
    else
        page.groups[reply.index].lost = isAway(reply.status)
        if ok then page.groups[reply.index].answer = reply.data
        page.remaining--
        nextExample()
        if page.remaining > 0 then return
    end if
    if page.tvReady <> true then return
    if page.similar <> invalid
        if page.similar.count() > 0 then placeRelated(page, titleRow("similar", m.words.more_like_this, "poster", page.similar))
        page.similar = invalid
    end if
    if page.similarReady = true and page.remaining = 0 and page.groups <> invalid
        groups = sharedCards(page.groups, m.item.id, m.words)
        if groups.count() > 0 then placeRelated(page, titleRow("shared", m.words.explore, "wide", groups))
        page.complete = true
        page.missing.delete("shared")
        for each entry in page.groups
            if entry.lost = true then page.missing.shared = true
        end for
        if page.missing.shared <> true then page.groups = invalid
    end if
    layoutTitle()
end sub

sub syncCard(item as object, played = true as boolean)
    updateCards(m.rows, item)
    if m.find <> invalid then updateCards(m.find.rows, item)
    for each rows in rowsInLive()
        updateCards(rows, item)
    end for
    if m.grid <> invalid
        if played and m.lastStop <> invalid then libraryChanging(m.grid,"watched","progress",m.lastStop)
        grid = m.grid
        while grid <> invalid
            if grid.rows <> invalid then updateCards(grid.rows, item)
            for each key in grid.pages
                page = grid.pages[key]
                if page.items <> invalid then updateCards([page], item)
            end for
            grid = grid.parent
        end while
    end if
    if played and m.rows.count() > 0
        kept = afterPlayback(m.rows, item)
        m.row = keepSelection(m.rows, m.row, kept)
        m.rows = kept
    end if
    if m.details <> invalid
        updateBook(m.details.book, item)
        if collectionPage(m.item) and m.item.id <> item.id
            updateCards(m.details.rows, item)
            m.details.stale = true
        end if
    end if
    for each previous in m.trail
        if previous.item = invalid then continue for
        if previous.item.id = item.id then previous.item.userData = item.userData
        ' What was played at once has no rows.
        if previous.details = invalid then continue for
        if collectionPage(previous.item) then previous.details.stale = true
        updateBook(previous.details.book, item)
        updateCards(previous.details.rows, item)
        if seriesTitle(previous.item) and item.type = "Episode" and previous.details.seriesId = item.seriesId
            if played
                advanceSeries(previous.details, item, item.userData.played = true)
            else if previous.details.target <> invalid and previous.details.target.id = item.id
                previous.details.target = item
            end if
        end if
    end for
end sub

sub openRelated(card as object, play as boolean)
    if card.type = "Program" or card.type = "TvChannel"
        enterLive(0,card,play)
        return
    end if
    if not onServer(card) and play then return
    if playable(card) or not onServer(card) or seriesTitle(card) or entryList(card) or recordPage(card) or collectionPage(card) or (personPage(card) and not play)
        m.opened = CreateObject("roTimespan")
        openTitle(card.id, play, m.item <> invalid and m.item.type = "Episode" and card.type = "Episode")
        return
    end if
    ' A song on its own is where a mix starts.
    if card.type = "Audio"
        if play then listenToSong(card) else gather(mixPath(card,m.user),"")
        return
    end if
    if play and subjectQuery(card) <> ""
        playSubject(card,false)
        return
    end if
    if card.type = "Studio" or card.type = "All"
        openLibraryCard(card,play)
        return
    end if
    query = subjectQuery(card)
    if query <> "" then openList(listPage(m.grid,{name:card.name},subjectSection(card.name),{}),query)
end sub

sub closeMenu()
    if m.menu = invalid then return
    menu = m.menu
    stopLines()
    if menu.ofSong = true then m.top.removeChild(menu.root) else m.page.removeChild(menu.root)
    m.menu = invalid
    paintLit()
    if menu.overCards then layoutCards()
    moveCaptions()
    if m.pageName = "title" and m.details <> invalid and m.details.changed = true then showTitle()
end sub

' A panel at the side with one choice under the other. The one in force has a tick.
sub openMenu(title as string, choices as object, selected = -1 as integer)
    closeMenu()
    ' The page of a song lies over all others.
    ofSong = m.nowPlaying <> invalid
    ground = m.page
    if ofSong then ground = m.top
    overCards = not ofSong and cardHere() <> invalid
    s = m.s
    m.menuSerial++
    root = place(ground, "Group", 0, 0)
    drawer = panel(root, s.canvas.w - s.channelPanel, 0, s.channelPanel, s.canvas.h)
    label(drawer, title, s.panelInset + s.optionInset, s.panelTop, s.panelRow - 2 * s.optionInset, m.t.title)
    y = s.panelTop + m.t.title.fontSize * m.t.title.height + s.sectionGap
    menu = {serial:m.menuSerial, root:root, title:title, choices:choices, index:0, selected:selected, top:y, overCards:overCards, ofSong:ofSong}
    if selected > 0 then menu.index = selected
    if choices.count() > 0 and choices[0].pick = "entry"
        menu.list = newOptions(drawer, s.panelInset, y - s.sectionGap + s.queueTop, "queueRow", s.panelRow, s.songRow)
        menu.list.append({picture:"queueStill", beside:s.songWords, apart:0, carries:true})
    else if choices.count() > 0 and choices[0].picture <> invalid
        menu.list = newOptions(drawer, s.panelInset, y, "chapter", s.panelRow, s.chapterRow)
        menu.list.append({picture:"chapterPicture", beside:s.optionGap, apart:s.smallGap})
    else
        menu.list = newOptions(drawer, s.panelInset, y, "panelRow", s.panelRow, s.optionHeight)
    end if
    menu.list.above = true
    m.menu = menu
    paintLit()
    if overCards then layoutCards()
    paintMenu()
    moveCaptions()
end sub

sub paintMenu()
    paintOptions(m.menu.list, m.menu.choices, m.menu.index, m.menu.selected)
end sub

' Words to read in the panel of the menus. It scrolls where they are more than it has room for.
sub tellInPanel(title as string, paragraphs as object)
    s = m.s
    openMenu(title, [])
    menu = m.menu
    lines = []
    width = s.panelRow - 2 * s.optionInset
    for each paragraph in paragraphs
        for each line in storyLines(paragraph, width, len(paragraph) + 1)
            lines.push(line)
        end for
    end for
    menu.lines = lines
    menu.panel = place(menu.root, "Group", s.canvas.w - s.channelPanel + s.panelInset + s.optionInset - s.gutter, menu.top)
    menu.labels = storyLabels(menu.panel, width, int((s.canvas.h - menu.top - s.panelInset) / s.summaryLeading))
    putStory(menu.labels, lines, 0)
end sub

function menuKey(key as string) as boolean
    if emptyMenuKey(key) then return true
    menu = m.menu
    if menu.card <> invalid and (key = "OK" or key = "play" or menu.answers <> invalid) then return cardMenuKey(key)
    if key = "back"
        closeMenu()
    else if menu.about <> invalid
        return storyKey(key)
    else if menu.lines <> invalid
        if key = "OK"
            closeMenu()
            return true
        end if
        if key = "up" and menu.index > 0 then menu.index--
        if key = "down" and menu.index + menu.labels.count() < menu.lines.count() then menu.index++
        lines = []
        for i = menu.index to menu.lines.count() - 1
            lines.push(menu.lines[i])
            if lines.count() = menu.labels.count() then exit for
        end for
        putStory(menu.labels, lines, 0)
    else if key = "up" or key = "down"
        if key = "up" and menu.index > 0 then menu.index--
        if key = "down" and menu.index + 1 < menu.choices.count() then menu.index++
        paintMenu()
    else if key = "OK" or key = "play"
        selected = menu.choices[menu.index]
        closeMenu()
        if selected = invalid then return true
        if menu.finding <> invalid
            useFinding(menu.finding, selected)
        else if selected.pick <> invalid
            useChoice(selected)
        end if
    else
        return false
    end if
    return true
end function
