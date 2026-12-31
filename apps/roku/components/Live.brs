sub enterLive(placeIndex as integer, card = invalid as dynamic, play = false as boolean, section = "guide" as string)
    m.turn++
    tv = {words:m.words,place:placeIndex,origin:m.pageName,card:card,play:play,all:[],channels:[],blocks:{},requests:{},serial:0,
        row:0,top:0,tab:section,tool:0,focus:"bar",mode:"guide",filter:false,showNew:true,showLive:true,version:0,summaries:{},lastTick:0,
        pages:[],changes:0,places:{},filled:{},lost:{}}
    if section <> "guide" then tv.focus = "tabs"
    m.tv = tv
    newPage("live")
    if placeIndex > 0
        tv.navigation = m.page.createChild("Group")
        drawNavigation(tv.navigation)
        focusNavigation(placeIndex)
    end if
    tv.hold = centred("",m.s.rowsTop,m.t.heading)
    finsBelow(m.s.topBar)
    if m.tuneNumber = invalid then m.tuneNumber = 0
    tv.tick = m.page.createChild("Timer")
    tv.tick.duration = .1
    tv.tick.repeat = true
    tv.tick.observeField("fire","liveTick")
    tv.tick.control = "start"
    tv.watch = CreateObject("roTimespan")
    tv.clock = CreateObject("roTimespan")
    tv.now = CreateObject("roDateTime").asSeconds()
    tv.base = tv.now
    tv.limit = tv.now + 48 * 3600
    for each kind in ["tvClock","tvAccess","tvEnd"]
        askLiveFact(kind)
    end for
    getStations(0)
    ' The plugin does not say what is being recorded.
    if card <> invalid and card.brief = true then lookUp(card)
end sub

sub askLiveFact(kind as string)
    paths = {tvClock:"/GetUtcTime",tvAccess:"/Users/Me",tvEnd:"/LiveTv/GuideInfo"}
    ask(kind,paths[kind])
end sub

' What Live TV still lacks, on the page that is open there. The guide itself looks after its programmes.
sub askLiveAgain()
    tv = m.tv
    page = topPage()
    if tv.card <> invalid and isTooLate(tv.outage) then return
    if isMap(tv.lost)
        for each kind in tv.lost.keys()
            if kind = "stations" then getStations(tv.lost[kind]) else askLiveFact(kind)
            tv.lost.delete(kind)
        end for
    end if
    if page <> invalid
        askLivePageAgain(page)
    else if tv.list <> invalid and tv.list.shelves <> invalid
        askLiveRowsAgain(tv.list)
    else if tv.list <> invalid and tv.list.agenda <> invalid
        askPlansAgain(tv.list)
    end if
end sub

sub askLivePageAgain(page as object)
    if page.kind = "programme"
        if page.isAway = true then askProgramme(page)
    else if page.failed <> true or not isAway(page.status)
        return
    else if page.kind = "rule"
        if page.waiting <= 0 then askRule(page)
    else if page.asked = invalid
        if page.list.entries.count() = 0 then askComing(page) else if page.next <> invalid then askComing(page,page.next)
    end if
end sub

sub getStations(start as integer)
    ask("stations","/LiveTv/Channels?userId=" + m.user + "&addCurrentProgram=false&enableFavoriteSorting=false&enableImageTypes=Primary&imageTypeLimit=1&startIndex=" + start.toStr() + "&limit=100",invalid,start)
end sub

sub disposeLive()
    tv = m.tv
    tv.tick.control = "stop"
    tv.tick.unobserveField("fire")
    m.finding = invalid
    leaveWatch()
    m.turn++
    m.tv = invalid
    m.corner = invalid
end sub

sub exitLive(destination = -1 as integer)
    tv = m.tv
    disposeLive()
    if destination >= 1
        openLibrary(destination)
    else if tv.origin = "search"
        showSearch()
    else if tv.origin = "title"
        showTitle()
    else if tv.origin = "loading" or tv.origin = "error"
        ' What was to be a page was a recording in the making.
        leaveTitle()
    else if tv.place = 0 and m.grid <> invalid
        showLibrary()
    else if m.rows.count() = 0
        showPeople()
    else
        if tv.place > 0 then m.bar = 1
        drawHome()
    end if
end sub

sub liveNow(tv as object)
    tv.cursor = tv.now
    tv.start = tv.cursor - (tv.cursor mod 1800)
    tv.day = 0
end sub

