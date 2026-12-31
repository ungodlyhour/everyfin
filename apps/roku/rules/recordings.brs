' Nobody says when a recording begins. Whatever is planned counts as running once it is on.
function onRecorder(cell as dynamic,now as integer) as boolean
    if cell = invalid or not usableText(cell.timer) then return false
    return cell.recording = true or (cell.first <= now and cell.last > now)
end function

function isOff(cell as dynamic,now as integer) as boolean
    return cell <> invalid and not onRecorder(cell,now) and (cell.first > now or cell.last <= now)
end function

' As a card: isRecordingNow in the client. What live TV found has not always a status.
function isGrowing(card as object) as boolean
    return card.growing = true or (card.type = "Recording" and card.status <> "Completed")
end function

function activeRecording(items as object,timer as dynamic) as dynamic
    for each item in items
        if usableText(item.timerId) and item.timerId = timer then return item
    end for
    return invalid
end function

' A second recording of a film may be filed as a version with no duration.
function recordingVersions(items as object) as object
    ids = []
    for each title in items
        if not isMap(title) then continue for
        for each version in itemsOf(title.mediaSources)
            if isMap(version) and usableText(version.id) and version.id <> title.id and version.runTimeTicks = invalid then ids.push(version.id)
        end for
    end for
    return ids
end function

function recordingItem(item as object,timer = invalid as dynamic) as object
    if timer <> invalid
        item.name = timer.name
        if not usableText(item.channelId) then item.channelId = timer.channelId
        if guideTime(item.startDate) <= 0 then item.startDate = timer.startDate
        if guideTime(item.endDate) <= 0 then item.endDate = timer.endDate
    end if
    item.type = "Recording"
    item.growing = true
    return item
end function

function recordedCards(data as dynamic,folders as boolean) as object
    cards = []
    for each item in itemsOf(data)
        if not validCard(item) then continue for
        if folders
            item.folder = true
        else
            if item.isInProgress = true or item.status = "InProgress" then continue for
            if not playable(item) then item.type = "Recording"
            if item.type = "Recording" then item.status = "Completed"
        end if
        cards.push(item)
        if not folders and cards.count() = 20 then exit for
    end for
    return cards
end function

' The first playlist may represent only a small part of the recording so far.
function recordingSpan(item as object,now as integer,edge as double,finished as boolean) as object
    began = guideTime(item.dateCreated)
    if began <= 0 then began = guideTime(item.startDate)
    if began <= 0 or began > now-edge then began = now-int(edge)
    total = guideTime(item.endDate)-began
    if finished or total < edge then total = edge
    if total < 1 then total = 1
    return {first:began,total:total,available:edge/total}
end function

function recordingPoint(p as object) as double
    if p.seek <> invalid then return p.seek
    if p.landing <> invalid then return p.requested
    return p.position
end function
