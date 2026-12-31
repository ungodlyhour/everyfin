' The cursor and guide blocks use UTC seconds. The day picker follows the local calendar.
function guideBlock(stamp as integer) as integer
    return stamp - (stamp mod 14400)
end function

function guideWindow(index as integer) as integer
    return int(index / 10) * 10
end function

function atTime(cells as dynamic, stamp as integer) as dynamic
    if cells = invalid then return invalid
    for each cell in cells
        if cell.first <= stamp and stamp < cell.last then return cell
    end for
    return invalid
end function

function guideStep(cells as object, stamp as integer, direction as integer) as integer
    cell = atTime(cells,stamp)
    if cell <> invalid
        if direction > 0 then return cell.last
        return cell.first - 1
    end if
    dest = stamp - stamp mod 1800
    if direction > 0 then dest += 1800 else dest--
    for each other in cells
        if direction > 0 and other.first > stamp and other.first < dest then dest = other.first
        if direction < 0 and other.last <= stamp and other.last > dest then dest = other.last - 1
    end for
    return dest
end function

function channelDigits(value as string) as string
    runs = CreateObject("roRegex","[^0-9]+","").replaceAll(value,"-").split("-")
    parts = []
    for each part in runs
        if part = "" then continue for
        while left(part,1) = "0" and len(part) > 1
            part = mid(part,2)
        end while
        parts.push(part)
    end for
    return parts.join("-")
end function

' ChannelDial keeps possible continuations apart from destinations.
function numberMatches(list as object, typed as string) as object
    result = {exact:-1,more:false,rows:[]}
    start = channelDigits(typed)
    if start = "" then return result
    separated = instr(1,typed,".") > 0 or instr(1,typed,"-") > 0
    unfinished = right(typed,1) = "." or right(typed,1) = "-"
    stem = start+"-"
    if unfinished then start = stem
    joined = []
    below = []
    for i = 0 to list.count()-1
        number = list[i].dial
        if number = invalid then number = channelDigits(list[i].number)
        if number = "" then continue for
        digits = number
        if not separated then digits = number.replace("-","")
        if number = start
            if result.exact < 0 then result.exact = i
            result.rows.push(i)
        else if not separated and digits = start
            joined.push(i)
        else
            if (unfinished or not separated) and left(number,len(stem)) = stem then below.push(i)
            if start = "0" or left(digits,len(start)) = start then result.more = true
        end if
    end for
    result.rows.append(joined)
    if result.rows.count() > 1 then result.more = true
    if result.rows.count() = 0 then result.rows = below
    return result
end function

' Use a date on the local calendar and the wall time at the left edge.
' Resolve its UTC offset at the destination, including a change overnight.
function guideDays(first as integer, shown as integer, finish as integer, localize as object) as object
    days = []
    today = localDate(localize(first))
    last = localDate(localize(finish-1))
    clock = localize(shown) mod 86400
    for day = today to last step 86400
        target = day+clock
        stamp = target-(localize(target)-target)
        adjustment = target-localize(stamp)
        if adjustment <> 0
            corrected = stamp+adjustment
            if localize(corrected) = target or corrected > stamp then stamp = corrected
        end if
        if stamp < first then stamp = first
        if stamp >= finish then stamp = finish-1
        days.push(stamp)
    end for
    if days.count() = 0 then days.push(first)
    return days
end function

' The order somebody chose for dates, or that of the country of the TV as long as it speaks English. language.dart.
function dateOrder(wish as string, region as dynamic) as string
    for each order in ["dayFirst","monthFirst","yearFirst"]
        if wish = order then return order
    end for
    if usableText(region)
        parts = ucase(region.replace("-","_")).split("_")
        for each country in ["CA","PH","US"]
            if parts[0] = "EN" and parts.peek() = country then return "monthFirst"
        end for
    end if
    return "dayFirst"
end function

function orderIn(words as object) as string
    if words["dateOrder"] = invalid then return "dayFirst"
    return words["dateOrder"]
end function

' Sunday is 0, as the TV counts.
function dayText(weekday as integer, day as integer, month as integer, words as object) as string
    weekdays = [words.weekday_7,words.weekday_1,words.weekday_2,words.weekday_3,words.weekday_4,words.weekday_5,words.weekday_6]
    months = [words.month_1,words.month_2,words.month_3,words.month_4,words.month_5,words.month_6,
        words.month_7,words.month_8,words.month_9,words.month_10,words.month_11,words.month_12]
    pattern = {dayFirst:words.day_day_first, monthFirst:words.day_month_first, yearFirst:words.day_year_first}[orderIn(words)]
    return pattern.replace("{weekday}",weekdays[weekday]).replace("{day}",day.toStr()).replace("{month}",months[month-1])
end function

function localDate(stamp as integer) as integer
    return stamp-stamp mod 86400
end function

