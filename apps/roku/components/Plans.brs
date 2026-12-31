' The recordings that are planned, the rules for series, and what can be set for each.
sub startPlans(view as object, y as integer)
    tv = m.tv
    view.y = y
    tv.serial++
    view.serial = tv.serial*10
    shape = "scheduleList"
    view.paths = ["/LiveTv/Timers?isActive=true","/LiveTv/Timers?isActive=false&isScheduled=true"]
    if tv.tab = "series"
        shape = "seriesList"
        view.paths = ["/LiveTv/SeriesTimers?sortBy=SortName&sortOrder=Ascending"]
    end if
    view.agenda = newAgenda(view.root,shape,y,m.s.lineInset,[])
    if tv.places[tv.tab] <> invalid then view.agenda.index = tv.places[tv.tab]
    view.parts = []
    view.remaining = view.paths.count()
    for i = 0 to view.paths.count()-1
        ask("plans",view.paths[i],invalid,view.serial+i)
    end for
end sub

sub askPlansAgain(view as object)
    if view.remaining > 0 or view.failed <> true or not isAway(view.status) then return
    view.renewing = true
    view.remaining = view.paths.count()
    for i = 0 to view.paths.count()-1
        ask("plans",view.paths[i],invalid,view.serial+i)
    end for
end sub

sub plansReply(reply as object, ok as boolean)
    view = m.tv.list
    if view = invalid or view.agenda = invalid then return
    arrived = reply.index-view.serial
    if arrived < 0 or arrived >= view.paths.count() then return
    if ok then view.parts[arrived] = reply.data else view.lost = reply.status
    if not ok then tryLater(reply.status)
    view.remaining--
    if view.remaining > 0 then return
    view.failed = view.lost <> invalid
    view.status = view.lost
    view.lost = invalid
    view.renewing = false
    current = invalid
    if view.agenda.entries.count() > 0 then current = view.agenda.entries[view.agenda.index].id
    if m.tv.tab = "series"
        rules = []
        for each rule in itemsOf(view.parts[0])
            if validCard(rule) then rules.push(rule)
        end for
        fillAgenda(view.agenda,rules,current)
    else
        fillAgenda(view.agenda,plannedCells(view.parts),current)
    end if
    drawListing()
end sub

sub paintPlans(view as object)
    words = ""
    action = ""
    if view.agenda.entries.count() = 0
        if view.remaining > 0 and view.renewing <> true
            words = m.words.connecting
        else if view.failed = true
            quietFailure(view,view.status)
            lightMessage(view,m.tv.focus = "cells")
            return
        else
            words = emptyWords(m.tv.tab)
        end if
    end if
    icon = "schedule"
    if m.tv.tab = "series" then icon = "recordSeries"
    if view.remaining > 0 then icon = ""
    quietMessage(view,words,icon,action)
    lightMessage(view,m.tv.focus = "cells")
    paintAgenda(view.agenda,m.tv.focus = "cells")
end sub

sub planKey(key as string)
    tv = m.tv
    view = tv.list
    list = view.agenda
    if moveAgenda(list,key)
        tv.places[tv.tab] = list.index
    else if key = "up" or key = "back"
        tv.focus = "tabs"
    else if key = "OK" and list.entries.count() = 0
        if view.remaining = 0 or view.renewing = true then showListing()
        return
    else if key = "OK"
        entry = list.entries[list.index]
        if tv.tab = "series" then rulePage(entry.id,entry.name) else openPlanned(entry)
        return
    end if
    drawListing()
end sub

' What was set by hand is no programme, and has nothing but options.
sub openPlanned(cell as object)
    if cell.id <> cell.timer
        programmePage(cell)
    else if m.tv.canRecord = true
        askTimer("options",cell)
    end if
end sub

sub timerPanel(timer as object, index = 0 as integer)
    rows = paddingRows(timer,m.words)
    rows.push({key:"cancel",name:m.words.recording_cancel,icon:"close"})
    name = ""
    if usableText(timer.name) then name = timer.name
    openMenu(name,rows)
    m.menu.index = index
    m.menu.action = "timerPanel"
    m.menu.timer = timer
    paintMenu()
