' Discovery belongs to this visit. A later request, Back or a new person
' must not open a recording from an earlier selection.
sub findRecordings(cell = invalid as dynamic)
    if m.recordSerial = invalid then m.recordSerial = 0
    m.recordSerial++
    m.finding = {serial:m.recordSerial,items:[],missing:[],versions:[],cell:cell}
    if cell = invalid then m.finding.view = m.tv.list
    ask("running","/LiveTv/Recordings?isInProgress=true&fields=ChannelInfo,Overview,DateCreated&enableTotalRecordCount=false&imageTypeLimit=1&userId="+m.user,invalid,m.recordSerial)
end sub

sub recordingAnswer(reply as object)
    f = m.finding
    if f = invalid or f.serial <> reply.index then return
    data = reply.data
    if data = invalid then f.failed = true
    if reply.kind = "running"
        for each item in itemsOf(data)
            if validCard(item) and usableText(item.timerId) and activeRecording(f.items,item.timerId) = invalid then f.items.push(recordingItem(item))
        end for
        if f.cell = invalid or activeRecording(f.items,f.cell.timer) = invalid
            ask("activeTimers","/LiveTv/Timers?isActive=true",invalid,f.serial)
            return
        end if
    else if reply.kind = "activeTimers"
        for each timer in itemsOf(data)
            if not validCard(timer) or timer.status <> "InProgress" or activeRecording(f.items,timer.id) <> invalid then continue for
            if f.cell = invalid or f.cell.timer = timer.id then f.missing.push(timer)
        end for
    else if reply.kind = "possibleVersions"
        f.versions = recordingVersions(itemsOf(data))
    else if data <> invalid and data.timerId = f.timer.id
        f.items.push(recordingItem(data,f.timer))
        f.versions = []
    end if
    if f.versions.count() > 0
        ask("recordedVersion","/Items/"+f.versions.shift()+"?userId="+m.user,invalid,f.serial)
    else if f.missing.count() > 0
        f.timer = f.missing.shift()
        ask("possibleVersions","/Items?userId="+m.user+"&recursive=true&mediaTypes=Video&fields=MediaSources&enableImages=false&enableTotalRecordCount=false&limit=50&searchTerm=",invalid,f.serial,{tag:f.timer.name})
    else
        m.finding = invalid
        if f.cell = invalid
            finishLiveRow(f.view,0,f.items,f.failed)
        else if m.tv <> invalid and m.tv.arrival <> invalid
            item = activeRecording(f.items,f.cell.timer)
            if item = invalid
                m.tv.arrival.nextAt = m.tv.watch.totalMilliseconds()+500
            else
                closeMenu()
                m.tv.arrival = invalid
                chooseStation(m.tv.channels[m.tv.row],false,false,item)
            end if
        end if
    end if
end sub

sub liveQuestion(title as string,detail as string,first as string,second as string,action as string,cell as object)
    closeMenu()
    s = m.s
    root = panel(m.page,0,0,s.canvas.w,s.canvas.h)
    root.color = m.c.scrim
    w = s.questionWidth
    titleH = m.t.title.fontSize*m.t.title.height
    bodyH = m.t.body.fontSize*m.t.body.height
    h = 2*s.questionTop+titleH+s.questionGap+bodyH+s.questionActions+s.buttonHeight
    x = (s.canvas.w-w)/2
    y = (s.canvas.h-h)/2
    picture(root,x,y,w,h,"question-"+m.density)
    y += s.questionTop
    label(root,title,x+s.questionInset,y,w-2*s.questionInset,m.t.title).horizAlign = "center"
    y += titleH+s.questionGap
    label(root,detail,x+s.questionInset,y,w-2*s.questionInset,m.t.body).horizAlign = "center"
    y += bodyH+s.questionActions
    width = textWidth(first,m.t.label)+textWidth(second,m.t.label)+4*s.actionInset+s.actionSpace
    x = (s.canvas.w-width)/2
    a = actionButton(root,{label:first},x,y)
    b = actionButton(root,{label:second},x+a.width+s.actionSpace,y)
    focusAction(a,true)
    focusAction(b,false)
    m.menu = {root:root,action:action,cell:cell,index:0,answers:[a,b]}
end sub

sub watchProgramme(cell as object)
    liveQuestion(cell.name,m.words.recording_running,m.words.watch_live,m.words.watch_from_start,"watchRecording",cell)
end sub

