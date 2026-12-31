sub drawNavigation(parent = invalid as dynamic)
    if parent = invalid then parent = m.page
    m.navRoot = parent
    s = m.s
    m.avatar = ownFace(m.navRoot, s.gutter - s.lineInset, s.navTop + s.barHeight + s.overlap)
    m.avatarEdge = picture(m.navRoot, s.gutter - s.lineInset, s.navTop + s.barHeight + s.overlap, s.avatar, s.avatar, "avatar-" + m.density)
    drawPlaces()
    m.time = label(m.navRoot, clockTime(), s.canvas.w - s.gutter - s.navWidth, s.navTop + s.gap, s.navWidth, m.t.fact)
    m.time.visible = setting(m.current,"clock_shown") = "on"
    m.time.horizAlign = "right"
    m.time.color = m.c.textMuted
    m.beside = unnotedSign(m.navRoot, 0, s.navTop + (s.navHeight - s.icon) / 2)
    signBeside(m.beside, m.time, m.t.fact, s.signGap)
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
    m.grid = invalid
    if index < 2
        m.bar = 1
        if m.rows.count() > 0 then drawHome() else showPeople()
        return
    end if
    if index = m.libraries.count()+2
        m.grid = {view:{name:m.words.favorites},heart:true,place:index,row:0,focus:"bar",pages:{}}
        showLibrary()
        return
    end if
    if index = m.libraries.count()+3
        enterSettings()
        return
    end if
    library = m.libraries[index-2]
    if library.live = true
        landing = landingTab(m.memory)
        enterLive(index,invalid,false,landing)
        m.tv.focus = "bar"
        return
    end if
    m.grid = libraryList(library,librarySections(library,m.words),m.memory)
    m.grid.place = index
    showLibrary()
end sub

' How many cards stand beside each other depends on the shape, and what is asked for at once on that.
sub shapeList(g as object)
    shape = listShape(g)
    columns = 1
    size = 50
    if shape <> "songRows"
        columns = gridColumns(shape)
        size = 3*columns
    end if
    if g.size <> size then g.pages = {}
    g.columns = columns
    g.size = size
end sub

function isRows(g as object) as boolean
    return g.sections[g.section].rows = true
end function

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
    g.parts = invalid
    g.mixing = false
    g.gathering = false
    dropPending(g)
    m.catalog = {tabs:[],letters:"#ABCDEFGHIJKLMNOPQRSTUVWXYZ"}
    if g.heading = invalid
        drawNavigation()
        x = s.gutter - s.actionInset
        strip = place(m.page,"Group",0,s.topBar)
        for each section in g.sections
            entry = actionButton(strip,{key:"section",label:left(section.name,32)},x,0,true)
            entry.x = x
            m.catalog.tabs.push(entry)
            x += entry.width + s.quietGap
        end for
        m.catalog.strip = strip
    else
        section = g.sections[0]
        y = s.titleTop
        ' Beside the tools it is in the middle of them.
        if section.music <> true and section.contents <> "Recordings" then y += (s.buttonHeight - m.t.title.height * m.t.title.fontSize) / 2
        m.catalog.heading = label(m.page,g.heading,s.gutter,y,s.titleWidth,m.t.title)
        titleFace(m.page)
    end if
    drawList()
end sub

