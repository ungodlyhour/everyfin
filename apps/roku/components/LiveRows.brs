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
    else
        view.titles = [m.words.on_now,m.words.series,m.words.films,m.words.sport,m.words.for_children,m.words.news]
    end if
    view.remaining = view.titles.count()
    for i = 0 to view.remaining-1
        askLiveRow(view,i)
    end for
end sub

sub askLiveRow(view as object, index as integer)
    if m.tv.tab = "programmes"
        ask("onShelf",programmeShelves(m.user,m.tv.now)[index],invalid,view.serial+index)
    else if index = 0
        findRecordings()
    else if index = 1
        ask("onShelf","/LiveTv/Recordings?userId="+m.user+"&isInProgress=false&limit=40&imageTypeLimit=1&enableTotalRecordCount=false",invalid,view.serial+1)
    else
        ask("onShelf","/LiveTv/Recordings/Folders?userId="+m.user,invalid,view.serial+2)
    end if
end sub

' Only the rows that did not come. The others stay.
sub askLiveRowsAgain(view as object)
    if view.remaining > 0 then return
    for i = 0 to view.titles.count()-1
        if not view.parts[i].failed or not isAway(view.parts[i].status) then continue for
        view.parts[i] = invalid
        view.remaining++
        view.renewing = true
        askLiveRow(view,i)
    end for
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
    view.parts[arrived] = {items:items,failed:failed,status:m.refusal}
    view.remaining--
    if failed
        view.failed = true
        view.status = m.refusal
        tryLater(m.refusal)
    end if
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
    if view.remaining = 0
        view.renewing = false
        view.failed = false
        for each part in view.parts
            if part.failed then view.failed = true
        end for
    end if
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
    bindAgain(view.shelves)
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
        if view.remaining > 0 and view.renewing <> true
            quietMessage(view,m.words.connecting,"")
        else if view.failed
            quietFailure(view,view.status)
        else if m.tv.tab = "programmes"
            quietMessage(view,m.words.programmes_empty,"")
        else
            quietMessage(view,emptyWords("recordings"),"")
        end if
        lightMessage(view,m.tv.focus = "cells")
        return
    end if
    quietMessage(view,"","")
    s = m.s
    extent = s.wide.h+s.rowExtra
    height = s.canvas.h-view.y
    offset = view.index*extent
    while view.shelves.count() < 4
        view.shelves.push(newShelf(view.stack,view.shelves.count()))
    end while
    for i = view.index to view.index+3
        shelf = view.shelves[i mod 4]
        shelf.area.visible = i < view.rows.count() and i*extent-offset < height
        if shelf.area.visible
            layoutShelf(shelf,view.rows[i],i,i*extent,i = view.index and m.tv.focus = "cells")
        else
            clearShelf(shelf)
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
        if key = "OK" and (view.remaining = 0 or view.renewing = true) then showListing()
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
    m.grid = libraryList({},[{key:"recordings",contents:"Recordings",shape:"wide"}],{})
    m.grid.place = tv.place
    m.grid.returnToRecordings = true
    if item.folder = true
        openLibraryCard(item,false)
    else
        openRelated(item,play)
    end if
end sub

' What stands where a list has nothing, in the middle of what is below the places. OK does the one thing there is to do.
sub quietMessage(view as object, message as string, icon as string, action = "" as string)
    if view.quiet <> invalid
        if view.quiet.message = message then return
        view.root.removeChild(view.quiet.root)
    end if
    view.quiet = {message:message,root:view.root.createChild("Group"),lines:[]}
    endFins()
    if message = "" then return
    s = m.s
    if message = m.words.connecting
        drawFins(view.quiet.root,(s.canvas.w-s.fins)/2,view.y+(s.canvas.h-view.y-s.fins)/2,"fins")
        return
    end if
    width = s.canvas.w-2*s.gutter
    lines = storyLines(message,width,3,m.t.heading)
    line = m.t.heading.height*m.t.heading.fontSize
    height = lines.count()*line
    if icon <> "" then height += s.messageIcon+s.messageGap
    if action <> "" then height += s.buttonHeight+s.messageGap
    y = view.y+(s.canvas.h-view.y-height)/2
    if icon <> ""
        label(view.quiet.root,chr(m.icons[icon]),(s.canvas.w-s.messageIcon)/2,y,s.messageIcon,m.t.messageIcon)
        y += s.messageIcon+s.messageGap
    end if
    for each text in lines
        node = label(view.quiet.root,text,s.gutter,y,width,m.t.heading)
        node.horizAlign = "center"
        view.quiet.lines.push(node)
        y += line
    end for
    if action = "" then return
    across = textWidth(action,m.t.label)+2*s.actionInset
    view.quiet.action = actionButton(view.quiet.root,{key:"remedy",label:action},(s.canvas.w-across)/2,y+s.messageGap)
end sub

' Why it did not come, and a way to ask again.
sub quietFailure(view as object, status as integer)
    quietMessage(view,loadWords(status,m.words),"error",m.words.try_again)
end sub

' With nothing to do here, the message itself shows whether the remote is on it.
sub lightMessage(view as object, lit as boolean)
    if view.quiet.action <> invalid
        focusAction(view.quiet.action,lit)
        return
    end if
    ink = m.c.textMuted
    if lit then ink = m.c.text
    for each line in view.quiet.lines
        line.color = ink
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
