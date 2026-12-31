function personPage(item as dynamic) as boolean
    return validCard(item) and item.type = "Person"
end function

' Everything somebody is in has a row of each kind, the newest first. As People in packages/core.
function workParts(item as object, user as string, words as object) as object
    parts = [
        {kind:"Movie",title:words.films,shape:"poster"}
        {kind:"Series",title:words.series,shape:"poster"}
        {kind:"Episode",title:words.episodes,shape:"wide"}
        {kind:"MusicVideo",title:words.music_videos,shape:"wide"}
        {kind:"Video",title:words.videos,shape:"wide"}
        {kind:"Audio",title:words.songs,shape:"square"}
    ]
    for each part in parts
        part.path = "/Items?userId=" + user + "&recursive=true&personIds=" + item.id + "&includeItemTypes=" + part.kind + "&sortBy=ProductionYear,PremiereDate,SortName&sortOrder=Descending&enableImageTypes=Primary,Thumb,Backdrop&imageTypeLimit=1&limit=20"
    end for
    return parts
end function

' Where there is more than the row has, it ends with the way to all of it.
function workRow(part as object, answer as object, item as object, words as object) as object
    cards = []
    for each card in itemsOf(answer)
        if validCard(card) and card.type = part.kind then cards.push(card)
    end for
    if cards.count() = 0 then return invalid
    if answer.totalRecordCount <> invalid and answer.totalRecordCount > itemsOf(answer).count()
        cards.push({id:"all-" + part.kind,name:words.show_all,type:"All",list:{name:item.name + " · " + part.title,kinds:part.kind,shape:part.shape,query:"personIds=" + item.id}})
    end if
    return titleRow("work",part.title,part.shape,cards)
end function

function lifeLines(item as object, today as string, words as object) as object
    lines = []
    born = item.premiereDate
    died = item.endDate
    if not usableText(born) then born = ""
    if not usableText(died) then died = ""
    if born <> ""
        line = words.born_on.replace("{date}",releaseDate(born,words))
        if died = "" then line += ", " + countText(yearsBetween(born,today),words.years_old_one,words.years_old_other)
        lines.push(line)
    end if
    places = itemsOf(item.productionLocations)
    if places.count() > 0 and usableText(places[0]) then lines.push(words.born_in.replace("{place}",places[0]))
    if died <> ""
        line = words.died_on.replace("{date}",releaseDate(died,words))
        if born <> "" then line += ", " + words.aged.replace("{count}",yearsBetween(born,died).toStr())
        lines.push(line)
    end if
    return lines
end function

function yearsBetween(first as string, last as string) as integer
    years = int(val(left(last,4))) - int(val(left(first,4)))
    if mid(last,6,5) < mid(first,6,5) then years--
    return years
end function

' What finds everything of a person, a genre, a studio or a tag. Empty for anything else.
function subjectQuery(card as object) as string
    if card.type = "Person" then return "personIds=" + card.id
    if card.type = "Genre" then return "genreIds=" + card.id
    if card.type = "Studio" then return "studioIds=" + card.id
    if card.type <> "Group" then return ""
    if usableText(card.tag) then return card.query + card.tag.encodeUriComponent()
    return card.query
end function

' What there is to watch of that, or else the songs. As Lineups in packages/core.
function subjectPath(query as string, user as string, mixed as boolean, heard as boolean) as string
    kinds = "&mediaTypes=Video"
    order = "SeriesSortName,SortName"
    if heard
        kinds = "&mediaTypes=Audio&includeItemTypes=Audio"
        order = "Album," + albumOrder()
    end if
    if mixed then order = "Random"
    return "/Items?userId=" + user + "&recursive=true&filters=IsNotFolder&isMissing=false&collapseBoxSetItems=false&enableTotalRecordCount=false&enableImageTypes=Primary,Thumb,Backdrop&imageTypeLimit=1&" + query + kinds + "&sortBy=" + order + "&limit=300"
end function
