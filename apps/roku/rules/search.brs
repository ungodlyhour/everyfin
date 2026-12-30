function searchKeyValue(keys as object) as string
    if keys.pad
        if keys.row = 3 then return ["turn","0","erase"][keys.col]
        return (keys.row * 3 + keys.col + 1).toStr()
    end if
    if keys.row = 6 then return ["turn"," ","erase"][keys.col]
    return mid("abcdefghijklmnopqrstuvwxyz1234567890",1 + keys.row * 6 + keys.col,1)
end function

function keyColumns(keys as object) as integer
    if keys.pad or keys.row = 6 then return 3
    return 6
end function

sub moveSearchKey(keys as object, key as string)
    last = 6
    if keys.pad then last = 3
    cols = keyColumns(keys)
    if key = "left" and keys.col > 0 then keys.col--
    if key = "right" and keys.col + 1 < cols then keys.col++
    if key = "down" and keys.row < last then keys.row++
    if key = "up" and keys.row > 0 then keys.row--
    if cols < keyColumns(keys) then keys.col *= 2
    if cols > keyColumns(keys) then keys.col = int(keys.col / 2)
end sub

function canHint(data as dynamic) as boolean
    if not isMap(data) or not isMap(data.policy) then return false
    p = data.policy
    if p.enableAllFolders <> true or p.maxParentalRating <> invalid then return false
    return itemsOf(p.blockUnratedItems).count() = 0 and itemsOf(p.blockedTags).count() = 0 and itemsOf(p.allowedTags).count() = 0
end function

function searchHistory(previous as dynamic, term as string) as object
    term = term.trim()
    kept = []
    if term <> "" then kept.push(term)
    for each old in itemsOf(previous)
        if lcase(old) <> lcase(term) then kept.push(old)
        if kept.count() = 10 then exit for
    end for
    return kept
end function

function searchKinds(scope as dynamic, empty as boolean) as object
    if empty then return ["suggestions"]
    if scope = invalid then return ["Movie","Series","Episode","Person","Studio","Playlist","MusicArtist","MusicAlbum","Audio","Program","TvChannel","BoxSet"]
    if scope.series then return ["Series","Episode"]
    return ["Movie"]
end function

function searchPath(kind as string, scope as dynamic, user as string, start = 0 as integer, favorites = false as boolean) as string
    path = "/Items?recursive=true"
    limit = 40
    if kind = "suggestions" or kind = "numbers"
        types = "Movie,Series"
        if scope <> invalid
            types = "Movie"
            if scope.series then types = "Series"
        end if
        path += "&includeItemTypes=" + types
        if kind = "suggestions"
            if scope = invalid then path += ",MusicArtist"
            limit = 20
            path += "&sortBy=IsFavoriteOrLiked,Random&sortOrder=Descending,Ascending"
        else
            limit = 150
            path += "&collapseBoxSetItems=false&sortBy=PlayCount,SortName&sortOrder=Descending,Ascending&startIndex=" + start.toStr()
        end if
    else if kind = "Program"
        limit = 200
        path += "&includeItemTypes=LiveTvProgram&fields=ChannelInfo,Overview"
    else if kind = "TvChannel"
        path += "&includeItemTypes=LiveTvChannel"
    else if kind = "MusicArtist"
        path = "/Artists?recursive=true"
    else if kind = "Person"
        path = "/Persons?recursive=true"
    else if kind = "Studio"
        path = "/Studios?recursive=true"
    else
        path += "&includeItemTypes=" + kind
    end if
    if favorites
        path += "&isFavorite=true&collapseBoxSetItems=false&sortBy=SortName"
        limit = 20
    end if
    if scope <> invalid then path += "&parentId=" + scope.id
    path += "&userId=" + user + "&limit=" + limit.toStr() + "&enableTotalRecordCount=false&enableImageTypes=Primary,Thumb,Backdrop&imageTypeLimit=1"
    if not favorites and kind <> "suggestions" and kind <> "numbers" then path += "&searchTerm="
    return path
end function

function firstShowings(items as object, now as integer) as object
    result = []
    slots = {}
    starts = {}
    stamp = CreateObject("roDateTime")
    for each item in items
        if not validCard(item) or not hasAirtime(item) then continue for
        stamp.fromISO8601String(item.endDate)
        if stamp.asSeconds() <= now then continue for
        stamp.fromISO8601String(item.startDate)
        at = stamp.asSeconds()
        if at <= 0 then continue for
        if slots[item.name] = invalid
            if result.count() = 40 then continue for
            slots[item.name] = result.count()
        else if starts[item.name] <= at
            continue for
        end if
        starts[item.name] = at
        result[slots[item.name]] = item
    end for
    return result
