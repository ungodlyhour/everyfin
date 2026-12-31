function homeTitle(card as object, kind as string, play as boolean) as string
    if not play and kind = "latest_in" and card.seriesId <> invalid then return card.seriesId
    return card.id
end function

function seriesTitle(card as dynamic) as boolean
    return validCard(card) and (card.type = "Series" or card.type = "Season")
end function

' The server leaves out what it does not have, unless the person wants to see that. It can only be looked at.
function episodesOf(answer as dynamic, series as string, withMissing = false as boolean) as object
    result = []
    for each episode in itemsOf(answer)
        if validCard(episode) and episode.type = "Episode" and (withMissing or playable(episode)) and (episode.seriesId = invalid or episode.seriesId = series)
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
        if unwatched and playable(episode) and (not isMap(episode.userData) or episode.userData.played <> true) then return i
    end for
    return 0
end function

function firstPlayable(episodes as object) as dynamic
    for each episode in episodes
        if playable(episode) then return episode
    end for
    return invalid
end function

' Why there is nothing to watch.
function absence(episode as object, words as object) as string
    if isToCome(episode) then return words.airs_on.replace("{date}",releaseDate(episode.premiereDate,words))
    return words.not_on_server
end function

' What stands beside its picture on the page of its season.
function episodeWords(episode as object, words as object) as object
    entry = {name:episode.name,detail:"",length:"",story:episode.overview}
    if episode.indexNumber <> invalid then entry.name = episode.indexNumber.toStr()+". "+episode.name
    if not playable(episode)
        entry.detail = absence(episode,words)
        return entry
    end if
    facts = []
    if episode.runTimeTicks <> invalid then facts.push(durationText(episode.runTimeTicks,words))
    if usableText(episode.premiereDate) then facts.push(releaseDate(episode.premiereDate,words))
    if episode.communityRating <> invalid and episode.communityRating > 0 then facts.push(words.rating.replace("{rating}",ratingText(episode.communityRating,words)))
    entry.detail = facts.join(" · ")
    return entry
end function

function episodeCaption(item as object, words as object) as string
    if not playable(item)
        facts = [absence(item,words)]
        if seasonPart(item) <> "" then facts.unshift(seasonPart(item))
        return facts.join(" · ")
    end if
    text = seasonPart(item)
    if item.runTimeTicks <> invalid then text += " · " + durationText(item.runTimeTicks, words)
    return text
end function

sub advanceSeries(page as object, item as object, finished as boolean)
    if page.episodes = invalid then return
    episodes = page.episodes.items
    index = episodeIndex(episodes, item)
    if index >= episodes.count() or episodes[index].id <> item.id then return
    following = index + 1
    while following < episodes.count() and not playable(episodes[following])
        following++
    end while
    if finished and following < episodes.count() then index = following
    if page.before = invalid or page.before.id <> item.id then page.before = {id:item.id, target:page.target, column:page.episodes.column}
    page.episodes.column = index
    page.target = episodes[index]
end sub

' Play on a series stands for what it stood for before this episode.
sub takeSeriesBack(page as object, item as object)
    if page.before = invalid or page.before.id <> item.id then return
    page.target = page.before.target
    if page.target <> invalid and page.target.id = item.id then page.target = item
    page.episodes.column = page.before.column
    page.before = invalid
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
