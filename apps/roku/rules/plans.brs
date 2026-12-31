function planOf(cell as object) as string
    if usableText(cell.timer)
        if usableText(cell.rule) then return "series"
        return "single"
    end if
    if usableText(cell.rule) then return "skipped"
    return ""
end function

function planWord(cell as object, now as integer, words as object) as string
    if onRecorder(cell,now) then return words.recording_now
    plan = planOf(cell)
    if plan = "" then return ""
    if plan = "skipped" then return words.recording_skipped
    return words.recording_will
end function

' The one thing worth knowing about a showing, if the person wants to know it.
function showingBadge(cell as object, tv as object) as string
    if cell.live and tv.showLive then return tv.words.live
    if cell.fresh and tv.showNew then return tv.words.new
    return ""
end function

' Everything that can be done with a showing, in the order of the other apps.
function showingActions(cell as object, now as integer, canRecord as boolean, words as object) as object
    actions = []
    running = cell.first <= now and cell.last > now
    recording = onRecorder(cell,now)
    if running
        name = words.watch
        if recording then name = words.watch_live
        actions.push({key:"watch",label:name,icon:"play"})
        if recording then actions.push({key:"fromStart",label:words.watch_from_start,icon:"replay"})
    end if
    if canRecord
        planned = usableText(cell.timer)
        if recording
            actions.push({key:"stop",label:words.recording_stop,icon:"stop"})
        else if planned
            actions.push({key:"cancel",label:words.recording_cancel,icon:"close"})
            actions.push({key:"options",label:words.recording_options,icon:"timer"})
        else if cell.last > now
            actions.push({key:"record",label:words.record,icon:"record"})
        end if
        if usableText(cell.rule)
            actions.push({key:"rule",label:words.series_recording_options,icon:"recordSeries"})
            actions.push({key:"cancelRule",label:words.series_recording_cancel,icon:"close"})
        else if cell.series and cell.last > now
            actions.push({key:"recordSeries",label:words.record_series,icon:"recordSeries"})
        end if
    end if
    if usableText(cell.channel) then actions.push({key:"channel",label:words.channel_open,icon:"liveTv"})
    return actions
end function

' The same in a menu, where the page of the showing is one of them.
function showingChoices(cell as object, now as integer, canRecord as boolean, words as object) as object
    choices = []
    details = {key:"details",name:words.open_details,icon:"info"}
    for each action in showingActions(cell,now,canRecord,words)
        if action.key = "channel" then choices.push(details)
        choices.push({key:action.key,name:action.label,icon:action.icon})
    end for
    if not usableText(cell.channel) then choices.push(details)
    return choices
end function

' What can be done with a channel in a list.
function stationChoices(station as object, words as object) as object
    heart = likedChoice(station,words)
    return [
        {key:"watch",name:words.watch,icon:"play"}
        {key:"favorite",name:heart.name,icon:heart.icon}
        {key:"programmes",name:words.channel_programmes,icon:"guide"}
    ]
end function

function ruleChoices(words as object) as object
    return [{key:"rule",name:words.series_recording_options,icon:"recordSeries"},{key:"cancelRule",name:words.series_recording_cancel,icon:"close"}]
end function

function mayRecord(policy as dynamic) as boolean
    return isMap(policy) and (policy.enableLiveTvManagement = true or policy.isAdministrator = true)
end function

' Which of these is done in live TV. The others leave somebody where they are.
function leadsToLive(key as string) as boolean
    return key = "watch" or key = "fromStart" or key = "details" or key = "channel" or key = "programmes" or key = "rule"
end function

' What the guide keeps of a showing, as the card it would be elsewhere. programmeCell takes it back.
function showingCard(cell as object) as object
    status = invalid
    if cell.recording = true then status = "InProgress"
    return {status:status,type:"Program",id:cell.id,name:cell.name,channelId:cell.channel,channelName:cell.channelName,channelPrimaryImageTag:cell.logo,
        startDate:guideIso(cell.first),endDate:guideIso(cell.last),isSeries:cell.series,timerId:cell.timer,seriesTimerId:cell.rule}
end function

function stationCard(station as object) as object
    return {type:"TvChannel",id:station.id,name:station.name,userData:{isFavorite:station.favorite}}
end function

' What there is to read about a programme.
function programmeLines(item as object, words as object) as object
    lines = []
    if usableText(item.overview) then lines.push(item.overview)
    addFact(lines,words.filter_genres,itemsOf(item.genres).join(", "))
    addFact(lines,words.filter_ratings,item.officialRating)
    if item.productionYear <> invalid then addFact(lines,words.year,item.productionYear.toStr())
    return lines
end function

function similarCards(data as dynamic, id as string) as object
    cards = []
    for each item in itemsOf(data)
        if not validCard(item) or item.id = id then continue for
        if playable(item) or seriesTitle(item) or (item.type = "Program" and programmeCell(item) <> invalid) then cards.push(item)
    end for
    return cards
end function

' How many of the first names have room. The buttons after them have just their icons.
function namesThatFit(named as object, iconOnly as integer, gap as integer, room as integer) as integer
    used = (named.count()-1)*gap
    for each width in named
        used += width
    end for
    fitting = named.count()
    while used > room and fitting > 0
        fitting--
        used -= named[fitting]-iconOnly
    end while
    return fitting
end function

