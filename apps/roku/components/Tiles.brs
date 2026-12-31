' Cards: a picture with its marks and what stands below it.
function makeTile(parent as object) as object
    s = m.s
    root = place(parent, "Group", 0, s.cardTop)
    art = place(root, "Group", 0, 0)
    clipped = art
    ' There is a picture behind these.
    if m.smooth and (m.pageName = "title" or topPage() <> invalid) then clipped = place(art, "MaskGroup", 0, 0)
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
    return {root:root, art:art, fill:fill, poster:poster, clipped:clipped, bar:bar, progress:progress, tick:tick, badge:badge, mark:mark, edge:edge, name:name, detail:detail, passing:0}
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
    tile.fill.color = m.c.surface
    if tile.spelled <> invalid
        tile.fill.removeChild(tile.spelled.root)
        tile.spelled = invalid
    end if
    look = "poster"
    if row.shape = "wide" then look = "wide"
    if look = "wide" and m.pageName = "home" and not showsEpisodes(m.memory.kept) then look = "series"
    path = ""
    if item.type <> "Group" then path = pictureOf(item, look)
    named = item.type = "All" or (item.type = "MusicGenre" and path = "")
    missing = path = "" and not named and item.type <> "Group"
    if item.folder = true or item.type = "Folder" then missing = true
    if named
        tile.poster.uri = ""
        wordTile(tile,item,w,h)
    else if missing
        tile.fill.color = m.c.surfaceRaised
        tile.poster.uri = ""
        emptyPicture(tile,item,w,h,row.shape)
    else if item.type = "Group"
        loadPicture(tile.poster, pictureOf(item.example, "wide"))
        if tile.shade = invalid
            tile.shade = picture(tile.poster, 0, 0, w, h, "shared-" + m.density)
            tile.symbol = label(tile.shade, "", s.sharedInset, s.sharedInset, s.tick, m.t.watched)
            tile.symbol.color = m.c.text
            tile.title = label(tile.shade, "", s.sharedInset, h - s.sharedInset - m.t.heading.fontSize * m.t.heading.height, w - 2 * s.sharedInset, m.t.heading)
        end if
        tile.symbol.text = chr(m.icons[item.icon])
        write(tile.title, item.name)
    else
        if item.type = "TvChannel"
            tile.poster.loadWidth = tile.poster.width
            tile.poster.loadHeight = tile.poster.height
            tile.poster.loadDisplayMode = "scaleToFit"
            tile.poster.uri = m.server + path + "format=Png&maxWidth=" + int(tile.poster.width).toStr() + "&maxHeight=" + int(tile.poster.height).toStr()
        else
            loadPicture(tile.poster, path, item.type = "Person" or item.type = "MusicArtist")
        end if
    end if
    if tile.placeholder <> invalid then tile.placeholder.visible = missing
    if tile.shade <> invalid then tile.shade.visible = item.type = "Group"
    write(tile.name, item.name)
    tile.name.translation = [0, (h + s.captionTop) * m.scale]
    tile.detail.translation = [0, (h + s.detailTop) * m.scale]
    write(tile.detail, yearsOf(item))
    tile.name.horizAlign = "left"
    if row.shape = "round" then tile.name.horizAlign = "center"
    if item.type = "Audio" or (item.type = "MusicAlbum" and row.kind <> "albums")
        write(tile.detail, artistLine(item))
    else if item.type = "Person" or item.type = "MusicArtist"
        write(tile.detail, item.caption)
    else if item.type = "Group"
        write(tile.name, item.caption)
    else if named
        write(tile.name, "")
    else if item.type = "Program"
        write(tile.detail, airing(item))
        if item.channelName <> invalid
            if tile.detail.text <> "" then tile.detail.text += " · "
            tile.detail.text += item.channelName
        end if
    else if row.kind = "episodes_in_season"
        write(tile.detail, episodeCaption(item, m.words))
    else if item.type = "Episode"
        if item.seriesName <> invalid then write(tile.name, item.seriesName)
        write(tile.detail, seasonPart(item) + " · " + item.name)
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
    tagTile(tile, item)
    pct = elapsedShare(item)
    tile.bar.visible = pct > 0
    tile.progress.visible = tile.bar.visible
    tile.bar.translation = [s.lineInset * m.scale, (h - s.lineInset - s.barHeight) * m.scale]
    tile.progress.translation = tile.bar.translation
    tile.bar.width = (w - 2 * s.lineInset) * m.scale
    tile.progress.width = tile.bar.width * pct
    if tile.clipped.subtype() = "MaskGroup" and tile.shape <> row.shape
        cutAs(tile.clipped, w, h, row.shape)
    end if
    tile.id = item.id
    tile.active = invalid
    tile.shape = row.shape
    tile.kind = row.kind