' What stands below the tabs. Every tab has its own.
sub drawList()
    s = m.s
    g = m.grid
    shelf = m.catalog
    if shelf.below <> invalid then m.page.removeChild(shelf.below)
    shelf.below = m.page.createChild("Group")
    y = s.topBar + s.gridButton + s.sectionInset
    x = s.gutter
    line = s.buttonHeight
    shelf.root = shelf.below
    shelf.y = y
    shelf.quiet = invalid
    shelf.shelves = invalid
    shelf.tiles = invalid
    shelf.list = invalid
    shelf.tools = invalid
    shelf.count = invalid
    shelf.named = invalid
    shelf.buttons = []
    if isRows(g)
        shelf.shelves = [newShelf(shelf.below,0),newShelf(shelf.below,1),newShelf(shelf.below,2)]
        refreshLibrary()
        return
    end if
    shapeList(g)
    section = g.sections[g.section]
    gap = s.toolGap
    if section.music = true then gap = s.musicToolGap
    if g.heading <> invalid
        y = s.titleTop
        if section.music = true
            y += m.t.title.height*m.t.title.fontSize + s.musicTitleGap
        else
            x += textWidth(g.heading,m.t.title) + s.headingGap
        end if
    end if
    ' A list without any tools has no line for them.
    top = y
    if section.music <> true or filterGroups(section).count() > 0
        shelf.tools = place(shelf.below,"Group",x,y)
        right = s.canvas.w - s.gutter
        countTop = y + s.gap
        if g.heading <> invalid and section.music <> true
            right -= s.cornerWidth + s.headingGap
            countTop += s.lineInset - s.overlap
        end if
        shelf.count = label(shelf.below,"",right - s.buttonWidth,countTop,s.buttonWidth,m.t.small)
        shelf.count.horizAlign = "right"
        shelf.ends = right - s.gutter
        shelf.named = label(shelf.below,"",x,y + (s.buttonHeight - m.t.label.height * m.t.label.fontSize) / 2,s.buttonWidth,m.t.label)
        shelf.named.horizAlign = "right"
        if section.contents = "Recordings" then line = m.t.title.height * m.t.title.fontSize
        top += line + gap
    end if
    shelf.y = top
    shelf.height = s.canvas.h - top
    if listShape(g) = "songRows"
        shelf.list = newSongs(shelf.below,"songRows",top,0,[],{height:shelf.height,below:s.songsEnd,numbered:false,artists:true,albums:true,headings:[]})
        shelf.list.book = g
        shelf.list.index = g.index
    else
        area = place(shelf.below,"Group",0,top)
        area.clippingRect = [0,0,s.canvas.w * m.scale,shelf.height * m.scale]
        shelf.stack = area.createChild("Group")
        m.tileSerial++
        shelf.stack.id = "posters" + m.tileSerial.toStr()
        shelf.scroll = motion(shelf.stack.id)
        shelf.tiles = []
        shelf.first = 0
        shelf.rail = place(shelf.below,"Group",s.canvas.w - s.gutter + s.gap,top)
        shelf.stepY = (shelf.height - s.gridTop) / len(shelf.letters)
    end if
    shelf.toolKeys = ""
    refreshLibrary()
end sub

' The tools change with what is in the list. The highlight stays on the same one.
sub drawTools()
    shelf = m.catalog
    if shelf.tools = invalid then return
    g = m.grid
    actions = listTools(g,m.words)
    keys = ""
    for each action in actions
        keys += action.key + action.label + action.icon + " "
    end for
    if keys = shelf.toolKeys then return
    before = ""
    if shelf.buttons[g.tool] <> invalid then before = shelf.buttons[g.tool].key
    shelf.toolKeys = keys
    if shelf.tools.getChildCount() > 0 then shelf.tools.removeChildrenIndex(shelf.tools.getChildCount(),0)
    shelf.buttons = []
    x = 0
    for each action in actions
        if action.key = before then g.tool = shelf.buttons.count()
        b = actionButton(shelf.tools,action,x,0)
        shelf.buttons.push(b)
        x += b.width + m.s.actionSpace
    end for
    if g.tool >= actions.count() then g.tool = 0
end sub

