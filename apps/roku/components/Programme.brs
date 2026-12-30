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
    raiseNotice()
end sub

function topPage() as dynamic
    if m.tv = invalid or m.tv.pages.count() = 0 then return invalid
    return m.tv.pages.peek()
end function

sub popPage()
    tv = m.tv
    m.page.removeChild(tv.pages.pop().root)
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
    for each page in m.tv.pages
        m.page.removeChild(page.root)
    end for
    m.tv.pages = []
end sub

' Something was planned or called off, here or on a page above.
sub plansChanged()
    tv = m.tv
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

sub programmePage(cell as object)
    page = {kind:"programme",cell:cell,index:0,story:"",genres:""}
    pushPage(page)
    if setting(m.current,"backdrops") = "on"
        s = m.s
        photo = picture(page.root,s.canvas.w-s.backdrop.w,0,s.backdrop.w,s.backdrop.h)
        loadPicture(photo,"/Items/"+cell.id+"/Images/Primary?")
        picture(page.root,s.canvas.w-s.backdrop.w,0,s.backdrop.w,s.backdrop.h,"fade-w-"+m.density)
        picture(page.root,s.canvas.w-s.backdrop.w,0,s.backdrop.w,s.backdrop.h,"fade-h-"+m.density)
    end if
    titleFace(page.root)
    drawProgramme(page)
    askProgramme(page)
end sub

sub askProgramme(page as object)
    ask("showing","/LiveTv/Programs/"+page.cell.id+"?userId="+m.user,invalid,page.serial)
end sub

sub programmeReply(page as object, data as dynamic, ok as boolean)
    cell = invalid
    if ok then cell = programmeCell(data)
    if cell = invalid
        page.gone = true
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
    drawProgramme(page)
end sub

' From the buttons up, as the heading of a film.
sub drawProgramme(page as object)
    s = m.s
    tv = m.tv
    cell = page.cell
    if page.body <> invalid then page.root.removeChild(page.body)
    page.body = page.root.createChild("Group")
    width = s.widestText-2*s.storyInset
    lines = storyLines(page.story,width,3)
    y = s.headingHeight-s.gap-s.storySpace-lines.count()*s.summaryLeading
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
    if page.gone = true
        label(page.body,m.words.programme_gone,s.gutter,s.headingHeight+s.gap,s.titleWidth,m.t.label)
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
    if page.index >= page.buttons.count() then page.index = page.buttons.count()-1
    if page.index < 0 then page.index = 0
    lightProgramme(page)
end sub

sub lightProgramme(page as object)
    for i = 0 to page.buttons.count()-1
        focusAction(page.buttons[i],i = page.index)
    end for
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
    if key = "left" and page.index > 0
        page.index--
    else if key = "right" and page.index+1 < page.buttons.count()
        page.index++
    else if key = "OK" and page.buttons.count() > 0
        useProgramme(page,page.buttons[page.index].key)
        return
    else if key = "play" and page.buttons.count() > 0 and page.buttons[0].key = "watch"
        useProgramme(page,"watch")
        return
    end if
    lightProgramme(page)
end sub

sub useProgramme(page as object, key as string)
    cell = page.cell
    if key = "watch"
        watchShowing(cell)
    else if key = "fromStart"
        fromBeginning(cell)
    else if key = "record" or key = "stop"
        requestTimer(cell)
    else if key = "recordSeries"
        planSeries(cell)
    else if key = "cancel"
        ask("timerState","/LiveTv/Timers/"+cell.timer,invalid,page.serial)
    else if key = "options"
        ask("timerOptions","/LiveTv/Timers/"+cell.timer,invalid,page.serial)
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
    tv = m.tv
    if tv.changing <> invalid or recordChoice(tv,cell) = invalid then return
    if not usableText(cell.timer)
        done = m.words.recording_planned
        if cell.first <= tv.now then done = m.words.recording_started
        tv.changing = {cell:cell,done:done}
        ask("timerDefaults","/LiveTv/Timers/Defaults?programId="+cell.id,invalid,0,{timer:{id:cell.id,url:m.server+"/LiveTv/Timers"}})
    else if cell.first > tv.now
        cancelTimer(cell,m.words.recording_cancelled)
    else
        askToStop(cell)
    end if
end sub

