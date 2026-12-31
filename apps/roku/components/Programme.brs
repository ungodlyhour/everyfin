' Pages over live TV: a programme, a series that is recorded and a channel. Back goes
' through them in order, and starting a channel closes them all.
sub pushPage(page as object)
    tv = m.tv
    if tv.pages.count() > 0 then tv.pages.peek().root.visible = false
    page.root = panel(m.page,0,0,m.s.canvas.w,m.s.canvas.h)
    page.root.color = m.c.background
    tv.serial++
    page.serial = tv.serial
    page.changes = tv.changes
    tv.pages.push(page)
end sub

function topPage() as dynamic
    if m.tv = invalid or itemsOf(m.tv.pages).count() = 0 then return invalid
    return m.tv.pages.peek()
end function

' What is open in live TV, for an answer that belongs to it.
function openInLive() as string
    if m.tv = invalid then return ""
    page = topPage()
    if page <> invalid then return page.serial.toStr()
    if m.tv.list = invalid then return "picture"
    return m.tv.tab
end function

sub popPage()
    tv = m.tv
    stopLines()
    m.page.removeChild(tv.pages.pop().root)
    turnCorner()
    page = topPage()
    if page <> invalid
        page.root.visible = true
        if page.changes <> tv.changes then renewPage(page)
    else if tv.list = invalid and tv.player = invalid
        exitLive()
    else if tv.list <> invalid
        renewList()
    end if
end sub

sub closePages()
    stopLines()
    for each page in m.tv.pages
        m.page.removeChild(page.root)
    end for
    m.tv.pages = []
    turnCorner()
end sub

' Something was planned or called off, here or on a page above.
sub plansChanged()
    tv = m.tv
    if tv = invalid then return
    tv.changes++
    tv.version++
    for each key in tv.blocks
        tv.blocks[key].stale = true
    end for
    page = topPage()
    if page <> invalid
        renewPage(page)
    else if tv.list <> invalid
        renewList()
    end if
    planGuide()
    updateStrip()
end sub

sub renewList()
    tv = m.tv
    if tv.list.changes <> tv.changes and (tv.tab = "schedule" or tv.tab = "series" or tv.tab = "recordings")
        showListing()
    else
        tv.list.changes = tv.changes
        drawListing()
    end if
end sub

sub renewPage(page as object)
    page.changes = m.tv.changes
    if page.kind = "programme"
        askProgramme(page)
    else if page.kind = "rule"
        askRule(page)
    else
        askComing(page)
    end if
end sub

function pageOf(serial as integer) as dynamic
    if m.tv = invalid then return invalid
    for each page in m.tv.pages
        if page.serial = serial then return page
    end for
    return invalid
end function

' With what was left of the page, it is as it was.
sub programmePage(cell as object, left = {} as object)
    page = {kind:"programme",cell:cell,section:0,action:0,rows:[],about:[],story:"",genres:""}
    page.append(left)
    page.section = lesser(page.section,page.rows.count())
    pushPage(page)
    if setting(m.current,"backdrops") = "on"
        s = m.s
        photo = picture(page.root,s.canvas.w-s.backdrop.w,0,s.backdrop.w,s.backdrop.h)
        loadPicture(photo,"/Items/"+cell.id+"/Images/Primary?")
        picture(page.root,s.canvas.w-s.backdrop.w,0,s.backdrop.w,s.backdrop.h,"fade-w-"+m.density)
        picture(page.root,s.canvas.w-s.backdrop.w,0,s.backdrop.w,s.backdrop.h,"fade-h-"+m.density)
    end if
    stack = place(page.root,"Group",0,0)
    stack.id = "programme"+page.serial.toStr()
    page.view = {stack:stack,content:place(stack,"Group",0,0),scroll:motion(stack.id),shelves:[],head:m.s.headingHeight+m.s.actionHeight+m.s.sectionGap,peek:m.s.peek}
    titleFace(page.view.content)
    drawProgramme(page)
    layoutProgramme(page)
    askProgramme(page)
end sub

sub layoutProgramme(page as object)
    layoutSections(page.view,page,100*page.serial)
    lightProgramme(page)
end sub

sub askProgramme(page as object)
    ask("showing","/LiveTv/Programs/"+page.cell.id+"?userId="+m.user,invalid,page.serial)
end sub

