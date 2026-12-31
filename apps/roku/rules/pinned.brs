' The collections, playlists and genres that somebody has put on Home: packages/core/lib/src/library/home_rows.dart.
' "above" says how many of the ten rows of the official apps one stands under.
function pinnedRows(who as object) as object
    rows = []
    for each row in itemsOf(parseJson(setting(who, "pinned_rows")))
        if isMap(row) and usableText(row.id) and usableText(row.type) and row.name <> invalid and row.above <> invalid then rows.push(row)
    end for
    return rows
end function

function canPin(item as object) as boolean
    return item.type = "BoxSet" or item.type = "Playlist" or item.type = "Genre" or item.type = "MusicGenre"
end function

function pinAt(rows as object, id as string) as integer
    for i = 0 to rows.count() - 1
        if rows[i].id = id then return i
    end for
    return -1
end function

' It goes below all others.
function pinned(rows as object, item as object) as object
    kept = unpinned(rows, item.id)
    kept.push({id:item.id, type:item.type, name:item.name, above:sectionDefaults().count()})
    return kept
end function

function unpinned(rows as object, id as string) as object
    kept = []
    for each row in rows
        if row.id <> id then kept.push(row)
    end for
    return kept
end function

function clampedPlace(row as object) as integer
    last = sectionDefaults().count()
    if row.above < 0 then return 0
    if row.above > last then return last
    return row.above
end function

' All rows from the top: {slot} for one of the official apps, {pin} for one of ours.
function wholeOrder(rows as object) as object
    order = []
    for above = 0 to sectionDefaults().count()
        for each row in rows
            if clampedPlace(row) = above then order.push({pin:row})
        end for
        if above < sectionDefaults().count() then order.push({slot:above})
    end for
    return order
end function

' Under the row that is "under" in the whole order without the one that moves. -1 is the top.
function movedPin(rows as object, id as string, under as integer) as object
    order = wholeOrder(unpinned(rows, id))
    moved = {pin:rows[pinAt(rows, id)]}
    result = []
    above = 0
    if under < 0 then result.push({id:moved.pin.id, type:moved.pin.type, name:moved.pin.name, above:0})
    for i = 0 to order.count() - 1
        if order[i].slot <> invalid then above++
        for each entry in [order[i], moved]
            if entry.pin = invalid or (entry.pin.id = id and i <> under) then continue for
            result.push({id:entry.pin.id, type:entry.pin.type, name:entry.pin.name, above:above})
        end for
    end for
    return result
end function

function pinnedPath(row as object, user as string) as string
    asked = "&enableTotalRecordCount=false&enableUserData=true&fields=Overview,MediaStreams&enableImageTypes=Primary,Thumb,Backdrop&imageTypeLimit=1"
    if row.type = "Playlist" then return "/Playlists/" + row.id + "/Items?userId=" + user + "&limit=20" + asked
    if row.type = "BoxSet" then return "/Items?userId=" + user + "&parentId=" + row.id + "&limit=20" + asked
    kinds = "Movie,Series"
    if row.type = "MusicGenre" then kinds = "MusicAlbum"
    return "/Items?userId=" + user + "&recursive=true&includeItemTypes=" + kinds + "&genreIds=" + row.id + "&sortBy=Random&limit=12" + asked
end function

' A genre shows others each time. While somebody is here it stays as it is.
function staysPinned(row as object) as boolean
    return row.type = "Genre" or row.type = "MusicGenre"
end function

function shapeOfKind(kind as string) as string
    if kind = "Episode" or kind = "Video" or kind = "MusicVideo" then return "wide"
    if kind = "MusicArtist" then return "round"
    if kind = "Playlist" or kind = "MusicAlbum" or kind = "Audio" then return "square"
    return "poster"
end function

function opensFromHome(item as dynamic) as boolean
    if not validCard(item) then return false
    return playable(item) or seriesTitle(item) or entryList(item) or recordPage(item) or collectionPage(item) or item.type = "Audio"
end function

' Which of the ten rows this one comes from. Sections are the arrangement of the official apps, once that is known.
function slotOfRow(kind as string, sections as dynamic) as integer
    names = {continue_watching:"resume", on_now:"livetv", next_up:"nextup", latest_in:"latestmedia", films:"latestmedia", episodes:"latestmedia"}
    slots = sectionDefaults()
    for i = 0 to slots.count() - 1
        held = slots[i]
        if isMap(sections) then held = sectionAt(sections, i)
        if held = names[kind] then return i
    end for
    return slots.count() - 1
end function

' "answers" has what is in each pinned row that has come so far, by its ID.
function withPinned(rows as object, pins as object, answers as object, sections as dynamic) as object
    result = []
    order = wholeOrder(pins)
    at = 0
    for each row in rows
        if row.pin <> invalid then continue for
        slot = slotOfRow(row.kind, sections)
        while at < order.count() and (order[at].slot = invalid or order[at].slot < slot)
            addPinned(result, order[at].pin, answers)
            at++
        end while
        result.push(row)
    end for
    while at < order.count()
        addPinned(result, order[at].pin, answers)
        at++
    end while
    return result
end function

sub addPinned(result as object, pin as dynamic, answers as object)
    if pin = invalid then return
    cards = []
    for each item in itemsOf(answers[pin.id])
        if opensFromHome(item) then cards.push(item)
    end for
    if cards.count() = 0 then return
    result.push({title:pin.name, kind:"pinned", pin:pin.id, shape:shapeOfKind(cards[0].type), items:cards, column:0, first:0})
end sub

' In the settings: what it is, and where it can go.
function pinnedRow(pin as object, who as object, sections as object, options as object, words as object) as object
    kinds = {BoxSet:words.collection, Playlist:words.playlist}
    icons = {BoxSet:"collection", Playlist:"playlist"}
    row = {key:"pinned", pin:pin.id, name:pin.name, icon:icons[pin.type], detail:kinds[pin.type], index:-1}
    if row.detail = invalid then row.detail = words.genre
    if row.icon = invalid then row.icon = "look"
    row.choices = [{name:words.home_place_top, value:-1, icon:"moveToTop"}]
    order = wholeOrder(unpinned(pinnedRows(who), pin.id))
    for i = 0 to order.count() - 1
        content = ""
        if order[i].pin <> invalid
            content = order[i].pin.name
        else
            for each option in options
                if option.value <> "none" and option.value = sectionAt(sections, order[i].slot) then content = option.name
            end for
        end if
        if content <> "" then row.choices.push({name:words.home_place.replace("{row}", content), value:i, icon:"move"})
    end for
    row.choices.push({name:words.home_unpin, value:"remove", icon:"delete"})
    return row
end function
