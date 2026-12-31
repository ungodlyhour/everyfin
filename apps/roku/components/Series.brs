sub prepareShow()
    id = m.item.seriesId
    if m.item.type = "Series" then id = m.item.id
    page = {section:0, action:0, rows:[], seriesId:id, waitingNext:false}
    m.details = page
    if m.item.type = "Season"
        page.seasons = [m.item]
        page.chosen = 0
        loadSeason(0)
        return
    end if
    askSeasons(page)
    if m.item.type = "Series"
        page.waitingNext = true
        ask("nextEpisode","/Shows/NextUp?seriesId=" + id + "&userId=" + m.user + "&limit=1&enableResumable=true&enableTotalRecordCount=false")
    end if
end sub

sub askSeasons(page as object)
    page.asksSeasons = m.turn
    ask("seasons", "/Shows/" + page.seriesId + "/Seasons?userId=" + m.user)
end sub

sub askSeasonsAgain(page as object)
    if page.withoutSeasons = invalid or not isAway(page.withoutSeasons) or page.asksSeasons = m.turn then return
    askSeasons(page)
end sub

' The page is good for much without them, as _loadRelated in the client. They take their place once they are here.
sub loseSeasons(status as integer)
    page = m.details
    page.asksSeasons = invalid
    page.withoutSeasons = status
    page.seasons = []
    tryLater(status)
    arrangeShow()
end sub

sub loadSeason(index as integer)
    page = m.details
    if page.loading = index then return
    page.loading = index
    query = "?userId=" + m.user + "&seasonId=" + page.seasons[index].id
    if m.item.type = "Season" then query += "&fields=Overview"
    ask("seasonEpisodes", "/Shows/" + page.seriesId + "/Episodes" + query, invalid, index)
end sub

sub showReply(reply as object, ok as boolean)
    page = m.details
    if page = invalid then return
    if reply.kind = "seasonEpisodes"
        if page.loading <> reply.index then return
        page.loading = invalid
        if page.tabs <> invalid and page.tabs.column <> reply.index then return
        episodes = episodesOf(reply.data, page.seriesId, true)
        if not ok and page.tabs = invalid and m.item.type <> "Season"
            loseSeasons(reply.status)
            return
        end if
        if not ok and m.pageName <> "title"
            m.details = invalid
            pageFailed(reply.status)
            return
        end if
        if m.pageName = "title" and page.tabs <> invalid and (not ok or episodes.count() = 0)
            page.enter = false
            page.tabs.column = page.chosen
            drawTabs()
            if ok then notify(m.words.library_empty) else sayRefused(reply.status)
            return
        end if
        acceptSeason(episodes, reply.index)
        return
    else if reply.kind = "shuffle"
        page.shuffling = false
        episodes = episodesOf(reply.data, page.seriesId)
        if not ok
            sayRefused(reply.status)
        else if episodes.count() = 0
            notify(m.words.nothing_to_play)
        else
            startFilm(true, episodes.shift(), episodes)
        end if
        return
    else if reply.kind = "seasons" and not ok
        loseSeasons(reply.status)
        return
    else if reply.kind = "seasons"
        page.seasons = []
        for each season in itemsOf(reply.data)
            if validCard(season) then page.seasons.push(season)
        end for
        if m.item.type = "Series" then m.item.childCount = page.seasons.count()
    else
        page.waitingNext = false
        page.target = episodesOf(reply.data, page.seriesId)[0]
    end if
    arrangeShow()
end sub

sub arrangeShow()
    page = m.details
    if page.waitingNext or page.seasons = invalid then return
    if page.seasons.count() = 0
        if m.pageName = "title" then return
        isEmpty = page.target = invalid and m.item.type = "Series"
        if isEmpty and page.withoutSeasons = invalid
            trouble(m.words.nothing_to_play)
        else if isEmpty and (m.autoPlay or m.pageName = "error")
            m.details = invalid
            pageFailed(page.withoutSeasons)
        else
            displayShow()
        end if
        return
    end if
    current = page.target
    if m.item.type = "Episode" then current = m.item
    page.chosen = seasonIndex(page.seasons, current)
    loadSeason(page.chosen)
end sub

