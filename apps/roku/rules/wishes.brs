' The languages somebody wants to hear and read: packages/core/lib/src/playback/language_wishes.dart. The best one comes first.
' There are none for whoever has no preference, or wants the one a film was made in, which only the server knows. The others
' are for when the first is missing.
function languageWishes(first as dynamic, others = [] as object) as object
    code = shortLanguage(first)
    if code = "" or first = "OriginalLanguage" then return []
    codes = [code]
    for each other in others
        code = shortLanguage(other)
        if code <> "" and wishPlace(codes,code) < 0 then codes.push(code)
    end for
    return codes
end function

function wishPlace(codes as object, code as string) as integer
    for i = 0 to codes.count()-1
        if codes[i] = code then return i
    end for
    return -1
end function

' What the profile on the server says about sounds and subtitles, and whether the next episode starts by itself.
function trackWishes(configuration = invalid as dynamic, who = invalid as dynamic) as object
    wishes = {audio:{isKept:true, languages:[]}, subtitles:{isKept:true, languages:[], mode:"Default"}, goesOn:true}
    if not isMap(configuration) then return wishes
    wishes.goesOn = configuration.enableNextEpisodeAutoPlay <> false
    wishes.audio.isKept = configuration.rememberAudioSelections <> false
    wishes.subtitles.isKept = configuration.rememberSubtitleSelections <> false
    wishes.audio.languages = languageWishes(configuration.audioLanguagePreference,otherLanguages(who,"audio"))
    wishes.subtitles.languages = languageWishes(configuration.subtitleLanguagePreference,otherLanguages(who,"subtitle"))
    if usableText(configuration.subtitleMode) then wishes.subtitles.mode = configuration.subtitleMode
    return wishes
end function

function otherLanguages(who as dynamic, kind as string) as object
    codes = []
    for each number in ["2","3","4"]
        codes.push(setting(who,kind+"_language_"+number))
    end for
    return codes
end function

function streamsOf(source as object, kind as string) as object
    streams = []
    for each stream in itemsOf(source.mediaStreams)
        if isMap(stream) and stream.type = kind and stream.index <> invalid then streams.push(stream)
    end for
    return streams
end function

' Somebody talking over the film, or only a part of its sound, as far as names tell.
function isTheFilm(track as object) as boolean
    others = CreateObject("roRegex","comm?ent|komment|descri|deskri|beschrij|beschreib|hörfilm|narrat|blind|isolated|karaoke|\b(?:ad|dvs|score)\b","i")
    for each name in [track.title,track.comment]
        if usableText(name) and others.isMatch(name) then return false
    end for
    return true
end function

' Nothing for those that do not say.
function inLanguage(tracks as object, code as string) as object
    found = []
    for each track in tracks
        if shortLanguage(track.language) = code then found.push(track)
    end for
    return found
end function

' For the server a file beside the video counts more than what is marked as the one to start with.
function marksOf(track as object) as integer
    marks = 0
    if track.isExternal = true then marks += 2
    if track.isDefault = true then marks++
    return marks
end function

' Of the same language, those that show or say everything come first.
function heaviestTrack(tracks as object) as dynamic
    best = invalid
    most = -1
    for each track in tracks
        weight = marksOf(track)*2
        if track.isForced <> true then weight++
        if weight > most
            best = track
            most = weight
        end if
    end for
    return best
end function

function wishedTrack(tracks as object, codes as object) as dynamic
    for each code in codes
        best = heaviestTrack(inLanguage(tracks,code))
        if best <> invalid then return best
    end for
    return invalid
end function

' The sound to start with where the first language is missing. Invalid when it is not, or when none of the others is there either:
' then the server knows best.
function wishedSound(source as object, codes as object) as dynamic
    tracks = streamsOf(source,"Audio")
    if codes.count() = 0 or inLanguage(tracks,codes[0]).count() > 0 then return invalid
    films = []
    for each track in tracks
        if isTheFilm(track) then films.push(track)
    end for
    best = wishedTrack(films,codes)
    if best = invalid then best = wishedTrack(tracks,codes)
    if best = invalid then return invalid
    return best.index
end function

function languageAt(tracks as object, index as dynamic) as string
    for each track in tracks
        if index <> invalid and track.index = index then return shortLanguage(track.language)
    end for
    return ""
end function

function onlyForced(tracks as object, forced as boolean) as object
    found = []
    for each track in tracks
        if (track.isForced = true) = forced then found.push(track)
    end for
    return found
end function

' The same for subtitles: what the server would turn on by its own rules if it knew all of the languages, and which sound is heard.
' -1 stands for none, and invalid for what the server chose.
function wishedSubtitle(source as object, codes as object, mode as string, heard as dynamic) as dynamic
    tracks = streamsOf(source,"Subtitle")
    sounds = streamsOf(source,"Audio")
    tongue = languageAt(sounds,heard)
    if codes.count() = 0 or (tongue = languageAt(sounds,source.defaultAudioStreamIndex) and languageAt(tracks,source.defaultSubtitleStreamIndex) = codes[0]) then return invalid
    best = invalid
    if mode = "Always"
        best = wishedTrack(onlyForced(tracks,false),codes)
        if best = invalid then best = forcedTrack(tracks,codes)
    else if mode = "OnlyForced"
        best = forcedTrack(tracks,codes)
    else if mode = "Smart"
        ' Nobody reads a language they want less than the one they hear.
        spokenAt = -1
        if tongue <> "" then spokenAt = wishPlace(codes,tongue)
        wanted = []
        for i = 0 to codes.count()-1
            if i = spokenAt then exit for
            wanted.push(codes[i])
        end for
        best = wishedTrack(tracks,wanted)
        if best = invalid and spokenAt >= 0 then best = forcedTrack(tracks,codes)
    else if mode <> "None"
        ' Those that come first because of what the file says about them, whatever their language.
        most = 0
        for each track in tracks
            if marksOf(track) > most then most = marksOf(track)
        end for
        marked = []
        for each track in tracks
            if marksOf(track) = most and (most > 0 or track.isForced = true) then marked.push(track)
        end for
        best = wishedTrack(marked,codes)
        if best = invalid then return invalid
    end if
    if best = invalid then return -1
    return best.index
end function

' Signs and words of another language, for somebody who understands the rest.
function forcedTrack(tracks as object, codes as object) as dynamic
    forced = onlyForced(tracks,true)
    best = wishedTrack(forced,codes)
    if best <> invalid then return best
    return heaviestTrack(inLanguage(forced,""))
end function

' What to start with where nobody chose anything. What was chosen for this video before is kept by the server.
sub wishTracks(picked as object, item as object, source as object, wishes as object)
    seen = isMap(item.userData) and usableText(item.userData.lastPlayedDate)
    if picked.audio = invalid and not (wishes.audio.isKept and seen)
        sound = wishedSound(source,wishes.audio.languages)
        if sound <> invalid then picked.audio = sound
    end if
    others = wishes.audio.languages.count() > 1 or wishes.subtitles.languages.count() > 1
    if picked.subtitle = invalid and others and not (wishes.subtitles.isKept and seen)
        heard = picked.audio
        if heard = invalid then heard = source.defaultAudioStreamIndex
        shown = wishedSubtitle(source,wishes.subtitles.languages,wishes.subtitles.mode,heard)
        if shown <> invalid then picked.subtitle = shown
    end if
end sub