' What was set by hand on the server has no programme, and can still be changed or called off.
function plannedCell(timer as dynamic) as dynamic
    if not isMap(timer) or not usableText(timer.id) then return invalid
    item = {}
    if isMap(timer.programInfo) then item.append(timer.programInfo)
    item.type = "Program"
    item.id = timer.id
    if usableText(timer.programId) then item.id = timer.programId
    for each key in ["name","channelId","channelName","channelPrimaryImageTag","startDate","endDate"]
        if timer.lookupCI(key) <> invalid then item[key] = timer.lookupCI(key)
    end for
    item.timerId = timer.id
    item.seriesTimerId = timer.seriesTimerId
    item.status = timer.status
    return programmeCell(item)
end function

function plannedCells(lists as object) as object
    cells = []
    seen = {}
    for each timers in lists
        for each timer in itemsOf(timers)
            cell = plannedCell(timer)
            if cell = invalid or seen[cell.timer] <> invalid then continue for
            seen[cell.timer] = true
            cells.push(cell)
        end for
    end for
    cells.sortBy("first")
    return cells
end function

function minutesText(seconds as integer, words as object) as string
    minutes = int(seconds/60)
    if minutes = 0 then return words.recording_on_time
    if minutes = 1 then return words.minutes_one.replace("{count}","1")
    return words.minutes_other.replace("{count}",minutes.toStr())
end function

function keepText(count as integer, words as object) as string
    if count = 0 then return words.rule_keep_all
    if count = 1 then return words.episode_count_one.replace("{count}","1")
    return words.episode_count_other.replace("{count}",count.toStr())
end function

' The value in force stands among the usual ones, whoever set it.
function planNumbers(usual as object, current as integer) as object
    numbers = []
    known = false
    for each number in usual
        if number > current and not known then numbers.push(current)
        if number >= current then known = true
        numbers.push(number)
    end for
    if not known then numbers.push(current)
    return numbers
end function

function planNumber(data as object, field as string) as integer
    value = data.lookupCI(field)
    if getInterface(value,"ifInt") = invalid then return 0
    return value
end function

' One row for each field, with what is in force and what can be chosen instead.
function planRow(field as string, name as string, value as dynamic, choices as object) as object
    row = {field:field,name:name,detail:"",value:value,choices:choices,index:0}
    for i = 0 to choices.count()-1
        if choices[i].value = value
            row.index = i
            row.detail = choices[i].name
        end if
    end for
    return row
end function

function paddingRows(data as object, words as object) as object
    rows = []
    names = {PrePaddingSeconds:words.recording_start_early,PostPaddingSeconds:words.recording_stop_late}
    for each field in ["PrePaddingSeconds","PostPaddingSeconds"]
        seconds = planNumber(data,field)
        choices = []
        for each number in planNumbers([0,60,120,180,300,600,900,1200,1800,2700,3600,5400,7200],seconds)
            choices.push({name:minutesText(number,words),value:number})
        end for
        rows.push(planRow(field,names[field],seconds,choices))
    end for
    return rows
end function

function ruleChannel(rule as object, anywhere as boolean, words as object) as string
    if anywhere or not usableText(rule.channelName) then return words.rule_any_channel
    return rule.channelName
end function

function ruleTime(rule as object, anytime as boolean, clock as string, words as object) as string
    if anytime or clock = "" then return words.rule_any_time
    return words.rule_about_time.replace("{time}",clock)
end function

function ruleEpisodes(newOnly as boolean, words as object) as string
    if newOnly then return words.rule_new_only
    return words.rule_all_episodes
end function

' The clock is the usual time of the series here, or nothing.
function ruleLine(rule as object, clock as string, words as object) as string
    return [ruleEpisodes(rule.recordNewOnly = true,words),ruleChannel(rule,rule.recordAnyChannel = true,words),ruleTime(rule,rule.recordAnyTime = true,clock,words)].join("   ")
end function

function ruleRows(rule as object, clock as string, words as object) as object
    rows = [planRow("RecordNewOnly",words.rule_episodes,rule.recordNewOnly = true,[
        {name:ruleEpisodes(true,words),value:true}
        {name:ruleEpisodes(false,words),value:false}
    ])]
    skip = planRow("SkipEpisodesInLibrary",words.rule_skip_library,rule.skipEpisodesInLibrary = true,[{name:words.on,value:true},{name:words.off,value:false}])
    skip.flag = true
    rows.push(skip)
    rows.push(planRow("RecordAnyChannel",words.channel,rule.recordAnyChannel = true,[
        {name:ruleChannel(rule,false,words),value:false}
        {name:ruleChannel(rule,true,words),value:true}
    ]))
    rows.push(planRow("RecordAnyTime",words.rule_time,rule.recordAnyTime = true,[
        {name:ruleTime(rule,false,clock,words),value:false}
        {name:ruleTime(rule,true,clock,words),value:true}
    ]))
    count = planNumber(rule,"KeepUpTo")
    choices = []
    for each number in planNumbers([0,1,2,3,5,10,15,20,30,40,50],count)
        choices.push({name:keepText(number,words),value:number})
    end for
    rows.push(planRow("KeepUpTo",words.rule_keep,count,choices))
    rows.append(paddingRows(rule,words))
    rows.push({key:"cancelRule",name:words.series_recording_cancel,icon:"close"})
    return rows
end function

' How far down a list is, with the highlighted row in the middle of it.
function agendaOffset(index as integer, count as integer, extent as float, top as float, height as float) as float
    offset = (index+.5)*extent-height/2
    most = top+count*extent-height
    if offset > most then offset = most
    if offset < 0 then return 0
    return offset
end function

' The first of the rows in sight in a menu, which moves by whole ones.
function firstOption(index as integer, count as integer, visible as integer) as integer
    first = index-int(visible/2)
    if first > count-visible then first = count-visible
    if first < 0 then return 0
    return first
end function
