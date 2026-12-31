' Over a channel the guide has no bar. One that was opened there has none either when the channel is gone.
function hasBar() as boolean
    return m.tv.player = invalid and m.tv.place > 0
end function

sub showListing()
    tv = m.tv
    stopLines()
    if tv.list <> invalid then m.page.removeChild(tv.list.root)
    s = m.s
    root = panel(m.page,0,0,s.canvas.w,s.canvas.h)
    root.color = m.c.background
    view = {root:root,tabs:[],tools:[],rows:[],times:[]}
    tv.list = view
    if hasBar()
        if tv.navigation = invalid
            tv.navigation = m.page.createChild("Group")
            drawNavigation(tv.navigation)
        else
            m.page.removeChild(tv.navigation)
            m.page.appendChild(tv.navigation)
        end if
    else
        tv.focus = "cells"
        label(root,m.words.guide,s.gutter,s.titleTop,s.side,m.t.title)
    end if
    drawLiveTabs(view)
    y = s.topBar+s.navHeight+s.guideLeft
    view.changes = tv.changes
    if tv.tab <> "guide" and tv.tab <> "channels"
        if tv.tab = "programmes" or tv.tab = "recordings" then startShelves(view,y) else startPlans(view,y)
        drawListing()
        return
    end if
    filterName = m.words.all_channels
    if tv.filter then filterName = m.words.favorites
    tools = [{key:"filter",label:filterName,icon:"filter"},{key:"number",label:m.words.channel_number,icon:"number"}]
    x = s.gutter
    if tv.tab = "guide"
        tools[1].label = ""
        tools.unshift({key:"date",label:dayName(tv.start),icon:"date"})
        tools.push({key:"settings",label:"",icon:"settings"})
        x = 0
        view.name = label(root,"",s.gutter,y,s.summaryWidth,m.t.programme)
        view.facts = label(root,"",s.gutter,y+s.avatar+s.border,s.summaryWidth,m.t.small)
        view.facts.color = m.c.text
        view.story = label(root,"",s.gutter,y+s.guideRow+s.overlap,s.summaryWidth,m.t.small,2)
        view.story.vertAlign = "top"
    end if
    tray = place(root,"Group",0,y)
    for each tool in tools
        control = actionButton(tray,tool,x,0)
        view.tools.push(control)
        x += control.width+s.toolGap
    end for
    view.y = y + s.buttonHeight + s.listTop
    if tv.tab = "guide"
        begins = s.canvas.w-s.gutter-x+s.toolGap
        tray.translation = [begins*m.scale, y*m.scale]
        ' With everything larger the tools come closer.
        if begins-s.toolGap < s.gutter+s.summaryWidth
            view.name.width = (begins-s.toolGap-s.gutter)*m.scale
            view.facts.width = view.name.width
        end if
        y += s.programmeBand
        view.y = y + s.guideHeader
        view.x = s.gutter - s.guideLeft + s.station
        view.width = s.canvas.w - view.x
        view.day = label(root,"",s.gutter,y+s.barHeight,s.station,m.t.guideDay)
        for i = 0 to 4
            mark = label(root,"",view.x+i*view.width/5,y+s.barHeight,view.width/5,m.t.guideTime)
            view.times.push(mark)
        end for
        label(root,chr(m.icons.arrowRight),s.canvas.w-s.icon,y+s.smallGap,s.icon,m.t.icon)
        label(root,chr(m.icons.arrowLeft),view.x-s.icon-s.badgeGap,y+s.smallGap,s.icon,m.t.icon).color = m.c.surfaceRaised
        view.layer = root.createChild("Group")
        view.hand = panel(root,view.x,view.y,1,s.canvas.h-view.y)
        view.hand.color = m.c.accent
        view.dot = picture(root,0,0,s.lineInset,s.lineInset,"dot-" + m.density)
        view.dot.blendColor = m.c.accent
    end if
    view.message = label(root,"",s.gutter,s.rowsTop,s.titleWidth,m.t.heading)
    drawListing()