sub planSeries(cell as object)
    if m.tv.changing <> invalid then return
    m.tv.changing = {cell:cell,done:m.words.series_recording_planned}
    ask("timerDefaults","/LiveTv/Timers/Defaults?programId="+cell.id,invalid,0,{timer:{id:cell.id,url:m.server+"/LiveTv/SeriesTimers"}})
end sub

' What is missed cannot be recorded again.
sub askToStop(cell as object)
    liveQuestion(m.words.recording_stop_question,m.words.recording_stop_detail,m.words.cancel,m.words.recording_stop,"endRecording",cell)
end sub

sub askToCancelRule(id as string, name as string)
    title = m.words.series_recording_cancel_question.replace("{name}",name)
    liveQuestion(title,m.words.series_recording_cancel_detail,m.words.cancel,m.words.series_recording_cancel,"cancelRule",{rule:id})
end sub

sub cancelTimer(cell as object, done as string)
    if m.tv.changing <> invalid then return
    m.tv.changing = {cell:cell,done:done}
    ask("timerChange","/LiveTv/Timers/"+cell.timer,{},0,{method:"DELETE"})
end sub

sub cancelRule(id as string)
    if m.tv.changing <> invalid then return
    m.tv.changing = {rule:id,done:m.words.series_recording_cancelled}
    ask("timerChange","/LiveTv/SeriesTimers/"+id,{},0,{method:"DELETE"})
end sub

' A recording can begin long before its programme, and nobody says when it does.
sub timerStateReply(page as object, timer as dynamic, ok as boolean)
    if not ok
        failedChange()
    else if timer.status = "InProgress"
        askToStop(page.cell)
    else
        cancelTimer(page.cell,m.words.recording_cancelled)
    end if
end sub

sub timerReply(reply as object, ok as boolean)
    tv = m.tv
    change = tv.changing
    if change = invalid then return
    cell = change.cell
    page = topPage()
    if reply.kind = "timerRefresh"
        if ok and reply.data.id = cell.id
            cell.timer = reply.data.timerId
            cell.rule = reply.data.seriesTimerId
        end if
    else if not ok
        tv.changing = invalid
        failedChange()
        return
    else
        notify(change.done)
        ' A page asks for itself. In the guide and over the picture this is the same showing.
        if page = invalid and cell <> invalid and cell.id <> cell.timer
            ask("timerRefresh","/LiveTv/Programs/"+cell.id+"?userId="+m.user)
            return
        end if
    end if
    tv.changing = invalid
    if change.rule <> invalid and page <> invalid and page.kind = "rule" and page.id = change.rule
        tv.changes++
        popPage()
    else
        plansChanged()
    end if
end sub

' It often means that things were not as they seemed, so look again.
sub failedChange()
    plansChanged()
    notify(m.words.error_unexpected)
end sub

' A few words at the top right for a moment, over whatever is there.
sub notify(words as string)
    s = m.s
    tv = m.tv
    if tv.notice <> invalid then m.page.removeChild(tv.notice.root)
    width = textWidth(words,m.t.label)+2*s.actionInset
    height = m.t.label.fontSize*m.t.label.height+2*s.noticeInset
    root = m.page.createChild("Group")
    picture(root,s.canvas.w-s.gutter-width,s.noticeTop,s.radius,height,"notice-left-"+m.density)
    middle = panel(root,s.canvas.w-s.gutter-width+s.radius,s.noticeTop,width-2*s.radius,height)
    middle.color = m.c.surfaceRaised
    picture(root,s.canvas.w-s.gutter-s.radius,s.noticeTop,s.radius,height,"notice-right-"+m.density)
    label(root,words,s.canvas.w-s.gutter-width+s.actionInset,s.noticeTop+s.noticeInset,width-s.actionInset,m.t.label)
    tv.notice = {root:root,untilAt:tv.watch.totalMilliseconds()+m.look.durations.noticeDuration}
end sub

' Whatever is drawn later would else cover it.
sub raiseNotice()
    if m.tv.notice = invalid then return
    m.page.removeChild(m.tv.notice.root)
    m.page.appendChild(m.tv.notice.root)
end sub

sub endNotice(now as integer)
    notice = m.tv.notice
    if notice = invalid or now < notice.untilAt then return
    m.page.removeChild(notice.root)
    m.tv.notice = invalid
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
