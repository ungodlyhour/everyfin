sub drawNavigation(parent = invalid as dynamic)
    if parent = invalid then parent = m.page
    m.navRoot = parent
    s = m.s
    m.avatar = picture(m.navRoot, s.gutter - s.lineInset, s.navTop + s.barHeight + s.overlap, s.avatar, s.avatar)
    m.avatarEdge = picture(m.navRoot, s.gutter - s.lineInset, s.navTop + s.barHeight + s.overlap, s.avatar, s.avatar, "avatar-" + m.density)
    if m.face <> invalid
        loadPicture(m.avatar, "/UserImage?userId=" + m.user + "&tag=" + m.face + "&", true)
    else
        label(m.navRoot, chr(m.icons.person), s.gutter, s.navTop + s.gap, s.avatar, m.t.icon)
    end if
    drawPlaces()
    m.time = label(m.navRoot, clockTime(), s.canvas.w - s.gutter - s.navWidth, s.navTop + s.gap, s.navWidth, m.t.fact)
    m.time.visible = setting(m.current,"clock_shown") = "on"
    m.time.horizAlign = "right"
    m.time.color = m.c.textMuted
    timer = m.navRoot.createChild("Timer")
    timer.duration = 30
    timer.repeat = true
    timer.observeField("fire","refreshTime")
    timer.control = "start"
end sub

sub drawPlaces()
    s = m.s
    if m.nav <> invalid then m.navRoot.removeChild(m.nav.window)
    leftEdge = s.gutter + s.avatar + s.gap
    window = place(m.navRoot,"Group",leftEdge,s.navTop)
    width = s.canvas.w - s.gutter - s.navWidth - leftEdge
    window.clippingRect = [0,0,width * m.scale,s.navHeight * m.scale]
    strip = window.createChild("Group")
    m.nav = {window:window, strip:strip, width:width, places:[], offset:0}
    names = [m.words.home]
    for each view in m.libraries
        if view.live = true then names.push(m.words.live_tv) else names.push(view.name)
    end for
    m.nav.search = actionButton(strip,{key:"search",icon:"search",label:""},0,0,true)
    x = m.nav.search.width + s.quietGap
    for each name in names
        while len(name) > 1 and textWidth(name,m.t.label) > s.side
            name = left(name,len(name) - 1)
        end while
        entry = actionButton(strip, {key:"place", label:name}, x, 0, true)
        entry.x = x
        m.nav.places.push(entry)
        x += entry.width + s.quietGap
    end for
    heart = actionButton(strip,{key:"favorites",icon:"favorite",label:""},x,0,true)
    heart.x = x
    m.nav.places.push(heart)
    x += heart.width+s.quietGap
    gear = actionButton(strip,{key:"settings",icon:"settings",label:""},x,0,true)
    gear.x = x
    m.nav.places.push(gear)
end sub

sub focusNavigation(active as integer)
    nav = m.nav
    m.avatarEdge.uri = "pkg:/images/avatar-" + m.density + ".png"
    if active = 0 then m.avatarEdge.uri = "pkg:/images/avatar-focus-" + m.density + ".png"
    current = 1
    if m.grid <> invalid then current = m.grid.place
    if m.tv <> invalid then current = m.tv.place
    if m.music <> invalid then current = m.music.place
    if m.pageName = "settings" then current = nav.places.count()
    focusAction(nav.search,active = -2)
    if m.pageName = "search"
        current = -2
        if active <> -2 then nav.search.glyph.color = m.c.text
    end if
    for i = 0 to nav.places.count() - 1
        entry = nav.places[i]
        focusAction(entry,active = i + 1)
        if i + 1 = current
            if active <> current
                if entry.caption <> invalid then entry.caption.color = m.c.text
                if entry.glyph <> invalid then entry.glyph.color = m.c.text
            end if
            if entry.x + entry.width > nav.width + nav.offset then nav.offset = entry.x + entry.width - nav.width
            if entry.x < nav.offset then nav.offset = entry.x
        end if
    end for
    nav.strip.translation = [-nav.offset * m.scale,0]
