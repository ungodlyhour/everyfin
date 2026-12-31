' What has a menu of its own when OK is held on its card.
function hasCardMenu(card as dynamic) as boolean
    if not validCard(card) or card.folder = true then return false
    if card.type = "Program" then return programmeCell(card) <> invalid
    if card.type = "TvChannel" or card.type = "SeriesTimer" then return true
    if playable(card) or not onServer(card) or holdsTitles(card) then return true
    return card.type = "Audio" or card.type = "Genre" or card.type = "Studio" or card.type = "Person"
end function

function holdsTitles(card as object) as boolean
    return seriesTitle(card) or collectionPage(card) or entryList(card) or recordPage(card) or card.type = "MusicGenre"
end function

function isMusical(card as object) as boolean
    return card.type = "Audio" or recordPage(card) or card.type = "MusicGenre" or (entryList(card) and heardList(card))
end function

' What can be done with a title wherever it is shown, as itemActions in the client. The facts say what the page around it is
' about, what only the list it is in can do, whether a song plays, whether it is on Home, what the plugin can do, and for what is
' on TV the time and whether this person may record.
function cardChoices(item as object, facts as object, words as object) as object
    if item.type = "Program" then return showingChoices(programmeCell(item),facts.now,facts.records and item.brief <> true,words)
    if item.type = "TvChannel" then return stationChoices(item,words)
    if item.type = "SeriesTimer" then return ruleChoices(words)
    isElsewhere = item.id <> facts.page
    choices = []
    if isElsewhere then choices.append(startChoices(item,facts,words))
    choices.append(itemsOf(facts.special))
    if isElsewhere
        if item.type <> "Audio" then choices.push({act:"open",name:words.open_details,icon:"info"})
        if playable(item) or seriesTitle(item) or collectionPage(item) then choices.push(watchedChoice(item,words))
        choices.push(likedChoice(item,words))
    end if
    if canPin(item)
        pin = {act:"pin",name:words.home_pin,icon:"home"}
        if facts.pinned then pin.name = words.home_unpin
        choices.push(pin)
    end if
    choices.append(watchingChoices(item,facts,words))
    choices.append(joinChoices(item,facts.collects,words))
    choices.append(linkChoices(item,facts.page,words))
    if itemsOf(item.mediaSources).count() > 0
        choices.push({act:"file",name:words.media_info,icon:"info"})
        if facts.subtitles = true and searchesSubtitles(item) then choices.push({act:"findSubtitles",name:words.search_subtitles,icon:"subtitles"})
    end if
    if facts.administers and fileChoices(fileOf(item),words).count() > 0 then choices.push({act:"files",name:words.delete_subtitles,icon:"subtitles"})
    if facts.administers and item.growing <> true then choices.push({act:"refresh",name:words.refresh,icon:"refresh"})
    if item.canDelete = true then choices.push({act:"delete",name:words.delete,icon:"delete"})
    return choices
end function

function startChoices(item as object, facts as object, words as object) as object
    if playable(item)
        if resumeAt(item) = 0 then return [{act:"play",name:words.play,icon:"play"}]
        return [{act:"play",name:words.resume_now,icon:"play"},{act:"restart",name:words.play_from_start,icon:"replay"}]
    end if
    if item.type = "Audio"
        choices = [{entry:"play",name:words.play,icon:"play"}]
        choices.append(queueChoices(facts.playing,words))
        choices.push({entry:"mix",name:words.instant_mix,icon:"mix"})
        return choices
    end if
    if not holdsTitles(item) and subjectQuery(item) = "" then return []
    choices = [{act:"play",name:words.play,icon:"play"},{act:"shuffle",name:words.shuffle,icon:"shuffle"}]
    if isMusical(item)
        choices.append(queueChoices(facts.playing,words))
        choices.push({entry:"mix",name:words.instant_mix,icon:"mix"})
    end if
    return choices
end function

function watchedChoice(item as object, words as object) as object
    if isMap(item.userData) and item.userData.played = true then return {act:"watched",name:words.mark_unwatched,icon:"watched"}
    return {act:"watched",name:words.mark_watched,icon:"check"}
end function

function likedChoice(item as object, words as object) as object
    if isMap(item.userData) and item.userData.isFavorite = true then return {act:"favorite",name:words.favorite_remove,icon:"favorite"}
    return {act:"favorite",name:words.favorite_add,icon:"favoriteBorder"}
end function

' With the plugin the place is kept. Without it, only forgetting the place takes a title out of the row.
function watchingChoices(item as object, facts as object, words as object) as object
    if not playable(item) and item.type <> "Series" then return []
    if facts.keepsPlaces and (resumeAt(item) > 0 or facts.isWatching)
        series = {act:"drop",id:item.id,name:words.remove_series_from_continue,detail:words.remove_series_from_continue_detail,icon:"close"}
        if item.type = "Series" then return [series]
        choices = [{act:"drop",id:item.id,name:words.remove_from_continue,icon:"close"}]
        if item.type <> "Episode" or not usableText(item.seriesId) then return choices
        series.id = item.seriesId
        choices.push(series)
        return choices
    end if
    if not playable(item) or resumeAt(item) = 0 then return []
    return [{act:"forget",id:item.id,name:words.remove_from_continue,detail:words.remove_from_continue_detail,icon:"close"}]
end function

