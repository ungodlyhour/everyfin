' Showings or series under each other, as RowList in the client. The highlighted one is in
' the middle, and only the rows in sight exist.
function newAgenda(parent as object, shape as string, y as float, top as float, entries as object) as object
    area = m.s[shape]
    height = m.s.canvas.h-y
    window = place(parent,"Group",area.x,y)
    window.clippingRect = [-area.inset*m.scale,0,(area.w+2*area.inset)*m.scale,height*m.scale]
    m.tileSerial++
    strip = place(window,"Group",0,0)
    strip.id = "agenda"+m.tileSerial.toStr()
    content = place(strip,"Group",0,0)
    edges = picture(content,-area.inset,top,area.w+2*area.inset,area.h,shape+"-"+m.density)
    return {root:window,strip:strip,content:content,edges:edges,slide:motion(strip.id),shape:shape,area:area,top:top,height:height,entries:entries,index:0,slots:[]}
end function

' A long list is a book, of which only the pages around the highlighted entry are here.
function agendaCount(list as object) as integer
    if list.book = invalid then return list.entries.count()
    if list.book.total = invalid then return 0
    return list.book.total
end function

function agendaEntry(list as object, index as integer) as object
    if list.book = invalid then return list.entries[carriedFrom(index,list.carried)]
    card = gridCard(list.book,carriedFrom(index,list.carried))
    if card = invalid then return {serial:-1}
    return card
end function

sub paintAgenda(list as object, active as boolean)
    area = list.area
    count = agendaCount(list)
    list.lit = active and count > 0
    if list.lit then m.lit = list
    list.edges.visible = list.lit and m.menu = invalid
    if count = 0 then return
    if list.index >= count then list.index = count-1
    songs = list.songs <> invalid
    needed = int(list.height/area.extent)+2
    if needed > count then needed = count
    while list.slots.count() < needed
        root = place(list.content,"Group",0,0)
        if songs
            list.slots.push(songSlot(root,list))
        else if list.book <> invalid or list.shape = "libraryList" or list.shape = "episodeList"
            list.slots.push(entrySlot(root,list))
        else if list.shape = "seriesList"
            list.slots.push(ruleSlot(root,area))
        else
            list.slots.push(showingSlot(root,area,list.shape <> "channelList"))
        end if
    end while
    if songs
        offset = songsOffset(list,count,m.s)
        first = firstSong(offset,count,list,m.s)
    else
        offset = agendaOffset(list.index,count,area.extent,list.top,list.height)
        first = int((offset-list.top)/area.extent)
    end if
    if first > count-needed then first = count-needed
    if first < 0 then first = 0
    for each slot in list.slots
        slot.root.visible = false
    end for
    for i = first to first+needed-1
        slot = list.slots[i mod list.slots.count()]
        slot.root.visible = true
        entry = agendaEntry(list,i)
        carried = list.carried <> invalid and i = list.carried.last
        if slot.index = i and slot.entry <> invalid and slot.entry = entry.serial and slot.carried = carried then continue for
        slot.index = i
        slot.entry = entry.serial
        slot.carried = carried
        slot.root.translation = [0,agendaPlace(list,i)*m.scale]
        if songs
            bindSong(slot,list,i,entry)
        else if list.book <> invalid or list.shape = "episodeList"
            bindEntry(slot,list,entry)
        else if list.shape = "libraryList"
            bindLibrary(slot,entry)
        else if list.shape = "seriesList"
            bindRule(slot,entry)
        else
            bindShowing(slot,list,i)
        end if
    end for
    edge = agendaPlace(list,list.index)
    if songs
        inkSongs(list)
        edge += m.s.songMargin
    end if
    list.edges.translation = [-area.inset*m.scale,edge*m.scale]
    list.content.translation = [0,-offset*m.scale]
    if list.offset <> invalid then glide(list.strip,list.slide,0,offset-list.offset)
    list.offset = offset
end sub

function agendaPlace(list as object, index as integer) as float
    if list.songs <> invalid then return list.top+songPlace(index,list.songs.headings,m.s)
    return list.top+index*list.area.extent
end function