end sub

function gridColumns(shape = "poster" as string) as integer
    s = m.s
    return int((s.canvas.w - 2 * s.gutter + s.cardGap) / (s[shape].w + s.cardGap))
end function

sub openLibrary(index as integer)
    m.turn++
    m.music = invalid
    if index < 2
        m.grid = invalid
        m.bar = 1
        if m.rows.count() > 0 then drawHome() else showPeople()
        return
    end if
    if index = m.libraries.count()+2
        m.grid = libraryList({name:m.words.favorites},gridColumns())
        m.grid.place = index
        m.grid.heart = true
        m.grid.row = 0
        showLibrary()
        return
    end if
    if index = m.libraries.count()+3
        m.grid = invalid
        enterSettings()
        return
    end if
    if m.libraries[index-2].music = true
        enterMusic(index)
        return
    end if
    if m.libraries[index-2].live = true
        m.grid = invalid
        enterLive(index)
        return
    end if
    library = m.libraries[index - 2]
    m.grid = libraryList(library,gridColumns(gridShape(library)))
    m.grid.place = index
    showLibrary()
end sub

sub showLibrary()
    if m.grid.returnToRecordings = true
        placeIndex = m.grid.place
        m.grid = invalid
        enterLive(placeIndex,invalid,false,"recordings")
        return
    end if
    if m.grid.heart = true
        showFavorites()
        return
    end if
    newPage("library")
    s = m.s
    g = m.grid
    g.jump = invalid
    for each key in g.pages
        if g.pages[key].items = invalid then g.pages[key] = invalid
    end for
    drawNavigation()
    first = m.words.films
    if g.view.series then first = m.words.series
    tabs = []
    x = s.gutter - s.actionInset
    if g.view.kind <> invalid or g.view.mixed = true then first = g.view.name
    names = [first,m.words.favorites]
    if g.parent <> invalid then names = [left(g.view.name,32)]
    for each name in names
        entry = actionButton(m.page, {key:"section",label:name},x,s.topBar,true)
        tabs.push(entry)
        x += entry.width + s.quietGap
    end for
    y = s.topBar + s.gridButton + s.sectionInset
    tools = place(m.page,"Group",s.gutter,y)
    count = label(m.page,"",s.canvas.w - s.gutter - s.buttonWidth,y + s.gap,s.buttonWidth,m.t.small)
    count.horizAlign = "right"
    top = y + s.buttonHeight + s.toolGap
    area = place(m.page,"Group",0,top)
    area.clippingRect = [0,0,s.canvas.w * m.scale,(s.canvas.h - top) * m.scale]
    stack = area.createChild("Group")
    stack.id = "posters"
    message = centred("",s.rowsTop,m.t.heading)
    m.catalog = {tabs:tabs,tools:tools,count:count,stack:stack,scroll:motion(stack.id),tiles:[],message:message,first:0}
    m.catalog.height = s.canvas.h - top
    m.catalog.letters = "#ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    m.catalog.rail = place(m.page,"Group",s.canvas.w - s.gutter + s.gap,top)
    m.catalog.stepY = (s.canvas.h - top - s.gridTop) / len(m.catalog.letters)
    drawTools()
    refreshLibrary()
end sub

sub drawTools()
    shelf = m.catalog
    if shelf.tools.getChildCount() > 0 then shelf.tools.removeChildrenIndex(shelf.tools.getChildCount(),0)
    shelf.buttons = []
    x = 0
    for each action in libraryTools(m.grid,m.words)
        b = actionButton(shelf.tools,action,x,0)
        shelf.buttons.push(b)
        x += b.width + m.s.actionSpace
    end for
end sub

