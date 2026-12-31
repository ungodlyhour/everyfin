sub drawHome(initial = false as boolean)
    if m.rows.count() = 0
        if m.lastStop = invalid
            loadHome()
        else
            waiting()
            m.pageName = "empty"
        end if
        return
    end if
    newPage("home")
    s = m.s
    m.posters = []
    m.backdrop = picture(m.page, s.canvas.w - s.backdrop.w, 0, s.backdrop.w, s.backdrop.h)
    m.backdrop.id = "wall"
    m.backdrop.observeField("loadStatus", "backdropReady")
    m.loadingWall = false
    m.loadedWall = ""
    m.wallPath = ""
    if m.smooth
        m.overlay = picture(m.page, s.canvas.w - s.backdrop.w, 0, s.backdrop.w, s.backdrop.h)
        m.overlay.id = "overlay"
        m.overlay.opacity = 0
        m.overlay.observeField("loadStatus", "backdropReady")
        m.fade = m.page.createChild("Animation")
        m.fade.duration = m.look.durations.backdropFade / 1000
        m.blend = m.fade.createChild("FloatFieldInterpolator")
        m.blend.key = [0,1]
        m.blend.fieldToInterp = "overlay.opacity"
    end if
    m.delay = m.page.createChild("Timer")
    m.delay.duration = m.look.durations.backdropDelay / 1000
    m.delay.observeField("fire", "loadBackdrop")
    backdropFades()
    drawNavigation()
    topY = s.topBar + s.headGap
    m.heading = label(m.page, "", s.gutter, topY - s.smallGap, s.titleWidth, m.t.display)
    m.subheading = label(m.page, "", s.gutter, topY + s.factsTop - s.lineInset, s.titleWidth, m.t.heading)
    m.facts = factsLine(m.page, s.gutter, topY + s.factsTop, s.summaryWidth)
    m.summary = storyLabels(m.page, s.summaryWidth, 2)
    m.shelves = []
    window = place(m.page, "Group", 0, s.rowsTop)
    window.clippingRect = [0, 0, s.canvas.w * m.scale, (s.canvas.h - s.rowsTop) * m.scale]
    m.stack = place(window, "Group", 0, 0)
    m.stack.id = "stack"
    m.scroll = motion("stack")
    ' As many as there is room for, and one that slides out.
    for i = 0 to int((s.canvas.h - s.rowsTop) / (s.wide.h + s.rowExtra)) + 1
        m.shelves.push(newShelf(m.stack, i))
    end for
    refreshHome()
    if not initial then refreshAfterStop()
    if not m.launched
        if setting(m.current,"backdrops") = "on" then m.posters.push(m.backdrop)
        if m.face <> invalid then m.posters.push(m.avatar)
    end if
end sub

sub backdropFades()
    s = m.s
    for each axis in ["w","h"]
        picture(m.page, s.canvas.w - s.backdrop.w - s.overlap, 0, s.backdrop.w + s.overlap, s.backdrop.h + s.overlap, "fade-" + axis + "-" + m.density)
    end for
end sub

function newShelf(parent as object, index as integer) as object
    area = place(parent, "Group", 0, 0)
    heading = label(area, "", m.s.gutter, 0, m.s.titleWidth, m.t.heading)
    strip = place(area, "Group", 0, 0)
    strip.id = "strip" + index.toStr()
    return {left:0, area:area, heading:heading, strip:strip, content:place(strip,"Group",0,0), slide:motion(strip.id), tiles:[]}
end function

function motion(name as string) as dynamic
    if not m.smooth then return invalid
    animation = m.page.createChild("Animation")
    animation.duration = m.look.durations.scrollDuration / 1000
    animation.easeFunction = "outCubic"
    slide = animation.createChild("Vector2DFieldInterpolator")
    slide.key = [0,1]
    slide.fieldToInterp = name + ".translation"
    return {animation:animation, slide:slide}
end function

sub glide(node as object, effect as dynamic, dx as float, dy as float)
    if effect = invalid then return
    effect.animation.control = "stop"
    node.translation = [0,0]
    if dx = 0 and dy = 0 then return
    effect.slide.keyValue = [[dx * m.scale, dy * m.scale],[0,0]]
    effect.animation.control = "start"
