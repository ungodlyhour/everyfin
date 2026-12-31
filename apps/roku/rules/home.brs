function playable(item as dynamic) as boolean
    return validCard(item) and onServer(item) and (item.type = "Movie" or item.type = "Episode" or item.type = "Recording" or item.type = "Video" or item.type = "MusicVideo")
end function

function homeRows(lists as object, headings as object) as object
    rows = []
    for each list in lists
        if not isMap(list) or list.kind = invalid or headings[list.kind] = invalid then continue for
        cards = []
        for each item in itemsOf(list)
            if playable(item) or (validCard(item) and item.type = "Program") then cards.push(item)
            ' The plugin does not say what is planned.
            if isMap(item) and item.type = "Program" then item.brief = true
            if cards.count() = 20 then exit for
        end for
        title = headings[list.kind]
        if list.library <> invalid then title = title.replace("{library}", list.library)
        shape = "poster"
        if list.kind = "continue_watching" or list.kind = "on_now" or list.kind = "next_up" or list.kind = "episodes" then shape = "wide"
        if cards.count() > 0 then rows.push({title: title, kind:list.kind, shape:shape, items: cards, column: 0, first:0})
    end for
    return rows
end function

function homeDestination(bar as integer, row as integer, key as string) as string
    if key = "back"
        if bar >= 0 then return "exit"
        return "bar"
    end if
    if bar >= 0
        if key = "down" or (bar = 1 and key = "OK") then return "top"
        return "place"
    end if
    if key = "up" and row = 0 then return "bar"
    return "row"
end function

function rowOffset(count as integer, column as integer, stepX as integer, available as integer) as integer
    last = count * stepX - available
    if last < 0 then return 0
    if last < column * stepX then return last
    return column * stepX
end function

function firstPicture(offset as integer, stepX as integer, count as integer, slots as integer) as integer
    first = int(offset / stepX) - 1
    if first <= 0 or count <= slots then return 0
    if first + slots > count then return count - slots
    return first
end function

function moveFocus(rows as object, row as integer, key as string) as integer
    current = rows[row]
    if key = "left" and current.column > 0 then current.column--
    if key = "right" and current.column + 1 < current.items.count() then current.column++
    if key = "up" and row > 0 then return row - 1
    if key = "down" and row + 1 < rows.count() then return row + 1
    return row
end function

function hasAirtime(item as object) as boolean
    if getInterface(item.startDate, "ifString") = invalid or getInterface(item.endDate, "ifString") = invalid then return false
    return len(item.startDate) >= 16 and len(item.endDate) >= 16
end function

function titleOf(item as object) as string
    if item.seriesName <> invalid then return item.seriesName + "   /   " + item.name
    return item.name
end function

function resumeAt(item as object) as longinteger
    if not isMap(item.userData) then return 0
    ticks = item.userData.playbackPositionTicks
    if ticks = invalid or ticks <= 0 then return 0
    if item.runTimeTicks <> invalid and ticks >= item.runTimeTicks then return 0
    return ticks
end function

function playAt(item as object, fromStart as boolean) as longinteger
    if fromStart then return 0
    return resumeAt(item)
end function

function watchedFraction(item as object) as double
    ticks = resumeAt(item)
    if ticks = 0 or item.runTimeTicks = invalid then return 0
    return 1# * ticks / item.runTimeTicks
end function

function canForget(token as string, item as dynamic, rows as object) as boolean
    return token <> "" and item = invalid and rows.count() = 0
end function

function hasRoom(model as string) as boolean
    ' Devices with OpenGL ES and at least 1 GB on Roku's hardware list.
    return instr(1, " 3810 3820 3821 3830 3920 3921 3940 3941 3942 4620 4630 4640 4660 4662 4670 4800 4850 6000 7000 9100 9102 9104 A000 C000 G000 J000 L000 M000 P000 ", " " + left(model, 4) + " ") > 0
end function

