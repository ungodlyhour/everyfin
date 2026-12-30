' Rows of cards in Live TV: programmes by kind, and recordings.
sub startShelves(view as object, y as integer)
    view.y = y
    view.shelves = []
    view.index = 0
    window = place(view.root,"Group",0,y)
    window.clippingRect = [0,0,m.s.canvas.w*m.scale,(m.s.canvas.h-y)*m.scale]
    view.strip = place(window,"Group",0,0)
    view.strip.id = "live"
    view.stack = place(view.strip,"Group",0,0)
    view.slide = motion(view.strip.id)
    askShelves(view)
end sub

' Room for ten answers in a visit. Whatever was asked for earlier has another number.
sub askShelves(view as object)
    tv = m.tv
    tv.serial++
    view.serial = tv.serial*10
    view.parts = []
    view.failed = false
    view.askedAt = tv.watch.totalMilliseconds()
    if tv.tab = "recordings"
        view.titles = [m.words.recording_now,m.words.recorded,m.words.folders]
        findRecordings()
        ask("onShelf","/LiveTv/Recordings?userId="+m.user+"&isInProgress=false&limit=40&imageTypeLimit=1&enableTotalRecordCount=false",invalid,view.serial+1)
        ask("onShelf","/LiveTv/Recordings/Folders?userId="+m.user,invalid,view.serial+2)
    else
        view.titles = [m.words.on_now,m.words.series,m.words.films,m.words.sport,m.words.for_children,m.words.news]
        paths = programmeShelves(m.user,tv.now)
        for i = 0 to paths.count()-1
            ask("onShelf",paths[i],invalid,view.serial+i)
        end for
    end if
    view.remaining = view.titles.count()
end sub

sub shelfReply(reply as object, ok as boolean)
    items = []
    if m.tv.tab = "recordings"
        items = recordedCards(reply.data,reply.index mod 10 = 2)
        if reply.index mod 10 = 1 and items.count() = 20 then items.push({id:"allRecorded",name:m.words.recorded,folder:true,allRecorded:true})
    else
        for each item in itemsOf(reply.data)
            if validCard(item) and item.type = "Program" then items.push(item)
        end for
    end if
    finishLiveRow(reply.index,items,not ok)
end sub

' Rows stand from the top down as they come in, so nothing moves away under the highlight.
' Those that are only renewed change all at once.
sub finishLiveRow(index as integer, items as object, failed as boolean)
    if m.tv = invalid or m.tv.list = invalid or m.tv.list.shelves = invalid then return
    view = m.tv.list
    arrived = index-view.serial
    if arrived < 0 or arrived >= view.titles.count() or view.parts[arrived] <> invalid then return
    view.parts[arrived] = {items:items,failed:failed}
    view.remaining--
    if failed then view.failed = true
    if view.renewing = true and view.remaining > 0 then return
    before = view.rows
    current = before[view.index]
    view.rows = []
    kind = "programmes"
    if m.tv.tab = "recordings" then kind = "recorded"
    for i = 0 to view.titles.count()-1
        part = view.parts[i]
        if part = invalid then exit for
        old = invalid
        for each row in before
            if row.part = i then old = row
        end for
        if part.failed and old <> invalid
            view.rows.push(old)
        else if part.items.count() > 0
            row = titleRow(kind,view.titles[i],"wide",part.items)
            row.part = i
            if old <> invalid then keepColumn(old,row)
            view.rows.push(row)
        end if
    end for
    view.index = 0
    for i = 0 to view.rows.count()-1
        if current <> invalid and view.rows[i].part <= current.part then view.index = i
    end for
    if view.remaining = 0 then view.renewing = false
    drawListing()
end sub

sub keepColumn(old as object, row as object)
    if old.column = 0 then return
    id = old.items[old.column].id
    for i = 0 to row.items.count()-1
        if row.items[i].id = id then row.column = i
    end for
end sub

' What is over makes room for what comes next. Ask at most once a minute, whatever the server says.
sub renewShelves()
    tv = m.tv
    view = tv.list
    for each shelf in view.shelves
        for each tile in shelf.tiles
            tile.id = invalid
        end for
    end for
    if tv.tab <> "programmes" or view.remaining > 0 or tv.watch.totalMilliseconds()-view.askedAt < 60000 then return
    for each row in view.rows
        for each item in row.items
            last = guideTime(item.endDate)
            if last > 0 and last <= tv.now
                view.renewing = true
                askShelves(view)
                return
            end if
        end for
    end for
