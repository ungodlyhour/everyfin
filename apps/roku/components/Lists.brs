sub listReply(reply as object, ok as boolean)
    if reply.kind = "shelf"
        partReply(reply,ok)
    else if reply.kind = "genreRow"
        genreReply(reply,ok)
    else if reply.kind = "offered"
        offeredReply(reply,ok)
    else if reply.kind = "playList"
        playListReply(reply,ok)
    else
        surpriseReply(reply,ok)
    end if
end sub

' What the tools above a list do: its order, its filters, how it looks, and playing it.
sub useTool(key as string)
    g = m.grid
    if key = "order"
        openOrders()
    else if key = "filter"
        openFilters(0)
    else if key = "look"
        openLook(0)
    else if key = "search"
        openSearch(g.view)
    else if key = "surprise"
        ask("surprise",surprisePath(g,m.user,m.words,false),invalid,0)
    else if key = "mix"
        gather(mixPath(g.whole,m.user),"")
    else if g.sections[g.section].music = true
        playMusic(key = "shuffle")
    else
        playList(key = "shuffle")
    end if
end sub

sub openOrders()
    g = m.grid
    choices = []
    selected = 0
    for each key in listOrders(g.sections[g.section])
        choice = {name:listOrder(key,m.words).name,order:key}
        if key = g.left.order
            selected = choices.count()
            if key <> "random" then choice.detail = m.words.sort_turn
        end if
        choices.push(choice)
    end for
    openMenu(m.words.sort,choices,selected)
end sub

sub openFilters(index as integer)
    g = m.grid
    choices = []
    names = g.offeredNames
    if names = invalid then names = {}
    for each group in filterGroups(g.sections[g.section])
        choices.push({name:filterGroupName(group,m.words),detail:chosenWords(g.left.choices,group,names,m.words),group:group})
    end for
    if g.left.choices.count() > 0 then choices.push({name:m.words.filter_reset,icon:"replay",reset:true})
    openMenu(m.words.filter,choices)
    if index >= choices.count() then index = choices.count()-1
    m.menu.index = index
    paintMenu()
end sub

' The list behind follows once a group is left.
sub openGroup(group as string, index as integer)
    g = m.grid
    title = filterGroupName(group,m.words)
    choices = fixedChoices(group,m.words)
    missing = choices.count() = 0
    if g.offered = invalid
        g.offered = {}
        g.offeredNames = {}
    end if
    source = choicesPath(g,group,m.user)
    if missing and g.offered[source] <> invalid
        choices = offeredChoices(group,g.offered[source])
        missing = false
    end if
    if missing then loadMenu(title,{kind:"offered",path:source}) else openMenu(title,choices)
    if not missing and choices.count() = 0 then sayInMenu(m.words.filter_nothing)
    m.menu.within = {group:group,index:index,source:source,before:g.left.choices}
    tickChoices()
end sub

sub tickChoices()
    within = m.menu.within
    ticked = {}
    for each value in itemsOf(m.grid.left.choices[within.group])
        ticked[value] = true
    end for
    for each choice in m.menu.choices
        choice.ticked = choice.value <> invalid and ticked.doesExist(choice.value)
        if choice.value <> invalid then m.grid.offeredNames[choice.value] = choice.name
    end for
    paintMenu()
end sub

sub offeredReply(reply as object, ok as boolean)
    menu = m.menu
    if menu = invalid or menu.within = invalid or menu.serial <> reply.index then return
    if not ok
        menuFailed(reply.status)
        return
    end if
    m.grid.offered[menu.within.source] = reply.data
    index = menu.within.index
    before = menu.within.before
    openGroup(menu.within.group,index)
    m.menu.within.before = before
end sub

sub openLook(index as integer)
    left = m.grid.left
    states = [m.words.off,m.words.on]
    choices = [{name:m.words.view_wide,detail:states[0],look:"wide"},{name:m.words.view_titles,detail:states[0],look:"names"}]
    if left.wide then choices[0].detail = states[1]
    if left.names then choices[1].detail = states[1]
    openMenu(m.words.view,choices)
    m.menu.index = index
    paintMenu()
end sub

' The official apps keep these under the same names, so a choice made there counts here too.
sub keepList(part as string, value as string)
    if m.grid.heading <> invalid then return
    name = keptName(m.grid.view,m.grid.sections[m.grid.section])
    if name <> "" then keepShared(name + part,value)
end sub

sub keepHow()
    name = ownName(m.grid)
    if name = "" then return
    m.current.lists = withKept(m.current.lists,name,leftHere(m.grid,m.words))
    m.memory.lists = m.current.lists
    cacheChoices()
end sub

sub keepShared(name as string, value as string)
    if not isMap(m.memory.kept) then return
    m.memory.kept[name] = value
    if name = "useEpisodeImagesInNextUpAndResume" then m.refresh = true
    requestDocument("sections",{key:"custom",id:m.memory.keptId,name:name,value:value})
end sub

