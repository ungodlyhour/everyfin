' What OK opens on the page there is, or invalid where it does something else.
function cardHere() as dynamic
    if m.menu <> invalid then return invalid
    if m.tv <> invalid then return liveCard()
    row = invalid
    g = m.grid
    if m.pageName = "home"
        if m.bar < 0 then row = m.rows[m.row]
    else if m.pageName = "search"
        if m.find.focus = "results" then row = m.find.rows[m.find.selected]
    else if m.pageName = "favorites" or (m.pageName = "library" and isRows(g))
        if g.focus = "cards" and g.rows <> invalid then row = g.rows[g.row]
    else if m.pageName = "library"
        if g.focus = "cards" and m.catalog.list = invalid then return gridCard(g,g.index)
    else if m.pageName = "title" and not entryList(m.item)
        page = m.details
        if page.shuffling = true then return invalid
        if m.item.type = "Season"
            if page.inList then row = page.episodes
        else if page.section > 0 and page.said = invalid and not inSongs(page) and (page.section > 1 or page.tabs = invalid)
            row = page.rows[page.section - 1]
            if row.book <> invalid then return gridCard(row.book,row.book.index)
        end if
    end if
    if row = invalid or row.items.count() = 0 then return invalid
    card = row.items[row.column]
    ' Several new episodes have one card, which is about their series.
    if row.kind = "latest_in" and usableText(card.seriesId) then return {id:card.seriesId,type:"Series",name:card.seriesName}
    return card
end function

function litCard() as dynamic
    card = cardHere()
    if hasCardMenu(card) then return card
    return invalid
end function

' What the page is about.
function aboutHere() as string
    if m.pageName = "title" then return m.item.id
    return ""
end function

' What can be done with it only where it is.
function specialHere() as dynamic
    if m.pageName <> "title" or not collectionPage(m.item) or m.collects <> true then return invalid
    return [{act:"leave",name:m.words.remove_from_collection,icon:"close"}]
end function

sub openCardMenu(card as object, page = "" as string, special = invalid as dynamic)
    if byTimer(card) then return
    facts = menuFacts(card,page,special)
    openMenu(card.name,cardChoices(card,facts,m.words))
    m.menu.card = card
    m.menu.facts = facts
    ' Some of it, such as whether there is a file, takes a request. Of what the page is about it is known already.
    if card.id = page then return
    if card.type = "Audio" or card.type = "SeriesTimer" then return
    path = "/Items/"
    if card.type = "Program" then path = "/LiveTv/Programs/"
    ask("cardFacts",path + card.id + "?userId=" + m.user,invalid,m.menu.serial)
end sub

function menuFacts(card as object, page as string, special as dynamic) as object
    facts = {page:page, special:special, collects:m.collects = true, administers:m.administers = true, subtitles:m.subtitles = true, playing:m.song <> invalid, pinned:pinAt(pinnedRows(m.current),card.id) >= 0}
    facts.keepsPlaces = isMap(m.features) and m.features.watching <> invalid
    facts.isWatching = inWatching(m.rows,card.id)
    facts.append(onAir())
    return facts
end function

' The highlight stays on what it is on, also when something comes in above it.
sub cardFactsReply(reply as object, ok as boolean)
    menu = m.menu
    if not ok or menu = invalid or menu.card = invalid or menu.serial <> reply.index or not hasCardMenu(reply.data) then return
    lit = menu.choices[menu.index]
    menu.card = reply.data
    ' The server lists the one watched last first, but the card is about the version with its own ID.
    if versionOf(menu.card,menu.card.id) <> invalid then menu.card.sourceId = menu.card.id
    menu.choices = cardChoices(menu.card,menuFacts(menu.card,menu.facts.page,menu.facts.special),m.words)
    menu.index = lesser(menu.index,menu.choices.count() - 1)
    for i = 0 to menu.choices.count() - 1
        choice = menu.choices[i]
        if choice.act = lit.act and choice.key = lit.key and choice.entry = lit.entry and choice.id = lit.id and choice.kind = lit.kind then menu.index = i
    end for
    paintMenu()
