function completePlaces(data as object) as boolean
    return data.allLibraries = true and type(data.libraries) = "roArray"
end function

function rokuLibraries(answer as dynamic) as object
    places = []
    for each view in itemsOf(answer)
        if not validCard(view) then continue for
        kind = ""
        if view.collectionType = invalid
            if view.type <> "CollectionFolder" then continue for
        else if getInterface(view.collectionType,"ifString") <> invalid
            kind = lcase(view.collectionType)
        else
            continue for
        end if
        if kind = "" or kind = "unknown" then places.push({id:view.id,name:view.name,mixed:true,series:false})
        if kind = "boxsets" then places.push({id:view.id,name:view.name,kind:"BoxSet",series:false})
        if kind = "playlists" then places.push({id:view.id,name:view.name,kind:"Playlist",series:false})
        if kind = "music" then places.push({id:view.id,name:view.name,music:true})
        if kind = "livetv" then places.push({id:view.id,name:view.name,live:true})
        if kind = "movies" or kind = "tvshows" then places.push({id:view.id, name:view.name, series:kind = "tvshows"})
    end for
    return places
end function

function libraryList(view as object, columns as integer) as object
    return {view:view, columns:columns, section:0, tool:0, focus:"bar", order:"SortName", descending:false, filter:"", names:true, letter:0, pages:{}, index:0, size:columns * 3}
end function

' How much of a series, a collection or a playlist of films is left to watch.
function unwatchedIn(item as object) as dynamic
    if not isMap(item.userData) or (item.type = "Playlist" and heardList(item)) then return invalid
    if item.type <> "Series" and item.type <> "BoxSet" and item.type <> "Playlist" then return invalid
    return item.userData.unplayedItemCount
end function

function gridShape(view as object) as string
    if view.kind = "Playlist" then return "square"
    return "poster"
end function

function contentGrid(parent as object, item as object) as object
    grid = libraryList({contents:item.type,series:false,id:item.id,name:item.name},parent.columns)
    grid.place = parent.place
    grid.parent = parent
    grid.focus = "cards"
    return grid
end function

function favoriteQueries(user as string) as object
    kinds = ["Movie","Series","Season","Episode","BoxSet","Playlist","Studio","Person","MusicArtist","MusicAlbum","Audio","TvChannel"]
    paths = []
    for each kind in kinds
        paths.push({kind:kind,path:searchPath(kind,invalid,user,0,true)})
    end for
    return paths
end function

function listPath(grid as object, user as string, start as integer, range = "" as string) as string
    paging = "&enableTotalRecordCount=true&enableUserData=true&enableImageTypes=Primary&imageTypeLimit=1&startIndex=" + start.toStr() + "&limit=" + grid.size.toStr()
    if grid.view.recordings = true then return "/LiveTv/Recordings?userId="+user+"&isInProgress=false"+paging
    if grid.view.contents = "Playlist" then return "/Playlists/"+grid.view.id+"/Items?userId="+user+paging
    if grid.view.contents = "BoxSet" then return "/Items?userId="+user+"&parentId="+grid.view.id+"&includeItemTypes=Movie,Series,Season,Episode,MusicAlbum,Audio&collapseBoxSetItems=false"+paging
    kind = "Movie"
    if grid.view.series then kind = "Series"
    if grid.view.mixed = true then kind = "Movie,Series,Episode,Video,Recording"
    path = "/Items?userId=" + user
    if grid.view.kind <> invalid
        kind = grid.view.kind
    else
        path += "&parentId=" + grid.view.id
    end if
    path += "&recursive=true&collapseBoxSetItems=false&includeItemTypes=" + kind
    if grid.section = 1 then path += "&isFavorite=true"
    if grid.filter <> "" then path += "&filters=" + grid.filter
    if grid.starts = "#" then path += "&nameLessThan=A"
    if grid.starts <> invalid and grid.starts <> "#" then path += "&nameStartsWith=" + grid.starts
    if range <> "" then return path + "&enableTotalRecordCount=true&limit=1&enableImages=false&" + range
    path += "&sortBy=" + grid.order + "&sortOrder="
    if grid.descending then path += "Descending" else path += "Ascending"
    return path + paging