end sub

sub refreshTime()
    if m.time = invalid or m.tv <> invalid then return
    m.time.text = clockTime()
    signBeside(m.beside, m.time, m.t.fact, m.s.signGap)
end sub

sub loadBackdrop()
    if m.pageName <> "home" or m.backdrop = invalid then return
    if setting(m.current,"backdrops") = "off" then return
    if m.loadingWall or m.wanted = m.loadedWall then return
    m.wallPath = m.wanted
    m.loadingWall = true
    m.nextWall = m.backdrop
    if m.smooth and m.loadedWall <> "" and not m.onOverlay then m.nextWall = m.overlay
    loadPicture(m.nextWall, m.wallPath)
    backdropReady()
end sub

sub backdropReady()
    if m.pageName <> "home" or not m.loadingWall then return
    status = m.nextWall.loadStatus
    if status <> "ready" and status <> "failed" then return
    m.loadingWall = false
    if status = "ready"
        if m.smooth and m.loadedWall <> ""
            m.fade.control = "stop"
            if m.onOverlay
                m.blend.keyValue = [1,0]
            else
                m.blend.keyValue = [0,1]
            end if
            m.onOverlay = not m.onOverlay
            m.fade.control = "start"
        else
            m.onOverlay = false
        end if
        m.loadedWall = m.wallPath
    end if
    if m.wanted <> m.wallPath then m.delay.control = "start"
end sub

sub describeCard(item as object)
    write(m.heading, item.name)
    write(m.subheading, "")
    extra = 0
    facts = []
    if item.type = "Episode"
        if item.seriesName <> invalid then write(m.heading, item.seriesName)
        write(m.subheading, item.name)
        extra = m.s.episodeGap
    end if
    if item.type = "Program"
        addKnown(facts, airing(item))
        addKnown(facts, item.channelName)
    end if
    facts.append(cardFacts(item, m.words))
    tellFacts(m.facts, facts)
    y = m.s.topBar + m.s.headGap + extra
    m.facts.root.translation = [m.s.gutter * m.scale, (y + m.s.factsTop) * m.scale]
    ' The rows begin higher with everything larger.
    count = lesser(int((m.s.rowsTop - m.s.gap - y - m.s.overviewTop) / m.s.summaryLeading), 2)
    if item.lines = invalid or item.readable <> m.readable or item.most <> count
        item.readable = m.readable
        item.most = count
        item.lines = []
        if count > 0 then item.lines = storyLines(item.overview, m.s.summaryWidth, count)
    end if
    putStory(m.summary, item.lines, y + m.s.overviewTop)
    m.wanted = pictureOf(item, "wall")
    m.delay.control = "stop"
    m.delay.control = "start"
end sub

' The same column keeps its slot. A one-card move replaces at most one poster.
sub putCard(shelf as object, row as object, col as integer, stepX as integer, selected as boolean)
    tile = shelf.tiles[col mod shelf.slots]
    tile.root.visible = true
    tile.root.translation = [(m.s.gutter + col * stepX) * m.scale, m.s.cardTop * m.scale]
    item = row.items[col]
    if tile.id <> item.id or tile.shape <> row.shape or tile.kind <> row.kind then bindTile(tile, item, row)
    zoomTile(tile, selected)
    if not m.launched and (m.pageName = "home" or m.pageName = "library") then m.posters.push(tile.poster)
    if selected then m.focus = tile.root
end sub

sub along(row as object, previous as integer, shelf = invalid as dynamic)
    if row.column = previous then return
    if shelf = invalid then shelf = m.shelves[0]
    stepX = m.s[row.shape].w + m.s.cardGap
    offset = rowOffset(row.items.count(), row.column, stepX, m.s.canvas.w - shelf.left - m.s.gutter * 2 + m.s.cardGap)
    zoomTile(shelf.tiles[previous mod shelf.slots], false)
    tile = shelf.tiles[row.column mod shelf.slots]
    zoomTile(tile, true)
    m.focus = tile.root
    if offset <> row.offset
        first = firstPicture(offset, stepX, row.items.count(), shelf.slots)
        if first > row.first then putCard(shelf, row, first + shelf.slots - 1, stepX, false)
        if first < row.first then putCard(shelf, row, first, stepX, false)
        shelf.content.translation = [-offset * m.scale, 0]
        glide(shelf.strip, shelf.slide, offset - row.offset, 0)
        row.first = first
        row.offset = offset
    end if
    if m.pageName = "home" then describeCard(row.items[row.column])