sub liveReply(reply as object, ok as boolean)
    tv = m.tv
    data = reply.data
    if not ok and (reply.kind = "stations" or reply.kind = "tvClock" or reply.kind = "tvAccess" or reply.kind = "tvEnd") and isAway(reply.status)
        tv.lost[reply.kind] = reply.index
        if tv.outage = invalid then tv.outage = CreateObject("roTimespan")
        tryLater(reply.status)
    end if
    if reply.kind = "onShelf"
        if tv.list <> invalid and tv.list.shelves <> invalid and int(reply.index/10)*10 = tv.list.serial then shelfReply(reply,ok)
    else if reply.kind = "plans"
        plansReply(reply,ok)
    else if reply.kind = "filled"
        if ok and itemsOf(data).count() > 0
            tv.filled[["recordings","schedule","schedule","series"][reply.index]] = true
            renewTabs()
        end if
    else if reply.kind = "showing" or reply.kind = "rule" or reply.kind = "rulePlans" or reply.kind = "coming" or reply.kind = "similar"
        pageReply(reply,ok)
    else if reply.kind = "tvAccess"
        tv.canRecord = ok and mayRecord(data.policy)
        if ok and not tv.canRecord then findFilledTabs()
        page = topPage()
        if page <> invalid and page.kind = "programme" then drawProgramme(page)
        renewTabs()
        updateStrip()
    else if reply.kind = "tvClock"
        if not ok or not isMap(data) then return
        stamp = guideTime(data.responseTransmissionTime)
        if stamp <= 0 then return
        tv.clock.mark()
        tv.now = stamp
        tv.base = stamp
        if tv.ends = invalid then tv.limit = stamp + 48 * 3600
        if tv.channels.count() > 0 and tv.moved <> true
            liveNow(tv)
            drawListing()
        end if
    else if reply.kind = "tvEnd"
        if ok and isMap(data) and guideTime(data.endDate) > tv.now
            tv.ends = guideTime(data.endDate)
            tv.limit = tv.ends
        end if
    else if reply.kind = "stations"
        items = itemsOf(data)
        for each station in items
            if not validCard(station) then continue for
            number = station.channelNumber
            if number = invalid then number = station.number
            if number = invalid then number = ""
            tag = invalid
            if isMap(station.imageTags) then tag = station.imageTags.primary
            favorite = isMap(station.userData) and station.userData.isFavorite = true
            tv.all.push({name:station.name,id:station.id,number:number.toStr(),dial:channelDigits(number.toStr()),tag:tag,favorite:favorite,userData:station.userData})
        end for
        offset = reply.index + items.count()
        if items.count() > 0 and data.totalRecordCount <> invalid and offset < data.totalRecordCount
            getStations(offset)
            return
        end if
        endFins()
        if not ok or tv.all.count() = 0
            tv.error = true
            if ok then tv.hold.text = m.words.channels_none else sayNoGuide(reply.status)
            return
        end if
        tv.error = false
        if tv.sorry <> invalid then quietMessage(tv.sorry,"","")
        tv.channels = tv.all
        tv.hold.visible = false
        liveNow(tv)
        if tv.left <> invalid
            reopenLive(tv.left)
        else if tv.card <> invalid
            launchStation(tv.card,tv.play)
        else
            showListing()
        end if
    else if reply.kind = "schedule"
        tv.version++
        batch = tv.requests[reply.index.toStr()]
        if batch = invalid then return
        tv.requests.delete(reply.index.toStr())
        if ok
            batch.rows = guideRows(data,batch)
            batch.loaded = tv.watch.totalMilliseconds()
        else
            batch.failed = tv.watch.totalMilliseconds()
        end if
        drawListing()
        updateStrip()
    else if reply.kind = "synopsis" or reply.kind = "programmeInfo"
        if reply.kind = "programmeInfo"
            if tv.lookup <> true then return
            tv.lookup = false
            if ok and tv.card <> invalid then tv.card = data
        end if
        if reply.kind = "synopsis" then tv.reading = invalid
        if ok and isMap(data) and data.id <> invalid
            if tv.summaries.count() >= 24 then tv.summaries = {}
            summary = ""
            if data.overview <> invalid then summary = left(data.overview,700)
            tv.summaries[data.id] = summary
        end if
        if reply.kind = "programmeInfo" and tv.card <> invalid and usableText(tv.card.channelId)
            ' Without an answer the card itself says enough.
            if tv.cursor <> invalid then launchStation(tv.card,tv.play)
            return
        else if reply.kind = "programmeInfo"
            tv.error = true
            tv.hold.visible = true
            tv.hold.text = m.words.programme_gone
        end if
        if tv.list <> invalid then drawBand()
    else if reply.kind = "recordMark"
        tv.marking = false
        if ok and tv.marked <> invalid
            item = tv.marked
            if not isMap(item.userData) then item.userData = {}
            item.userData.isFavorite = item.userData.isFavorite <> true
            updateStrip()
        end if
    else if reply.kind = "stationMark"
        if not ok then sayRefused(reply.status)
        if ok and tv.all[reply.index] <> invalid then tv.all[reply.index].favorite = not tv.all[reply.index].favorite
        tv.marking = false
        page = topPage()
        if page <> invalid and page.kind = "channel" then drawChannel(page)
        updateStrip()
    else
        watchReply(reply,ok)
    end if