end sub

' Choices for one field, of a single recording or of a series on its page.
sub planChoices(row as object, timer = invalid as dynamic)
    index = 0
    if timer <> invalid then index = m.menu.index
    openMenu(row.name,row.choices,row.index)
    m.menu.action = "planChoice"
    m.menu.row = row
    m.menu.timer = timer
    m.menu.origin = index
end sub

sub planMenuKey(menu as object, key as string)
    if key = "OK" and menu.action = "timerPanel"
        row = menu.choices[menu.index]
        if row.field <> invalid
            planChoices(row,menu.timer)
        else
            closeMenu()
            cell = plannedCell(menu.timer)
            if cell = invalid then return
            if menu.timer.status = "InProgress" then askToStop(cell) else cancelTimer(cell,m.words.recording_cancelled)
        end if
        return
    end if
    if key = "OK"
        closeMenu()
        value = menu.choices[menu.index].value
        if value <> menu.row.value then savePlan(menu.row.field,value,menu.timer)
        if menu.timer <> invalid then timerPanel(menu.timer,menu.origin)
    else if key = "back" and menu.action = "planChoice" and menu.timer <> invalid
        timerPanel(menu.timer,menu.origin)
    else
        menuKey(key)
    end if
end sub

' The choice shows at once. The network thread reads the newest version before it changes that one field.
sub savePlan(field as string, value as dynamic, timer as dynamic)
    page = topPage()
    data = timer
    path = "/LiveTv/Timers/"
    if data = invalid
        data = page.rule
        path = "/LiveTv/SeriesTimers/"
    end if
    replaceField(data,field,value)
    m.top.request = {kind:"document",document:"plan",turn:m.turn,index:0,auth:authorization(),server:m.server,user:m.user,
        edit:{id:data.id,path:path+data.id,field:field,value:value}}
    if timer = invalid then drawRule(page)
end sub

sub planSaved(reply as object, ok as boolean)
    if ok and reply.refused <> true then plansChanged() else failedChange(reply.status)
end sub

sub rulePage(id as string, name as string, left = {} as object)
    page = {kind:"rule",id:id,name:name,index:0,side:true,rows:[]}
    pushPage(page)
    titleFace(page.root)
    page.y = m.s.titleTop+m.t.title.fontSize*m.t.title.height+m.s.sectionGap
    page.list = newAgenda(page.root,"ruleList",page.y,m.s.lineInset,[])
    if left.rule = invalid
        awaitRule(page)
        return
    end if
    page.rule = left.rule
    standAsLeft(page,left.at)
    drawRule(page)
    askRule(page)
end sub

sub awaitRule(page as object)
    s = m.s
    page.side = true
    clearNote(page)
    drawFins(page.note,(s.canvas.w-s.fins)/2,(s.canvas.h-s.fins)/2,"fins")
    askRule(page)
end sub

' What a page says for as long as it has no list.
sub clearNote(page as object)
    endFins()
    if page.note <> invalid then page.root.removeChild(page.note)
    page.note = page.root.createChild("Group")
    page.said = invalid
end sub

sub askRule(page as object)
    page.waiting = 2
    ask("rule","/LiveTv/SeriesTimers/"+page.id,invalid,page.serial)
    ask("rulePlans","/LiveTv/Timers?isActive=false&isScheduled=true&seriesTimerId="+page.id,invalid,page.serial)
end sub

' The page is useful without what is planned.
sub ruleReply(page as object, reply as object, ok as boolean)
    page.waiting--
    if reply.kind = "rule"
        if ok
            page.rule = reply.data
            page.failed = false
        else
            page.known = isStillAway(page.status,reply.status)
            page.failed = true
            page.status = reply.status
            tryLater(reply.status)
        end if
    else
        current = invalid
        if page.list.entries.count() > 0 then current = page.list.entries[page.list.index].id
        fillAgenda(page.list,plannedCells([reply.data]),current)
    end if
    if page.waiting <= 0 and (page.failed <> true or page.said = invalid or page.known <> true) then drawRule(page)