sub refreshLibrary()
    g = m.grid
    if g.heart = true
        loadFavorites()
        return
    end if
    shelf = m.catalog
    if g.heading = invalid
        selected = -1
        if g.focus = "bar" then selected = g.place
        focusNavigation(selected)
        focusTabs()
    end if
    if isRows(g)
        askRows()
        paintRows()
        return
    end if
    drawTools()
    for i = 0 to shelf.buttons.count() - 1
        focusAction(shelf.buttons[i],g.focus = "tools" and g.tool = i)
    end for
    askPages()
    message = ""
    action = ""
    page = g.pages[pageKey(g,g.index)]
    hasFailed = page <> invalid and page.failed = true
    if hasFailed
        quietFailure(shelf,page.status)
    else if g.total = 0
        message = m.words.library_empty
        if isNarrowed(g)
            message = m.words.list_no_match
            action = m.words.filter_reset
        end if
    end if
    if not hasFailed then quietMessage(shelf,message,"",action)
    lightMessage(shelf,g.focus = "cards")
    if shelf.count <> invalid
        shelf.count.text = ""
        if g.total <> invalid and g.total > 0 then shelf.count.text = countWords(g)
    end if
    if shelf.list <> invalid
        shelf.list.index = g.index
        paintAgenda(shelf.list,g.focus = "cards")
        nameCard("")
    else
        drawGrid()
        drawLetters()
    end if
end sub

function countWords(g as object) as string
    many = m.words.items_other
    one = m.words.items_one
    if g.sections[g.section].kinds = "Audio"
        many = m.words.song_count_other
        one = m.words.song_count_one
    end if
    if g.total = 1 then many = one
    return many.replace("{count}",g.total.toStr())
end function

' There are more of them than fit. The one in use is always in sight.
sub focusTabs()
    g = m.grid
    shelf = m.catalog
    for i = 0 to shelf.tabs.count() - 1
        entry = shelf.tabs[i]
        focusAction(entry,g.focus = "tabs" and i = g.section)
        if g.focus <> "tabs" and i = g.section then entry.caption.color = m.c.text
    end for
    entry = shelf.tabs[g.section]
    over = entry.x + entry.width - (m.s.canvas.w - m.s.gutter)
    if over < 0 then over = 0
    shelf.strip.translation = [-over * m.scale,m.s.topBar * m.scale]
end sub

sub askPages()
    g = m.grid
    if g.left.order = "random" and g.ids = invalid
        if g.mixing <> true
            g.mixing = true
            ask("mixed",mixedPath(g,m.user,m.words))
        end if
        return
    end if
    for each start in pageWindow(g)
        key = pageKey(g,start)
        if g.pages[key] = invalid
            g.pages[key] = {pending:true}
            ask("library",pagePath(g,start),invalid,start)
        end if
    end for
end sub

sub askListAgain()
    g = m.grid
    if isRows(g)
        askRowsAgain(g)
        return
    end if
    starts = lostPages(g)
    if starts.count() = 0 then return
    if g.left.order = "random" and (g.ids = invalid or g.ids.count() = 0)
        g.ids = invalid
        askPages()
        return
    end if
    for each start in starts
        ask("library",pagePath(g,start),invalid,start)
    end for
end sub

function pagePath(g as object, start as integer) as string
    if g.ids = invalid then return listPath(g) + pagingQuery(start,g.size)
    ids = []
    for i = start to start + g.size - 1
        if i < g.ids.count() then ids.push(g.ids[i])
    end for
    return "/Items?userId=" + m.user + "&ids=" + ids.join(",") + pagingQuery(0,g.size)
end function

function listPath(g as object) as string
    return sectionPath(g,m.user,m.words) + startsQuery(g.starts) + orderQuery(g,m.words)
end function

sub drawGrid()
    g = m.grid
    kind = "library"
    if g.sections[g.section].music = true then kind = "music"
    names = g.left.names
    lit = paintPosters(m.catalog,g,{kind:kind,shape:listShape(g),names:names,active:g.focus = "cards"})
    message = ""
    if not names and lit <> invalid
        message = lit.name.text
        if lit.detail.text <> "" then message += " · " + lit.detail.text
    end if
    nameCard(message)
end sub

function posterStep(shape as string, names as boolean) as integer
    height = m.s[shape].h + m.s.gridGap
    if names then height += m.s.gridCaption
    return height
end function