' Up and down go row by row, the channel keys about a screen at once.
function moveAgenda(list as object, key as string) as boolean
    by = 0
    if key = "up" then by = -1
    if key = "down" then by = 1
    if key = "channelup" then by = -6
    if key = "channeldown" then by = 6
    count = agendaCount(list)
    if by = 0 or count = 0 then return false
    index = list.index+by
    if index >= count then index = count-1
    if index < 0 then index = 0
    if index = list.index then return false
    list.index = index
    return true
end function

' Rows that are drawn anew know it by their number.
sub fillAgenda(list as object, entries as object, id = invalid as dynamic)
    for each entry in entries
        if entry.serial = invalid then numberEntry(entry)
    end for
    list.entries = entries
    if id = invalid then return
    for i = 0 to entries.count()-1
        if entries[i].id = id then list.index = i
    end for
end sub

sub numberEntry(entry as object)
    m.tileSerial++
    entry.serial = m.tileSerial
end sub

function showingSlot(root as object, area as object, hasChannel as boolean) as object
    s = m.s
    small = m.t.small.height*m.t.small.fontSize
    line = m.t.label.height*m.t.label.fontSize
    slot = {root:root,hasChannel:hasChannel}
    slot.day = label(root,"",0,(area.h-small-line)/2,s.whenWidth,m.t.day)
    slot.span = label(root,"",0,0,s.whenWidth,m.t.label)
    x = s.whenWidth+s.gridGap
    y = (area.h-small-line-s.overlap)/2
    slot.name = label(root,"",x,y,1,m.t.label)
    y += line+s.overlap
    slot.badge = label(root,"",x,y,s.channelArt,m.t.day)
    slot.detail = label(root,"",x,y,1,m.t.small)
    slot.right = area.w
    if hasChannel
        slot.logo = logoBox(root,area.w,area.h/2,"right")
        slot.station = label(root,"",area.w-s.rulePicture,(area.h-small)/2,s.rulePicture,m.t.small)
        slot.station.horizAlign = "right"
        slot.right = area.w-s.rulePicture-s.gridGap
    end if
    slot.mark = label(root,"",slot.right-s.planMark,(area.h-s.planMark)/2,s.planMark,m.t.planMark)
    return slot
end function

sub bindShowing(slot as object, list as object, index as integer)
    s = m.s
    area = list.area
    cell = list.entries[index]
    small = m.t.small.height*m.t.small.fontSize
    line = m.t.label.height*m.t.label.fontSize
    slot.day.text = ""
    y = (area.h-line)/2
    if index = 0 or localDate(wallTime(list.entries[index-1].first)) <> localDate(wallTime(cell.first))
        slot.day.text = dayName(cell.first)
        y = (area.h-small-line)/2+small
    end if
    slot.span.text = slotTime(cell.first)+" – "+slotTime(cell.last)
    slot.span.translation = [0,y*m.scale]
    markPlan(slot.mark,planOf(cell))
    room = slot.right-s.whenWidth-s.gridGap
    if slot.mark.visible then room -= s.planMark+s.gridGap
    write(slot.name, cell.name)
    slot.name.width = room*m.scale
    badge = showingBadge(cell,m.tv)
    x = s.whenWidth+s.gridGap
    slot.badge.text = badge
    if badge <> ""
        width = textWidth(badge+"   ",m.t.day)
        x += width
        room -= width
    end if
    write(slot.detail, cell.detail)
    if cell.detail = "" then write(slot.detail, spanText(cell))
    slot.detail.translation = [x*m.scale,slot.badge.translation[1]]
    slot.detail.width = room*m.scale
    if slot.hasChannel
        write(slot.station, "")
        if usableText(cell.logo)
            loadLogo(slot.logo,cell.channel,cell.logo,s.rulePicture,s.navHeight)
        else
            slot.logo.uri = ""
            if cell.channelName <> invalid then write(slot.station, cell.channelName)
        end if
    end if
end sub

sub markPlan(mark as object, plan as string)
    mark.visible = plan <> ""
    glyph = "recordSeries"
    if plan = "single" then glyph = "record"
    mark.text = chr(m.icons[glyph])
    mark.color = m.c.recording
    if plan = "skipped" then mark.color = m.c.textMuted
