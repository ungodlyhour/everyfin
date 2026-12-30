sub programmeActions()
    tv = m.tv
    detail = tv.detail
    if detail.recordButton <> invalid then detail.root.removeChild(detail.recordButton.group)
    detail.recordButton = invalid
    if detail.fromStart <> invalid then detail.root.removeChild(detail.fromStart.group)
    detail.fromStart = invalid
    x = m.s.gutter+detail.watch.width+m.s.actionSpace
    if onRecorder(detail.cell,tv.now)
        detail.fromStart = actionButton(detail.root,{label:m.words.watch_from_start,icon:"replay"},x,m.s.rowsTop+m.s.gap)
        x += detail.fromStart.width+m.s.actionSpace
        focusAction(detail.fromStart,detail.beginning = true)
    else
        detail.beginning = false
    end if
    choice = recordChoice(tv,detail.cell)
    if choice = invalid
        detail.record = false
    else
        detail.recordButton = actionButton(detail.root,choice,x,m.s.rowsTop+m.s.gap)
        focusAction(detail.recordButton,detail.record)
    end if
    focusAction(detail.watch,not detail.record and detail.beginning <> true)
end sub

sub requestTimer(cell as object)
    tv = m.tv
    if tv.changing <> invalid or recordChoice(tv,cell) = invalid then return
    if cell.timer = invalid
        tv.changing = cell
        ask("timerDefaults","/LiveTv/Timers/Defaults?programId="+cell.id,invalid,0,{timer:{id:cell.id,url:m.server+"/LiveTv/Timers"}})
    else if cell.first > tv.now
        cancelTimer(cell)
    else
        liveQuestion(m.words.recording_stop_question,m.words.recording_stop_detail,m.words.cancel,m.words.recording_stop,"endRecording",cell)
    end if
end sub

sub cancelTimer(cell as object)
    m.tv.changing = cell
    ask("timerChange","/LiveTv/Timers/"+cell.timer,{},0,{method:"DELETE"})
end sub

sub timerReply(reply as object, ok as boolean)
    tv = m.tv
    cell = tv.changing
    if cell = invalid then return
    if ok and reply.kind = "timerChange"
        ask("timerRefresh","/LiveTv/Programs/"+cell.id)
        return
    end if
    tv.changing = invalid
    if ok and isMap(reply.data) and reply.data.id = cell.id
        cell.timer = reply.data.timerId
        if tv.detail <> invalid and tv.detail.id = cell.id
            tv.detail.cell.timer = cell.timer
            programmeActions()
        end if
    else
        openMenu(m.words.page_failed,[{name:m.words.ok}])
        m.menu.action = "notice"
    end if
    tv.version++
    tv.blocks = {}
    planGuide()
    drawListing()
    updateStrip()
end sub