end sub

sub layoutShelf(shelf as object, row as object, index as integer, y as integer, active as boolean)
    s = m.s
    size = s[row.shape]
    stepX = size.w + s.cardGap
    ' While a panel is open, nothing on the page behind it is lit.
    active = active and m.menu = invalid
    shelf.area.translation = [0, y * m.scale]
    write(shelf.heading, row.title)
    shelf.heading.color = m.c.textMuted
    if active then shelf.heading.color = m.c.text
    offset = rowOffset(row.items.count(), row.column, stepX, s.canvas.w - shelf.left - s.gutter * 2 + s.cardGap)
    shelf.slots = int((s.canvas.w - shelf.left) / stepX) + 3
    if shelf.slots > row.items.count() then shelf.slots = row.items.count()
    while shelf.tiles.count() < shelf.slots
        shelf.tiles.push(makeTile(shelf.content))
    end while
    row.first = firstPicture(offset, stepX, row.items.count(), shelf.slots)
    row.offset = offset
    shelf.index = index
    shelf.content.translation = [-offset * m.scale, 0]
    for col = row.first to row.first + shelf.slots - 1
        putCard(shelf, row, col, stepX, active and col = row.column)
    end for
    for j = shelf.slots to shelf.tiles.count() - 1
        tile = shelf.tiles[j]
        tile.root.visible = false
        tile.poster.uri = ""
        tile.id = invalid
    end for
    glide(shelf.strip, shelf.slide, 0, 0)
end sub

sub refreshHome(change = 0 as integer)
    s = m.s
    if not m.launched then m.posters = []
    y = 0
    dy = 0
    if change = 1
        m.shelves.push(m.shelves.shift())
        dy = s[m.rows[m.row - 1].shape].h + s.rowExtra
    else if change = -1
        m.shelves.unshift(m.shelves.pop())
        dy = -(s[m.rows[m.row].shape].h + s.rowExtra)
    end if
    focusNavigation(m.bar)
    last = m.shelves.count() - 1
    for i = 0 to last
        shelf = m.shelves[i]
        index = m.row + i
        if i = last
            ' Keep the row that is sliding out, with at most one above or below.
            shelf.area.visible = m.smooth and change <> 0 and shelf.index <> invalid
            if change = 1 then shelf.area.translation = [0, -dy * m.scale]
            continue for
        end if
        shelf.area.visible = index < m.rows.count()
        if not shelf.area.visible
            clearShelf(shelf)
            continue for
        end if
        row = m.rows[index]
        size = s[row.shape]
        layoutShelf(shelf, row, index, y, i = 0 and m.bar < 0)
        y += size.h + s.rowExtra
    end for
    if change <> 0 then glide(m.stack, m.scroll, 0, dy)
    row = m.rows[m.row]
    describeCard(row.items[row.column])
end sub

sub navigate(key as string)
    before = m.row
    destination = homeDestination(m.bar, m.row, key)
    if destination = "exit"
        m.top.request = {kind:"exit"}
        return
    else if destination = "top"
        m.row = 0
        m.bar = -1
    else if destination = "place"
        if (key = "left" and m.bar = 1) or (key = "right" and m.bar = 0)
            openSearch()
            return
        end if
        if key = "right" and m.bar = 1
            openLibrary(2)
            return
        end if

    else if destination = "bar"
        m.bar = 1
    else
        row = m.rows[m.row]
        previous = row.column
        m.row = moveFocus(m.rows, m.row, key)
        if key = "left" or key = "right"
            along(row, previous)
            return
        end if
    end if
    if abs(m.row - before) > 1
        glide(m.stack, m.scroll, 0, 0)
        refreshHome()
    else
        refreshHome(m.row - before)
    end if
end sub