sub refreshLibrary()
    g = m.grid
    if g.heart = true
        loadFavorites()
        return
    end if
    shelf = m.catalog
    selected = -1
    if g.focus = "bar" then selected = g.place
    focusNavigation(selected)
    for i = 0 to shelf.tabs.count() - 1
        entry = shelf.tabs[i]
        focusAction(entry,g.focus = "tabs" and i = g.section)
        if g.focus <> "tabs" and i = g.section then entry.caption.color = m.c.text
    end for
    for i = 0 to shelf.buttons.count() - 1
        focusAction(shelf.buttons[i],g.focus = "tools" and g.tool = i)
    end for
    for each start in pageWindow(g)
        key = pageKey(g,start)
        if g.pages[key] = invalid
            g.pages[key] = {pending:true}
            ask("library",listPath(g,m.user,start),invalid,start)
        end if
    end for
    shelf.message.text = ""
    page = g.pages[pageKey(g,g.index)]
    if page <> invalid and page.failed = true
        shelf.message.text = m.words.try_again
    else if g.total = 0
        shelf.message.text = m.words.nothing_found
    end if
    shelf.count.text = ""
    if g.total <> invalid
        pattern = m.words.items_other
        if g.total = 1 then pattern = m.words.items_one
        shelf.count.text = pattern.replace("{count}",g.total.toStr())
    end if
    drawGrid()
    drawLetters()
end sub

sub drawGrid()
    g = m.grid
    s = m.s
    shelf = m.catalog
    row = int(g.index / g.columns)
    shape = gridShape(g.view)
    stepY = s[shape].h + s.gridGap
    if g.names then stepY += s.gridCaption
    stepX = (s.canvas.w - 2 * s.gutter + s.cardGap) / g.columns
    scroll = row * stepY
    if g.total <> invalid
        rows = int((g.total + g.columns - 1) / g.columns)
        last = intAtLeast(s.gridTop + rows * stepY - s.gridGap + s.gridBottom - shelf.height,0)
        if last < scroll then scroll = last
    end if
    move = scroll - shelf.first
    shelf.first = scroll
    row = int(scroll / stepY)
    cells = g.columns * 4
    for offset = -g.columns to cells - g.columns - 1
        index = row * g.columns + offset
        if index < 0
            old = shelf.tiles[cells + offset]
            if old <> invalid then old.root.visible = false
            continue for
        end if
        slot = index mod cells
        tile = shelf.tiles[slot]
        item = gridCard(g,index)
        if item = invalid
            if tile <> invalid
                tile.root.visible = false
                tile.poster.uri = ""
                tile.id = invalid
            end if
            continue for
        end if
        if tile = invalid
            tile = makeTile(shelf.stack)
            shelf.tiles[slot] = tile
        end if
        tile.root.visible = true
        if tile.id <> item.id
            item.count = unwatchedIn(item)
            bindTile(tile,item,{kind:"library",shape:shape})
            if not libraryCard(item) then tile.detail.text = m.words.nothing_to_play
        end if
        tile.root.translation = [(s.gutter + (index mod g.columns) * stepX) * m.scale,(s.gridTop + int(index / g.columns) * stepY - scroll) * m.scale]
        tile.name.visible = g.names
        tile.detail.visible = g.names
        zoomTile(tile,index = g.index and g.focus = "cards")
    end for
    if move <> 0 and abs(move) <= stepY then glide(shelf.stack,shelf.scroll,0,move)
end sub

sub drawLetters()
    shelf = m.catalog
    g = m.grid
    s = m.s
    rail = shelf.rail
    rail.visible = g.starts <> invalid or (g.total <> invalid and g.total >= s.lettersFrom)
    if g.parent <> invalid or g.view.recordings = true then rail.visible = false
    if not rail.visible then return
    if rail.getChildCount() = 0
        for i = 1 to len(shelf.letters)
            node = label(rail,mid(shelf.letters,i,1),0,(i-1)*shelf.stepY,s.rail,m.t.small)
            node.horizAlign = "center"
        end for
    end if
    if g.focus <> "letters"
        item = gridCard(g,g.index)
        if item <> invalid then g.letter = intAtLeast(instr(1,shelf.letters,ucase(left(item.name,1))) - 1,0)
    end if
    for i = 0 to rail.getChildCount() - 1
        ink = m.c.textMuted
        if i = g.letter then ink = m.c.text
        if g.focus = "letters" and i = g.letter then ink = m.c.accent
        rail.getChild(i).color = ink
    end for
