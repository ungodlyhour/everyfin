' Files with subtitles beside a video: what somebody can find for it elsewhere, and what is there: subtitle_files.dart and
' subtitle_search.dart in the client.

' The server looks for them for films and episodes alone.
function searchesSubtitles(item as object) as boolean
    return (item.type = "Movie" or item.type = "Episode") and item.locationType <> "Virtual" and item.growing <> true
end function

' Those made for exactly this file come first.
function foundChoices(answer as dynamic, words as object) as object
    exact = []
    others = []
    for each result in itemsOf(answer)
        if not isMap(result) or not usableText(result.id) then continue for
        name = ""
        if usableText(result.name) then name = result.name
        choice = {value:result.id, name:name, detail:foundDetail(result, words)}
        if result.isHashMatch = true then exact.push(choice) else others.push(choice)
    end for
    exact.append(others)
    return exact
end function

' What decides comes first, because the end may be cut off.
function foundDetail(result as object, words as object) as string
    parts = []
    if result.isHashMatch = true then parts.push(words.subtitles_exact_match)
    if result.aiTranslated = true
        parts.push(words.subtitles_by_ai)
    else if result.machineTranslated = true
        parts.push(words.subtitles_by_machine)
    end if
    if result.forced = true then parts.push(words.info_forced)
    if result.hearingImpaired = true then parts.push(words.info_hearing_impaired)
    if usableText(result.providerName) then parts.push(result.providerName)
    if usableText(result.format) then parts.push(ucase(result.format))
    count = result.downloadCount
    if count = 1
        parts.push(countText(1, words.downloads_one, words.downloads_other))
    else if count <> invalid
        parts.push(words.downloads_other.replace("{count}", grouped(count, words)))
    end if
    return parts.join("  ·  ")
end function

' 12,345 the way the language writes it.
function grouped(count as integer, words as object) as string
    text = count.toStr()
    for i = len(text) - 3 to 1 step -3
        text = left(text, i) + words.thousands_separator + mid(text, i + 1)
    end for
    return text
end function

' The files that can be deleted, by the name of the track and that of the file.
function fileChoices(file as object, words as object, languages = [] as object) as object
    choices = []
    for each entry in namedTracks(file, "Subtitle", words, languages)
        if entry.track.isExternal <> true then continue for
        choice = {act:"deleteFile", index:entry.index, name:entry.name}
        if usableText(entry.track.path) then choice.detail = entry.track.path.replace("\", "/").split("/").peek()
        choices.push(choice)
    end for
    return choices
end function

function versionOf(item as object, id as string) as dynamic
    for each source in itemsOf(item.mediaSources)
        if source.id <> invalid and sameSource(source.id, id) then return source
    end for
    return invalid
end function

' The subtitles that were not there before, or nothing.
function newFile(before as object, after as object) as dynamic
    for each track in itemsOf(after.mediaStreams)
        if track.type = "Subtitle" and usableText(track.path) and not hasFile(before, track.path) then return track
    end for
    return invalid
end function

function hasFile(source as object, path as string) as boolean
    for each track in itemsOf(source.mediaStreams)
        if isMap(track) and track.path = path then return true
    end for
    return false
end function

' The new number of a track after the server read the same file again. Files beside the video come first, so each one that is
' added or removed numbers the others anew. Below zero when it is gone.
function renumbered(index as dynamic, before as object, after as object) as integer
    if index = invalid or index < 0 then return -1
    spot = 0
    wanted = invalid
    for each track in itemsOf(before.mediaStreams)
        if track.index = index
            wanted = track
            exit for
        end if
        if track.isExternal <> true then spot++
    end for
    if wanted = invalid then return -1
    for each track in itemsOf(after.mediaStreams)
        if wanted.isExternal = true
            if track.isExternal = true and track.path = wanted.path and track.displayTitle = wanted.displayTitle then return track.index
        else if track.isExternal <> true
            if spot = 0 then return track.index
            spot--
        end if
    end for
    return -1
end function
