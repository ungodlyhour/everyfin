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
        showTitle()
    end if
end sub

' Append in reading order, even if the examples arrive before Similar.
sub requestRelated()
    page = m.details
    if page.complete = true or m.item.type = "Episode" then return
    if m.item.type = "Series" and page.tvReady <> true
        ask("soon", "/LiveTv/Programs?userId=" + m.user + "&librarySeriesId=" + m.item.id + "&hasAired=false&sortBy=StartDate&limit=20")
    else
        page.tvReady = true
    end if
    if page.similarReady <> true then ask("similar", "/Items/" + m.item.id + "/Similar?userId=" + m.user + "&limit=20")
    page.groups = sharedQueries(m.item)
    page.nextQuery = 0
    page.remaining = page.groups.count()
    for i = 1 to 4
        nextExample()
    end for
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
    if m.pageName <> "title" and not (m.pageName = "library" and reply.kind = "mark") then return
    page = m.details
    if reply.kind = "mark"
        view = markingView()
        request = view.mark
        view.mark = invalid
        if not ok
            openMenu(m.words.page_failed, [])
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
    else if reply.kind = "soon"
        page.tvReady = true
        programmes = []
        for each programme in itemsOf(reply.data)
            if validCard(programme) and programme.type = "Program" and hasAirtime(programme) then programmes.push(programme)
        end for
        if programmes.count() > 0 then page.rows.push(titleRow("soon", m.words.on_tv, "wide", programmes))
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
        if ok then page.groups[reply.index].answer = reply.data
        page.remaining--
        nextExample()
        if page.remaining > 0 then return
    end if
    if page.tvReady <> true then return
    if page.similar <> invalid
        if page.similar.count() > 0 then page.rows.push(titleRow("similar", m.words.more_like_this, "poster", page.similar))
        page.similar = invalid
    end if
    if page.similarReady = true and page.remaining = 0
        groups = sharedCards(page.groups, m.item.id, m.words)
        if groups.count() > 0 then page.rows.push(titleRow("shared", m.words.explore, "wide", groups))
        page.groups = invalid
        page.complete = true
    end if
    layoutTitle()
end sub

sub syncCard(item as object, played = true as boolean)
    updateCards(m.rows, item)
    if m.find <> invalid then updateCards(m.find.rows, item)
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
        if collectionPage(previous.item) then previous.details.stale = true
        updateBook(previous.details.book, item)
        if previous.item.id = item.id then previous.item.userData = item.userData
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
    if playable(card) or seriesTitle(card) or entryList(card) or recordPage(card) or collectionPage(card)
        m.opened = CreateObject("roTimespan")
        openTitle(card.id, play, m.item <> invalid and m.item.type = "Episode" and card.type = "Episode")
        return
    end if
    ' A song on its own is where a mix starts.
    if card.type = "Audio"
        if play then listenToSong(card) else gather(mixPath(card,m.user),"")
        return
    end if
    if card.type = "Studio"
        openLibraryCard(card,play)
        return
    end if
    query = ""
    if card.type = "Group" then query = card.query
    if card.type = "Group" and usableText(card.tag) then query += card.tag.encodeUriComponent()
    if card.type = "Person" then query = "personIds=" + card.id
    if query <> "" then openList(listPage(m.grid,{name:card.name},subjectSection(card.name),{}),query)
end sub

sub closeMenu()
    if m.menu = invalid then return
    m.page.removeChild(m.menu.root)
    m.menu = invalid
    paintLit()
end sub

' A panel at the side with one choice under the other. The one in force has a tick.
sub openMenu(title as string, choices as object, selected = -1 as integer)
    closeMenu()
    s = m.s
    m.menuSerial++
    root = place(m.page, "Group", 0, 0)
    drawer = panel(root, s.canvas.w - s.channelPanel, 0, s.channelPanel, s.canvas.h)
    label(drawer, title, s.panelInset + s.optionInset, s.panelTop, s.panelRow - 2 * s.optionInset, m.t.title)
    y = s.panelTop + m.t.title.fontSize * m.t.title.height + s.sectionGap
    menu = {serial:m.menuSerial, root:root, title:title, choices:choices, index:0, selected:selected, top:y}
    if selected > 0 then menu.index = selected
    menu.list = newOptions(drawer, s.panelInset, y, "panelRow", s.panelRow, s.optionHeight)
    menu.list.above = true
    m.menu = menu
    paintLit()
    paintMenu()
end sub

sub paintMenu()
    paintOptions(m.menu.list, m.menu.choices, m.menu.index, m.menu.selected)
end sub

sub showAbout(file as boolean)
    title = m.words.about_title
    item = m.item
    if m.pageName = "video" then item = m.playItem
    paragraphs = aboutLines(item, m.words)
    if file
        title = m.words.media_info
        paragraphs = [textsOf(fileBadges(item, m.words)).join("   ·   ")]
        for each track in itemsOf(fileOf(item).mediaStreams)
            if track.displayTitle <> invalid then paragraphs.push(track.displayTitle)
        end for
    end if
    tellInPanel(title, paragraphs)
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
    menu = m.menu
    if key = "back"
        closeMenu()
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
        if selected <> invalid
            if selected.pick <> invalid
                useChoice(selected)
            else if selected.pinning = true
                togglePin(m.item)
            else if selected.entry <> invalid
                useSong(selected,menu.about)
            else if selected.key <> invalid
                showAbout(selected.key = "file")
            end if
        end if
    else
        return false
    end if
    return true
end function