end sub

function spanText(cell as object) as string
    minutes = int((cell.last-cell.first)/60)
    if minutes < 60 then return durationText(positionTicks(cell.last-cell.first),m.words)
    return m.words.runtime_hours.replace("{hours}",int(minutes/60).toStr()).replace("{minutes}",(minutes mod 60).toStr())
end function

' A logo keeps its own shape, so its frame is what stands at the edge.
function logoBox(parent as object, x as float, middle as float, side as string) as object
    frame = place(parent,"LayoutGroup",x,middle)
    frame.horizAlignment = side
    frame.vertAlignment = "center"
    logo = picture(frame,0,0,0,0)
    logo.addFields({most:[0,0]})
    logo.loadDisplayMode = "limitSize"
    logo.observeField("loadStatus","logoFits")
    return logo
end function

sub logoFits(event as object)
    logo = event.getRoSGNode()
    if logo.loadStatus <> "ready" or logo.bitmapWidth <= 0 or logo.bitmapHeight <= 0 then return
    factor = logo.most[0]/logo.bitmapWidth
    if logo.bitmapHeight*factor > logo.most[1] then factor = logo.most[1]/logo.bitmapHeight
    logo.width = logo.bitmapWidth*factor
    logo.height = logo.bitmapHeight*factor
end sub

sub loadLogo(poster as object, id as string, tag as string, w as float, h as float)
    poster.most = [int(w*m.scale+.5),int(h*m.scale+.5)]
    poster.loadWidth = poster.most[0]
    poster.loadHeight = poster.most[1]
    url = m.server+"/Items/"+id+"/Images/Primary?format=Png&tag="+tag+"&maxWidth="+poster.most[0].toStr()+"&maxHeight="+poster.most[1].toStr()
    if poster.uri <> url then poster.uri = url
end sub

function ruleSlot(root as object, area as object) as object
    s = m.s
    line = m.t.label.height*m.t.label.fontSize
    small = m.t.small.height*m.t.small.fontSize
    slot = {root:root}
    frame = root
    y = (area.h-s.ruleHeight)/2
    if m.smooth
        frame = place(root,"MaskGroup",0,y)
        frame.maskUri = "pkg:/images/mask-rulePicture-"+m.density+".png"
        y = 0
    end if
    slot.ground = panel(frame,0,y,s.rulePicture,s.ruleHeight)
    slot.glyph = label(slot.ground,chr(m.icons.recordSeries),(s.rulePicture-m.t.missing.fontSize)/2,(s.ruleHeight-m.t.missing.fontSize)/2,s.icon*2,m.t.missing)
    slot.photo = picture(frame,0,y,s.rulePicture,s.ruleHeight)
    x = s.rulePicture+s.cardGap
    y = (area.h-line-small-s.border)/2
    slot.name = label(root,"",x,y,area.w-x,m.t.label)
    slot.detail = label(root,"",x,y+line+s.border,area.w-x,m.t.small)
    return slot
end function

sub bindRule(slot as object, rule as object)
    write(slot.name, rule.name)
    write(slot.detail, ruleLine(rule,ruleClock(rule),m.words))
    path = rulePicturePath(rule)
    slot.photo.visible = path <> ""
    if path = "" then slot.photo.uri = "" else loadPicture(slot.photo,path)
end sub

function rulePicturePath(rule as object) as string
    if usableText(rule.parentThumbItemId) and usableText(rule.parentThumbImageTag) then return "/Items/"+rule.parentThumbItemId+"/Images/Thumb?tag="+rule.parentThumbImageTag+"&"
    if usableText(rule.parentPrimaryImageItemId) and usableText(rule.parentPrimaryImageTag) then return "/Items/"+rule.parentPrimaryImageItemId+"/Images/Primary?tag="+rule.parentPrimaryImageTag+"&"
    return ""
end function

function ruleClock(rule as object) as string
    stamp = guideTime(rule.startDate)
    if stamp <= 0 then return ""
    return slotTime(stamp)
end function