end sub

function cardMenuKey(key as string) as boolean
    menu = m.menu
    if menu.answers <> invalid then return deleteKey(key)
    if key <> "OK" and key <> "play" then return menuKey(key)
    closeMenu()
    choice = menu.choices[menu.index]
    if choice <> invalid and choice.act = "deleteFile"
        askToDeleteFile(menu.card,menu.file,choice)
    else if choice <> invalid
        useCard(choice,menu.card)
    end if
    return true
end function

sub useCard(choice as object, card as object)
    act = choice.act
    if choice.key <> invalid
        useBroadcast(choice.key,card)
    else if act = invalid
        useSong(choice,card)
    else if act = "entry"
        useEntry(m.details,choice.entry)
    else if act = "play" or act = "restart" or act = "shuffle"
        playCard(card,act)
    else if act = "music"
        useSongWay(choice.way,card)
    else if act = "queue"
        useQueuedSong(choice)
    else if act = "open" and choice.id <> invalid
        behind = invalid
        if m.nowPlaying <> invalid then behind = leaveSong()
        openOver(choice.id,behind)
    else if act = "open" and m.pageName = "title" and entryList(m.item)
        openTitle(card.id,false)
    else if act = "open"
        pressKey("OK")
    else if act = "favorite" and (songsHere() or card.id = aboutHere())
        markTitle(card,"favorite")
    else if act = "watched" or act = "favorite"
        markCard(card,act)
    else if act = "join"
        offerLists(card,choice.kind)
    else if act = "list"
        if choice.id = invalid then askListName(choice.kind,[card.id]) else joinList(choice,card)
    else if act = "leave"
        changeCard("cardLeave","/Collections/" + m.item.id + "/Items?ids=" + card.id,invalid,{list:m.item.id},{method:"DELETE"})
    else if act = "pin"
        togglePin(card)
    else if act = "drop"
        changeCard("cardDrop","/everyfin/api/watching/1/removed/" + choice.id,invalid,{id:choice.id},{method:"PUT",key:"watched"})
    else if act = "forget"
        changeCard("cardForget","/UserItems/" + choice.id + "/UserData?userId=" + m.user,{PlaybackPositionTicks:0},{card:card},{method:"POST",key:"watched"})
    else if act = "refresh"
        offerRefresh(card)
    else if act = "refreshing"
        refreshTitle(card,choice)
    else if act = "delete"
        askToDelete(card)
    else if act = "file"
        tellInPanel(m.words.media_info,fileLines(card,m.words))
    else if act = "findSubtitles"
        findSubtitles(card,fileOf(card))
    else if act = "files"
        offerFiles(card,fileOf(card))
    end if
end sub

' The page of a song lies over another one, and so does a video. Back leads to both.
sub openOver(id as string, behind as dynamic)
    if behind <> invalid and m.pageName <> "title" then m.trail.push({item:m.item,details:m.details})
    leaveForTitle()
    openTitle(id,false)
    if behind <> invalid then m.trail.peek().behind = behind
end sub

sub playCard(card as object, act as string)
    leaveForTitle()
    if isMusical(card)
        way = ""
        if act = "shuffle" then way = "mixed"
        gather(holderPath(card,m.user,act = "shuffle"),way)
        return
    end if
    if subjectQuery(card) <> ""
        playSubject(card,act = "shuffle")
        return
    end if
    m.opened = CreateObject("roTimespan")
    openTitle(card.id,true,m.item <> invalid and m.item.type = "Episode" and card.type = "Episode")
    m.playWay = act
end sub

sub markCard(card as object, key as string)
    change = markRequest(card,key)
    body = invalid
    if change.method = "POST" then body = {}
    changeCard("cardMark",change.path + "?userId=" + m.user,body,{card:card,key:key,value:change.value},change)
end sub

' It counts wherever somebody has gone meanwhile.
sub changeCard(kind as string, path as string, body as dynamic, about as object, how as object)
    m.changeSerial++
    m.changing[m.changeSerial.toStr()] = about
    ask(kind,path,body,m.changeSerial,how)
