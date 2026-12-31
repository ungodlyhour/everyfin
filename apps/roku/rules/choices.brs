' What can be chosen before a title plays: the version, the sound and the subtitles. "picked" on the title has the numbers of
' those that somebody chose, and -1 stands for no subtitles. "recalled" says which of them nobody chose for this title.
function pickedOf(item as object) as object
    if isMap(item.picked) then return item.picked
    return {}
end function

function heardTrack(item as object, source as object) as dynamic
    picked = pickedOf(item).audio
    if picked <> invalid then return picked
    return source.defaultAudioStreamIndex
end function

function shownTrack(item as object, source as object) as integer
    picked = pickedOf(item).subtitle
    if picked = invalid then picked = source.defaultSubtitleStreamIndex
    if picked = invalid then return -1
    return picked
end function

function newChoice(key as string, icon as string, name as string, options as object, value as dynamic) as object
    choice = {key:key, icon:icon, name:name, options:options, index:0}
    for i = 0 to options.count() - 1
        options[i].pick = key
        if value <> invalid and options[i].value = value then choice.index = i
    end for
    choice.label = name + ": " + options[choice.index].name
    return choice
end function

' How a track is made only stands below it where nothing else tells it from another. What the server has to convert always says so:
' track_options.dart. Without "facts" about this TV nobody knows that.
function trackChoice(entry as object, source as object, words as object, facts as dynamic) as object
    option = {name:entry.name, value:entry.index}
    track = entry.track
    said = []
    if entry.twin = true
        if usableText(track.profile) and track.profile <> "LC"
            said.push(track.profile)
        else if usableText(track.codec)
            said.push(codecName(track.codec))
        end if
        if track.isExternal = true then said.push(words.info_external)
    end if
    if facts <> invalid and track.type = "Audio" and not playsSound(track, facts) then said.push(words.music_converted)
    if facts <> invalid and track.type = "Subtitle" and isDrawn(source, track.index, facts.drawn) then said.push(words.info_picture_converted)
    if said.count() > 0 then option.detail = said.join(" · ")
    return option
end function

function soundChoices(source as object, words as object, languages = [] as object, facts = invalid as dynamic) as object
    options = []
    for each entry in namedTracks(source, "Audio", words, languages)
        options.push(trackChoice(entry, source, words, facts))
    end for
    return options
end function

function subtitleChoices(source as object, words as object, languages = [] as object, facts = invalid as dynamic) as object
    options = [{name:words.off, value:-1}]
    for each entry in namedTracks(source, "Subtitle", words, languages)
        options.push(trackChoice(entry, source, words, facts))
    end for
    return options
end function

' Those that come first in the lists of tracks: what somebody wants to hear and to read, what the app is in, and what is on.
function menuLanguages(wishes as object, source as object, selected as dynamic) as object
    languages = []
    languages.append(wishes.audio.languages)
    languages.append(wishes.subtitles.languages)
    languages.push(shortLanguage("en"))
    if selected = invalid then return languages
    for each track in itemsOf(source.mediaStreams)
        if isMap(track) and track.index = selected and shortLanguage(track.language) <> "" then languages.push(shortLanguage(track.language))
    end for
    return languages
end function

function titleChoices(item as object, words as object, wishes = trackWishes() as object, facts = invalid as dynamic) as object
    choices = []
    if not playable(item) then return choices
    source = fileOf(item)
    versions = []
    for each version in itemsOf(item.mediaSources)
        if version.id <> invalid
            name = version.name
            if not usableText(name) then name = words.version
            versions.push({name:name, value:version.id})
        end if
    end for
    if versions.count() > 1 then choices.push(newChoice("version", "versions", words.version, versions, source.id))
    sounds = soundChoices(source, words, menuLanguages(wishes, source, heardTrack(item, source)), facts)
    if sounds.count() > 1 then choices.push(newChoice("audio", "audio", words.audio, sounds, heardTrack(item, source)))
    subtitles = subtitleChoices(source, words, menuLanguages(wishes, source, shownTrack(item, source)), facts)
    if subtitles.count() > 1 then choices.push(newChoice("subtitles", "subtitles", words.subtitles, subtitles, shownTrack(item, source)))
    return choices
end function

' The tracks belong to the file they were chosen from.
sub pickOption(item as object, option as object)
    if option.pick = "version"
        item.sourceId = option.value
        item.picked = invalid
        source = fileOf(item)
        if source.runTimeTicks <> invalid then item.runTimeTicks = source.runTimeTicks
        return
    end if
    picked = {}
    picked.append(pickedOf(item))
    recalled = {}
    if isMap(item.recalled) then recalled.append(item.recalled)
    key = {audio:"audio", subtitles:"subtitle", second:"second"}[option.pick]
    if key <> invalid
        picked[key] = option.value
        recalled.delete(key)
    end if
    item.picked = picked
    item.recalled = recalled
end sub

' The server draws these into the picture.
function isDrawn(source as object, index as integer, drawn = invalid as dynamic) as boolean
    for each track in itemsOf(source.mediaStreams)
        if not isMap(track) or track.type <> "Subtitle" or track.index <> index then continue for
        if track.isTextSubtitleStream <> true or drawn = "all" then return true
        return drawn = "styled" and usableText(track.codec) and (lcase(track.codec) = "ass" or lcase(track.codec) = "ssa")
    end for
    return false
end function

' What can be shown together with the subtitles that are on: those that the app draws itself.
function secondChoices(source as object, shown as integer, drawn as dynamic, words as object, languages = [] as object) as object
    options = [{pick:"second", value:-1, name:words.off}]
    if shown < 0 or isDrawn(source, shown, drawn) then return options
    for each entry in namedTracks(source, "Subtitle", words, languages)
        if entry.index = shown or isDrawn(source, entry.index, drawn) then continue for
        option = trackChoice(entry, source, words, invalid)
        option.pick = "second"
        options.push(option)
    end for
    return options
end function

' What the player calls the sound with this number, or nothing where it has another list than the file.
function playerSound(plan as object, available as dynamic, index as integer) as string
    tracks = itemsOf(available)
    count = 0
    for each track in itemsOf(plan.file.mediaStreams)
        if isMap(track) and track.type = "Audio" then count++
    end for
    if plan.method <> "DirectPlay" or tracks.count() <> count then return ""
    id = tracks[placeOfSound(plan.file, index)].track
    if id = invalid then return ""
    return id
end function

' The place of a sound among those of its file. The player counts them in the same order.
function placeOfSound(source as object, index as integer) as integer
    spot = 0
    for each track in itemsOf(source.mediaStreams)
        if isMap(track) and track.type = "Audio" and track.index <> invalid and track.index < index then spot++
    end for
    return spot
end function
