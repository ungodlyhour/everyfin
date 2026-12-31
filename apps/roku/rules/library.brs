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
        if kind = "" or kind = "unknown" then places.push({id:view.id,name:view.name,collection:"mixed"})
        if kind = "livetv" then places.push({id:view.id,name:view.name,live:true})
        if kind = "movies" or kind = "tvshows" or kind = "boxsets" or kind = "playlists" or kind = "music" then places.push({id:view.id,name:view.name,collection:kind})
    end for
    return places
end function

function libraryList(view as object, sections as object, memory as object) as object
    grid = {view:view,sections:sections,memory:memory,focus:"bar",letter:0}
    useSection(grid,startSection(view,sections,memory.kept))
    return grid
end function

' How much of a series, a collection or a playlist of films is left to watch.
function unwatchedIn(item as object) as dynamic
    if not isMap(item.userData) or (item.type = "Playlist" and heardList(item)) then return invalid
    if item.type <> "Series" and item.type <> "BoxSet" and item.type <> "Playlist" then return invalid
    return item.userData.unplayedItemCount
end function

function favoriteQueries(user as string) as object
    kinds = ["Movie","Series","Season","Episode","BoxSet","Playlist","Studio","Person","MusicArtist","MusicAlbum","Audio","TvChannel"]
    paths = []
    for each kind in kinds
        paths.push({kind:kind,path:searchPath(kind,invalid,user,0,true)})
    end for
    return paths
end function

function pageKey(grid as object, index as integer) as string
    return int(index / grid.size).toStr()
end function

' What was still on its way when its page was left does not come any more.
sub dropPending(grid as object)
    for each key in grid.pages.keys()
        page = grid.pages[key]
        if page = invalid or page.items = invalid then grid.pages.delete(key)
    end for
end sub

function gridCard(grid as object, index as integer) as dynamic
    page = grid.pages[pageKey(grid,index)]
    if page = invalid or page.items = invalid then return invalid
    item = page.items[index mod grid.size]
    if not validCard(item) or not usableText(item.type) then return invalid
    return item
end function

' Whether a title can come or go in a list when it is marked. Rows of suggestions follow what was watched.
function dependsOn(grid as object, field as string) as boolean
    if field = "deleted" then return true
    section = grid.sections[grid.section]
    if section.rows = true then return section.key = "suggestions"
    status = itemsOf(grid.left.choices.status)
    if field = "favorite"
        if section.only = "IsFavorite" or itemsOf(grid.left.choices.liked).count() > 0 then return true
        for each value in status
            if value = "IsFavorite" then return true
        end for
        return false
    end if
    for each value in status
        if value <> "IsFavorite" then return true
    end for
    return grid.left.order = "played" or grid.left.order = "plays"
end function

sub libraryChanging(grid as dynamic, field as string, kind as string, turn as integer)
    while grid <> invalid
        if grid.heart = true or dependsOn(grid,field)
            ' An insertion or removal changes every later offset, including prefetched pages.
            if grid.changes = invalid then grid.changes = {}
            grid.changes[kind + turn.toStr()] = true
            grid.pages = {}
            grid.total = invalid
            grid.jump = invalid
            grid.stale = true
        end if
        grid = grid.parent
    end while
end sub

function librarySettled(grid as dynamic, kind as string, turn as dynamic) as boolean
    if turn = invalid then return false
    key = kind + turn.toStr()
    settled = false
    visible = true
    origin = grid
    while origin <> invalid
        if origin.changes <> invalid and origin.changes.doesExist(key)
            origin.changes.delete(key)
            if visible then settled = origin.changes.count() = 0
        end if
        origin = origin.parent
        visible = false
    end while
    return settled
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
    if grid.left.descending = true then index = grid.total - preceding - own
    if index >= grid.total then index = grid.total - 1
    return intAtLeast(index,0)
end function

' The pages of a list in sight that did not come because the server could not be reached. They say so until they are here.
function lostPages(book as object) as object
    starts = []
    for each start in pageWindow(book)
        page = book.pages[pageKey(book,start)]
        if page = invalid or page.failed <> true or page.asking = true or not isAway(page.status) then continue for
        page.asking = true
        starts.push(start)
    end for
    return starts
end function

function retryGridPage(grid as object, page as dynamic) as boolean
    return grid.focus = "cards" and page <> invalid and page.failed = true
end function