sub acceptSeason(items as object, index as integer)
    page = m.details
    page.chosen = index
    season = page.seasons[index]
    if m.item.type = "Season"
        page.episodes = titleRow("episodes_in_season", m.words.episodes, "wide", items)
        page.episodes.column = episodeIndex(items, invalid, true)
        page.rows = [page.episodes]
        page.target = items[page.episodes.column]
        if not playable(page.target) then page.target = firstPlayable(items)
        page.inList = items.count() > 0
        displayShow()
        return
    end if
    if page.tabs = invalid
        page.tabs = titleRow("seasons", m.words.seasons, "strip", page.seasons)
        page.tabs.column = index
        page.rows.unshift(page.tabs)
    else if page.episodes <> invalid
        page.rows.delete(1)
    end if
    if items.count() > 0
        if page.target = invalid and m.item.type = "Series" then page.target = firstPlayable(items)
        current = page.target
        if m.item.type = "Episode" then current = m.item
        if season.lastCard <> invalid then current = season.lastCard
        page.episodes = titleRow("episodes_in_season", m.words.episodes, "wide", items)
        page.episodes.column = episodeIndex(items, current)
        page.rows.shift()
        page.rows.unshift(page.episodes)
        page.rows.unshift(page.tabs)
    end if
    if m.pageName <> "title"
        displayShow()
    else if page.withoutSeasons <> invalid
        placeSeasons(page)
    else
        if page.enter then page.section = 2
        page.enter = false
        layoutTitle()
    end if
end sub

' Above what is there already, which stays where it is on the screen.
sub placeSeasons(page as object)
    view = m.detailsView
    added = 1
    page.withoutSeasons = invalid
    if page.episodes <> invalid
        added = 2
        view.shelves.unshift(newShelf(view.content, view.shelves.count()))
    end if
    view.shelves.unshift(invalid)
    view.offset = invalid
    if page.section > 0 then page.section += added
    updateEnding()
    layoutTitle()
end sub

sub displayShow()
    if m.autoPlay and m.playWay = "shuffle"
        m.autoPlay = false
        showTitle()
        shuffleEpisodes()
    else if m.autoPlay and m.details.target <> invalid
        startFilm(false, m.details.target)
    else
        showTitle()
    end if
end sub

sub drawTabs()
    s = m.s
    view = m.detailsView
    page = m.details
    if view.tabs = invalid
        view.tabs = place(view.content, "Group", 0, 0)
        view.buttonsBySeason = []
        x = s.gutter - s.actionInset
        for each season in page.seasons
            action = {key:season.id, label:season.name}
            if isMap(season.userData) and season.userData.played = true then action.icon = "check"
            choice = actionButton(view.tabs, action, x, 0)
            choice.x = x
            view.buttonsBySeason.push(choice)
            x += choice.width + s.smallGap
        end for
        view.timer = m.page.createChild("Timer")
        view.timer.duration = m.look.durations.backdropDelay / 1000
        view.timer.observeField("fire","changeSeason")
    end if
    offset = 0
    for i = 0 to view.buttonsBySeason.count() - 1
        choice = view.buttonsBySeason[i]
        focused = page.section = 1 and i = page.tabs.column
        if i = page.tabs.column and choice.x + choice.width > s.canvas.w - s.gutter
            offset = choice.x + choice.width + s.gutter - s.canvas.w
        end if
        for each piece in [choice.first,choice.middle,choice.last]
            piece.visible = focused
        end for
        focusAction(choice, focused)
        if not focused and i <> page.chosen then choice.caption.color = m.c.textMuted
    end for
    base = view.head
    view.tabs.translation = [-offset * m.scale, (base + (s.seasonHeight - s.buttonHeight) / 2) * m.scale]
end sub

sub changeSeason()
    if m.pageName <> "title" or m.details.tabs = invalid then return
    page = m.details
    if page.tabs.column <> page.chosen then loadSeason(page.tabs.column)
end sub

function tabKey(key as string) as boolean
    page = m.details
    if key = "left" or key = "right"
        moveFocus(page.rows, 0, key)
        page.enter = false
        drawTabs()
        m.detailsView.timer.control = "stop"
        m.detailsView.timer.control = "start"
    else if key = "down" and page.tabs.column <> page.chosen
        page.enter = true
        m.detailsView.timer.control = "stop"
        changeSeason()
    else if key = "OK" or key = "play"
        openTitle(page.seasons[page.tabs.column].id, key = "play")
    else
        page.enter = false
        return false
    end if
    return true
end function

sub shuffleEpisodes()
    if m.details.shuffling = true then return
    season = invalid
    if m.item.type = "Season" then season = m.item.id
    m.details.shuffling = true
    ask("shuffle", shufflePath(m.details.seriesId, m.user, season))
end sub