sub programmeReply(page as object, reply as object, ok as boolean)
    data = reply.data
    ' What was there once stays: LoadView in the client.
    if not ok and page.cast = true then return
    wasAway = page.isAway = true
    page.isAway = not ok and isAway(reply.status)
    if page.isAway then tryLater(reply.status)
    if page.isAway and wasAway then return
    cell = invalid
    if ok then cell = programmeCell(data)
    if cell = invalid
        page.gone = not page.isAway
        drawProgramme(page)
        return
    end if
    page.gone = false
    if not usableText(cell.logo) then cell.logo = page.cell.logo
    page.cell = cell
    page.story = ""
    if usableText(data.overview) then page.story = data.overview
    facts = []
    if usableText(data.officialRating) then facts.push(data.officialRating)
    names = []
    for each name in itemsOf(data.genres)
        if usableText(name) and names.count() < 2 then names.push(name)
    end for
    if names.count() > 0 then facts.push(names.join(", "))
    page.genres = facts.join("   ")
    page.about = programmeLines(data,m.words)
    drawProgramme(page)
    if page.cast <> true
        page.cast = true
        cast = castCards(data.people,m.words)
        if cast.count() > 0 then page.rows.push(titleRow("cast",m.words.cast_and_crew,"portrait",cast))
        layoutProgramme(page)
    end if
    if page.related <> true then ask("similar","/Items/"+cell.id+"/Similar?userId="+m.user+"&limit=20",invalid,page.serial)
end sub

sub likeProgramme(page as object, data as dynamic)
    if page.related = true then return
    page.related = true
    cards = similarCards(data,page.cell.id)
    if cards.count() = 0 then return
    page.rows.push(titleRow("similar",m.words.more_like_this,"poster",cards))
    layoutProgramme(page)
end sub

' From the buttons up, as the heading of a film.
sub drawProgramme(page as object)
    s = m.s
    tv = m.tv
    cell = page.cell
    if page.body <> invalid then page.view.content.removeChild(page.body)
    page.body = page.view.content.createChild("Group")
    width = s.canvas.w-2*s.gutter
    lines = storyLines(page.story,width,3)
    y = s.headingHeight-s.gap-s.storySpace-lines.count()*s.summaryLeading
    page.mark = raisedBox(page.body,s.gutter-s.storyInset,y-s.storySpace,width+2*s.storyInset,lines.count()*s.summaryLeading+2*s.storySpace)
    page.mark.visible = page.section < 0
    putStory(storyLabels(page.body,width,3),lines,y)
    y -= s.storySpace+s.badgeGap+m.t.fact.fontSize*m.t.fact.height
    x = s.gutter
    for each word in [{text:planWord(cell,tv.now,m.words),ink:m.c.recording},{text:showingBadge(cell,tv),ink:m.c.accent}]
        if word.text = "" then continue for
        if word.text = m.words.recording_skipped then word.ink = m.c.textMuted
        label(page.body,word.text,x,y,s.side,m.t.strongFact).color = word.ink
        x += textWidth(word.text+"   ",m.t.strongFact)
    end for
    facts = [dayName(cell.first),slotTime(cell.first)+" – "+slotTime(cell.last),spanText(cell)]
    if page.genres <> "" then facts.push(page.genres)
    label(page.body,facts.join("   "),x,y,s.gutter+width-x,m.t.fact)
    if cell.detail <> ""
        y -= s.lineInset+m.t.heading.fontSize*m.t.heading.height
        label(page.body,cell.detail,s.gutter,y,width,m.t.heading)
    end if
    names = storyLines(cell.name,width,2,m.t.display)
    y -= s.lineInset
    for i = names.count()-1 to 0 step -1
        y -= m.t.display.fontSize*m.t.display.height
        label(page.body,names[i],s.gutter,y,width,m.t.display)
    end for
    station = stationOf(cell)
    if station <> invalid
        x = s.gutter
        y -= s.lineInset+s.stripLogoHeight
        if usableText(station.tag)
            loadLogo(logoBox(page.body,x,y+s.stripLogoHeight/2,"left"),station.id,station.tag,s.stripLogo,s.stripLogoHeight)
            x += s.stripLogo+s.actionSpace
        end if
        line = label(page.body,[station.number,station.name].join("   ").trim(),x,y+(s.stripLogoHeight-m.t.label.fontSize*m.t.label.height)/2,width,m.t.label)
        line.color = m.c.textMuted
    end if
    drawProgrammeActions(page)
end sub