end sub

' On the picture of an episode that there is not.
sub tagTile(tile as object, item as object)
    text = ""
    if not onServer(item)
        text = m.words.missing
        if isToCome(item) then text = m.words.unaired
    end if
    if tile.tagged = text then return
    tile.tagged = text
    if tile.tag <> invalid then tile.art.removeChild(tile.tag)
    tile.tag = invalid
    if text = "" then return
    s = m.s
    line = m.t.tag.height * m.t.tag.fontSize
    width = textWidth(text, m.t.tag) + 2 * s.tagInset
    tile.tag = raisedBox(tile.art, s.lineInset, s.lineInset, width, line + 2 * s.tagPad, "scrim", s.radius / 2)
    label(tile.tag, text, s.tagInset, s.tagPad, width, m.t.tag)
end sub

' The way to all of a row, and a genre of music, which seldom has a picture. Their name is one.
sub wordTile(tile as object, item as object, w as integer, h as integer)
    s = m.s
    root = tile.fill.createChild("Group")
    tile.spelled = {root:root,nodes:[],lights:item.type = "All"}
    if tile.spelled.lights
        line = m.t.label.height * m.t.label.fontSize
        y = (h - s.allIcon - s.allGap - line) / 2
        tile.spelled.nodes = [label(root,chr(m.icons.look),0,y,w,m.t.all),label(root,item.name,0,y + s.allIcon + s.allGap,w,m.t.label)]
        for each node in tile.spelled.nodes
            node.horizAlign = "center"
        end for
        return
    end if
    sum = 0
    for i = 1 to len(item.name)
        sum += asc(mid(item.name,i,1))
    end for
    tile.fill.color = m.c.people[sum mod m.c.people.count()]
    lines = storyLines(item.name,w - 2 * s.namedInset,3,m.t.heading)
    line = m.t.heading.height * m.t.heading.fontSize
    y = h - s.namedInset - lines.count() * line
    for each text in lines
        tile.spelled.nodes.push(label(root,text,s.namedInset,y,w - 2 * s.namedInset,m.t.heading))
        y += line
    end for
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
    if tile.spelled <> invalid and tile.spelled.lights
        for each node in tile.spelled.nodes
            node.color = m.c.textMuted
            if active then node.color = m.c.text
        end for
    end if
    tile.name.color = m.c.textMuted
    if active
        rim = m.s.border
        scale = m.s.zoom
        name += "-focus"
        tile.name.color = m.c.text
    end if
    if tile.detail <> invalid
        if active then tile.passing = lightLines({small:tile.name,detail:tile.detail},tile.passing) else dimLines(tile.passing)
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

sub emptyPicture(tile as object, item as object, w as integer, h as integer, shape as string)
    if tile.placeholder <> invalid then tile.fill.removeChild(tile.placeholder)
    tile.placeholder = tile.fill.createChild("Group")
    glyph = m.icons.movie
    if item.type = "Person" or item.type = "MusicArtist" then glyph = m.icons.person
    if item.type = "MusicAlbum" then glyph = m.icons.album
    if item.type = "BoxSet" then glyph = m.icons.collection
    if item.folder = true or item.type = "Folder" or item.type = "CollectionFolder" then glyph = m.icons.folder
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

' A shelf that is not in sight keeps no pictures.
sub clearShelf(shelf as object)
    for each tile in shelf.tiles
        tile.poster.uri = ""
        tile.id = invalid
    end for
end sub

' The same titles with other marks. Every tile looks at its own again.
sub bindAgain(shelves as object)
    for each shelf in shelves
        if shelf = invalid then continue for
        for each tile in shelf.tiles
            if tile <> invalid then tile.id = invalid
        end for
    end for
end sub
