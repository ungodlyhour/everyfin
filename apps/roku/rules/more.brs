' What stands under More in the player: _showMore in player_menu.dart, in its order. Playing on another device and watching
' together are not possible here.
function moreChoices(way as object, words as object) as object
    rows = []
    if way.about then rows.push(moreRow("about", "info", words.about_title))
    if way.count > 1 then rows.push(moreRow("queue", "playlist", words.queue, queuePlace(way, words)))
    if way.version <> invalid then rows.push(moreRow("version", "movie", words.version, way.version))
    if way.quality <> invalid then rows.push(moreRow("quality", "quality", words.quality, way.quality))
    ' The server draws the subtitles of a channel in, and a broadcast never comes again.
    if way.live <> true
        rows.push(moreRow("look", "subtitles", words.subtitle_look, way.moved))
        rows.push(moreRow("repeat", "repeat", words.repeat, namedIn(loopChoices(words), way.loop)))
    end if
    if way.sleep = invalid then way.sleep = words.off
    rows.push(moreRow("sleep", "sleep", words.sleep_timer, way.sleep))
    rows.push(moreRow("person", "switchPerson", words.switch_person, way.person))
    rows.append(itemsOf(way.unnoted))
    if way.converts then rows.push(moreRow("delivery", "server", words.how_played, namedIn(deliveryChoices(way, words), way.delivery)))
    shown = words.off
    if way.insight = true then shown = words.on
    rows.push({pick:"insight", value:"info", icon:"statistics", name:words.playback_info, detail:shown})
    return rows
end function

function moreRow(key as string, icon as string, caption as string, detail = invalid as dynamic) as object
    return {pick:"more", value:key, icon:icon, name:caption, detail:detail}
end function

function queuePlace(way as object, words as object) as string
    return words.queue_position.replace("{number}", way.number.toStr()).replace("{count}", way.count.toStr())
end function

' What stands under More while a song plays, beside what any song has: _showMore in now_playing_screen.dart. Only a whole
' queue can be saved.
function songWays(queue as object, sleep as dynamic, unnoted as object, words as object) as object
    ways = [{act:"music", way:"mix", name:words.instant_mix, icon:"mix"}]
    ways.append(wholeWays(queue, words))
    timer = {act:"music", way:"sleep", name:words.sleep_timer, icon:"sleep"}
    if sleep <> invalid then timer.name += "  ·  " + sleep
    ways.push(timer)
    for each choice in unnoted
        ways.push({act:"music", way:"unnoted", name:choice.name + "  ·  " + choice.detail, icon:choice.icon})
    end for
    ways.push({act:"music", way:"sound", name:words.music_settings, icon:"volume"})
    ways.push({act:"music", way:"stop", name:words.music_stop, icon:"stop"})
    return ways
end function

' What can be done with one of the queue: _openMenu in queue_panel.dart.
function entryWays(isOn as boolean, count as integer, words as object) as object
    ways = []
    if not isOn
        ways.push({way:"play", name:words.play, icon:"play"})
        ways.push({way:"next", name:words.play_after_this, icon:"next"})
    end if
    if count > 1 then ways.push({way:"move", name:words.move, icon:"move"})
    if not isOn then ways.push({way:"take", name:words.queue_remove, icon:"close"})
    return ways
end function

function songEntryWays(queue as object, at as integer, words as object) as object
    ways = entryWays(at = queue.index, queue.items.count(), words)
    song = queue.items[at]
    liked = likedChoice(song, words)
    ways.push({way:"like", name:liked.name, icon:liked.icon})
    for each way in ways
        way.act = "queue"
        way.at = at
        way.serial = song.serial
    end for
    ways.append(wholeWays(queue, words))
    return ways
end function

function videoEntryWays(steps as integer, count as integer, words as object) as object
    ways = entryWays(steps = 0, count, words)
    if count > 1 then ways.push({way:"clear", name:words.queue_clear, icon:"delete"})
    for each way in ways
        way.pick = "queued"
        way.value = way.way
        way.steps = steps
    end for
    return ways
end function

function wholeWays(queue as object, words as object) as object
    if queue.items.count() < 2 then return []
    return [{act:"music", way:"save", name:words.queue_save, icon:"playlistAdd"}, {act:"music", way:"clear", name:words.queue_clear, icon:"delete"}]
end function

' The place and the name of the one with this value.
function placeIn(choices as object, value as dynamic) as integer
    for i = 0 to choices.count() - 1
        if choices[i].value = value then return i
    end for
    return -1
end function

function namedIn(choices as object, value as string) as string
    return choices[placeIn(choices, value)].name
end function

function loopChoices(words as object) as object
    return [{pick:"loop", value:"off", name:words.off}, {pick:"loop", value:"one", name:words.repeat_this}, {pick:"loop", value:"all", name:words.repeat_queue}]
end function

' Of a broadcast the server always makes something, because it cannot be paused itself.
function deliveryChoices(way as object, words as object) as object
    choices = [{pick:"delivery", value:"", name:words.automatic}]
    if way.live <> true
        choices.push({pick:"delivery", value:"original", name:words.info_original})
        choices.push({pick:"delivery", value:"repackaged", name:words.info_repackaged, detail:words.repackaged_detail})
    end if
    choices.push({pick:"delivery", value:"converted", name:words.music_converted, detail:words.converted_detail})
    return choices
end function

function sleepEnd(item as object, words as object) as string
    if item.type = "Audio" then return words.sleep_end_song
    if item.type = "Episode" then return words.sleep_end_episode
    if item.type = "Movie" then return words.sleep_end_movie
    return words.sleep_end_other
end function

' Without an item there is no end to wait for.
function sleepChoices(item as dynamic, words as object) as object
    choices = [{pick:"sleep", value:"off", name:words.off}]
    for each minutes in ["30", "60", "90"]
        choices.push({pick:"sleep", value:minutes, name:words.minutes_other.replace("{count}", minutes)})
    end for
    if item <> invalid then choices.push({pick:"sleep", value:"after", name:sleepEnd(item, words)})
    return choices
end function

' Each file of a title, with what tells it from the others.
function versionRows(item as object, words as object) as object
    rows = []
    for each source in itemsOf(item.mediaSources)
        if not isMap(source) or source.id = invalid then continue for
        name = source.name
        if not usableText(name) then name = words.version
        facts = []
        addPicture(facts, firstVideo(source), words)
        details = textsOf(facts)
        video = firstVideo(source)
        if isMap(video) and usableText(video.codec) then details.push(codecName(video.codec))
        if source.size <> invalid then details.push(sizeText(source.size))
        rows.push({pick:"playVersion", value:source.id, name:name, detail:details.join("  ·  ")})
    end for
    return rows
end function

function sizeText(bytes as double) as string
    if bytes >= 1000000000 then return shortNumber(bytes / 1000000000) + " GB"
    return (-int(-bytes / 1000000)).toStr() + " MB"
end function

' What comes after this one. Invalid at the end.
function comingAfter(queue as dynamic, earlier as object, item as object, loop as string) as dynamic
    following = playNext(queue)
    if following <> invalid or loop <> "all" then return following
    if earlier.count() > 0 then return earlier[0]
    return item
end function