' The lists somebody can put it in. Changing collections takes a right of its own.
function joinChoices(item as object, collects as boolean, words as object) as object
    choices = []
    if item.growing <> true and (playable(item) or holdsTitles(item) or item.type = "Audio") then choices.push({act:"join",kind:"Playlist",name:words.add_to_playlist,icon:"playlistAdd"})
    if collects and item.growing <> true and (playable(item) or seriesTitle(item) or collectionPage(item) or recordPage(item)) then choices.push({act:"join",kind:"BoxSet",name:words.add_to_collection,icon:"collection"})
    return choices
end function

' A new one, then those that are there.
function listChoices(lists as object, kind as string, words as object) as object
    name = words.new_playlist
    if kind = "BoxSet" then name = words.new_collection
    choices = [{act:"list",kind:kind,name:name,icon:"add"}]
    for each list in lists
        if list.open then choices.push({act:"list",kind:kind,id:list.id,name:list.name})
    end for
    return choices
end function

' The way to whatever it is part of.
function linkChoices(item as object, page as string, words as object) as object
    choices = []
    if usableText(item.seriesId) and item.seriesId <> page then choices.push({act:"open",id:item.seriesId,name:words.go_to_series,icon:"series"})
    if item.type <> "Season" and usableText(item.seasonId) and item.seasonId <> page then choices.push({act:"open",id:item.seasonId,name:words.go_to_season,icon:"folder"})
    if item.type = "Audio" and usableText(item.albumId) and item.albumId <> page then choices.push({act:"open",id:item.albumId,name:words.go_to_album,icon:"album"})
    if item.type = "Audio" or item.type = "MusicAlbum" then choices.append(artistChoices(item,page,words))
    return choices
end function

function inWatching(rows as object, id as string) as boolean
    for each row in rows
        if row.kind = "continue_watching" or row.kind = "next_up"
            for each card in row.items
                if card.id = id or card.seriesId = id then return true
            end for
        end if
    end for
    return false
end function

' The rows once a title, or a whole series, was taken out of what somebody is watching.
function withoutWatching(rows as object, id as string) as object
    kept = []
    for each row in rows
        if row.kind <> "continue_watching" and row.kind <> "next_up"
            kept.push(row)
            continue for
        end if
        copy = {}
        copy.append(row)
        copy.items = []
        for each card in row.items
            if card.id <> id and card.seriesId <> id then copy.items.push(card)
        end for
        if copy.items.count() > 0 then kept.push(copy)
    end for
    return kept
end function

' Why the server did not do something, as explainFailure in the client.
function failureWords(status as integer, words as object) as string
    if status = 401 or status = 403 then return words.error_not_allowed
    if isAway(status) then return words.error_server_unreachable
    return words.error_unexpected
end function

' The same for a whole page: describeError in load_view.dart. Nobody expected what is not named there.
function loadWords(status as integer, words as object) as string
    if status = 403 then return words.error_server_forbids
    if isOdd(status) then return words.error_unexpected
    return words.error_server_unreachable
end function

function isOdd(status as integer) as boolean
    return not isAway(status) and status <> 403
end function

' Whether a page that asked again hears nothing else than before.
function isStillAway(before as dynamic, status as dynamic) as boolean
    return before <> invalid and status <> invalid and isAway(before) and isAway(status)
end function

' Whether the server could not be reached. What stands in front of it answers with the last ones while it starts or is down.
function isAway(status as integer) as boolean
    return status <= 0 or status > 501
end function

function wholeName(item as object) as string
    names = []
    if usableText(item.seriesName) then names.push(item.seriesName)
    if item.type = "Episode" and seasonPart(item) <> "" then names.push(seasonPart(item))
    names.push(item.name)
    return names.join(" · ")
end function

function lossWords(item as object, words as object) as string
    if item.type = "Playlist" or item.type = "BoxSet" then return words.delete_detail_list
    if seriesTitle(item)
        count = item.recursiveItemCount
        if count = invalid then count = item.childCount
        if count = invalid then count = 0
        return countText(count,words.delete_detail_episodes_one,words.delete_detail_episodes_other)
    end if
    if item.isFolder = true then return words.delete_detail_folder
    return countText(intAtLeast(itemsOf(item.mediaSources).count(),1),words.delete_detail_versions_one,words.delete_detail_versions_other)
end function

function refreshChoices(words as object) as object
    full = "metadataRefreshMode=FullRefresh&imageRefreshMode=FullRefresh"
    return [
        {act:"refreshing",name:words.refresh_new_files,how:"metadataRefreshMode=Default&imageRefreshMode=Default&replaceAllMetadata=false&replaceAllImages=false"}
        {act:"refreshing",name:words.refresh_missing,how:full + "&replaceAllMetadata=false&replaceAllImages=false"}
        {act:"refreshing",name:words.refresh_replace_text,how:full + "&replaceAllMetadata=true&replaceAllImages=false"}
        {act:"refreshing",name:words.refresh_replace_all,how:full + "&replaceAllMetadata=true&replaceAllImages=true"}
    ]
end function

' Takes a title and everything of it out of the rows, and rows that are empty then.
sub dropCards(rows as object, id as string)
    for i = rows.count() - 1 to 0 step -1
        items = rows[i].items
        if items = invalid or items.count() = 0 then continue for
        for j = items.count() - 1 to 0 step -1
            if items[j].id = id or items[j].seriesId = id or items[j].seasonId = id then items.delete(j)
        end for
        if items.count() = 0
            rows.delete(i)
        else if rows[i].column <> invalid
            rows[i].column = lesser(rows[i].column,items.count() - 1)
        end if
    end for
end sub