' Posters in rows and columns, those of the one in use first as far as the list goes on. Returns that one.
function paintPosters(shelf as object, g as object, style as object) as dynamic
    s = m.s
    row = int(g.index / g.columns)
    stepY = posterStep(style.shape,style.names)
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
    lit = invalid
    ' One row above what is in sight, and what comes in below while it scrolls.
    cells = g.columns * intAtLeast(int(shelf.height / stepY) + 3,4)
    for slot = cells to shelf.tiles.count() - 1
        if shelf.tiles[slot] <> invalid then shelf.tiles[slot].root.visible = false
    end for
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
            bindTile(tile,item,style)
            if not libraryCard(item) then tile.detail.text = m.words.nothing_to_play
        end if
        tile.root.translation = [(s.gutter + (index mod g.columns) * stepX) * m.scale,(s.gridTop + int(index / g.columns) * stepY - scroll) * m.scale]
        tile.name.visible = style.names and item.type <> "MusicGenre"
        tile.detail.visible = style.names
        zoomTile(tile,index = g.index and style.active and m.menu = invalid)
        if index = g.index then lit = tile
    end for
    if move <> 0 and abs(move) <= stepY then glide(shelf.stack,shelf.scroll,0,move)
    return lit
end function

' Without titles below the cards, the one in use has its name beside the tools.
sub nameCard(message as string)
    shelf = m.catalog
    if shelf.named = invalid then return
    s = m.s
    begins = shelf.tools.translation[0] / m.scale
    for each b in shelf.buttons
        begins += b.width + s.actionSpace
    end for
    ends = m.s.canvas.w - s.gutter
    if shelf.count.text <> "" then ends = shelf.ends + s.gutter - textWidth(shelf.count.text,m.t.small) - s.headingGap
    write(shelf.named, message)
    shelf.named.translation = [begins * m.scale,shelf.named.translation[1]]
    shelf.named.width = (ends - begins) * m.scale
end sub

sub drawLetters()
    shelf = m.catalog
    g = m.grid
    s = m.s
    rail = shelf.rail
    rail.visible = hasLetters(g,s.lettersFrom)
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

' The list anew, after its order or what it was narrowed down by has changed.
sub reloadLibrary()
    m.turn++
    g = m.grid
    g.pages = {}
    g.total = invalid
    g.ids = invalid
    g.mixing = false
    g.jump = invalid
    g.index = 0
    refreshLibrary()
end sub

sub chooseSection(index as integer)
    m.turn++
    g = m.grid
    useSection(g,index)
    g.rows = invalid
    g.parts = invalid
    g.mixing = false
    drawList()
end sub

' What a tile and the marks count on. A place whose title is gone stays empty.
sub readyCards(items as object)
    for each item in items
        if item = invalid then continue for
        numberEntry(item)
        item.caption = ""
        if not isMap(item.userData) then item.userData = {}
        if isMap(item.imageTags) then item.primary = item.imageTags.primary
    end for
end sub

sub libraryReply(reply as object, ok as boolean)
    g = m.grid
    data = reply.data
    kind = reply.kind
    if kind = "library"
        key = pageKey(g,reply.index)
        if g.pages[key] = invalid then return
        if ok
            items = data.items
            if g.ids = invalid
                g.total = data.totalRecordCount
            else
                items = inOrder(g.ids,reply.index,g.size,items)
            end if
            readyCards(items)
            g.pages[key] = {items:items}
        else
            g.pages[key] = {failed:true,status:reply.status}
            tryLater(reply.status)
        end if
    else if kind = "mixed"
        g.mixing = false
        g.ids = []
        g.pages = {}
        if ok
            for each item in data.items
                if isMap(item) and usableText(item.id) then g.ids.push(item.id)
            end for
            g.total = g.ids.count()
        else
            g.pages[pageKey(g,g.index)] = {failed:true,status:reply.status}
            tryLater(reply.status)
        end if
    else
        jump = g.jump
        if jump = invalid or jump.serial <> reply.index then return
        if not ok
            g.jump = invalid
            sayRefused(reply.status)
            return
        end if
        jump[kind] = data.totalRecordCount
        if jump.beforeLetter = invalid or jump.ownLetter = invalid then return
        g.index = letterPlace(g,jump.beforeLetter,jump.ownLetter)
        g.jump = invalid
        g.focus = "cards"
    end if
    if g.total <> invalid
        if g.index >= g.total then g.index = intAtLeast(g.total - 1,0)
        if g.total = 0 and g.focus = "cards" and not isNarrowed(g) then leaveCards()
    end if
    refreshLibrary()
    if kind = "library" and reply.index = 0 then beginLaunchClock()