end sub

sub drawRule(page as object)
    s = m.s
    clearNote(page)
    if page.failed = true and page.rule = invalid
        page.rows = []
        page.side = false
        page.said = sayFailure(page.note,{x:s.gutter,y:0,w:s.canvas.w-2*s.gutter,h:s.canvas.h},page.status)
        paintSide(page)
        return
    end if
    label(page.note,page.name,s.gutter,s.titleTop,s.titleWidth,m.t.title)
    rule = page.rule
    clock = ruleClock(rule)
    if m.tv.canRecord = true
        page.rows = ruleRows(rule,clock,m.words)
        if page.options = invalid then page.options = newOptions(page.root,s.gutter-s.optionInset,page.y,"ruleWidth",s.ruleWidth,s.optionHeight)
    else
        page.side = false
        y = page.y
        for each fact in [[m.words.rule_episodes,ruleEpisodes(rule.recordNewOnly = true,m.words)],[m.words.channel,ruleChannel(rule,rule.recordAnyChannel = true,m.words)],[m.words.rule_time,ruleTime(rule,rule.recordAnyTime = true,clock,m.words)]]
            label(page.note,fact[0],s.gutter,y,s.ruleWidth,m.t.small)
            label(page.note,fact[1],s.gutter,y+s.factHeight,s.ruleWidth,m.t.label)
            y += s.optionHeight
        end for
    end if
    if page.list.entries.count() = 0
        text = label(page.note,m.words.rule_nothing_planned,s.ruleList.x-s.timerInset+s.optionInset,page.y+s.optionInset,s.ruleList.w,m.t.body)
        text.color = m.c.textMuted
        page.side = true
    end if
    paintSide(page)
end sub

sub channelPage(station as object, left = {} as object)
    s = m.s
    page = {kind:"channel",station:station,index:0,side:true,rows:[]}
    pushPage(page)
    titleFace(page.root)
    if usableText(station.tag) then loadLogo(logoBox(page.root,s.gutter,s.titleTop+s.channelPicture.h/2,"left"),station.id,station.tag,s.channelPicture.w,s.channelPicture.h)
    y = s.titleTop+s.channelPicture.h+s.gridGap
    label(page.root,station.number,s.gutter,y,s.side,m.t.small)
    y += m.t.small.fontSize*m.t.small.height
    label(page.root,station.name,s.gutter,y,s.side,m.t.title)
    y += m.t.title.fontSize*m.t.title.height+s.sectionGap
    page.options = newOptions(page.root,s.gutter-s.optionInset,y,"sideRow",s.sideRow,s.optionHeight)
    page.list = newAgenda(page.root,"channelList",s.cornerSpace,s.titleTop,[])
    page.y = s.cornerSpace
    if left.at <> invalid then standAsLeft(page,left.at)
    askComing(page)
    drawChannel(page)
end sub

sub askComing(page as object, start = 0 as integer)
    page.asked = start
    page.since = m.tv.now
    limit = 60
    ' What is lit is still among them.
    if start = 0 then limit = intAtLeast(page.list.index+21,limit)
    ask("coming","/LiveTv/Programs?userId="+m.user+"&channelIds="+page.station.id+"&hasAired=false&maxStartDate="+guideIso(m.tv.now+604800)+"&sortBy=StartDate&enableImages=false&enableUserData=false&startIndex="+start.toStr()+"&limit="+limit.toStr(),invalid,page.serial)
end sub

