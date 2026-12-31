' What somebody chose by hand for a series goes for its other episodes, and for what they watch next:
' packages/core/lib/src/playback/track_memory.dart. A number means nothing in another file, so this keeps what tells a track from
' the others. Roku has little room for each app. So the names are short: language, title, codec and place, with a mark for the
' title instead of its words.
function traitsOf(source as object, kind as string, index as integer) as dynamic
    spot = 0
    for each track in itemsOf(source.mediaStreams)
        if not isMap(track) or track.type <> kind then continue for
        if track.index = index
            traits = {t:titleMark(track.displayTitle), p:spot}
            if usableText(track.language) then traits.l = track.language
            if usableText(track.codec) then traits.c = track.codec
            return traits
        end if
        spot++
    end for
    return invalid
end function

function titleMark(title as dynamic) as integer
    if not usableText(title) then return 0
    bytes = CreateObject("roByteArray")
    bytes.fromAsciiString(title)
    return bytes.getCRC32()
end function

function alikeTrack(wanted as dynamic, source as object, kind as string) as dynamic
    if not isMap(wanted) then return invalid
    language = shortLanguage(wanted.l)
    best = invalid
    most = 0
    spot = -1
    for each track in itemsOf(source.mediaStreams)
        if not isMap(track) or track.type <> kind then continue for
        spot++
        points = 0
        if language <> "" and language = shortLanguage(track.language) then points += 2
        if wanted.t <> 0 and wanted.t = titleMark(track.displayTitle) then points += 2
        ' Whatever else is the same, it is not the same kind of track.
        if points = 0 then continue for
        if (wanted.c = invalid and track.codec = invalid) or (usableText(wanted.c) and usableText(track.codec) and wanted.c = track.codec) then points++
        if wanted.p = spot then points++
        if points > most
            most = points
            best = track.index
        end if
    end for
    return best
end function

' What is on goes on in another version of the same video, whoever chose it: carryTracks in track_memory.dart. Whatever has no
' counterpart there is left out.
function carriedTracks(plan as object, source as object) as object
    carried = {}
    for each part in [{key:"audio", kind:"Audio", index:plan.heard}, {key:"subtitle", kind:"Subtitle", index:plan.shown}, {key:"second", kind:"Subtitle", index:plan.second}]
        if part.index = invalid then continue for
        same = alikeTrack(traitsOf(plan.file, part.kind, part.index), source, part.kind)
        if same <> invalid then carried[part.key] = same
    end for
    ' Nothing says that somebody wants none when there were none to choose from.
    if plan.shown < 0 and streamsOf(plan.file, "Subtitle").count() > 0 then carried.subtitle = -1
    return carried
end function

' The version of the next video that goes by the same name, such as "4K": findSameVersion in track_memory.dart. Nothing where there
' is no choice.
function sameVersion(name as dynamic, versions as object) as dynamic
    if not usableText(name) or versions.count() < 2 then return invalid
    for each source in versions
        if isMap(source) and usableText(source.name) and source.name = name then return source
    end for
    return invalid
end function

' Whether nobody picked it for this file: it comes from the series, the settings or another version.
function isRecalled(item as object, key as string) as boolean
    return isMap(item.recalled) and item.recalled[key] = true
end function

' With what the others have where nothing was chosen here. False stands for no subtitles.
function mergedTracks(first as object, others as object) as object
    merged = {}
    merged.append(others)
    merged.append(first)
    return merged
end function

' The same choice in this file. Whatever has no counterpart there is left to the server.
function recalledTracks(chosen as object, source as object, wishes as object) as object
    picked = {}
    if wishes.audio.isKept
        sound = alikeTrack(chosen.audio, source, "Audio")
        if sound <> invalid then picked.audio = sound
    end if
    if wishes.subtitles.isKept and chosen.subtitle <> invalid
        if isMap(chosen.subtitle)
            shown = alikeTrack(chosen.subtitle, source, "Subtitle")
            if shown <> invalid then picked.subtitle = shown
        else
            picked.subtitle = -1
        end if
    end if
    if wishes.subtitles.isKept and isMap(chosen.second)
        second = alikeTrack(chosen.second, source, "Subtitle")
        if second <> invalid and (picked.subtitle = invalid or (picked.subtitle >= 0 and picked.subtitle <> second)) then picked.second = second
    end if
    return picked
end function

' What this option of a menu says for other files. Nothing when it is about something else, or nobody wants it kept.
function traitsOfOption(option as object, source as object, wishes as object) as object
    if option.pick = "audio" and wishes.audio.isKept
        traits = traitsOf(source, "Audio", option.value)
        if traits <> invalid then return {audio:traits}
    else if option.pick = "subtitles" and wishes.subtitles.isKept
        if option.value < 0 then return {subtitle:false}
        traits = traitsOf(source, "Subtitle", option.value)
        if traits <> invalid then return {subtitle:traits}
    else if option.pick = "second" and wishes.subtitles.isKept
        if option.value < 0 then return {second:false}
        traits = traitsOf(source, "Subtitle", option.value)
        if traits <> invalid then return {second:traits}
    end if
    return {}
end function

function seriesTracks(person as dynamic, seriesId as dynamic) as object
    if isMap(person) and usableText(seriesId) then return keptUnder(person.tracks,seriesId)
    return {}
end function

sub keepSeriesTracks(person as object, seriesId as string, chosen as object)
    person.tracks = withKept(person.tracks,seriesId,chosen)
end sub

function keptUnder(all as dynamic, id as string) as object
    for each kept in itemsOf(all)
        if isMap(kept) and kept.id = id and isMap(kept.chosen) then return kept.chosen
    end for
    return {}
end function

' Those that somebody chose something for last stand at the end, and the oldest one makes way.
function withKept(all as dynamic, id as string, chosen as object) as object
    rest = []
    for each kept in itemsOf(all)
        if isMap(kept) and kept.id <> id then rest.push(kept)
    end for
    if chosen.count() > 0 then rest.push({id:id, chosen:chosen})
    while rest.count() > 16
        rest.shift()
    end while
    return rest
end function

' A film can have thirty of them. So those in the languages of whoever watches come first.
function ownFirst(tracks as object, languages as object) as object
    first = []
    others = []
    for each track in tracks
        isOwn = false
        for each language in languages
            if shortLanguage(track.language) = language then isOwn = true
        end for
        if isOwn then first.push(track) else others.push(track)
    end for
    first.append(others)
    return first
end function
