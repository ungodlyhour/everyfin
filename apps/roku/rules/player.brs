' As in LineMark, only a settled mark asks the player to seek. Times on the remote
' are milliseconds, positions in the video are seconds.
function seekLine(length as double, direct as boolean, chapters as dynamic) as object
    line = {length:length, rest:700, back:10, ahead:30, edges:[], steps:[60,30,10,5,2], rung:-1, down:0, pace:0}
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
    stepSize = line.ahead
    if way < 0 then stepSize = line.back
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

function playNext(queue as dynamic) as dynamic
    if queue <> invalid and queue.count() > 0 then return queue[0]
    return invalid
end function

' Whoever starts an episode goes on with those after it, also in the next season.
function followingPath(item as object, user as string) as dynamic
    if item.type <> "Episode" or not usableText(item.seriesId) then return invalid
    return "/Shows/" + item.seriesId + "/Episodes?startItemId=" + item.id + "&isMissing=false&limit=101&fields=Overview&userId=" + user
end function

function episodesAfter(answer as dynamic, item as object) as object
    after = []
    for each episode in itemsOf(answer)
        if isMap(episode) and usableText(episode.id) and episode.id <> item.id then after.push(episode)
    end for
    return after
end function

' In the order of player_menu.dart. The way says how many chapters there are, whether there is something before this, and what
' comes next.
function playerActions(item as object, subs as object, audio as object, words as object, way as object) as object
    actions = []
    if audio.count() > 1 then actions.push({key:"audio", icon:"audio", label:words.audio})
    if subs.count() > 1 then actions.push({key:"subtitles", icon:"subtitles", label:words.subtitles})
    if way.chapters > 1 then actions.push({key:"chapters", icon:"chapters", label:words.chapters})
    if way.before then actions.push({key:"previous", icon:"previous", label:words.previous})
    if way.following <> invalid
        caption = words.next
        if way.following.type = "Episode" then caption = words.next_episode
        actions.push({key:"next", icon:"next", label:caption})
    end if
    heart = "favoriteBorder"
    if item.userData.isFavorite = true then heart = "favorite"
    actions.push({key:"favorite", icon:heart, label:""})
    if fileBadges(item, words).count() > 0 or aboutLines(item, words).count() > 0 then actions.push({key:"more", icon:"more", label:words.more})
    return actions
end function

' The one before it, so that Previous leads further back than to where somebody started.
function earlierPath(item as object, user as string) as string
    return "/Shows/" + item.seriesId + "/Episodes?adjacentTo=" + item.id + "&isMissing=false&fields=Overview&userId=" + user
end function

function episodeBefore(answer as dynamic, item as object) as dynamic
    before = invalid
    for each episode in itemsOf(answer)
        if not isMap(episode) or not usableText(episode.id) then continue for
        if episode.id = item.id then return before
        before = episode
    end for
    return invalid
end function

' Each with its picture where the server has made some.
function chapterChoices(chapters as dynamic, id as string) as object
    choices = []
    someHave = false
    all = itemsOf(chapters)
    for i = 0 to all.count()-1
        chapter = all[i]
        if not isMap(chapter) then continue for
        name = (i+1).toStr()
        if usableText(chapter.name) then name = chapter.name
        start = chapterStart(chapter)
        choice = {pick:"chapter", value:i, name:name, start:start, detail:clockLabel(int(start)), picture:"/Items/"+id+"/Images/Chapter/"+i.toStr()+"?"}
        if usableText(chapter.imageTag)
            choice.picture += "tag="+chapter.imageTag+"&"
            someHave = true
        end if
        choices.push(choice)
    end for
    if not someHave
        for each choice in choices
            choice.picture = invalid
        end for
    end if
    return choices
end function

function chapterAt(choices as object, seconds as double) as integer
    found = -1
    for i = 0 to choices.count()-1
        if choices[i].start <= seconds then found = i
    end for
    return found
end function

' The chapters of another version than the item itself are known to nobody yet.
function hasOwnTimeline(item as object, source as string) as boolean
    if item.trickplay = invalid and item.chapters = invalid then return false
    return itemsOf(item.mediaSources).count() < 2 or sameSource(item.id, source)
end function

sub addEdges(line as object, parts as object)
    for each part in parts
        line.edges.push(part.first)
        line.edges.push(part.last)
    end for
end sub

' Whether a jump is over: the picture is nearer to where it was to go than to where it was.
function hasLanded(position as double, target as double, from as double) as boolean
    return abs(position - target) < 2 or abs(position - target) < abs(position - from)
end function

function placeAhead(position as double, went as dynamic, apart as double) as double
    if went <> invalid and position < went and went - position <= apart then return went
    return position
end function

' Where to go on after a pause of so many seconds, to pick up the thread: pauseStepBacks in constants.dart. Never to before
' what was just seen.
function placeAfterPause(rested as integer, position as double, watchedFrom as double) as double
    back = 0
    if rested >= 60 then back = 3
    if rested >= 300 then back = 6
    if rested >= 1200 then back = 10
    target = position-back
    if target < watchedFrom then target = watchedFrom
    if position-target < 2 then return position
    return target
end function

' Whether the server's trailers and intros come before this.
function hasIntros(item as object, ticks as longinteger, who as dynamic) as boolean
    return ticks = 0 and (item.type = "Movie" or item.type = "Episode") and setting(who,"cinema_mode") = "on"
end function

' Below the name of the series.
function captionOf(item as object) as string
    code = episodeCode(item)
    if code = "" then return item.name
    return code + " · " + item.name
end function
