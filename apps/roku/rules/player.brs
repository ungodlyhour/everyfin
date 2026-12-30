' As in LineMark, only a settled mark asks the player to seek. Times on the remote
' are milliseconds, positions in the video are seconds.
function seekLine(length as double, direct as boolean, chapters as dynamic) as object
    line = {length:length, rest:700, edges:[], steps:[60,30,10,5,2], rung:-1, down:0, pace:0}
    if direct then line.rest = 400
    addChapters(line, chapters)
    return line
end function

sub addChapters(line as object, chapters as dynamic)
    for each chapter in itemsOf(chapters)
        if isMap(chapter) and chapter.startPositionTicks <> invalid then line.edges.push(chapter.startPositionTicks / 10000000#)
    end for
end sub

function clampMark(line as object, point as double) as double
    if point > line.length - 2 then point = line.length - 2
    if point < 0 then return 0
    return point
end function

function runAt(line as object, now as integer) as object
    age = (now - line.since) / 1000#
    if age < 0 then age = 0
    full = line.length / 5#
    first = 30
    if first > full then first = full
    growth = log(2) / .4
    after = log(full / first) / growth
    pace = 1
    if age >= after
        speed = full
        pace = 3
    else
        speed = first * exp(growth * age)
        if speed >= 120 then pace = 2
    end if
    distance = (speed - first) / growth
    if age > after then distance += (age - after) * full
    return {point:line.origin + line.down * distance, speed:speed, pace:pace}
end function

sub moveMark(line as object, position as double, way as integer, now as integer)
    if line.length <= 2 then return
    if line.down = way
        if line.since = invalid
            line.since = now
            line.origin = line.place
        end if
        line.last = now
        return
    end if
    if line.down <> 0 then releaseMark(line, line.down, now)
    if line.place = invalid then line.place = position
    stepSize = 30
    if way < 0 then stepSize = 10
    if line.rung >= 0
        if line.way <> way and line.rung < line.steps.count() - 1 then line.rung++
        stepSize = line.steps[line.rung]
    end if
    line.place = clampMark(line, line.place + way * stepSize)
    line.way = way
    line.down = way
    line.last = now
    line.due = now + line.rest
    if line.rung >= 0 then line.due = now + 1500
end sub

sub releaseMark(line as object, way as integer, now as integer, exact = false as boolean)
    if line.down <> way then return
    if line.since <> invalid
        sample = runAt(line, now)
        seen = clampMark(line, sample.point)
        if not exact and seen = sample.point then seen = runAt(line, now - 250).point
        if seen <> line.origin
            line.rung = 2
            if sample.speed >= 300 then line.rung = 1
            if sample.speed >= 600 then line.rung = 0
            reach = sample.speed * .05
            nearest = seen
            if seen = clampMark(line, sample.point) and seen <> sample.point then reach = 0
            for each edge in line.edges
                if abs(edge - seen) < reach and (edge - line.origin) * way >= 0
                    nearest = edge
                    reach = abs(edge - seen)
                end if
            end for
            seen = nearest
        end if
        line.place = clampMark(line, seen)
        line.since = invalid
        line.pace = 0
        line.due = now + line.rest
        if line.rung >= 0 then line.due = now + 1500
    end if
    line.down = 0
end sub

function jumpReady(line as object, now as integer) as boolean
    if line.place = invalid then return false
    if line.since <> invalid
        if now - line.last >= 500
            releaseMark(line, line.down, line.last, true)
            line.due += 500
        else
            sample = runAt(line, now)
            line.place = clampMark(line, sample.point)
            line.pace = sample.pace
        end if
    else if line.down <> 0 and now - line.last >= 2000
        line.down = 0
    end if
    return line.down = 0 and now >= line.due
end function

function previewLayout(item as object, source as string, width as integer) as dynamic
    if not isMap(item.trickplay) then return invalid
    best = invalid
    for each id in item.trickplay
        if not sameSource(id, source) or not isMap(item.trickplay[id]) then continue for
        for each key in item.trickplay[id]
            info = item.trickplay[id][key]
            if not isMap(info) then continue for
            usable = true
            for each field in ["Width", "Height", "Interval", "TileWidth", "TileHeight", "ThumbnailCount"]
                if info[field] = invalid or val(info[field].toStr()) < 1 then usable = false
            end for
            if not usable then continue for
            if best = invalid or (best.width > width and info.width < best.width) or (info.width <= width and info.width > best.width) then best = info
        end for
    end for
    return best
end function

function previewTile(layout as object, at as double) as object
    index = int(at * 1000 / layout.interval)
    if index >= layout.thumbnailCount then index = layout.thumbnailCount - 1
    count = layout.tileWidth * layout.tileHeight
    return {sheet:int(index / count), x:index mod layout.tileWidth, y:int((index mod count) / layout.tileWidth)}
end function

function playNext(details as dynamic, item as object, queue as dynamic) as dynamic
    if queue <> invalid
        if queue.count() > 0 then return queue[0]
        return invalid
    end if
    if item.type <> "Episode" or details = invalid or details.episodes = invalid then return invalid
    episodes = details.episodes.items
    index = episodeIndex(episodes, item)
    if index + 1 < episodes.count() and episodes[index].id = item.id then return episodes[index + 1]
    return invalid
end function

function trackChoices(tracks as dynamic, audio as boolean, words as object) as object
    choices = []
    if not audio then choices.push({name:words.off, track:"", audio:false})
    for each entry in itemsOf(tracks)
        id = entry.trackName
        if audio then id = entry.track
        if id = invalid or id = "" then continue for
        name = entry.description
        if audio then name = entry.name
        if name = invalid or name = "" then name = entry.language
        if name = invalid then name = ""
        choices.push({name:name, track:id, audio:audio})
    end for
    used = {}
    for i = 0 to choices.count()-1
        choice = choices[i]
        caption = choice.name.trim()
        base = caption
        if base <> "" then base += " "
        n = i + 1
        while caption = "" or used[caption] = true
            caption = base + n.toStr()
            n++
        end while
        choice.name = caption
        used[caption] = true
    end for
    return choices
end function

function playerActions(item as object, subs as object, audio as object, words as object, following as dynamic) as object
    actions = []
    if subs.count() > 1 then actions.push({key:"subtitles", icon:"subtitles", label:words.subtitles})
    if audio.count() > 1 then actions.push({key:"audio", icon:"audio", label:words.audio})
    heart = "favoriteBorder"
    if item.userData.isFavorite = true then heart = "favorite"
    actions.push({key:"favorite", icon:heart, label:""})
    if following <> invalid then actions.push({key:"next", icon:"next", label:words.next_episode})
    if fileBadges(item, words).count() > 0 or aboutLines(item, words).count() > 0 then actions.push({key:"more", icon:"more", label:words.more})
    return actions
end function

sub addSegments(line as object, answer as dynamic)
    for each part in itemsOf(answer)
        if not isMap(part) or part.startTicks = invalid or part.endTicks = invalid or part.endTicks <= part.startTicks then continue for
        first = part.startTicks / 10000000#
        last = part.endTicks / 10000000#
        line.edges.push(first)
        line.edges.push(last)
        if part.type = "Intro" then line.intro = {first:first, last:last}
    end for
end sub