sub drawProgrammeActions(page as object)
    s = m.s
    page.buttons = []
    if page.gone = true or page.isAway = true
        note = m.words.programme_gone
        if page.isAway then note = m.words.error_server_unreachable
        room = {x:s.gutter,y:s.headingHeight,w:s.canvas.w-2*s.gutter,h:s.canvas.h-s.headingHeight}
        page.buttons = drawMessage(page.body,room,note,"error",[{key:"again",label:m.words.try_again}]).buttons
        page.section = 0
        page.action = 0
        lightProgramme(page)
        return
    end if
    page.actions = showingActions(page.cell,m.tv.now,m.tv.canRecord = true,m.words)
    widths = []
    for each action in page.actions
        widths.push(textWidth(action.label,m.t.label)+2*s.actionInset+s.icon+s.iconGap)
    end for
    whole = namesThatFit(widths,s.icon+2*s.iconInset,s.actionSpace,s.canvas.w-2*s.gutter)
    x = s.gutter
    for i = 0 to page.actions.count()-1
        action = page.actions[i]
        name = action.label
        if i >= whole then name = ""
        control = actionButton(page.body,{key:action.key,label:name,icon:action.icon},x,s.headingHeight)
        page.buttons.push(control)
        x += control.width+s.actionSpace
    end for
    page.action = intAtLeast(lesser(page.action,page.buttons.count()-1),0)
    lightProgramme(page)
end sub

sub lightProgramme(page as object)
    for i = 0 to page.buttons.count()-1
        focusAction(page.buttons[i],page.section = 0 and i = page.action and not inCorner())
    end for
    page.mark.visible = page.section < 0 and not inCorner()
end sub

function overKey(key as string) as boolean
    page = topPage()
    if key = "back"
        popPage()
    else if page.kind = "programme"
        programmeKey(page,key)
    else
        sideKey(page,key)
    end if
    return true
end function

sub programmeKey(page as object, key as string)
    if key = "OK" or key = "play"
        if page.section > 0
            row = page.rows[page.section-1]
            openFromLive(row.items[row.column],key = "play")
        else if key = "play"
            if page.buttons.count() > 0 and page.buttons[0].key = "watch" then useShowing("watch",page.cell)
        else if page.section < 0
            tellInPanel(page.cell.name,page.about)
        else if page.buttons.count() > 0
            key = page.buttons[page.action].key
            if key = "again" then askProgrammeAgain(page) else useShowing(key,page.cell)
        end if
        return
    end if
    before = page.section
    column = 0
    if before > 0 then column = page.rows[before-1].column
    moveInTitle(page,key,page.buttons.count(),page.story <> "")
    if page.section <> before
        layoutProgramme(page)
    else if key = "up"
        enterCorner()
    else if before > 0
        along(page.rows[before-1],column,page.view.shelves[before-1])
    else
        lightProgramme(page)
    end if
end sub

sub askProgrammeAgain(page as object)
    page.gone = false
    page.isAway = false
    drawProgramme(page)
    askProgramme(page)
end sub

' From its page or from the menu of its card.
sub useShowing(key as string, cell as object)
    if key = "watch"
        watchShowing(cell)
    else if key = "fromStart"
        fromBeginning(cell)
    else if key = "record" or key = "stop"
        requestTimer(cell)
    else if key = "recordSeries"
        planSeries(cell)
    else if key = "cancel" or key = "options"
        askTimer(key,cell)
    else if key = "details"
        programmePage(cell)
    else if key = "rule"
        rulePage(cell.rule,cell.name)
    else if key = "cancelRule"
        askToCancelRule(cell.rule,cell.name)
    else if key = "channel"
        station = stationOf(cell)
        if station = invalid then notify(m.words.programme_gone) else channelPage(station)
    end if
end sub

sub watchShowing(cell as object)
    station = stationOf(cell)
    if station = invalid then notify(m.words.programme_gone) else chooseStation(station,false)
end sub

' What is on starts, what comes later tells about itself.
sub openShowing(cell as object)
    now = m.tv.now
    if onRecorder(cell,now)
        watchProgramme(cell)
    else if cell.first <= now and cell.last > now
        watchShowing(cell)
    else
        programmePage(cell)
    end if
end sub