end function

function resultRows(parts as object, term as string, words as object, now as integer) as object
    names = {suggestions:words.suggestions, Movie:words.films, Series:words.series, Season:words.seasons, Episode:words.episodes, Person:words.people, Studio:words.studios, Program:words.programmes}
    names.append({MusicArtist:words.artists,MusicAlbum:words.albums,Audio:words.songs,Playlist:words.playlists,BoxSet:words.collections,TvChannel:words.channels})
    rows = []
    best = []
    seen = {}
    term = lcase(term.trim())
    for each part in parts
        shape = "poster"
        if part.kind = "MusicAlbum" or part.kind = "Audio" or part.kind = "Playlist" or part.kind = "TvChannel" then shape = "square"
        if part.kind = "MusicArtist" then shape = "round"
        if part.kind = "Episode" or part.kind = "Program" or part.kind = "Studio" then shape = "wide"
        cards = []
        source = itemsOf(part)
        if part.kind = "Program" then source = firstShowings(source,now)
        for each item in source
            if not validCard(item) or seen[item.id] = true then continue for
            if part.kind = "suggestions"
                if item.type <> "Movie" and item.type <> "Series" and item.type <> "MusicArtist" then continue for
            else if part.kind = "numbers"
                if not libraryTitle(item) then continue for
            else if item.type <> part.kind
                continue for
            end if
            seen[item.id] = true
            if item.type = "Person" or item.type = "MusicArtist"
                item.caption = ""
                if isMap(item.imageTags) then item.primary = item.imageTags.primary
            end if
            if item.type = "Studio" then item.query = "studioIds=" + item.id
            if part.kind = "numbers" or (term <> "" and (item.type = "Movie" or item.type = "Series" or item.type = "MusicArtist") and instr(1," " + lcase(item.name)," " + term) > 0)
                best.push(item)
            else
                cards.push(item)
            end if
        end for
        if cards.count() > 0 then rows.push(titleRow(part.kind,names[part.kind],shape,cards))
    end for
    if best.count() > 0 then rows.unshift(titleRow("best",words.best_matches,"poster",best))
    return rows
end function

function nextLetters(rows as object, term as string) as string
    if term = "" or rows.count() = 0 or rows[0].kind <> "best" then return ""
    letters = ""
    for each item in rows[0].items
        if item.following <> invalid
            letters += item.following
            continue for
        end if
        name = " " + lcase(item.name)
        at = instr(1,name," " + lcase(term))
        if at > 0 then letters += mid(name,at + 1 + len(term),1)
    end for
    return letters
end function

function searchGroupPath(item as object, user as string) as string
    suffix = "&userId=" + user + "&limit=50&enableTotalRecordCount=false"
    if item.type = "Playlist" then return "/Playlists/" + item.id + "/Items?" + mid(suffix,2)
    if item.type = "TvChannel" then return "/LiveTv/Programs?channelIds=" + item.id + "&hasAired=false&sortBy=StartDate&fields=Overview" + suffix
    if item.type = "MusicArtist" then return "/Items?artistIds=" + item.id + "&recursive=true&includeItemTypes=Audio" + suffix
    if item.type = "MusicAlbum" then return "/Items?parentId=" + item.id + "&sortBy=ParentIndexNumber,IndexNumber&includeItemTypes=Audio" + suffix
    if item.type = "BoxSet" then return "/Items?parentId=" + item.id + suffix
    return ""
end function

function songStream(server as string, id as string, device as string, rate = "320000" as string) as string
    return server + "/Audio/" + id + "/stream.mp3?deviceId=" + device + "&audioCodec=mp3&maxAudioChannels=2&audioBitRate=" + rate
end function

' Jellyfin already returns each group in play count order.
function rankedNumbers(hits as object) as object
    groups = [[],[],[],[],[]]
    for each hit in hits
        rank = 4
        if hit.prefix then rank = 2
        if resumeAt(hit) > 0 then rank--
        if hit.exact then rank = 0
        groups[rank].push(hit)
    end for
    result = []
    for each group in groups
        result.append(group)
    end for
    return result
end function

function dialWords(hits as object) as object
    choices = []
    seen = {}
    for each hit in hits
        if seen[hit.word] <> true
            choices.push(hit.word)
            seen[hit.word] = true
        end if
        if choices.count() = 5 then exit for
    end for
    if choices.count() < 2 then return []
    return choices
end function

sub collectSearch(f as object, words as object, now as integer)
    f.rows = resultRows(f.parts,f.reading,words,now)
    f.parts = []
    f.numbers = invalid
    f.selected = 0
    if f.focus <> "history" then f.recent = 0
    f.loaded = true
end sub
