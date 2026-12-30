sub programmeActions()
    tv = m.tv
    detail = tv.detail
    if detail.recordButton <> invalid then detail.root.removeChild(detail.recordButton.group)
    detail.recordButton = invalid
    choice = recordChoice(tv,detail.cell)
    if choice = invalid
        detail.record = false
    else
        x = m.s.gutter+detail.watch.width+m.s.actionSpace
        detail.recordButton = actionButton(detail.root,choice,x,m.s.rowsTop+m.s.gap)
        focusAction(detail.recordButton,detail.record)
    end if
    focusAction(detail.watch,not detail.record)
end sub

sub requestTimer(cell as object)
    tv = m.tv
    if tv.changing <> invalid or recordChoice(tv,cell) = invalid then return
    if cell.timer = invalid
        tv.changing = cell
        ask("timerDefaults","/LiveTv/Timers/Defaults?programId="+cell.id)
    else if cell.first > tv.now
        cancelTimer(cell)
    else
        openMenu(m.words.recording_stop_question,[{name:m.words.cancel},{name:m.words.recording_stop}])
        m.menu.action = "endRecording"
        m.menu.cell = cell
        label(m.menu.root,m.words.recording_stop_detail,m.s.canvas.w-m.s.menuWidth+m.s.actionInset,m.s.topBar+2*m.s.menuRow,m.s.side,m.t.body,3)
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
    if ok and reply.kind = "timerDefaults" and isMap(reply.data)
        ask("timerChange","/LiveTv/Timers",reply.data)
        return
    end if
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