sub fromBeginning(cell as object)
    openMenu(m.words.recording_starting,[])
    m.menu.action = "awaitRecording"
    m.tv.arrival = {cell:cell,untilAt:m.tv.watch.totalMilliseconds()+10000}
    findRecordings(cell)
end sub

sub awaitRecording(now as integer)
    tv = m.tv
    pending = tv.arrival
    if now >= pending.untilAt
        m.finding = invalid
        tv.arrival = invalid
        closeMenu()
        chooseStation(tv.channels[tv.row],false)
        tv.player.message = m.words.recording_no_start
        showStrip()
    else if pending.nextAt <> invalid and now >= pending.nextAt
        pending.nextAt = invalid
        findRecordings(pending.cell)
    end if
end sub

sub watchSelection(play as boolean)
    tv = m.tv
    cell = atTime(showsBetween(tv,tv.row,tv.now,1),tv.now)
    if onRecorder(cell,tv.now) then watchProgramme(cell) else chooseStation(tv.channels[tv.row],play)
end sub

sub catchRecording()
    p = m.tv.player
    if p.landing <> invalid then return
    if p.edge <= 3
        p.message = m.words.live_cannot_wind
        return
    end if
    p.message = ""
    target = liveTarget(p.position,0,p.edge,86400)
    if p.landing = invalid and target > p.position
        p.seek = target
        p.seekAt = 0
    end if
    began = guideTime(p.recording.dateCreated)
    if began <= 0 then began = guideTime(p.recording.startDate)
    if p.edge >= m.tv.now-began-5 or m.tv.watch.totalMilliseconds()-p.firstPlay > 35000 then p.catchUp = false
end sub

sub startShelves(view as object, y as integer)
    tv = m.tv
    tv.serial++
    view.serial = tv.serial
    view.y = y
    view.index = 0
    view.shelves = []
    view.message = label(view.root,"",m.s.gutter,m.s.rowsTop,m.s.titleWidth,m.t.heading)
    view.parts = []
    view.remaining = 3
    view.titles = [m.words.recording_now,m.words.recorded,m.words.folders]
    findRecordings()
    ask("recorded","/LiveTv/Recordings?userId="+m.user+"&isInProgress=false&limit=40&imageTypeLimit=1&enableTotalRecordCount=false",invalid,view.serial)
    ask("folders","/LiveTv/Recordings/Folders?userId="+m.user,invalid,view.serial)
end sub

sub finishLiveRow(view as dynamic,index as integer,items as object,failed as dynamic)
    if view = invalid or m.tv = invalid or m.tv.list = invalid or view.serial <> m.tv.list.serial then return
    if failed = true then view.failed = true
    view.parts[index] = items
    view.remaining--
    if view.remaining > 0 then return
    for i = 0 to view.parts.count()-1
        part = view.parts[i]
        if part <> invalid and part.count() > 0
            if i = 1 and part.count() = 20 then part.push({id:"allRecorded",name:m.words.recorded,folder:true,allRecorded:true})
            view.rows.push(titleRow("recorded",view.titles[i],"wide",part))
        end if
    end for
    drawListing()
end sub

sub paintLiveRows(view as object)
    if view.rows.count() = 0
        view.message.text = m.words.recordings_empty
        if view.failed = true then view.message.text = m.words.page_failed+"   "+m.words.try_again
        if view.remaining > 0 then view.message.text = m.words.connecting
        return
    end if
    y = view.y
    first = view.index
    if view.rows.count() <= 2 then first = 0
    for i = 0 to 2
        if view.shelves.count() = i then view.shelves.push(newShelf(view.root,i))
        shelf = view.shelves[i]
        index = first+i
        shelf.area.visible = index < view.rows.count() and y < m.s.canvas.h
        if shelf.area.visible
            row = view.rows[index]
            layoutShelf(shelf,row,index,y,index = view.index and m.tv.focus = "cells")
            y += m.s[row.shape].h+m.s.rowExtra
        else
            for each tile in shelf.tiles
                tile.poster.uri = ""
                tile.id = invalid
            end for
        end if
    end for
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
    else if key = "down" and view.index+1 < view.rows.count()
        view.index++
    else if key = "left" and row.column > 0
        row.column--
    else if key = "right" and row.column+1 < row.items.count()
        row.column++
    else if key = "OK" or key = "play"
        item = row.items[row.column]
        if item.growing = true
            launchStation(item,false)
        else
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
                openRelated(item,key = "play")
            end if
        end if
        return
    end if
    drawListing()
end sub
