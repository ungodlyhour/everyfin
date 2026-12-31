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
    end if
    return {}
end function

function seriesTracks(person as dynamic, seriesId as dynamic) as object
    if isMap(person) and usableText(seriesId)
        for each kept in itemsOf(person.tracks)
            if isMap(kept) and kept.id = seriesId and isMap(kept.chosen) then return kept.chosen
        end for
    end if
    return {}
end function

' The series somebody chose something for last stand at the end, and the oldest one makes way.
sub keepSeriesTracks(person as object, seriesId as string, chosen as object)
    tracks = []
    for each kept in itemsOf(person.tracks)
        if isMap(kept) and kept.id <> seriesId then tracks.push(kept)
    end for
    tracks.push({id:seriesId, chosen:chosen})
    while tracks.count() > 16
        tracks.shift()
    end while
    person.tracks = tracks
end sub

' What the profile on the server says about sounds and subtitles, and whether the next episode starts by itself.
function trackWishes(configuration = invalid as dynamic) as object
    wishes = {audio:{isKept:true, languages:[]}, subtitles:{isKept:true, languages:[]}, goesOn:true}
    if not isMap(configuration) then return wishes
    wishes.goesOn = configuration.enableNextEpisodeAutoPlay <> false
    wishes.audio.isKept = configuration.rememberAudioSelections <> false
    wishes.subtitles.isKept = configuration.rememberSubtitleSelections <> false
    wishes.audio.languages = languageWishes(configuration.audioLanguagePreference)
    wishes.subtitles.languages = languageWishes(configuration.subtitleLanguagePreference)
    return wishes
end function

function languageWishes(first as dynamic) as object
    code = shortLanguage(first)
    if code = "" then return []
    return [code]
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