end sub

' In the place of the guide. With the bar above it, it takes the light only once somebody comes down to it.
sub sayNoGuide(status as integer)
    tv = m.tv
    s = m.s
    if tv.sorry = invalid then tv.sorry = {root:m.page.createChild("Group"),y:s.topBar+s.navHeight+s.guideLeft+s.programmeBand+s.guideHeader}
    quietFailure(tv.sorry,status)
    lightMessage(tv.sorry,tv.place = 0 or tv.focus = "cells")
end sub

sub pageReply(reply as object, ok as boolean)
    page = pageOf(reply.index)
    if page = invalid then return
    if reply.kind = "showing"
        programmeReply(page,reply,ok)
    else if reply.kind = "similar"
        likeProgramme(page,reply.data)
    else if reply.kind = "rule" or reply.kind = "rulePlans"
        ruleReply(page,reply,ok)
    else
        comingReply(page,reply,ok)
    end if
end sub

' Whoever may not record would find nothing in most of these places.
sub findFilledTabs()
    paths = ["/LiveTv/Recordings?limit=1&enableTotalRecordCount=false&userId="+m.user,"/LiveTv/Timers?isActive=true","/LiveTv/Timers?isActive=false&isScheduled=true","/LiveTv/SeriesTimers"]
    for i = 0 to paths.count()-1
        ask("filled",paths[i],invalid,i)
    end for
end sub

sub renewTabs()
    tv = m.tv
    if tv.list = invalid or tv.list.tabs.count() = liveTabs(tv).count() then return
    drawLiveTabs(tv.list)
    drawListing()
end sub

sub lookUp(card as object)
    m.tv.lookup = true
    ask("programmeInfo","/LiveTv/Programs/" + card.id)
end sub

sub launchStation(card as object, play as boolean)
    tv = m.tv
    if tv.lookup = true then return
    if isGrowing(card)
        playRecording(card)
        return
    end if
    id = card.channelId
    if card.type = "TvChannel" then id = card.id
    if id = invalid
        lookUp(card)
        return
    end if
    cell = programmeCell(card)
    ' What is not on tells about itself, also on a channel that is not in the list.
    if not play and tv.way = invalid and isOff(cell,tv.now)
        programmePage(cell)
        return
    end if
    index = stationIndex(tv.all,id)
    if index < 0 and (tv.list <> invalid or tv.pages.count() > 0)
        notify(m.words.programme_gone)
        return
    else if index < 0
        tv.hold.visible = true
        tv.hold.text = m.words.programme_gone
        tv.error = true
        return
    end if
    if tv.way <> invalid
        way = tv.way
        tv.way = invalid
        useBroadcast(way,card)
        return
    end if
    if onRecorder(cell,tv.now)
        watchProgramme(cell)
    else
        chooseStation(tv.all[index],false)
    end if
end sub

' Requests stay bounded even while the viewer holds a direction for minutes.
sub needGuide(tv as object, keep as object, row as integer, stamp as integer)
    if row < 0 or row >= tv.channels.count() then return
    key = scheduleKey(row,stamp)
    if keep[key] <> invalid then return
    batch = tv.blocks[key]
    if batch <> invalid and batch.failed <> invalid and tv.watch.totalMilliseconds()-batch.failed >= 10000 then batch = invalid
    if batch <> invalid and batch.loaded <> invalid and tv.watch.totalMilliseconds()-batch.loaded >= 900000 then batch.stale = true
    if (batch = invalid or (batch.stale = true and batch.loaded <> invalid)) and tv.requests.count() < 2
        ' What was there stays in sight until the new answer is in.
        shown = invalid
        if batch <> invalid then shown = batch.rows
        first = guideWindow(row)
        ids = []
        for i = first to first+9
            if i >= tv.channels.count() then exit for
            ids.push(tv.channels[i].id)
        end for
        batch = {ids:ids,start:guideBlock(stamp),rows:shown}
        tv.serial++
        tv.requests[tv.serial.toStr()] = batch
        ask("schedule","/LiveTv/Programs",guideRequest(m.user,batch),tv.serial)
    end if
    if batch <> invalid then keep[key] = batch
