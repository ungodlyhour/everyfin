' What the sounds and subtitles of a file are called: packages/core/lib/src/playback/track_names.dart and track_words.dart.
function shortLanguage(code as dynamic) as string
    if not usableText(code) then return ""
    short = lcase(code).replace("_", "-").split("-")[0]
    if short = "und" or short = "unk" or short = "mis" or short = "zxx" then return ""
    known = languageCodes()[short]
    if known <> invalid then return known
    return short
end function

' What a file starts with comes first, then what is forced, and what lies beside the video comes last.
function trackRank(track as object) as integer
    rank = 0
    if track.isExternal = true then rank += 4
    if track.isForced <> true then rank += 2
    if track.isDefault <> true then rank += 1
    return rank
end function

function tracksOf(source as object, kind as string) as object
    tracks = []
    for each track in itemsOf(source.mediaStreams)
        if not isMap(track) or track.type <> kind or track.index = invalid then continue for
        spot = tracks.count()
        while spot > 0
            other = tracks[spot - 1]
            if trackRank(other) < trackRank(track) or (trackRank(other) = trackRank(track) and other.index < track.index) then exit while
            spot--
        end while
        tracks.push(track)
        for i = tracks.count() - 1 to spot + 1 step -1
            tracks[i] = tracks[i - 1]
        end for
        tracks[spot] = track
    end for
    return tracks
end function

' Spaces and signs stand between words, with the numbers behind them: "5.1ch" is "ch".
function wordsOf(text as string) as object
    found = {}
    word = ""
    for i = 1 to len(text) + 1
        letter = lcase(mid(text, i, 1))
        code = 0
        if letter <> "" then code = asc(letter)
        isDigit = code >= 48 and code <= 57
        if (code >= 97 and code <= 122) or (isDigit and word <> "") or (code > 191 and code <> 8211 and code <> 8212 and (code < 65280 or code > 65295))
            word += letter
        else if not isDigit and word <> ""
            found[word] = true
            word = ""
        end if
    end for
    return found
end function

function technicalWords() as object
    known = {}
    for each word in ("forced sdh cc hearing impaired hard of for the default dts hd ma hra master x es dolby digital plus atmos truehd true dd ddp ac ac3 e eac3 aac he pcm lpcm flac opus vorbis mp2 mp3 stereo mono surround ch channel channels kbps kbit kb s khz bit bits srt subrip ass ssa pgs vobsub sup vtt webvtt audio sound track sub subs subtitle subtitles").split(" ")
        known[word] = true
    end for
    return known
end function

' Whether a title says anything that is not said without it. Many are only a language, a mark or a codec.
function tellsMore(said as object, track as object, language as string) as boolean
    code = shortLanguage(track.language)
    known = technicalWords()
    known.append(wordsOf(language))
    own = ownLanguages()[code]
    if own <> invalid then known.append(wordsOf(own))
    for each word in said
        if known[word] = invalid and not (code <> "" and len(word) <= 3 and shortLanguage(word) = code) then return true
    end for
    return false
end function

function hasPart(text as string, part as dynamic) as boolean
    return usableText(part) and instr(1, lcase(text), lcase(part)) > 0
end function

' What the server puts behind the language.
function besideLanguage(track as object, word as string) as boolean
    others = [track.profile, track.codec, "dolby digital", "dolby digital+", "dts", track.channelLayout, track.localizedDefault, track.localizedForced, track.localizedExternal, track.localizedHearingImpaired, "default", "forced", "external", "hearing impaired"]
    if track.channels <> invalid then others.push(track.channels.toStr() + " ch")
    for each other in others
        if usableText(other) and lcase(other) = lcase(word) then return true
    end for
    return false
end function

' In the words of the server. Before version 12 it says it only within the name that it puts together.
function languageOf(track as object) as string
    code = shortLanguage(track.language)
    if code = "" or code = "mul" then return ""
    if usableText(track.localizedLanguage) then return track.localizedLanguage
    own = ownLanguages()[code]
    if not usableText(track.displayTitle)
        if own <> invalid then return own
        return track.language
    end if
    rest = track.displayTitle
    title = ""
    if usableText(track.title) then title = track.title
    if title <> ""
        at = instr(1, rest, title)
        if at > 0 then rest = left(rest, at - 1) + mid(rest, at + len(title))
        if left(rest, 3) = " - " then rest = mid(rest, 4)
    end if
    first = rest.split(" - ")[0].split(";")[0].split(",")[0].trim()
    if title = "" or (first <> "" and not besideLanguage(track, first)) then return first
    if hasPart(title, own) then return own
    return ""
end function

function nameOfTrack(track as object, language as string, anyKnown as boolean, words as object) as string
    title = ""
    if usableText(track.title) then title = track.title.trim()
    said = wordsOf(title)
    saysForced = said["forced"] <> invalid
    saysHearing = said["sdh"] <> invalid or said["cc"] <> invalid or said["hearing"] <> invalid
    if title <> "" and (said.count() = 0 or not tellsMore(said, track, language)) then title = ""
    parts = []
    if language = "" and title = "" and (anyKnown or track.type <> "Audio") then parts.push(words.language_unknown)
    if language <> "" and not hasPart(title, language) then parts.push(language)
    if title <> "" then parts.push(title)
    if track.type = "Audio" and soundLayout(track, words) <> "" then parts.push(lcase(left(soundLayout(track, words), 1)) + mid(soundLayout(track, words), 2))
    isForced = track.isForced = true
    if saysForced then isForced = title = ""
    isForHearing = track.isHearingImpaired = true
    if saysHearing then isForHearing = title = ""
    if isForced then parts.push(words.track_forced)
    if isForHearing then parts.push(words.track_hard_of_hearing)
    name = parts.join(", ")
    if name = "" then name = words.language_unknown
    return ucase(left(name, 1)) + mid(name, 2)
end function

' All sounds or all subtitles of a file, in the order of the menus. Those that would be called the same are numbered.
function namedTracks(source as object, kind as string, words as object, languages = [] as object) as object
    tracks = ownFirst(tracksOf(source, kind), languages)
    anyKnown = false
    for each track in tracks
        if languageOf(track) <> "" then anyKnown = true
    end for
    named = []
    places = {}
    for each track in tracks
        entry = {index:track.index, name:nameOfTrack(track, languageOf(track), anyKnown, words), track:track}
        key = lcase(entry.name)
        if places[key] = invalid then places[key] = []
        places[key].push(entry)
        named.push(entry)
    end for
    for each key in places
        if places[key].count() > 1
            for i = 0 to places[key].count() - 1
                places[key][i].twin = true
                if i > 0 then places[key][i].name += " (" + (i + 1).toStr() + ")"
            end for
        end if
    end for
    return named
end function
