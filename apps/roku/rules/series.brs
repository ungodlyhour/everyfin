function homeTitle(card as object, kind as string, play as boolean) as string
    if not play and kind = "latest_in" and card.seriesId <> invalid then return card.seriesId
    return card.id
end function

function seriesTitle(card as dynamic) as boolean
    return validCard(card) and (card.type = "Series" or card.type = "Season")
end function

function episodesOf(answer as dynamic, series as string) as object
    result = []
    for each episode in itemsOf(answer)
        if playable(episode) and episode.type = "Episode" and episode.isMissing <> true and (episode.seriesId = invalid or episode.seriesId = series)
            result.push(episode)
        end if
    end for
    return result
end function

function seasonIndex(seasons as object, nextUp as dynamic) as integer
    first = 0
    for i = 0 to seasons.count() - 1
        season = seasons[i]
        if nextUp <> invalid
            if nextUp.seasonId = season.id then return i
            if nextUp.seasonId = invalid and nextUp.parentIndexNumber <> invalid and nextUp.parentIndexNumber = season.indexNumber then return i
        end if
        if seasons[first].indexNumber = 0 and season.indexNumber <> 0 then first = i
    end for
    return first
end function

function episodeIndex(episodes as object, target as dynamic, unwatched = false as boolean) as integer
    for i = 0 to episodes.count() - 1
        episode = episodes[i]
        if target <> invalid and target.id = episode.id then return i
        if unwatched and (not isMap(episode.userData) or episode.userData.played <> true) then return i
    end for
    return 0
end function

function episodeCaption(item as object, words as object) as string
    text = seasonPart(item)
    if item.runTimeTicks <> invalid then text += " · " + durationText(item.runTimeTicks, words)
    return text
end function

sub advanceSeries(page as object, item as object, finished as boolean)
    if page.episodes = invalid then return
    episodes = page.episodes.items
    index = episodeIndex(episodes, item)
    if index >= episodes.count() or episodes[index].id <> item.id then return
    if finished and index + 1 < episodes.count() then index++
    page.episodes.column = index
    page.target = episodes[index]
end sub

function shufflePath(series as string, user as string, season = invalid as dynamic) as string
    path = "/Shows/" + series + "/Episodes?userId=" + user + "&isMissing=false"
    if season <> invalid then return path + "&seasonId=" + season + "&sortBy=Random&limit=300"
    return path + "&sortBy=Random&limit=100"
end function

sub markEpisodes(page as object, item as object)
    if page.episodes = invalid then return
    for i = 0 to page.episodes.items.count() - 1
        episode = editableTitle(page.episodes.items[i])
        applyMark(episode, {key:"watched", value:item.userData.played})
        page.episodes.items[i] = episode
    end for
    if page.target <> invalid and (item.type = "Series" or item.id = page.target.seasonId)
        page.target = editableTitle(page.target)
        applyMark(page.target, {key:"watched", value:item.userData.played})
    end if
end sub