end sub

sub cardChanged(reply as object, ok as boolean)
    about = m.changing[reply.index.toStr()]
    if about = invalid then return
    m.changing.delete(reply.index.toStr())
    if reply.kind = "cardFile" or reply.kind = "cardFileGone"
        filesChanged(reply,about,ok)
        return
    end if
    if not ok
        sayRefused(reply.status)
        return
    end if
    if reply.kind = "cardGone"
        titleGone(about.card,about.page)
        return
    else if reply.kind = "cardRefresh"
        notify(m.words.refresh_started)
        return
    else if reply.kind = "cardJoin"
        notify(m.words.added_to.replace("{name}",about.name))
        listChanged(about.list)
        return
    else if reply.kind = "cardLeave"
        listChanged(about.list)
        return
    else if reply.kind = "cardDrop"
        useWatching(withoutWatching(m.rows,about.id))
        notify(m.words.removed_from_continue)
    else
        card = editableTitle(about.card)
        if reply.kind = "cardForget"
            card.userData.playbackPositionTicks = 0
        else
            applyMark(card,about)
        end if
        syncCard(card,false)
        if m.details <> invalid and m.pageName = "title" then updateCards(m.details.rows,card)
        if reply.kind = "cardForget" then placeForgotten(card)
        if reply.kind = "cardForget" or (about.key = "watched" and about.value) then useWatching(afterPlayback(m.rows,card))
    end if
    repaintCards()
    ' What comes next in a series is up to the server.
    if reply.kind = "cardMark" and about.key = "watched" and m.rows.count() > 0
        m.refresh = true
        refreshAfterStop()
    end if
end sub

' An open list has one more now, or one less.
sub listChanged(id as dynamic)
    if id = invalid then return
    for each previous in m.trail
        if previous.item <> invalid and previous.details <> invalid and previous.item.id = id then previous.details.stale = true
    end for
    if m.pageName <> "title" or m.item.id <> id then return
    if entryList(m.item)
        renewEntries(m.details)
    else
        m.details.stale = true
        renewContents()
    end if
end sub

' On the page of the title itself there is nothing to resume any more.
sub placeForgotten(card as object)
    if m.pageName <> "title" or m.item.id <> card.id then return
    m.item.userData.playbackPositionTicks = 0
    drawActions("play")
end sub

sub useWatching(rows as object)
    if m.rows.count() = 0 then return
    if rows.count() = 0
        ' It was all there was, so what Home has instead is up to the server.
        m.rows = rows
        if m.pageName = "home" then loadHome()
        return
    end if
    m.row = keepSelection(m.rows,m.row,rows)
    m.rows = rows
end sub

' The cards on the page have other marks now.
sub repaintCards()
    if m.pageName = "title" and m.item.type = "Season"
        refreshSeason()
        return
    end if
    shelves = invalid
    if m.tv <> invalid then shelves = shelvesInLive()
    if m.pageName = "home" then shelves = m.shelves
    if m.pageName = "search" then shelves = m.keyboardView.shelves
    if m.pageName = "favorites" then shelves = m.catalog.shelves
    if m.pageName = "library"
        if isRows(m.grid) then shelves = m.catalog.shelves else shelves = [m.catalog]
    end if
    if m.pageName = "title" and not entryList(m.item) then shelves = m.detailsView.shelves
    if shelves = invalid then return
    bindAgain(shelves)
    layoutCards()
end sub

sub layoutCards()
    if m.tv <> invalid
        page = topPage()
        if page = invalid
            drawListing()
        else if page.kind = "programme"
            layoutProgramme(page)
        end if
    else if m.pageName = "home"
        refreshHome()
    else if m.pageName = "search"
        layoutResults()
    else if m.pageName = "favorites"
        paintFavorites()
    else if m.pageName = "library"
        refreshLibrary()
    else if m.item.type = "Season"
        refreshSeason()
    else
        layoutTitle()
    end if
end sub