sub requestTimer(cell as object)
    tv = onAir()
    if m.planning <> invalid or recordChoice({canRecord:tv.records,now:tv.now,words:m.words},cell) = invalid then return
    if not usableText(cell.timer)
        done = m.words.recording_planned
        if cell.first <= tv.now then done = m.words.recording_started
        m.planning = {cell:cell,done:done}
        ask("timerDefaults","/LiveTv/Timers/Defaults?programId="+cell.id,invalid,0,{timer:{id:cell.id,url:m.server+"/LiveTv/Timers"}})
    else if cell.first > tv.now
        cancelTimer(cell,m.words.recording_cancelled)
    else
        askToStop(cell)
    end if
end sub

sub planSeries(cell as object)
    if m.planning <> invalid then return
    m.planning = {cell:cell,done:m.words.series_recording_planned}
    ask("timerDefaults","/LiveTv/Timers/Defaults?programId="+cell.id,invalid,0,{timer:{id:cell.id,url:m.server+"/LiveTv/SeriesTimers"}})
end sub

' What is missed cannot be recorded again.
sub askToStop(cell as object)
    askQuestion(m.words.recording_stop_question,m.words.recording_stop_detail,[m.words.cancel,m.words.recording_stop],"endRecording",cell)
end sub

sub askToCancelRule(id as string, name as string)
    title = m.words.series_recording_cancel_question.replace("{name}",name)
    askQuestion(title,m.words.series_recording_cancel_detail,[m.words.cancel,m.words.series_recording_cancel],"cancelRule",{rule:id})
end sub

sub cancelTimer(cell as object, done as string)
    if m.planning <> invalid then return
    m.planning = {cell:cell,done:done}
    ask("timerChange","/LiveTv/Timers/"+cell.timer,{},0,{method:"DELETE"})
end sub

sub cancelRule(id as string)
    if m.planning <> invalid then return
    m.planning = {rule:id,done:m.words.series_recording_cancelled}
    ask("timerChange","/LiveTv/SeriesTimers/"+id,{},0,{method:"DELETE"})
end sub

' A recording can begin long before its programme, and nobody says when it does.
sub askTimer(key as string, cell as object)
    m.changeSerial++
    m.timerAsked = {serial:m.changeSerial,key:key,cell:cell,place:openInLive()}
    ask("timerState","/LiveTv/Timers/"+cell.timer,invalid,m.changeSerial)
end sub

sub timerStateReply(reply as object, ok as boolean)
    asked = m.timerAsked
    if asked = invalid or asked.serial <> reply.index or asked.place <> openInLive() or m.menu <> invalid then return
    m.timerAsked = invalid
    if not ok
        failedChange(reply.status)
    else if asked.key = "options"
        timerPanel(reply.data)
    else if asked.key = "menu"
        cell = plannedCell(reply.data)
        if cell <> invalid then openCardMenu(showingCard(cell))
    else if reply.data.status = "InProgress"
        askToStop(asked.cell)
    else
        cancelTimer(asked.cell,m.words.recording_cancelled)
    end if
end sub

' It counts wherever somebody has gone meanwhile.
sub timerReply(reply as object, ok as boolean)
    change = m.planning
    if change = invalid then return
    cell = change.cell
    page = topPage()
    if reply.kind = "timerRefresh"
        if ok and reply.data.id = cell.id
            cell.timer = reply.data.timerId
            cell.rule = reply.data.seriesTimerId
        end if
    else if not ok
        m.planning = invalid
        failedChange(reply.status)
        return
    else
        notify(change.done)
        ' A page asks for itself. In the guide and over the picture this is the same showing.
        if m.tv <> invalid and page = invalid and cell <> invalid and cell.id <> cell.timer
            ask("timerRefresh","/LiveTv/Programs/"+cell.id+"?userId="+m.user)
            return
        end if
    end if
    m.planning = invalid
    if change.rule <> invalid and page <> invalid and page.kind = "rule" and page.id = change.rule
        m.tv.changes++
        popPage()
    else
        plansChanged()
    end if
end sub

' It often means that things were not as they seemed, so look again.
sub failedChange(status as integer)
    plansChanged()
    sayRefused(status)
end sub

' What can be done changes when it begins and when it is over.
sub refreshProgramme(page as object)
    if page.gone = true then return

    before = ""
    for each action in page.actions
        before += action.key+" "
    end for
    now = ""
    for each action in showingActions(page.cell,m.tv.now,m.tv.canRecord = true,m.words)
        now += action.key+" "
    end for
    if before <> now then drawProgramme(page)
end sub