end sub

' Up from the cards, or away from a list that turned out to be empty.
sub leaveCards()
    g = m.grid
    if m.catalog.buttons <> invalid and m.catalog.buttons.count() > 0
        g.focus = "tools"
    else if g.heading = invalid
        g.focus = "tabs"
    end if
end sub

sub goToLetter()
    g = m.grid
    letter = mid(m.catalog.letters,g.letter+1,1)
    if not inNameOrder(g)
        starts = letter
        if g.starts = letter then starts = invalid
        g.starts = starts
        g.focus = "cards"
        reloadLibrary()
        return
    end if
    m.menuSerial++
    jump = {serial:m.menuSerial, ownLetter:0}
    g.jump = jump
    if letter = "#"
        jump.beforeLetter = 0
    else
        ask("beforeLetter",letterPath(g,"&nameLessThan=" + letter),invalid,jump.serial)
    end if
    if isTurned(g,m.words)
        jump.ownLetter = invalid
        ask("ownLetter",letterPath(g,startsQuery(letter)),invalid,jump.serial)
    else if letter = "#"
        g.index = 0
        g.jump = invalid
        g.focus = "cards"
    end if
end sub

function letterPath(g as object, range as string) as string
    return sectionPath(g,m.user,m.words) + range + "&enableTotalRecordCount=true&limit=1&enableImages=false"
end function

function libraryKey(key as string) as boolean
    if m.menu <> invalid then return listMenuKey(key)
    g = m.grid
    g.jump = invalid
    if key = "back"
        if g.heading <> invalid
            leaveList()
        else if g.focus = "bar"
            openLibrary(1)
        else
            g.focus = "bar"
            refreshLibrary()
        end if
        return true
    end if
    if g.focus = "bar"
        if key = "left" or (key = "right" and g.place < m.libraries.count() + 3)
            index = g.place - 1
            if key = "right" then index = g.place + 1
            openLibrary(index)
            return true
        end if
        if key = "down" then g.focus = "tabs"
        if key = "OK" then g.focus = "cards"
    else if g.focus = "tabs"
        index = g.section
        if key = "up" then g.focus = "bar"
        if key = "OK" then g.focus = "cards"
        if key = "down"
            g.focus = "cards"
            if m.catalog.buttons.count() > 0 then g.focus = "tools"
        end if
        if key = "left" and index > 0 then index--
        if key = "right" and index + 1 < g.sections.count() then index++
        if index <> g.section
            chooseSection(index)
            return true
        end if
    else if isRows(g)
        return rowsKey(key)
    else if g.focus = "tools"
        if key = "left" and g.tool > 0 then g.tool--
        if key = "right" and g.tool < m.catalog.buttons.count() - 1 then g.tool++
        if key = "up" and g.heading = invalid then g.focus = "tabs"
        if key = "down" and (g.total <> 0 or isNarrowed(g)) then g.focus = "cards"
        if key = "OK"
            useTool(m.catalog.buttons[g.tool].key)
            return true
        end if
    else if g.focus = "letters"
        if key = "left" then g.focus = "cards"
        if key = "up"
            if g.letter > 0 then g.letter-- else g.focus = "tools"
        end if
        if key = "down" and g.letter + 1 < len(m.catalog.letters) then g.letter++
        if key = "OK" then goToLetter()
    else
        return cardsKey(g,key)
    end if
    refreshLibrary()
    return true