end sub

sub drawLiveTabs(view as object)
    if view.places <> invalid then view.root.removeChild(view.places)
    view.places = view.root.createChild("Group")
    view.tabs = []
    x = m.s.gutter-m.s.actionInset
    for each entry in liveTabs(m.tv)
        control = actionButton(view.places,entry,x,m.s.topBar,true)
        view.tabs.push(control)
        x += control.width+m.s.quietGap
    end for
end sub

function slotTime(stamp as integer) as string
    return clockTime(guideIso(stamp))
end function

function wallTime(stamp as integer) as integer
    local = CreateObject("roDateTime")
    local.fromSeconds(stamp)
    local.toLocalTime()
    return local.asSeconds()
end function

function dayName(stamp as integer) as string
    now = CreateObject("roDateTime").asSeconds()
    if m.tv <> invalid then now = m.tv.now
    day = CreateObject("roDateTime")
    day.fromSeconds(stamp)
    day.toLocalTime()
    difference = localDate(day.asSeconds())-localDate(wallTime(now))
    if difference = -86400 then return m.words.yesterday
    if difference = 0 then return m.words.today
    if difference = 86400 then return m.words.tomorrow
    return dayText(day.getDayOfWeek(),day.getDayOfMonth(),day.getMonth(),m.words)
end function

' As many whole rows as there is room for.
function listingRows() as integer
    tv = m.tv
    s = m.s
    if tv.side <> invalid then return channelRows(tv.side)
    if tv.tab = "guide" then return intAtLeast(int((s.canvas.h-tv.list.y+s.guideGap)/s.guideRow),1)
    return channelRows(tv.list)
end function

sub drawListing()
    tv = m.tv
    view = tv.list
    if view = invalid and tv.side = invalid then return
    rows = listingRows()
    if tv.top > tv.row then tv.top = tv.row
    if tv.top+rows <= tv.row then tv.top = tv.row-rows+1
    if tv.top+rows > tv.channels.count() then tv.top = intAtLeast(tv.channels.count()-rows,0)
    planGuide()
    if tv.side <> invalid
        drawChannels(tv.side,true)
        return
    end if
    if hasBar()
        active = -1
        if tv.focus = "bar" then active = tv.place
        focusNavigation(active)
        m.time.text = slotTime(tv.now)
        signBeside(m.beside, m.time, m.t.fact, m.s.signGap)
    end if
    for i = 0 to view.tabs.count()-1
        here = view.tabs[i].key = tv.tab
        focusAction(view.tabs[i],here and tv.focus = "tabs")
        if here and tv.focus <> "tabs" then view.tabs[i].caption.color = m.c.text
    end for
    for i = 0 to view.tools.count()-1
        focusAction(view.tools[i],tv.focus = "tools" and tv.tool = i)
    end for
    if view.shelves <> invalid
        paintLiveRows(view)
        return
    else if view.agenda <> invalid
        paintPlans(view)
        return
    end if
    view.message.text = ""
    if tv.channels.count() = 0 then view.message.text = m.words.channels_none
    if tv.tab <> "guide"
        drawChannels(view,false)
        return
    end if
    s = m.s
    view.day.text = dayName(tv.start)
    for i = 0 to view.times.count()-1
        view.times[i].text = slotTime(tv.start+i*1800)
    end for
    view.hand.visible = tv.start <= tv.now
    view.dot.visible = view.hand.visible
    x = view.x + (tv.now-tv.start)*view.width/guideSpan()
    view.hand.translation = [x*m.scale,view.y*m.scale]
    view.dot.translation = [(x-s.smallGap)*m.scale,(view.y-s.lineInset)*m.scale]
    ' One more, as far as it can be seen.
    for i = 0 to listingRows()
        if i = view.rows.count()
            root = place(view.layer,"Group",0,view.y+i*s.guideRow)
            num = label(root,"",s.gutter,s.guideLeft,s.channelWidth,m.t.guideName)
            logo = picture(root,s.gutter+s.channelWidth,s.badgeGap,s.channelArt,s.stripLogoHeight)
            fallback = label(root,"",s.gutter+s.channelWidth,s.guideLeft,s.station-s.channelWidth-s.actionInset,m.t.small)
            view.rows.push({root:root,number:num,logo:logo,cells:[],fallback:fallback})
        end if
        row = view.rows[i]
        index = tv.top+i
        row.root.visible = index < tv.channels.count()
        if not row.root.visible then continue for
        station = tv.channels[index]
        if row.id <> station.id then bindStation(row,station)
        selected = tv.focus = "cells" and tv.row = index and m.menu = invalid
        if row.start = tv.start and row.selected = selected and row.cursor = tv.cursor and row.version = tv.version then continue for
        row.start = tv.start
        row.selected = selected
        row.cursor = tv.cursor
        row.version = tv.version
        cells = showsBetween(tv,index,tv.start,guideSpan())
        n = 0
        for each tile in guideTiles(cells,tv.start,tv.start+guideSpan())
            n = paintCell(row,n,tile.first,tile.last,tile.cell)
        end for
        while n < row.cells.count()
            row.cells[n].root.visible = false
            n++
        end while
    end for
    drawBand()
