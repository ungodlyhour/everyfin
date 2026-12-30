' The cursor and guide blocks are in UTC seconds. Local time is only for labels.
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
    dest = stamp + direction * 1800
    for each other in cells
        if direction > 0 and other.first > stamp and other.first < dest then dest = other.first
        if direction < 0 and other.last <= stamp and other.last > dest then dest = other.last - 1
    end for
    return dest
end function

function channelDigits(value as string) as string
    while left(value,1) = "0" and len(value) > 1 and mid(value,2,1) <> "."
        value = mid(value,2)
    end while
    return value
end function

function numberMatches(list as object, typed as string) as object
    result = {exact:-1,more:false,rows:[]}
    if typed = "" then return result
    prefix = channelDigits(typed)
    for i = 0 to list.count() - 1
        number = channelDigits(list[i].number)
        if left(number,len(prefix)) = prefix
            if number = prefix
                result.exact = i
                result.rows.unshift(i)
            else
                result.more = true
                result.rows.push(i)
            end if
        end if
    end for
    return result
end function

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
    return {id:item.id, name:item.name, channel:item.channelId, first:first, last:last, detail:detail,
        live:item.isLive = true, fresh:item.isSeries = true and item.isRepeat = false, timer:item.timerId}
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
    return rows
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
            if result.count() > 0 and result.peek().id = cell.id then continue for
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
