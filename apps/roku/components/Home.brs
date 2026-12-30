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
    m.facts = label(m.page, "", s.gutter, topY + s.factsTop, s.summaryWidth, m.t.fact)
    m.facts.color = m.c.textMuted
    m.summary = storyLabels(m.page, s.summaryWidth, 2)
    m.shelves = []
    window = place(m.page, "Group", 0, s.rowsTop)
    window.clippingRect = [0, 0, s.canvas.w * m.scale, (s.canvas.h - s.rowsTop) * m.scale]
    m.stack = place(window, "Group", 0, 0)
    m.stack.id = "stack"
    m.scroll = motion("stack")
    for i = 0 to 2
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
    if m.time <> invalid and m.tv = invalid then m.time.text = clockTime()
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
    m.heading.text = item.name
    m.subheading.text = ""
    extra = 0
    facts = []
    if item.type = "Episode"
        if item.seriesName <> invalid then m.heading.text = item.seriesName
        m.subheading.text = item.name
        extra = m.s.episodeGap
        facts.push(seasonPart(item))
    end if
    if item.type = "Program"
        if hasAirtime(item) then facts.push(airing(item))
        if item.channelName <> invalid then facts.push(item.channelName)
    end if
    if item.productionYear <> invalid then facts.push(item.productionYear.toStr())
    if item.runTimeTicks <> invalid and item.type <> "Program" then facts.push(durationText(item.runTimeTicks, m.words))
    if item.officialRating <> invalid and item.officialRating <> "" then facts.push(item.officialRating)
    if item.communityRating <> invalid then facts.push(item.communityRating.toStr())
    resolution = quality(item, m.words.filter_is_sd)
    if resolution <> "" then facts.push(resolution)
    m.facts.text = facts.join("     ")
    y = m.s.topBar + m.s.headGap + extra
    m.facts.translation = [m.s.gutter * m.scale, (y + m.s.factsTop) * m.scale]
    if item.lines = invalid then item.lines = storyLines(item.overview, m.s.summaryWidth, 2)
    putStory(m.summary, item.lines, y + m.s.overviewTop)
    m.wanted = pictureOf(item, true, true)
    m.delay.control = "stop"
    m.delay.control = "start"
end sub

function makeTile(parent as object) as object
    s = m.s
    root = place(parent, "Group", 0, s.cardTop)
    art = place(root, "Group", 0, 0)
    clipped = art
    if m.smooth and m.pageName = "title" then clipped = place(art, "MaskGroup", 0, 0)
    fill = panel(clipped, 0, 0, s.wide.w, s.wide.h)
    poster = picture(clipped, 0, 0, s.wide.w, s.wide.h)
    bar = panel(art, s.lineInset, 0, s.wide.w, s.barHeight)
    bar.color = m.c.ahead
    progress = panel(art, s.lineInset, 0, s.wide.w, s.barHeight)
    progress.color = m.c.accent
    tick = picture(art, 0, s.lineInset, s.tick, s.tick, "sign")
    label(tick, chr(m.icons.watched), 0, 0, s.tick, m.t.watched)
    badge = picture(art, 0, s.lineInset, s.count, s.count, "tick")
    mark = label(badge, "", 0, (s.count - m.t.count.fontSize) / 2, s.count, m.t.count)
    mark.horizAlign = "center"
    edge = picture(art, 0, 0, s.wide.w, s.wide.h, "wide-" + m.density)
    name = label(root, "", 0, 0, s.wide.w, m.t.small)
    detail = label(root, "", 0, 0, s.wide.w, m.t.detail)
    return {root:root, art:art, fill:fill, poster:poster, clipped:clipped, bar:bar, progress:progress, tick:tick, badge:badge, mark:mark, edge:edge, name:name, detail:detail}
end function

