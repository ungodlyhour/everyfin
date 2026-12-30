' The rows of a library: what to watch next, what is expected and its genres.
function shelfPath(path as string, view as object, user as string, limit as integer) as string
    joint = "?"
    if instr(1,path,"?") > 0 then joint = "&"
    return path+joint+"userId="+user+"&parentId="+view.id+"&limit="+limit.toStr()+"&enableTotalRecordCount=false&enableImageTypes=Primary,Thumb,Backdrop&imageTypeLimit=1"
end function

function holdings(view as object) as string
    if view.collection = "movies" then return "Movie"
    if view.collection = "tvshows" then return "Series"
    return "BoxSet"
end function

function rowParts(key as string, view as object, user as string, words as object) as object
    if key = "genres" then return [{kind:"genres",path:shelfPath("/Genres?includeItemTypes="+holdings(view),view,user,500)}]
    if key = "upcoming" then return [{kind:"upcoming",path:shelfPath("/Shows/Upcoming",view,user,100)}]
    if view.collection = "music"
        parts = []
        titles = [words.sort_added,words.sort_heard,words.sort_most_heard,words.favorite_artists,words.favorite_albums,words.favorite_songs]
        paths = musicQueries(view.id,user)
        for i = 0 to paths.count()-1
            shape = "square"
            if i = 3 then shape = "round"
            parts.push({kind:"music",title:titles[i],shape:shape,path:paths[i]})
        end for
        return parts
    end if
    kinds = ""
    if view.collection = "movies" then kinds = "&includeItemTypes=Movie"
    if view.collection = "tvshows" then kinds = "&includeItemTypes=Episode"
    parts = [{kind:"continue_watching",title:words.continue_watching,shape:"wide",path:shelfPath("/UserItems/Resume?mediaTypes=Video"+kinds,view,user,20)}]
    if view.collection <> "movies" then parts.push({kind:"next_up",title:words.next_up,shape:"wide",path:shelfPath("/Shows/NextUp?enableResumable=false",view,user,24)})
    latest = "/Items/Latest"
    if kinds <> "" then latest += "?"+mid(kinds,2)
    parts.push({kind:"latest_in",title:words.latest_in.replace("{library}",view.name),shape:"poster",path:shelfPath(latest,view,user,20)})
    if view.collection = "movies" then parts.push({kind:"advice",path:"/Movies/Recommendations?userId="+user+"&parentId="+view.id+"&categoryLimit=6&itemLimit=20"})
    if view.collection = "tvshows" then parts.push({kind:"watched",path:shelfPath("/Items?recursive=true&includeItemTypes=Episode&filters=IsPlayed&sortBy=DatePlayed&sortOrder=Descending",view,user,200)})
    return parts
end function

' Films like those that someone watched or liked. The server makes these.
function adviceRows(data as dynamic, words as object) as object
    rows = []
    for each advice in itemsOf(data)
        if not isMap(advice) then continue for
        name = ""
        if usableText(advice.baselineItemName) then name = advice.baselineItemName
        kind = ""
        if usableText(advice.recommendationType) then kind = advice.recommendationType
        title = words.because_watched.replace("{name}",name)
        if kind = "SimilarToLikedItem" then title = words.because_liked.replace("{name}",name)
        if instr(1,kind,"Director") > 0 then title = words.directed_by.replace("{names}",name)
        if instr(1,kind,"Actor") > 0 then title = words.starring.replace("{name}",name)
        cards = []
        for each item in itemsOf(advice.items)
            if validCard(item) then cards.push(item)
        end for
        rows.push(titleRow("advice",title,"poster",cards))
    end for
    return rows
end function

' The three series watched last, each of which has others like it.
function lastSeries(data as dynamic) as object
    result = {last:[],known:{}}
    for each episode in itemsOf(data)
        if not isMap(episode) or not usableText(episode.seriesId) or result.known.doesExist(episode.seriesId) then continue for
        result.known[episode.seriesId] = true
        name = ""
        if usableText(episode.seriesName) then name = episode.seriesName
        if result.last.count() < 3 then result.last.push({id:episode.seriesId,name:name})
    end for
    return result
end function

' Without what someone has seen or started, and what an earlier row has. A row of fewer than three is no help.
function siftRows(rows as object, known as object) as object
    sifted = []
    seen = {}
    seen.append(known)
    for each row in rows
        fresh = []
        for each item in row.items
            data = item.userData
            if not isMap(data) then data = {}
            started = data.playbackPositionTicks <> invalid and data.playbackPositionTicks > 0
            if data.played <> true and not started and not seen.doesExist(item.id) then fresh.push(item)
        end for
        if fresh.count() < 3 then continue for
        for each item in fresh
            seen[item.id] = true
        end for
        row.items = fresh
        sifted.push(row)
    end for
    return sifted
end function

' Each genre has a few titles picked at random, asked for once its row is near, behind the way to all of them.
function genreRows(data as dynamic, view as object, user as string, words as object) as object
    rows = []
    for each genre in itemsOf(data)
        if not validCard(genre) then continue for
        row = titleRow("genre",genre.name,"poster",[{id:"all-"+genre.id,name:words.show_all,type:"All",genre:{id:genre.id,name:genre.name}}])
        row.path = shelfPath("/Items?recursive=true&collapseBoxSetItems=false&includeItemTypes="+holdings(view)+"&genreIds="+genre.id+"&sortBy=Random",view,user,12)
        rows.push(row)
    end for
    return rows
end function

' One row for each day on which the server expects episodes. The first field of a day is its date.
function dayRows(data as dynamic) as object
    rows = []
    for each episode in itemsOf(data)
        if not validCard(episode) or not usableText(episode.premiereDate) then continue for
        day = left(episode.premiereDate,10)
        if rows.count() = 0 or rows.peek().day <> day
            row = titleRow("day","","wide",[])
            row.day = day
            rows.push(row)
        end if
        rows.peek().items.push(episode)
    end for
    return rows
end function
