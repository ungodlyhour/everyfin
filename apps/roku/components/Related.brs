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
    if m.pageName <> "title" and not (m.pageName = "search" and reply.kind = "browse") then return
    page = m.details
    if reply.kind = "mark"
        request = m.detailsView.mark
        m.detailsView.mark = invalid
        if not ok
            openMenu(m.words.page_failed, [])
            return
        end if
        applyMark(m.item, request)
        if seriesTitle(m.item) and request.key = "watched"
            markEpisodes(page, m.item)
            if m.item.type = "Season"
                refreshSeason()
            else
                for each shelf in m.detailsView.shelves
                    if shelf <> invalid
                        for each tile in shelf.tiles
                            tile.id = invalid
                        end for
                    end if
                end for
                layoutTitle()
            end if
        end if
        syncCard(m.item, false)
        updateEnding()
        drawActions(request.key)
        return
    else if reply.kind = "browse"
        menu = m.menu
        if menu = invalid or menu.serial <> reply.index then return
        if not ok
            openMenu(m.words.page_failed, [])
        else
            matches = []
            for each item in itemsOf(reply.data)
                if validCard(item) and (playable(item) or seriesTitle(item) or item.type = "Audio" or item.type = "Program" or item.type = "MusicAlbum") then matches.push(item)
            end for
            if matches.count() = 0
                openMenu(m.words.nothing_found, [])
            else
                openMenu(menu.title, matches)
            end if
        end if
        return
    else if reply.kind = "soon"
        page.tvReady = true
        programmes = []
        for each programme in itemsOf(reply.data)
            if validCard(programme) and programme.startDate <> invalid and programme.endDate <> invalid then programmes.push(programme)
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
        for each key in m.grid.pages
            page = m.grid.pages[key]
            if page.items <> invalid then updateCards([page], item)
        end for
    end if
    if played and m.rows.count() > 0
        kept = afterPlayback(m.rows, item)
        m.row = keepSelection(m.rows, m.row, kept)
        m.rows = kept
    end if
    for each previous in m.trail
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
    if card.type = "Program"
        openMenu(airing(card), [])
        menu = m.menu
        label(menu.root, card.name, m.s.canvas.w - m.s.menuWidth + m.s.actionInset, m.s.topBar, m.s.menuWidth - 2 * m.s.actionInset, m.t.heading)
        if card.overview <> invalid then label(menu.root, card.overview, m.s.canvas.w - m.s.menuWidth + m.s.actionInset, m.s.topBar + m.s.titleTop, m.s.menuWidth - 2 * m.s.actionInset, m.t.body, 6)
        return
    end if
    if playable(card) or seriesTitle(card)
        m.opened = CreateObject("roTimespan")
        openTitle(card.id, play, m.item <> invalid and m.item.type = "Episode" and card.type = "Episode")
        return
    end if
    if card.type = "Audio"
        listenToSong(card,play)
        return
    end if
    if m.pageName = "search"
        path = searchGroupPath(card,m.user)
        if path <> ""
            openMenu(card.name,[{name:m.words.connecting}])
            ask("browse",path,invalid,m.menuSerial)
            return
        end if
    end if
    query = card.query
    if card.type = "Person" then query = "personIds=" + card.id
    openMenu(card.name, [{name:m.words.connecting}])
    ask("browse", relatedPath(50, "sortBy=SortName&" + query), invalid, m.menuSerial, card)
end sub

sub closeMenu()
    if m.menu <> invalid then m.page.removeChild(m.menu.root)
    m.menu = invalid
end sub

sub openMenu(title as string, choices as object)
    closeMenu()
    s = m.s
    m.menuSerial++
    root = panel(m.page, 0, 0, s.canvas.w, s.canvas.h)
    root.color = m.c.scrim
    drawer = panel(root, s.canvas.w - s.menuWidth, 0, s.menuWidth, s.canvas.h)
    label(drawer, title, s.actionInset, s.titleTop, s.menuWidth - 2 * s.actionInset, m.t.title)
    menu = {serial:m.menuSerial, root:root, title:title, choices:choices, index:0, slots:[]}
    m.menu = menu
    y = s.topBar
    while menu.slots.count() < choices.count() and y + s.menuRow < s.canvas.h
        fill = panel(drawer, s.gap, y, s.menuWidth - 2 * s.gap, s.menuRow)
        text = label(fill, "", s.actionInset, (s.menuRow - s.factHeight) / 2, s.menuWidth - 2 * (s.gap + s.actionInset), m.t.label)
        menu.slots.push({background:fill,caption:text})
        y += s.menuRow
    end while
    paintMenu()
end sub

sub paintMenu()
    menu = m.menu
    first = menu.index - menu.slots.count() + 1
    if first < 0 then first = 0
    for i = 0 to menu.slots.count() - 1
        slot = menu.slots[i]
        slot.caption.text = menu.choices[first + i].name
        highlight(slot, first + i = menu.index)
    end for
end sub

sub showAbout(file as boolean)
    s = m.s
    title = m.words.about_title
    item = m.item
    if m.pageName = "video" then item = m.playItem
    paragraphs = aboutLines(item, m.words)
    if file
        title = m.words.media_info
        paragraphs = [fileBadges(item, m.words).join("   ·   ")]
        for each track in itemsOf(fileOf(item).mediaStreams)
            if track.displayTitle <> invalid then paragraphs.push(track.displayTitle)
        end for
    end if
    openMenu(title, [])
    menu = m.menu
    lines = []
    for each paragraph in paragraphs
        for each line in storyLines(paragraph, s.menuWidth - 2 * s.actionInset, len(paragraph) + 1)
            lines.push(line)
        end for
    end for
    menu.lines = lines
    menu.panel = place(menu.root, "Group", s.canvas.w - s.menuWidth + s.actionInset - s.gutter, s.topBar)
    menu.labels = storyLabels(menu.panel, s.menuWidth - 2 * s.actionInset, int((s.canvas.h - s.topBar - s.titleTop) / s.summaryLeading))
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
            if m.pageName = "library"
                applyLibraryOption(selected)
            else if selected.songAction <> invalid
                controlSong(selected.songAction)
            else if selected.track <> invalid
                selectTrack(selected)
            else if selected.key <> invalid
                showAbout(selected.key = "file")
            else if playable(selected) or seriesTitle(selected) or selected.type = "Audio" or selected.type = "Program" or selected.type = "MusicAlbum"
                openRelated(selected, key = "play")
            end if
        end if
    else
        return false
    end if
    return true
end function
