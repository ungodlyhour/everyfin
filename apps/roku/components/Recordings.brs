' Discovery belongs to this visit. A later request, Back or a new person
' must not open a recording from an earlier selection.
sub findRecordings(cell = invalid as dynamic)
    if m.recordSerial = invalid then m.recordSerial = 0
    m.recordSerial++
    m.finding = {serial:m.recordSerial,items:[],missing:[],versions:[],cell:cell}
    if cell = invalid then m.finding.part = m.tv.list.serial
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
            finishLiveRow(f.part,f.items,f.failed = true)
        else if m.tv <> invalid and m.tv.arrival <> invalid
            item = activeRecording(f.items,f.cell.timer)
            if item = invalid
                m.tv.arrival.nextAt = m.tv.watch.totalMilliseconds()+500
            else
                closeMenu()
                m.tv.arrival = invalid
                chooseStation(stationOf(f.cell),false,false,item)
            end if
        end if
    end if
end sub

' The file plays by itself. The server names the channel it comes from, but not always its ID, and it is only needed for what is
' around the picture.
sub playRecording(card as object)
    tv = m.tv
    card.growing = true
    station = tv.all[0]
    for each other in tv.all
        if other.id = card.channelId or (card.channelId = invalid and other.name = card.channelName) then station = other
    end for
    chooseStation(station,false,false,card)
end sub

function stationOf(cell as object) as dynamic
    index = stationIndex(m.tv.all,cell.channel)
    if index < 0 then return invalid
    return m.tv.all[index]
end function

sub watchProgramme(cell as object)
    askQuestion(cell.name,m.words.recording_running,[m.words.watch_live,m.words.watch_from_start],"watchRecording",cell)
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
        chooseStation(stationOf(pending.cell),false)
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