sub bindTile(tile as object, item as object, row as object)
    s = m.s
    size = s[row.shape]
    w = size.w
    h = size.h
    for each node in [tile.fill, tile.poster, tile.name, tile.detail]
        node.width = int(w * m.scale + 0.5)
    end for
    tile.fill.height = int(h * m.scale + 0.5)
    tile.poster.height = tile.fill.height
    noFace = (item.type = "Person" or item.type = "MusicArtist") and item.primary = invalid
    tile.fill.color = m.c.surface
    missing = (m.pageName = "search" or m.pageName = "favorites" or m.pageName = "library" or m.pageName = "music" or (m.pageName = "title" and recordPage(m.item))) and isMap(item.imageTags) and item.imageTags.primary = invalid and item.albumPrimaryImageTag = invalid and row.shape <> "wide"
    if item.folder = true then missing = true
    if noFace or missing
        tile.fill.color = m.c.surfaceRaised
        tile.poster.uri = ""
        emptyPicture(tile,item,w,h,row.shape)
    else if item.type = "Group"
        loadPicture(tile.poster, pictureOf(item.example, true))
        if tile.shade = invalid
            tile.shade = picture(tile.poster, 0, 0, w, h, "shared-" + m.density)
            tile.symbol = label(tile.shade, "", s.sharedInset, s.sharedInset, s.tick, m.t.watched)
            tile.symbol.color = m.c.text
            tile.title = label(tile.shade, "", s.sharedInset, h - s.sharedInset - m.t.heading.fontSize * m.t.heading.height, w - 2 * s.sharedInset, m.t.heading)
        end if
        tile.symbol.text = chr(m.icons[item.icon])
        tile.title.text = item.name
    else
        if item.type = "TvChannel"
            tile.poster.loadWidth = tile.poster.width
            tile.poster.loadHeight = tile.poster.height
            tile.poster.loadDisplayMode = "scaleToFit"
            tile.poster.uri = m.server + pictureOf(item,false) + "format=Png&maxWidth=" + int(tile.poster.width).toStr() + "&maxHeight=" + int(tile.poster.height).toStr()
        else
            loadPicture(tile.poster, pictureOf(item, row.shape = "wide"), item.type = "Person" or item.type = "MusicArtist")
        end if
    end if
    if tile.placeholder <> invalid then tile.placeholder.visible = noFace or missing
    tile.name.text = item.name
    tile.name.translation = [0, (h + s.captionTop) * m.scale]
    tile.detail.translation = [0, (h + s.detailTop) * m.scale]
    tile.detail.text = ""
    if item.productionYear <> invalid then tile.detail.text = item.productionYear.toStr()
    tile.name.horizAlign = "left"
    if row.shape = "round" then tile.name.horizAlign = "center"
    if item.type = "Audio" or (item.type = "MusicAlbum" and row.kind <> "albums")
        tile.detail.text = artistLine(item)
    else if item.type = "Person" or item.type = "MusicArtist"
        tile.detail.text = item.caption
    else if item.type = "Group"
        tile.name.text = item.caption
    else if item.type = "Program"
        tile.detail.text = airing(item)
        if item.channelName <> invalid
            if tile.detail.text <> "" then tile.detail.text += " · "
            tile.detail.text += item.channelName
        end if
    else if row.kind = "episodes_in_season"
        tile.detail.text = episodeCaption(item, m.words)
    else if item.type = "Episode"
        if item.seriesName <> invalid then tile.name.text = item.seriesName
        tile.detail.text = seasonPart(item) + " · " + item.name
    end if
    tile.tick.translation = [(w - s.lineInset - s.tick) * m.scale, s.lineInset * m.scale]
    tile.tick.visible = row.kind <> "music" and row.kind <> "albums" and row.kind <> "latest_in" and isMap(item.userData) and item.userData.played = true
    tile.badge.translation = [(w - s.lineInset - s.count) * m.scale, s.lineInset * m.scale]
    tile.badge.visible = row.kind = "latest_in" and item.count <> invalid and item.count > 1
    if row.kind = "library"
        tile.badge.visible = not tile.tick.visible and item.count <> invalid and item.count > 0
        tile.badge.uri = "pkg:/images/sign.png"
        tile.mark.color = m.c.text
    end if
    if tile.badge.visible
        tile.mark.text = item.count.toStr()
        if item.count > s.maxCount then tile.mark.text = s.maxCount.toStr() + "+"
    end if
    pct = elapsedShare(item)
    tile.bar.visible = pct > 0
    tile.progress.visible = tile.bar.visible
    tile.bar.translation = [s.lineInset * m.scale, (h - s.lineInset - s.barHeight) * m.scale]
    tile.progress.translation = tile.bar.translation
    tile.bar.width = (w - 2 * s.lineInset) * m.scale
    tile.progress.width = tile.bar.width * pct
    if tile.clipped.subtype() = "MaskGroup" and tile.shape <> row.shape
        tile.clipped.maskUri = "pkg:/images/mask-" + row.shape + "-" + m.density + ".png"
    end if
    tile.id = item.id
    tile.active = invalid
    tile.shape = row.shape
    tile.kind = row.kind
