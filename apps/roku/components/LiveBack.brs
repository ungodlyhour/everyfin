' From live TV to the page of a title and back. A title needs the app for itself, so live TV closes, and is built again as it was.

' Where somebody is there. Without anything on the screen yet it only says what was to come.
function leaveLive() as object
    tv = m.tv
    if tv.left <> invalid
        ' It is not even back yet.
        left = tv.left
        disposeLive()
        return {page:"live",live:left}
    end if
    left = {place:tv.place,card:tv.card,tab:tv.tab,origin:tv.origin,pages:[],rows:[],hasList:tv.list <> invalid,canRecord:tv.canRecord}
    left.kept = copyOf(tv,["focus","tool","top","filter","showLive","showNew","places"])
    if left.hasList
        if tv.channels.count() > 0 then left.station = tv.channels[tv.row].id
        ' What stands at now goes on with the time.
        if tv.cursor > tv.now then left.time = copyOf(tv,["cursor","start"])
        if tv.list.shelves <> invalid
            left.rows = tv.list.rows
            left.index = tv.list.index
        end if
    end if
    for each page in itemsOf(tv.pages)
        copy = copyOf(page,["kind","cell","station","id","name","rows","section","action","cast","related","story","genres","about","rule"])
        if page.list <> invalid then copy.at = {index:page.index,side:page.side,next:page.next,entries:page.list.entries,entry:page.list.index}
        left.pages.push(copy)
    end for
    if tv.player <> invalid
        if tv.player.recording <> invalid and tv.player.played then keepPoint()
        left.player = copyOf(tv.player,["recording","previous","resumeAt","resumePaused"])
        left.player.channel = tv.player.station.id
    end if
    disposeLive()
    return {page:"live",live:left}
end function

function copyOf(whole as object, keys as object) as object
    copy = {}
    for each key in keys
        copy[key] = whole[key]
    end for
    return copy
end function

sub reopenLive(left as object)
    tv = m.tv
    tv.left = invalid
    tv.append(left.kept)
    if tv.canRecord = invalid then tv.canRecord = left.canRecord
    filterChannels()
    ' The channel or recording that was on below it all. Music that was chosen since goes on instead.
    player = left.player
    if player <> invalid and m.song = invalid and stationIndex(tv.all,player.channel) >= 0
        chooseStation(tv.all[stationIndex(tv.all,player.channel)],false,false,player.recording)
        tv.player.append(player)
    end if
    if left.hasList
        tv.row = intAtLeast(stationIndex(tv.channels,left.station),0)
        if left.time <> invalid and left.time.cursor > tv.now
            tv.append(left.time)
            tv.moved = true
        end if
        showListing()
        if left.rows.count() > 0
            ' They stay until all of the new ones are here.
            tv.list.rows = left.rows
            tv.list.index = lesser(left.index,left.rows.count()-1)
            tv.list.renewing = true
            drawListing()
        end if
    end if
    for each page in left.pages
        if page.kind = "programme"
            programmePage(page.cell,page)
        else if page.kind = "rule"
            rulePage(page.id,page.name,page)
        else if stationIndex(tv.all,page.station.id) >= 0
            channelPage(tv.all[stationIndex(tv.all,page.station.id)],page)
        end if
    end for
    if tv.list = invalid and tv.pages.count() = 0 and tv.player = invalid then exitLive()
end sub

' The remote stands where it did on the page of a series or a channel, and the list is there at once.
sub standAsLeft(page as object, at as object)
    page.index = at.index
    page.side = at.side
    page.next = at.next
    fillAgenda(page.list,at.entries)
    page.list.index = at.entry
end sub

' Back from the title leads to the page it was opened from.
sub leaveForTitle()
    if m.tv = invalid then return
    m.trail.push({item:m.item,details:m.details,behind:leaveLive()})
    m.item = invalid
    m.details = invalid
    waiting()
end sub

' Where nothing came of it.
sub leaveWaiting()
    if m.pageName = "loading" and m.item = invalid and m.trail.count() > 0 then leaveTitle()
end sub

sub openFromLive(card as object, play as boolean)
    if card.type = "Program" or isGrowing(card)
        launchStation(card,play)
        return
    end if
    leaveForTitle()
    openRelated(card,play)
end sub

' The rows of cards in live TV, on what is open and on what Back leads to.
function rowsInLive() as object
    lists = []
    pages = []
    if m.tv <> invalid
        pages.append(itemsOf(m.tv.pages))
        if m.tv.list <> invalid and m.tv.list.shelves <> invalid then lists.push(m.tv.list.rows)
    end if
    for each previous in m.trail
        if previous.behind = invalid or previous.behind.live = invalid then continue for
        pages.append(previous.behind.live.pages)
        lists.push(previous.behind.live.rows)
    end for
    for each page in pages
        if page.kind = "programme" then lists.push(page.rows)
    end for
    return lists
end function

function shelvesInLive() as dynamic
    page = topPage()
    if page <> invalid and page.kind = "programme" then return page.view.shelves
    if page = invalid and m.tv.list <> invalid then return m.tv.list.shelves
    return invalid
end function

' After something has gone from its rows.
sub layoutLive()
    for each page in m.tv.pages
        if page.kind = "programme" then page.section = lesser(page.section,page.rows.count())
    end for
    view = m.tv.list
    if view <> invalid and view.shelves <> invalid then view.index = intAtLeast(lesser(view.index,view.rows.count()-1),0)
    layoutCards()
end sub