end sub

sub paintLiveRows(view as object)
    if view.rows.count() = 0
        if view.remaining > 0
            quietMessage(view,m.words.connecting,"")
        else if view.failed
            quietMessage(view,m.words.page_failed+chr(10)+m.words.try_again,"refresh")
        else if m.tv.tab = "programmes"
            quietMessage(view,m.words.programmes_empty,"")
        else
            quietMessage(view,emptyWords("recordings"),"")
        end if
        return
    end if
    quietMessage(view,"","")
    s = m.s
    extent = s.wide.h+s.rowExtra
    height = s.canvas.h-view.y
    offset = shelfOffset(view.index,view.rows.count(),extent,height)
    while view.shelves.count() < 4
        view.shelves.push(newShelf(view.stack,view.shelves.count()))
    end while
    first = int(offset/extent)
    for i = first to first+3
        shelf = view.shelves[i mod 4]
        shelf.area.visible = i < view.rows.count() and i*extent-offset < height
        if shelf.area.visible
            layoutShelf(shelf,view.rows[i],i,i*extent,i = view.index and m.tv.focus = "cells")
        else
            for each tile in shelf.tiles
                tile.poster.uri = ""
                tile.id = invalid
            end for
        end if
    end for
    view.stack.translation = [0,-offset*m.scale]
    if view.offset <> invalid and view.offset <> offset then glide(view.strip,view.slide,0,offset-view.offset)
    view.offset = offset
end sub

sub liveRowKey(key as string)
    tv = m.tv
    view = tv.list
    row = view.rows[view.index]
    if key = "back" or key = "up"
        if key = "back" and row <> invalid and row.column > 0
            row.column = 0
        else if view.index > 0 and key = "up"
            view.index--
        else
            tv.focus = "tabs"
        end if
    else if row = invalid
        if key = "OK" and view.remaining = 0 then showListing()
        return
    else if key = "down" and view.index+1 < view.rows.count()
        view.index++
    else if key = "left" and row.column > 0
        row.column--
    else if key = "right" and row.column+1 < row.items.count()
        row.column++
    else if key = "OK" or key = "play"
        openLiveCard(row.items[row.column],key = "play")
        return
    end if
    drawListing()
end sub

sub openLiveCard(item as object, play as boolean)
    tv = m.tv
    if item.growing = true or item.type = "Program"
        launchStation(item,play)
        return
    end if
    disposeLive()
    anchor = libraryList({series:false},posterColumns())
    anchor.place = tv.place
    anchor.returnToRecordings = true
    m.grid = anchor
    if item.folder = true
        m.grid = contentGrid(anchor,item)
        m.grid.view.mixed = true
        m.grid.view.recordings = item.allRecorded
        showLibrary()
    else
        openRelated(item,play)
    end if
end sub

' What stands where a list has nothing, in the middle of what is below the places.
sub quietMessage(view as object, message as string, icon as string)
    if view.quiet <> invalid
        if view.quiet.message = message then return
        view.root.removeChild(view.quiet.root)
    end if
    view.quiet = {message:message,root:view.root.createChild("Group")}
    if message = "" then return
    s = m.s
    lines = message.split(chr(10))
    line = m.t.heading.height*m.t.heading.fontSize
    height = lines.count()*line
    if icon <> "" then height += s.messageIcon+s.messageGap
    y = view.y+(s.canvas.h-view.y-height)/2
    if icon <> ""
        label(view.quiet.root,chr(m.icons[icon]),(s.canvas.w-s.messageIcon)/2,y,s.messageIcon,m.t.messageIcon)
        y += s.messageIcon+s.messageGap
    end if
    for each text in lines
        label(view.quiet.root,text,s.gutter,y,s.canvas.w-2*s.gutter,m.t.heading).horizAlign = "center"
        y += line
    end for
end sub

function emptyWords(key as string) as string
    record = m.tv.canRecord = true
    if key = "schedule"
        if record then return m.words.schedule_empty
        return m.words.schedule_none
    else if key = "series"
        if record then return m.words.rules_empty
        return m.words.rules_none
    end if
    if record then return m.words.recordings_empty
    return m.words.recordings_none
end function