end sub

sub zoomTile(tile as object, active as boolean)
    if tile.active = active then return
    animate = m.smooth and tile.active <> invalid
    tile.active = active
    size = m.s[tile.shape]
    if tile.shape = "face" then size = {w:m.s.face, h:m.s.face}
    scale = 1
    rim = 0
    name = tile.shape
    tile.name.color = m.c.textMuted
    if active
        rim = m.s.border
        scale = m.s.zoom
        name += "-focus"
        tile.name.color = m.c.text
    end if
    origin = [(1 - scale) * size.w * m.scale / 2, (1 - scale) * size.h * m.scale / 2]
    if animate
        if tile.zoom = invalid
            m.tileSerial++
            tile.art.id = "art" + m.tileSerial.toStr()
            tile.zoom = motion(tile.art.id)
            tile.zoom.animation.duration = m.look.durations.focusDuration / 1000
            tile.zoom.size = tile.zoom.animation.createChild("Vector2DFieldInterpolator")
            tile.zoom.size.key = [0,1]
            tile.zoom.size.fieldToInterp = tile.art.id + ".scale"
        end if
        tile.zoom.animation.control = "stop"
        tile.zoom.slide.keyValue = [tile.art.translation, origin]
        tile.zoom.size.keyValue = [tile.art.scale, [scale,scale]]
        tile.zoom.animation.control = "start"
    else
        if tile.zoom <> invalid then tile.zoom.animation.control = "stop"
        tile.art.scale = [scale,scale]
        tile.art.translation = origin
    end if
    if tile.clipped <> invalid and tile.clipped.subtype() = "MaskGroup"
        name = "rim-" + tile.shape
        tile.edge.visible = active
    else
        tile.edge.visible = active or m.smooth or tile.shape = "face" or tile.shape = "round"
    end if
    tile.edge.uri = "pkg:/images/" + name + "-" + m.density + ".png"
    tile.edge.translation = [-rim * m.scale,-rim * m.scale]
    tile.edge.width = (size.w + 2 * rim) * m.scale
    tile.edge.height = (size.h + 2 * rim) * m.scale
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
    shelf.area.translation = [0, y * m.scale]
    shelf.heading.text = row.title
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
    for i = 0 to 2
        shelf = m.shelves[i]
        index = m.row + i
        if i = 2
            ' Keep the row that is sliding out, with at most one above or below.
            shelf.area.visible = m.smooth and change <> 0 and shelf.index <> invalid
            if change = 1 then shelf.area.translation = [0, -dy * m.scale]
            continue for
        end if
        shelf.area.visible = index < m.rows.count()
        if not shelf.area.visible
            for each tile in shelf.tiles
                tile.poster.uri = ""
                tile.id = invalid
            end for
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

sub emptyPicture(tile as object, item as object, w as integer, h as integer, shape as string)
    if tile.placeholder <> invalid then tile.fill.removeChild(tile.placeholder)
    tile.placeholder = tile.fill.createChild("Group")
    glyph = m.icons.movie
    if item.type = "Person" or item.type = "MusicArtist" then glyph = m.icons.person
    if item.type = "MusicAlbum" then glyph = m.icons.album
    if item.type = "BoxSet" then glyph = m.icons.collection
    if item.folder = true then glyph = m.icons.folder
    if item.type = "Playlist" then glyph = m.icons.queue
    if item.type = "Audio" then glyph = m.icons.music
    if item.type = "TvChannel" then glyph = m.icons.liveTv
    lines = []
    if item.type <> "Person" and shape <> "round" then lines = storyLines(item.name,w-2*m.s.gap,3,m.t.small)
    height = m.t.small.fontSize * m.t.small.height
    style = m.t.missing
    if m.pageName <> "search" then style = m.t.person
    top = (h - height * lines.count() - style.fontSize) / 2
    if lines.count() > 0 then top -= m.s.lineInset / 2
    symbol = label(tile.placeholder,chr(glyph),0,top,w,style)
    symbol.horizAlign = "center"
    top += style.fontSize + m.s.lineInset
    for each value in lines
        caption = label(tile.placeholder,value,m.s.gap,top,w-2*m.s.gap,m.t.small)
        caption.horizAlign = "center"
        top += height
    end for
end sub
