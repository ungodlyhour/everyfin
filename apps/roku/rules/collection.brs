' A collection: what it holds, in the order its maker chose.
function collectionPage(item as dynamic) as boolean
    return validCard(item) and item.type = "BoxSet"
end function

function contentsPath(id as string, user as string, start as integer, limit as integer) as string
    return "/Items?userId="+user+"&parentId="+id+pagingQuery(start,limit)
end function

' The kinds with a row of their own, in the order of their rows. Everything else stands together in the last.
function contentKinds(words as object) as object
    return [
        {type:"Movie",title:words.films,shape:"poster"}
        {type:"Series",title:words.series,shape:"poster"}
        {type:"Season",title:words.seasons,shape:"poster"}
        {type:"Episode",title:words.episodes,shape:"wide"}
        {type:"Video",title:words.videos,shape:"wide"}
        {type:"MusicVideo",title:words.music_videos,shape:"wide"}
        {type:"MusicAlbum",title:words.albums,shape:"square"}
        {type:"Book",title:words.books,shape:"poster"}
        {type:"AudioBook",title:words.audiobooks,shape:"poster"}
        {type:"BoxSet",title:words.collections,shape:"poster"}
        {type:"",title:words.other,shape:"poster"}
    ]
end function

function contentRows(items as object, words as object) as object
    kinds = contentKinds(words)
    places = {}
    for each kind in kinds
        kind.items = []
        places[kind.type] = kind
    end for
    for each item in items
        kind = places[item.type]
        if kind = invalid then kind = places[""]
        kind.items.push(item)
    end for
    rows = []
    for each kind in kinds
        if kind.items.count() = 0 then continue for
        look = "library"
        if kind.type = "MusicAlbum" then look = "music"
        rows.push(titleRow(look,kind.title,kind.shape,kind.items))
    end for
    return rows
end function

' One kind only, or too much to sort: everything in rows below each other. Later pages come when they are near.
function posterRow(row as object, items as object, total as integer, columns as integer) as object
    book = {size:items.count(),columns:columns,index:0,total:total,pages:{}}
    book.pages["0"] = {items:items}
    if total > items.count()
        book.size = 3*columns
        first = []
        for i = 0 to book.size-1
            first.push(items[i])
        end for
        book.pages["0"] = {items:first}
    end if
    return {kind:row.kind,title:"",shape:row.shape,items:[],column:0,book:book}
end function

' Whoever comes back finds the highlight where it was, also when something is gone.
sub keepPlaces(rows as object, before as object)
    for each row in rows
        for each old in before
            if old.title <> row.title then continue for
            row.column = lesser(old.column,intAtLeast(row.items.count()-1,0))
            if row.book <> invalid and old.book <> invalid then row.book.index = lesser(old.book.index,intAtLeast(row.book.total-1,0))
        end for
    end for
end sub

function lesser(one as integer, other as integer) as integer
    if one < other then return one
    return other
end function

' The same rows with other titles in them can stay on screen.
function sameRows(rows as object, before as object) as boolean
    if rows.count() <> before.count() then return false
    for i = 0 to rows.count()-1
        if rows[i].title <> before[i].title or rows[i].shape <> before[i].shape then return false
    end for
    return true
end function

' Whether it stands for others that can be watched, or be heard.
function holdsOthers(item as object, heard as boolean) as boolean
    kind = item.type
    if kind = "Folder" or kind = "BoxSet" then return true
    if kind = "Playlist" then return heardList(item) = heard
    if heard then return kind = "MusicAlbum" or kind = "MusicArtist" or kind = "MusicGenre"
    return kind = "Series" or kind = "Season"
end function

function insidePath(item as object, user as string, heard = false as boolean, mixed = false as boolean) as string
    if heard then return holderPath(item,user,mixed)
    if item.type = "Series" then return "/Shows/"+item.id+"/Episodes?userId="+user+"&isMissing=false&limit=100"
    order = "SeriesSortName,SortName"
    if mixed then order = "Random"
    return "/Items?userId="+user+"&parentId="+item.id+"&recursive=true&filters=IsNotFolder&mediaTypes=Video&isMissing=false&collapseBoxSetItems=false&enableTotalRecordCount=false&enableImageTypes=Primary,Thumb,Backdrop&imageTypeLimit=1&sortBy="+order+"&limit=300"
end function

' The server puts the specials of a series first. They only play when there is nothing else.
function insideCards(items as object, heard as boolean) as object
    cards = []
    specials = []
    for each item in items
        if heard
            if validCard(item) and item.type = "Audio" then cards.push(item)
        else if playable(item) and item.isMissing <> true
            if item.type = "Episode" and item.parentIndexNumber = 0 then specials.push(item) else cards.push(item)
        end if
    end for
    if cards.count() = 0 then return specials
    return cards
end function
