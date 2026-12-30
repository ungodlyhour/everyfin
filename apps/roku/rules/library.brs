function videoLibraries(answer as dynamic) as object
    places = []
    for each view in itemsOf(answer)
        if not validCard(view) or view.collectionType = invalid then continue for
        kind = lcase(view.collectionType)
        if kind = "movies" or kind = "tvshows" then places.push({id:view.id, name:view.name, series:kind = "tvshows"})
    end for
    return places
end function

function libraryList(view as object, columns as integer) as object
    return {view:view, columns:columns, section:0, tool:0, focus:"bar", order:"SortName", descending:false, filter:"", names:true, letter:0, pages:{}, index:0, size:columns * 3}
end function

function listPath(grid as object, user as string, start as integer, range = "" as string) as string
    kind = "Movie"
    if grid.view.series then kind = "Series"
    path = "/Items?userId=" + user + "&parentId=" + grid.view.id + "&recursive=true&includeItemTypes=" + kind
    if grid.section = 1 then path += "&isFavorite=true"
    if grid.filter <> "" then path += "&filters=" + grid.filter
    if grid.starts = "#" then path += "&nameLessThan=A"
    if grid.starts <> invalid and grid.starts <> "#" then path += "&nameStartsWith=" + grid.starts
    if range <> "" then return path + "&enableTotalRecordCount=true&limit=1&enableImages=false&" + range
    path += "&sortBy=" + grid.order + "&sortOrder="
    if grid.descending then path += "Descending" else path += "Ascending"
    path += "&enableTotalRecordCount=true&enableUserData=true&enableImageTypes=Primary&imageTypeLimit=1"
    return path + "&startIndex=" + start.toStr() + "&limit=" + grid.size.toStr()
end function

function pageKey(grid as object, index as integer) as string
    return int(index / grid.size).toStr()
end function

function gridCard(grid as object, index as integer) as dynamic
    page = grid.pages[pageKey(grid,index)]
    if page = invalid or page.items = invalid then return invalid
    return page.items[index mod grid.size]
end function

function pageWindow(grid as object) as object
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
    return [
        {key:"sort",label:words.sort + ": " + order,icon:arrow}
        {key:"filter",label:filter,icon:"filter"}
        {key:"look",label:"",icon:"look"}
    ]
end function