end sub

sub bindStation(row as object, station as object)
    row.id = station.id
    row.start = invalid
    row.number.text = station.number
    row.logo.uri = ""
    if row.fallback <> invalid then write(row.fallback, "")
    if station.tag <> invalid
        logo = row.logo
        logo.loadDisplayMode = "scaleToFit"
        logo.loadWidth = logo.width
        logo.loadHeight = logo.height
        logo.uri = m.server + "/Items/" + station.id + "/Images/Primary?format=Png&tag=" + station.tag + "&maxWidth=" + int(logo.width).toStr() + "&maxHeight=" + int(logo.height).toStr()
    else
        if row.fallback <> invalid then write(row.fallback, station.name)
    end if
end sub

function paintCell(row as object, index as integer, first as integer, last as integer, cell as dynamic) as integer
    tv = m.tv
    view = tv.list
    s = m.s
    if last > tv.start+guideSpan() then last = tv.start+guideSpan()
    x = (first-tv.start)*view.width/guideSpan()
    width = (last-first)*view.width/guideSpan()
    gap = s.guideGap
    if width < gap*2 then gap = width/2
    width -= gap
    focused = row.selected and tv.cursor >= first and tv.cursor < last
    if index = row.cells.count()
        root = place(row.root,"Group",0,0)
        fill = panel(root,0,0,1,s.guideRow-s.guideGap)
        name = label(root,"",s.guideInset,0,1,m.t.guideName)
        shape = {root:root,fill:fill,name:name}
        if m.smooth
            shape.leftEnd = picture(root,0,0,s.guideRadius,s.guideRow-s.guideGap)
            shape.rightEnd = picture(root,0,0,s.guideRadius,s.guideRow-s.guideGap)
        end if
        row.cells.push(shape)
    end if
    tile = row.cells[index]
    tile.root.visible = true
    tile.root.translation = [(view.x+x)*m.scale,0]
    pixels = intAtLeast(int(width*m.scale+.5),1)
    tone = "surface"
    ink = m.c.text
    if first <= tv.now and last > tv.now then tone = "surfaceRaised"
    if last <= tv.now then ink = m.c.textMuted
    if focused
        tone = "focus"
        ink = m.c.onFocus
    end if
    tile.fill.color = m.c[tone]
    a = 0
    b = 0
    if m.smooth
        if tile.tone <> tone
            tile.leftEnd.uri = "pkg:/images/guide-"+tone+"-left-"+m.density+".png"
            tile.rightEnd.uri = "pkg:/images/guide-"+tone+"-right-"+m.density+".png"
            tile.tone = tone
        end if
        radius = int(s.guideRadius*m.scale+.5)
        if pixels > 2*radius
            a = radius
            b = radius
            if cell <> invalid and cell.first < tv.start then a = 0
            if cell <> invalid and cell.last > tv.start+guideSpan() then b = 0
        end if
        tile.leftEnd.visible = a > 0
        tile.rightEnd.visible = b > 0
        tile.rightEnd.translation = [pixels-b,0]
        tile.fill.translation = [a,0]
    end if
    tile.fill.width = pixels-a-b
    name = m.words.no_guide
    detail = ""
    badge = ""
    if cell <> invalid
        name = cell.name
        if width > s.buttonHeight
            detail = cell.detail
            badge = showingBadge(cell,tv)
        end if
    else if tv.blocks[scheduleKey(tv.top,tv.start)] = invalid
        name = ""
    end if
    planned = cell <> invalid and planOf(cell) <> "" and width > s.buttonHeight
    if planned
        plan = planOf(cell)
        art = "series"
        if plan = "single" then art = "single"
        if tile.mark = invalid then tile.mark = picture(tile.root,0,0,3*s.guideMark+1,2*(s.guideMark+1))
        tile.mark.uri = "pkg:/images/plan-"+art+"-"+m.density+".png"
        tile.mark.blendColor = m.c.recording
        if plan = "skipped" then tile.mark.blendColor = m.c.textMuted
        tile.mark.translation = [(width-s.guideInset-3*s.guideMark-1)*m.scale,(s.guideMarkTop-s.guideMark-1)*m.scale]
    end if
    if tile.mark <> invalid then tile.mark.visible = planned
    tile.name.color = ink
    write(tile.name, name)
    tile.name.visible = width > s.guideInset*2
    tile.name.width = intAtLeast(int((width-2*s.guideInset)*m.scale),1)
    if planned then tile.name.width -= s.actionInset*m.scale
    y = s.gridGap
    extra = detail <> "" or badge <> ""
    if extra
        y = s.badgeGap
        if tile.detail = invalid
            tile.badge = label(tile.root,"",s.guideInset,s.avatar-s.overlap,s.buttonHeight,m.t.detail)
            tile.detail = label(tile.root,"",s.guideInset,s.avatar-s.overlap,s.station,m.t.detail)
        end if
        offset = 0
        if badge <> "" then offset = textWidth(badge,m.t.detail)+s.badgeGap
        write(tile.detail, detail)
        tile.detail.color = m.c.textMuted
        tile.detail.translation = [(s.guideInset+offset)*m.scale,(s.avatar-s.overlap)*m.scale]
        tile.detail.width = intAtLeast(int(tile.name.width-offset*m.scale),1)
        tile.badge.text = badge
        tile.badge.color = m.c.accent
        if focused
            tile.detail.color = ink
            tile.badge.color = ink
        end if
    end if
    if tile.detail <> invalid
        tile.detail.visible = extra and width > 2*s.actionInset
        tile.badge.visible = extra
    end if
    tile.name.translation = [s.guideInset*m.scale,y*m.scale]
    return index+1
end function

sub drawBand()
    tv = m.tv
    view = tv.list
    if tv.tab <> "guide" or tv.channels.count() = 0 then return
    cell = atTime(showsBetween(tv,tv.row,tv.cursor,1),tv.cursor)
    station = tv.channels[tv.row]
    view.facts.text = station.number
    write(view.name, station.name)
    write(view.story, "")
    if cell = invalid then return
    write(view.name, cell.name)
    parts = [slotTime(cell.first)+" – "+slotTime(cell.last),station.name]
    if cell.detail <> "" then parts.push(cell.detail)
    parts.push(spanText(cell))
    view.facts.text = parts.join("   ")
    if cell.live and tv.showLive then view.facts.text = m.words.live+"   "+view.facts.text
    if tv.summaries[cell.id] <> invalid
        write(view.story, tv.summaries[cell.id])
    else if tv.readId <> cell.id
        tv.readId = cell.id
        tv.readAt = tv.watch.totalMilliseconds()+m.look.durations.backdropDelay
    end if
end sub