end sub

sub reloadLibrary()
    m.turn++
    g = m.grid
    g.pages = {}
    g.total = invalid
    g.jump = invalid
    g.index = 0
    drawTools()
    refreshLibrary()
end sub

sub libraryReply(reply as object, ok as boolean)
    g = m.grid
    data = reply.data
    if reply.kind = "library"
        key = pageKey(g,reply.index)
        if g.pages[key] = invalid then return
        if ok
            g.total = data.totalRecordCount
            if g.index >= g.total then g.index = intAtLeast(g.total - 1,0)
            if g.total = 0 and g.focus = "cards" then g.focus = "tabs"
            g.pages[key] = {items:data.items}
        else
            g.pages[key] = {failed:true}
        end if
    else
        jump = g.jump
        if jump = invalid or jump.serial <> reply.index then return
        if not ok
            g.jump = invalid
            openMenu(m.words.page_failed,[])
            return
        end if
        jump[reply.kind] = data.totalRecordCount
        if jump.beforeLetter = invalid or jump.ownLetter = invalid then return
        g.index = letterPlace(g,jump.beforeLetter,jump.ownLetter)
        g.jump = invalid
        g.focus = "cards"
    end if
    refreshLibrary()
    if not m.launched and m.beaconClock = invalid and reply.kind = "library" and reply.index = 0
        m.beaconClock = CreateObject("roTimespan")
        m.beacon.control = "start"
    end if
end sub

sub goToLetter()
    g = m.grid
    letter = mid(m.catalog.letters,g.letter+1,1)
    if g.order <> "SortName"
        if g.starts = letter then g.starts = invalid else g.starts = letter
        g.focus = "cards"
        reloadLibrary()
        return
    end if
    m.menuSerial++
    jump = {serial:m.menuSerial, ownLetter:0}
    g.jump = jump
    own = "nameStartsWith=" + letter
    if letter = "#"
        jump.beforeLetter = 0
        own = "nameLessThan=A"
    else
        ask("beforeLetter",listPath(g,m.user,0,"nameLessThan=" + letter),invalid,jump.serial)
    end if
    if g.descending
        jump.ownLetter = invalid
        ask("ownLetter",listPath(g,m.user,0,own),invalid,jump.serial)
    else if letter = "#"
        g.index = 0
        g.jump = invalid
        g.focus = "cards"
    end if
end sub

sub openKeyMenu(title as string, choices as object, key as dynamic)
    openMenu(title,choices)
    for i = 0 to choices.count()-1
        if choices[i].key = key
            m.menu.index = i
            m.menu.selected = i
        end if
    end for
    paintMenu()
end sub

sub libraryOptions()
    g = m.grid
    if g.parent <> invalid or g.view.recordings = true
        named = "off"
        if g.names then named = "on"
        openKeyMenu(m.words.view_titles,[{name:m.words.on,key:"on"},{name:m.words.off,key:"off"}],named)
    else if g.tool = 0
        openKeyMenu(m.words.sort,[{name:m.words.sort_name,key:"SortName"},{name:m.words.sort_added,key:"DateCreated"},{name:m.words.sort_released,key:"PremiereDate"}],g.order)
    else if g.tool = 1
        openKeyMenu(m.words.filter,[{name:m.words.all,key:""},{name:m.words.filter_is_unplayed,key:"IsUnplayed"},{name:m.words.filter_is_played,key:"IsPlayed"}],g.filter)
    else if g.tool = 3
        openSearch(g.view)
    else
        named = "off"
        if g.names then named = "on"
        openKeyMenu(m.words.view_titles,[{name:m.words.on,key:"on"},{name:m.words.off,key:"off"}],named)
    end if