end function

function cardsKey(g as object, key as string) as boolean
    page = g.pages[pageKey(g,g.index)]
    if key = "OK" and retryGridPage(g,page)
        g.pages.delete(pageKey(g,g.index))
        if g.ids <> invalid and g.ids.count() = 0 then g.ids = invalid
        refreshLibrary()
        return true
    end if
    if g.total = 0
        if key = "up" then leaveCards()
        if key = "OK"
            g.left.choices = {}
            keepHow()
            g.starts = invalid
            reloadLibrary()
        else
            refreshLibrary()
        end if
        return true
    end if
    if m.catalog.list <> invalid
        if key = "left" or (key = "up" and g.index = 0)
            leaveCards()
        else if key = "OK"
            holdOK()
            return true
        else if key = "options"
            entryHeld()
            return true
        else if key = "play"
            songChosen()
            return true
        else if moveAgenda(m.catalog.list,key)
            g.index = m.catalog.list.index
        else
            return true
        end if
        refreshLibrary()
        return true
    end if
    if key = "OK" or key = "play"
        item = gridCard(g,g.index)
        if item <> invalid then openLibraryCard(item,key = "play")
        return true
    end if
    if key = "up" and g.index < g.columns
        leaveCards()
    else if g.total <> invalid
        before = g.index
        g.index = nextCard(g,key)
        if key = "right" and g.index = before and m.catalog.rail.visible then g.focus = "letters"
    end if
    refreshLibrary()
    return true
end function

sub openLibraryCard(item as object, play as boolean)
    if item.type = "All" and item.list <> invalid
        about = item.list
        page = listPage(m.grid,{name:about.name},{key:"about",name:about.name,kinds:about.kinds,shape:about.shape,music:about.kinds = "Audio"},{})
        chooseOrder(page,"released",m.words)
        openList(page,about.query)
    else if item.type = "All"
        openList(listPage(m.grid,{id:m.grid.view.id,name:item.genre.name,collection:m.grid.view.collection},genreSection(m.grid.view,item.genre.name),{}),"genreIds="+item.genre.id)
    else if item.type = "MusicGenre"
        if play
            gather(holderPath(item,m.user),"")
            return
        end if
        page = listPage(m.grid,{name:item.name},albumSection(m.words),{lists:m.memory.lists})
        page.whole = item
        openList(page,"genreIds="+item.id)
    else if item.type = "Studio"
        openList(listPage(m.grid,{name:item.name},subjectSection(item.name),{}),"studioIds="+item.id)
    else if item.type = "Folder" or item.type = "CollectionFolder" or item.folder = true
        if item.allRecorded = true
            openList(listPage(m.grid,{name:item.name},{key:"contents",name:item.name,contents:"Recordings",shape:"wide"},{}))
        else
            openList(listPage(m.grid,{id:item.id,name:item.name},folderSection(item.name),{}))
        end if
    else if not libraryCard(item)
        openMenu(item.name,[{name:m.words.nothing_to_play}])
    else
        openRelated(item,play)
    end if
end sub

function genreSection(view as object, name as string) as object
    return {key:"about",name:name,kinds:holdings(view),shape:"poster"}
end function

' A list over the page that is open. Back leads there again, also to the page of a title and to a search.
sub openList(page as object, about = "" as string)
    m.turn++
    page.about = about
    if m.pageName = "title" or m.pageName = "search"
        if m.pageName = "title" then m.trail.push({item:m.item,details:m.details})
        page.over = m.trail
        page.find = m.find
        m.trail = []
        m.find = invalid
        m.item = invalid
        m.details = invalid
    end if
    m.grid = page
    showLibrary()
end sub

sub leaveList()
    m.turn++
    page = m.grid
    m.grid = page.parent
    if page.over = invalid
        showLibrary()
        return
    end if
    m.find = page.find
    m.trail = page.over
    leaveTitle()
end sub