end function

function pageKey(grid as object, index as integer) as string
    return int(index / grid.size).toStr()
end function

function gridCard(grid as object, index as integer) as dynamic
    page = grid.pages[pageKey(grid,index)]
    if page = invalid or page.items = invalid then return invalid
    item = page.items[index mod grid.size]
    if not validCard(item) or not usableText(item.type) then return invalid
    return item
end function

sub libraryChanging(grid as dynamic, field as string, kind as string, turn as integer)
    if grid = invalid then return
    if field = "favorite"
        if grid.section <> 1 and grid.heart <> true then return
    else if grid.filter = ""
        return
    end if
    ' An insertion or removal changes every later offset, including prefetched pages.
    if grid.changes = invalid then grid.changes = {}
    grid.changes[kind + turn.toStr()] = true
    grid.pages = {}
    grid.total = invalid
    grid.jump = invalid
end sub

function librarySettled(grid as dynamic, kind as string, turn as dynamic) as boolean
    if turn = invalid then return false
    key = kind + turn.toStr()
    visible = true
    origin = grid
    while origin <> invalid
        if origin.changes <> invalid and origin.changes.doesExist(key)
            origin.changes.delete(key)
            return origin.changes.count() = 0 and visible
        end if
        origin = origin.parent
        visible = false
    end while
    return false
end function

function pageWindow(grid as object) as object
    if grid.changes <> invalid and grid.changes.count() > 0 then return []
    first = int(grid.index / grid.size)
    starts = [first * grid.size]
    if grid.total <> invalid and (first + 1) * grid.size < grid.total then starts.push((first + 1) * grid.size)
    if first > 0 then starts.push((first - 1) * grid.size)
    kept = {}
    for each start in starts
        key = pageKey(grid,start)
        if grid.pages[key] <> invalid then kept[key] = grid.pages[key]
    end for
    grid.pages = kept
    return starts
end function

function nextCard(grid as object, key as string) as integer
    here = grid.index
    col = here mod grid.columns
    if key = "left" and col > 0 then return here - 1
    if key = "right" and col + 1 < grid.columns and here + 1 < grid.total then return here + 1
    if key = "up" and here >= grid.columns then return here - grid.columns
    if key = "channelup" then return col + intAtLeast(here - col - 2 * grid.columns, 0)
    if key = "down" or key = "channeldown"
        if here - col + grid.columns >= grid.total then return here
        here += grid.columns
        if key = "channeldown" then here += grid.columns
        if here >= grid.total then here = grid.total - 1
    end if
    return here
end function

function intAtLeast(value as integer, least as integer) as integer
    if value < least then return least
    return value
end function

function letterPlace(grid as object, preceding as integer, own as integer) as integer
    index = preceding
    if grid.descending then index = grid.total - preceding - own
    if index >= grid.total then index = grid.total - 1
    return intAtLeast(index,0)
end function

function libraryTools(grid as object, words as object) as object
    arrow = "ascending"
    if grid.descending then arrow = "descending"
    order = words.sort_name
    if grid.order = "DateCreated" then order = words.sort_added
    if grid.order = "PremiereDate" then order = words.sort_released
    filter = words.filter
    if grid.filter <> "" then filter = words.filter_count.replace("{count}", "1")
    look = {key:"look",label:"",icon:"look"}
    if grid.parent <> invalid or grid.view.recordings = true then return [look]
    actions = [
        {key:"sort",label:words.sort + ": " + order,icon:arrow}
        {key:"filter",label:filter,icon:"filter"}
        look
    ]
    if grid.view.kind = invalid and grid.view.mixed <> true then actions.push({key:"search",label:"",icon:"search"})
    return actions
end function

function retryGridPage(grid as object, page as dynamic) as boolean
    return grid.focus = "cards" and page <> invalid and page.failed = true
end function