function guideTiles(cells as object, edge as integer, finish as integer) as object
    tiles = []
    for each cell in cells
        if cell.first >= finish then exit for
        if cell.last <= edge then continue for
        gapTiles(tiles,edge,cell.first)
        if cell.first > edge then edge = cell.first
        last = cell.last
        if last > finish then last = finish
        tiles.push({first:edge,last:last,cell:cell})
        edge = last
    end for
    gapTiles(tiles,edge,finish)
    return tiles
end function

sub gapTiles(tiles as object, edge as integer, finish as integer)
    while edge < finish
        boundary = edge-edge mod 1800+1800
        if boundary > finish then boundary = finish
        tiles.push({first:edge,last:boundary})
        edge = boundary
    end while
end sub

function guideTime(stamp as dynamic) as integer
    if getInterface(stamp,"ifString") = invalid then return 0
    dt = CreateObject("roDateTime")
    dt.fromISO8601String(stamp)
    return dt.asSeconds()
end function

function guideIso(stamp as integer) as string
    dt = CreateObject("roDateTime")
    dt.fromSeconds(stamp)
    return dt.toISOString()
end function

function guideRequest(user as string, batch as object) as object
    return {UserId:user, ChannelIds:batch.ids, MinEndDate:guideIso(batch.start+1), MaxStartDate:guideIso(batch.start+14399),
        SortBy:["StartDate"], EnableImages:false, EnableTotalRecordCount:false, EnableUserData:false, Fields:[]}
end function

function programmeCell(item as dynamic) as dynamic
    if not validCard(item) or not hasAirtime(item) then return invalid
    first = guideTime(item.startDate)
    last = guideTime(item.endDate)
    if last <= first or first <= 0 then return invalid
    detail = ""
    if item.parentIndexNumber <> invalid then detail = "S" + item.parentIndexNumber.toStr()
    if item.indexNumber <> invalid then detail = (detail + " E" + item.indexNumber.toStr()).trim()
    if item.episodeTitle <> invalid
        if detail <> "" then detail += " · "
        detail += item.episodeTitle
    end if
    return {id:item.id, name:item.name, channel:item.channelId, channelName:item.channelName, logo:item.channelPrimaryImageTag,
        first:first, last:last, detail:detail, live:item.isLive = true, series:item.isSeries = true,
        fresh:item.isSeries = true and item.isRepeat = false, timer:item.timerId, rule:item.seriesTimerId,
        recording:item.status = "InProgress"}
end function

function guideRows(data as dynamic, batch as object) as object
    rows = {}
    for each id in batch.ids
        rows[id] = []
    end for
    for each item in itemsOf(data)
        if not isMap(item) or item.channelId = invalid or rows[item.channelId] = invalid then continue for
        cell = programmeCell(item)
        if cell <> invalid then rows[item.channelId].push(cell)
    end for
    for each id in batch.ids
        rows[id] = guideShows(rows[id])
    end for
    return rows
end function

' Trim before taking a slice. A short interruption must not bring back
' the earlier programme when the band requests only one second.
function guideShows(cells as object) as object
    cells.sortBy("first")
    shows = []
    for each cell in cells
        if shows.count() > 0
            prior = shows.peek()
            if prior.first = cell.first
                shows.pop()
            else if prior.last > cell.first
                prior.last = cell.first
            end if
        end if
        shows.push(cell)
    end for
    return shows
end function

function stationIndex(list as object, id as dynamic) as integer
    for i = 0 to list.count()-1
        if list[i].id = id then return i
    end for
    return -1
end function

function scheduleKey(row as integer, stamp as integer) as string
    return int(row / 10).toStr() + "-" + guideBlock(stamp).toStr()
end function

function showsBetween(tv as object, row as integer, start as integer, span as integer) as object
    result = []
    if row < 0 or row >= tv.channels.count() then return result
    id = tv.channels[row].id
    for stamp = guideBlock(start) to start + span step 14400
        batch = tv.blocks[scheduleKey(row,stamp)]
        if batch = invalid or batch.rows = invalid or batch.rows[id] = invalid then continue for
        for each cell in batch.rows[id]
            if cell.last <= start or cell.first >= start + span then continue for
            ' Only the later block can see a following show that cuts this one short.
            if result.count() > 0 and result.peek().id = cell.id then result.pop()
            result.push(cell)
        end for
    end for
    return result
end function

function guideSpan() as integer
    ' Keep five half hours on even the smallest TV.
    return 9000
end function

function recordChoice(tv as object, cell as dynamic) as dynamic
    if tv.canRecord <> true or cell = invalid or cell.last <= tv.now then return invalid
    words = tv.words
    choice = {key:"record",label:words.record,icon:"record"}
    if cell.timer <> invalid
        choice.label = words.recording_cancel
        if cell.first <= tv.now then choice.label = words.recording_stop
        choice.icon = "stop"
    end if
    return choice
end function
