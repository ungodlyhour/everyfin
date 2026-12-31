' The menus of what is on TV, wherever its card is: showBroadcastMenu in live_tv_actions.dart.

' The time and whether this person may record, also where live TV is not open.
function onAir() as object
    if m.tv <> invalid then return {now:m.tv.now,records:m.tv.canRecord = true}
    return {now:CreateObject("roDateTime").asSeconds(),records:mayRecord(m.policy)}
end function

' What is lit in live TV, as a card.
function liveCard() as dynamic
    tv = m.tv
    if tv.cursor = invalid or tv.error = true or tv.dial <> invalid or tv.arrival <> invalid then return invalid
    page = topPage()
    if page <> invalid
        if page.kind = "programme"
            if page.section < 1 then return invalid
            row = page.rows[page.section-1]
            return row.items[row.column]
        end if
        if page.side or page.list.entries.count() = 0 then return invalid
        return showingCard(page.list.entries[page.list.index])
    end if
    if tv.side <> invalid then return stationCard(tv.channels[tv.row])
    view = tv.list
    if view = invalid or tv.focus <> "cells" then return invalid
    if view.shelves <> invalid
        row = view.rows[view.index]
        if row = invalid then return invalid
        return row.items[row.column]
    else if view.agenda <> invalid
        entry = view.agenda.entries[view.agenda.index]
        if entry = invalid then return invalid
        if tv.tab = "schedule" then return showingCard(entry)
        if tv.canRecord = true then return {type:"SeriesTimer",id:entry.id,name:entry.name}
        return invalid
    end if
    if tv.channels.count() = 0 then return invalid
    cell = invalid
    if tv.tab = "guide" then cell = atTime(showsBetween(tv,tv.row,tv.cursor,1),tv.cursor)
    if cell <> invalid then return showingCard(cell)
    return stationCard(tv.channels[tv.row])
end function

' A recording in the making says little about itself, but its timer knows the programme. What was set by hand is no programme, and
' has nothing but options.
function byTimer(card as object) as boolean
    if not usableText(card.timerId) then return false
    if isGrowing(card)
        askTimer("menu",{timer:card.timerId})
    else if card.type = "Program" and card.id = card.timerId
        if onAir().records then askTimer("options",programmeCell(card))
    else
        return false
    end if
    return true
end function

sub useBroadcast(key as string, card as object)
    if m.tv = invalid and leadsToLive(key)
        enterLive(0,card)
        ' Its menu has asked already.
        m.tv.append({way:key,lookup:false})
    else if card.type = "TvChannel"
        useStation(key,card)
    else if card.type = "SeriesTimer"
        useShowing(key,{rule:card.id,name:card.name})
    else
        useShowing(key,programmeCell(card))
    end if
end sub

sub useStation(key as string, card as object)
    if m.tv = invalid
        markCard(card,"favorite")
        return
    end if
    station = m.tv.all[intAtLeast(stationIndex(m.tv.all,card.id),0)]
    if key = "watch"
        chooseStation(station,false)
    else if key = "programmes"
        channelPage(station)
    else
        ' The menu asked the server, and this list may be older.
        station.favorite = isMap(card.userData) and card.userData.isFavorite = true
        likeStation(station)
    end if
end sub

sub likeStation(station as object)
    if m.tv.marking = true then return
    change = markRequest({id:station.id,userData:{isFavorite:station.favorite}},"favorite")
    m.tv.marking = true
    ask("stationMark",change.path+"?userId="+m.user,{},stationIndex(m.tv.all,station.id),change)
end sub

' Whether the key was for the options of a recording, or for a question about one.
function recordingMenuKey(key as string) as boolean
    menu = m.menu
    if menu.action = "timerPanel" or menu.action = "planChoice"
        planMenuKey(menu,key)
        return true
    end if
    if menu.action <> "endRecording" and menu.action <> "cancelRule" then return false
    if questionKey(key) or key <> "OK" then return true
    closeMenu()
    if menu.index = 0 then return true
    if menu.action = "endRecording" then cancelTimer(menu.cell,m.words.recording_stopped) else cancelRule(menu.cell.rule)
    return true
end function