end sub

sub applyLibraryOption(choice as object)
    g = m.grid
    if g.tool = 0 and g.parent = invalid and g.view.recordings <> true
        if g.order = choice.key
            g.descending = not g.descending
        else
            g.order = choice.key
            g.descending = g.order <> "SortName"
        end if
    else if g.tool = 1
        g.filter = choice.key
    else
        g.names = choice.key = "on"
        drawGrid()
        return
    end if
    g.starts = invalid
    reloadLibrary()
end sub

function libraryKey(key as string) as boolean
    if m.menu <> invalid then return menuKey(key)
    g = m.grid
    if g.jump <> invalid then g.jump = invalid
    page = g.pages[pageKey(g,g.index)]
    if key = "back"
        if g.parent <> invalid
            m.turn++
            m.grid = g.parent
            showLibrary()
            return true
        end if
        if g.focus = "bar"
            openLibrary(1)
            return true
        end if
        g.focus = "bar"
    else if key = "OK" and retryGridPage(g,page)
        g.pages.delete(pageKey(g,g.index))
    else if g.focus = "bar"
        if key = "left" or (key = "right" and g.place < m.libraries.count() + 3)
            index = g.place - 1
            if key = "right" then index = g.place + 1
            openLibrary(index)
            return true
        end if
        if key = "down" then g.focus = "tabs"
        if key = "OK" then g.focus = "cards"
    else if g.focus = "tabs"
        if key = "up" then g.focus = "bar"
        if key = "down" then g.focus = "tools"
        if key = "OK" then g.focus = "cards"
        if (key = "left" and g.section = 1) or (key = "right" and g.section = 0 and m.catalog.tabs.count() > 1)
            g.section = 1 - g.section
            g.starts = invalid
            reloadLibrary()
            return true
        end if
    else if g.focus = "tools"
        if key = "left" and g.tool > 0 then g.tool--
        if key = "right" and g.tool < m.catalog.buttons.count() - 1 then g.tool++
        if key = "up" then g.focus = "tabs"
        if key = "down" and g.total <> 0 then g.focus = "cards"
        if key = "OK"
            libraryOptions()
            return true
        end if
    else if g.focus = "letters"
        if key = "left" then g.focus = "cards"
        if key = "up"
            if g.letter > 0 then g.letter-- else g.focus = "tools"
        end if
        if key = "down" and g.letter + 1 < len(m.catalog.letters) then g.letter++
        if key = "OK" then goToLetter()
    else if key = "OK" or key = "play"
        item = gridCard(g,g.index)
        if item <> invalid
            openLibraryCard(item,key = "play")
            return true
        end if
    else if key = "up" and g.index < g.columns
        g.focus = "tools"
    else if g.total <> invalid
        before = g.index
        g.index = nextCard(g,key)
        if key = "right" and g.index = before and m.catalog.rail.visible then g.focus = "letters"
    end if
    refreshLibrary()
    return true
end function

sub openLibraryCard(item as object, play as boolean)
    if not libraryCard(item)
        openMenu(item.name,[{name:m.words.nothing_to_play}])
    else if item.type = "BoxSet"
        m.turn++
        m.grid = contentGrid(m.grid,item)
        showLibrary()
    else if item.type = "Audio" and m.grid.parent <> invalid
        items = m.grid.pages[pageKey(m.grid,m.grid.index)].items
        tracks = musicCards(items,true)
        index = 0
        for i = 0 to (m.grid.index mod m.grid.size)-1
            if items[i].type = "Audio" then index++
        end for
        startQueue(tracks,index,true)
    else
        openRelated(item,play)
    end if
end sub