sub sharedTaken(edit as object)
    if isMap(m.memory.taken) then m.memory.taken[edit.name] = edit.value
end sub

' The server has not taken it, so what it took last still holds.
sub sharedLost(edit as object, status as integer)
    if not isMap(m.memory.kept) or m.memory.kept[edit.name] = invalid or m.memory.kept[edit.name] <> edit.value then return
    before = invalid
    if isMap(m.memory.taken) then before = m.memory.taken[edit.name]
    if before = invalid then m.memory.kept.delete(edit.name) else m.memory.kept[edit.name] = before
    if edit.name = "useEpisodeImagesInNextUpAndResume" then m.refresh = true
    if m.pageName <> "settings" then return
    sayRefused(status)
    renewSettings()
end sub

sub keptReply(reply as object, ok as boolean)
    if not ok or m.sync = invalid or reply.index <> m.sync.serial then return
    m.memory.kept = reply.data.customPrefs
    m.memory.taken = {}
    m.memory.taken.append(m.memory.kept)
    m.memory.keptId = reply.data.id
    if showsEpisodes(m.memory.kept) and m.pageName = "home" and m.shelves <> invalid
        bindAgain(m.shelves)
        refreshHome()
    end if
end sub

function listMenuKey(key as string) as boolean
    menu = m.menu
    within = menu.within
    choice = menu.choices[menu.index]
    if within <> invalid and key = "back"
        closeMenu()
        if formatJson(within.before) <> formatJson(m.grid.left.choices)
            keepHow()
            reloadLibrary()
        end if
        openFilters(within.index)
        return true
    end if
    if key <> "OK" or choice = invalid then return menuKey(key)
    if within <> invalid
        if choice.value = invalid then return true
        m.grid.left.choices = toggleChoice(m.grid.left.choices,within.group,choice.value,choice.without)
        tickChoices()
    else if choice.order <> invalid
        closeMenu()
        chooseOrder(m.grid,choice.order,m.words)
        keepList("",keptOrder(m.grid,m.words))
        if m.grid.sections[m.grid.section].music = true then keepHow()
        reloadLibrary()
    else if choice.group <> invalid
        openGroup(choice.group,menu.index)
    else if choice.reset = true
        closeMenu()
        m.grid.left.choices = {}
        keepHow()
        reloadLibrary()
        openFilters(0)
    else if choice.look <> invalid
        left = m.grid.left
        left[choice.look] = not left[choice.look]
        if choice.look = "wide"
            look = "Poster"
            if left.wide then look = "Thumb"
            keepList("-_view",look)
        else
            keepHow()
        end if
        index = menu.index
        closeMenu()
        drawList()
        openLook(index)
    else
        return menuKey(key)
    end if
    return true
end function

' Whoever plays a list wants what is on screen, in its order. A shuffled one is picked by the server.
sub playList(mixed as boolean)
    g = m.grid
    if g.gathering = true then return
    g.gathering = true
    path = playablePath(g,m.user,m.words,mixed)
    if not mixed and g.ids <> invalid then path = pagePath(g,0)
    ask("playList",path)
end sub

sub playListReply(reply as object, ok as boolean)
    m.grid.gathering = false
    items = []
    for each item in itemsOf(reply.data)
        if playable(item) then items.push(item)
    end for
    if items.count() = 0
        if ok then notify(m.words.nothing_to_play) else sayRefused(reply.status)
        return
    end if
    startFilm(true,items.shift(),items)
end sub

sub playMusic(mixed as boolean)
    g = m.grid
    if g.sections[g.section].kinds = "Audio"
        if mixed
            gather(playablePath(g,m.user,m.words,true),"mixed")
        else
            playSongs(0)
        end if
    else if isMap(g.whole)
        way = ""
        if mixed then way = "mixed"
        gather(holderPath(g.whole,m.user,mixed),way)
    else
        gather(playablePath(g,m.user,m.words,true),"mixed")
    end if
end sub

' From a song of a long list on. The rest of it comes while it plays.
sub playSongs(index as integer)
    g = m.grid
    songs = loadedSongs(g,index)
    if songs.items.count() = 0 then return
    source = invalid
    if g.ids = invalid then source = {path:listPath(g)+"&enableTotalRecordCount=false&enableImageTypes=Primary&imageTypeLimit=1",next:songs.next,total:g.total}
    startQueue(songs.items,songs.index,true,source)
end sub

' Not the same title twice in a row, unless there is no other.
sub surpriseReply(reply as object, ok as boolean)
    if not ok
        sayRefused(reply.status)
        return
    end if
    for each item in itemsOf(reply.data)
        if validCard(item) and item.id <> m.surprise
            m.surprise = item.id
            openTitle(item.id,false)
            return
        end if
    end for
    path = ""
    if reply.index = 0 then path = surprisePath(m.grid,m.user,m.words,true)
    if path <> ""
        ask("surprise",path,invalid,1)
    else
        notify(m.words.nothing_found)
    end if
end sub