' Which picture of a title stands for it, as ItemArtwork in the client. "series" gives nothing away about an episode, and
' "wall" is what fills the page behind. The cards that the plugin sends say the same in fewer words. Without a picture it is "".
function pictureOf(item as object, shape = "poster" as string) as string
    own = item.imageTags
    if not isMap(own) then own = item
    mine = picturePath(item.id,"Primary",own.primary)
    if shape = "poster"
        if item.type = "Audio" then return firstText([picturePath(item.albumId,"Primary",item.albumPrimaryImageTag),mine])
        tag = item.seriesPrimaryImageTag
        if tag = invalid then tag = item.seriesPrimary
        series = picturePath(item.seriesId,"Primary",tag)
        if item.type = "Episode" then return firstText([series,mine])
        if item.type = "Season" then return firstText([mine,series])
        return mine
    end if
    behind = backdropOf(item)
    if shape = "wall" and behind <> "" then return behind
    thumb = picturePath(item.id,"Thumb",own.thumb)
    inherited = picturePath(item.parentThumbItemId,"Thumb",item.parentThumbImageTag)
    if item.type = "Episode" and shape = "series" then return firstText([inherited,behind,mine,thumb])
    if item.type = "Episode" or item.type = "Video" or (usableText(item.type) and left(item.type,5) = "Photo") then return firstText([mine,thumb,inherited,behind])
    return firstText([thumb,inherited,behind,mine])
end function

' Whether an episode under Continue watching and Next up has its own picture, which can give away what happens.
function showsEpisodes(kept as dynamic) as boolean
    return isMap(kept) and usableText(kept.useEpisodeImagesInNextUpAndResume) and kept.useEpisodeImagesInNextUpAndResume = "true"
end function

' Of its own, or of what it belongs to.
function backdropOf(item as object) as string
    if usableText(item.backdrop)
        if usableText(item.parentBackdropItemId) then return picturePath(item.parentBackdropItemId,"Backdrop",item.backdrop)
        return picturePath(item.id,"Backdrop",item.backdrop)
    end if
    own = picturePath(item.id,"Backdrop",itemsOf(item.backdropImageTags)[0])
    return firstText([own,picturePath(item.parentBackdropItemId,"Backdrop",itemsOf(item.parentBackdropImageTags)[0])])
end function

function picturePath(id as dynamic, kind as string, tag as dynamic) as string
    if not usableText(id) or not usableText(tag) then return ""
    return "/Items/" + id + "/Images/" + kind + "?tag=" + tag + "&"
end function

function firstText(texts as object) as string
    for each text in texts
        if text <> "" then return text
    end for
    return ""
end function

function durationText(ticks as longinteger, words as object) as string
    minutes = int(ticks / 600000000#)
    if minutes < 1 then minutes = 1
    hours = int(minutes / 60)
    template = words.runtime_minutes
    if hours > 0 then template = words.runtime_hours
    if hours > 0 and minutes mod 60 = 0 then template = words.runtime_whole_hours
    return template.replace("{hours}", hours.toStr()).replace("{minutes}", (minutes mod 60).toStr())
end function

function quality(item as object, sd as string) as string
    video = item
    if type(item.mediaStreams) = "roArray"
        for each track in item.mediaStreams
            if isMap(track) and track.type = "Video" then video = track
        end for
    end if
    if video.width = invalid or video.height = invalid then return ""
    if video.width >= 3000 then return "4K"
    if video.width >= 1900 or video.height > 800 then return "1080p"
    if video.width >= 1200 then return "720p"
    return sd
end function

function seasonPart(item as object) as string
    if item.parentIndexNumber = invalid or item.indexNumber = invalid then return ""
    return "S" + item.parentIndexNumber.toStr() + " E" + item.indexNumber.toStr()
end function

' Match the shelf first, then the title. If it disappeared keep the nearest slot.
function keepSelection(before as object, selected as integer, after as object) as integer
    result = selected
    if result >= after.count() then result = after.count() - 1
    if result < 0 then return 0
    for i = 0 to after.count() - 1
        row = after[i]
        for j = 0 to before.count() - 1
            old = before[j]
            if old.kind <> row.kind or old.title <> row.title then continue for
            if j = selected then result = i
            row.column = old.column
            if row.column >= row.items.count() then row.column = row.items.count() - 1
            for col = 0 to row.items.count() - 1
                if row.items[col].id = old.items[old.column].id then row.column = col
            end for
            exit for
        end for
    end for
    return result
end function

function afterPlayback(rows as object, item as object) as object
    kept = []
    for each row in rows
        if row.kind = "next_up" or (row.kind = "continue_watching" and resumeAt(item) = 0)
            cards = []
            for each card in row.items
                if card.id <> item.id then cards.push(card)
            end for
            if cards.count() = 0 then continue for
            copy = {}
            copy.append(row)
            copy.items = cards
            kept.push(copy)
        else
            kept.push(row)
        end if
    end for
    return kept
end function