sub comingReply(page as object, reply as object, ok as boolean)
    data = reply.data
    start = page.asked
    page.asked = invalid
    isKnown = page.failed = true and isStillAway(page.status,reply.status)
    page.failed = not ok
    page.status = reply.status
    if not ok then tryLater(reply.status)
    if isKnown then return
    if ok
        cells = []
        if start > 0 then cells.append(page.list.entries)
        items = itemsOf(data)
        for each item in items
            cell = programmeCell(item)
            if cell <> invalid then cells.push(cell)
        end for
        current = invalid
        if start = 0 and page.list.entries.count() > 0 then current = page.list.entries[page.list.index].id
        fillAgenda(page.list,cells,current)
        page.next = invalid
        if data.totalRecordCount <> invalid and start+items.count() < data.totalRecordCount and items.count() > 0 then page.next = start+items.count()
    end if
    drawChannel(page)
end sub

sub drawChannel(page as object)
    s = m.s
    heart = {key:"favorite",name:m.words.favorite_add,icon:"favoriteBorder"}
    if page.station.favorite then heart = {key:"favorite",name:m.words.favorite_remove,icon:"favorite"}
    page.rows = [{key:"watch",name:m.words.watch,icon:"play"},heart]
    clearNote(page)
    if page.list.entries.count() = 0
        page.side = true
        room = {x:s.channelList.x,y:s.titleTop,w:s.channelList.w,h:s.canvas.h-s.titleTop}
        if page.asked <> invalid and page.failed <> true
            drawFins(page.note,room.x+(room.w-s.fins)/2,room.y+(room.h-s.fins)/2,"fins")
        else if page.failed = true
            page.said = sayFailure(page.note,room,page.status)
        else
            drawMessage(page.note,room,m.words.channel_no_guide,"",[])
        end if
    end if
    paintSide(page)
end sub

' A menu at the left and a list at the right, on the page of a series and of a channel.
sub paintSide(page as object)
    side = page.side and not inCorner()
    other = not page.side and not inCorner()
    if page.options <> invalid
        index = -1
        if side then index = page.index
        paintOptions(page.options,page.rows,index)
    end if
    if page.said <> invalid
        index = -1
        if other then index = page.said.index
        paintButtons(page.said.buttons,index)
    end if
    paintAgenda(page.list,other)
end sub

sub sideKey(page as object, key as string)
    if page.said <> invalid and not page.side
        saidOnPage(page,key)
        return
    end if
    if page.side
        if key = "right" and (page.said <> invalid or page.list.entries.count() > 0)
            page.side = false
        else if key = "up" and page.index > 0
            page.index--
        else if key = "up"
            enterCorner()
        else if key = "down" and page.index+1 < page.rows.count()
            page.index++
        else if key = "OK" and page.rows.count() > 0
            useSide(page,page.rows[page.index])
            return
        end if
    else if key = "left" and page.rows.count() > 0
        page.side = true
    else if key = "OK"
        cell = page.list.entries[page.list.index]
        if cell = invalid then return
        if page.kind = "channel" then openShowing(cell) else openPlanned(cell)
        return
    else if not moveAgenda(page.list,key) and key = "up"
        enterCorner()
    else
        if page.next <> invalid and page.asked = invalid and page.list.index > page.list.entries.count()-20 then askComing(page,page.next)
    end if
    paintSide(page)
end sub

sub saidOnPage(page as object, key as string)
    if key = "up" then enterCorner()
    if key = "left" and page.said.index = 0 and page.rows.count() > 0
        page.side = true
        paintSide(page)
    end if
    if inCorner() or page.side then return
    chosen = saidKey(page.said,key)
    if chosen = "report"
        askForReport()
    else if chosen = "again" and page.kind = "rule"
        awaitRule(page)
    else if chosen = "again"
        page.failed = false
        askComing(page)
        drawChannel(page)
    end if
end sub

sub useSide(page as object, row as object)
    if row.flag = true
        savePlan(row.field,not row.value,invalid)
    else if row.field <> invalid
        planChoices(row)
    else if row.key = "cancelRule"
        askToCancelRule(page.id,page.name)
    else if row.key = "watch"
        chooseStation(page.station,false)
    else
        likeStation(page.station)
    end if
end sub