end sub

sub planGuide()
    tv = m.tv
    keep = {}
    if (tv.list <> invalid and (tv.tab = "guide" or tv.tab = "channels")) or tv.side <> invalid
        start = tv.now
        if tv.list <> invalid and tv.tab = "guide" then start = tv.start
        last = start + guideSpan() - 1
        rows = listingRows()
        for each index in [tv.row,tv.top,tv.top+rows,tv.top-1,tv.top+rows+1]
            needGuide(tv,keep,index,start)
            if guideBlock(last) <> guideBlock(start) then needGuide(tv,keep,index,last)
        end for
    end if
    if tv.player <> invalid
        row = stationIndex(tv.channels,tv.player.station.id)
        at = shownTime(tv)
        needGuide(tv,keep,row,at)
        needGuide(tv,keep,row,at+10800)
    end if
    tv.blocks = keep
end sub

sub liveTick(event as object)
    tv = m.tv
    if tv = invalid or not event.getRoSGNode().isSameNode(tv.tick) then return
    millis = tv.watch.totalMilliseconds()
    tv.now = tv.base + int(tv.clock.totalMilliseconds()/1000)
    if tv.dial <> invalid and tv.dial.due <> invalid and millis >= tv.dial.due
        acceptNumber()
        return
    end if
    if tv.readAt <> invalid and tv.reading = invalid and millis >= tv.readAt
        tv.readAt = invalid
        tv.reading = tv.readId
        ask("synopsis","/LiveTv/Programs/" + tv.readId)
    end if
    if tv.arrival <> invalid then awaitRecording(millis)
    if tv.player <> invalid then watchTick(millis)
    if millis - tv.lastTick >= 15000
        tv.lastTick = millis
        if tv.cursor <> invalid and tv.cursor < tv.now then liveNow(tv)
        if tv.player <> invalid and tv.list = invalid then planGuide()
        tv.version++
        page = topPage()
        if page <> invalid and page.kind = "programme" then refreshProgramme(page)
        if tv.list <> invalid and tv.list.shelves <> invalid then renewShelves()
        drawListing()
    end if
end sub

function liveKey(key as string) as boolean
    tv = m.tv
    if key = "options" or key = "volumeup" or key = "volumedown" or key = "volumemute" then return false
    if tv.place > 0 and tv.focus <> "cells" and (tv.error = true or tv.cursor = invalid)
        if moveLiveBar(key) then return true
    end if
    if tv.error = true
        if key = "OK"
            disposeLive()
            origin = tv.origin
            enterLive(tv.place,tv.card,tv.play,tv.tab)
            m.tv.origin = origin
            m.tv.append({way:tv.way,left:tv.left,outage:tv.outage})
        else if key = "back"
            exitLive()
        else if tv.sorry <> invalid and tv.place > 0 and (key = "up" or key = "down")
            tv.focus = "bar"
            if key = "down" then tv.focus = "cells"
            active = tv.place
            if key = "down" then active = -1
            focusNavigation(active)
            lightMessage(tv.sorry,key = "down")
        end if
    else if tv.cursor = invalid
        if key = "back" then exitLive()
    else if tv.dial <> invalid
        numberKey(key)
    else if tv.lookup = true and key = "back"
        exitLive()
    else if tv.arrival <> invalid
        if key = "back"
            tv.arrival = invalid
            m.finding = invalid
            closeMenu()
            if tv.list = invalid and tv.player = invalid and tv.pages.count() = 0 then exitLive()
        end if
    else if m.menu <> invalid
        listingMenuKey(key)
    else if tv.pages.count() > 0
        return overKey(key)
    else if channelKey(key) <> ""
        showNumber(false)
        numberKey(key)
    else if tv.list <> invalid
        listingKey(key)
    else
        watchKey(key)
    end if
    return true
end function
