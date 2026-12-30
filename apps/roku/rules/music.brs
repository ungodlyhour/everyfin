' MusicLibrary.getSuggestions and MusicView use the same order on every screen.
function musicSections(words as object) as object
    return [words.suggestions,words.albums,words.album_artists,words.artists,words.playlists,words.songs,words.genres]
end function

function musicQueries(view as string, user as string, section as integer, offset as integer) as object
    options = "userId="+user+"&imageTypeLimit=1&enableImageTypes=Primary&recursive=true"
    local = options+"&parentId="+view
    albums = "/Items?includeItemTypes=MusicAlbum&"+local
    songs = "/Items?includeItemTypes=Audio&"+local
    artists = "/Artists?"+local
    if section > 0
        paths = ["",albums,"/Artists/AlbumArtists?"+local,artists,"/Items?includeItemTypes=Playlist&mediaTypes=Audio&"+options,songs,"/Genres?"+local]
        return [paths[section]+"&sortBy=SortName&startIndex="+offset.toStr()+"&limit=48"]
    end if
    played = songs+"&filters=IsPlayed&sortOrder=Descending&sortBy="
    fav = "&isFavorite=true&sortBy=SortName"
    paths = ["/Items/Latest?includeItemTypes=Audio&"+local,played+"DatePlayed",played+"PlayCount",artists+fav,albums+fav,songs+fav]
    for i = 0 to paths.count()-1
        paths[i] += "&limit=20&enableTotalRecordCount=false"
    end for
    return paths
end function

function musicCards(data as dynamic, tracks = false as boolean) as object
    cards = []
    for each item in itemsOf(data)
        if not validCard(item) then continue for
        kind = item.type
        if kind <> "Audio" and (tracks or (kind <> "MusicAlbum" and kind <> "MusicArtist" and kind <> "Playlist" and kind <> "MusicGenre" and kind <> "Genre")) then continue for
        if isMap(item.imageTags) then item.primary = item.imageTags.primary
        cleanChildren(item,"artists","text")
        item.caption = ""
        cards.push(item)
    end for
    return cards
end function

function musicRows(parts as object, words as object, section as integer, columns as integer) as object
    rows = []
    titles = [words.sort_added,words.sort_heard,words.sort_most_heard,words.favorite_artists,words.favorite_albums,words.favorite_songs]
    for i = 0 to parts.count()-1
        items = parts[i]
        if items = invalid or items.count() = 0 then continue for
        shape = "square"
        if items[0].type = "MusicArtist" then shape = "round"
        if section = 0
            rows.push(titleRow("music",titles[i],shape,items))
        else
            for j = 0 to items.count()-1
                if j mod columns = 0 then rows.push(titleRow("music","",shape,[]))
                rows.peek().items.push(items[j])
            end for
        end if
    end for
    return rows
end function

function genreSongs(genre as object, user as string, offset as integer) as string
    return "/Items?genreIds="+genre.id+"&includeItemTypes=Audio&recursive=true&userId="+user+"&sortBy=Album,"+albumOrder()+"&limit=50&startIndex="+offset.toStr()
end function

function songAddress(song as object, device as string) as string
    url = songStream(song.server,song.item.id,device,song.rate)+"&playSessionId="+song.plan.session
    if song.offset > 0 then url += "&startTimeTicks="+positionTicks(song.offset).toStr()
    return url
end function

function songPoint(song as object) as double
    if song.offset = invalid then return song.node.position
    return song.offset+song.node.position
end function

' A queue holds what is near. A longer list has a source, which says where the rest comes from.
function songQueue(items as object, index as integer, source = invalid as dynamic) as object
    if source <> invalid then source.at = items.count()
    ' Songs that join it do not join the page that these come from.
    songs = []
    songs.append(items)
    return {items:songs,index:index,loop:0,failures:0,source:source}
end function

function queueHasMore(queue as object) as boolean
    if queue.source = invalid then return false
    return queue.source.asked <> true and queue.source.next < queue.source.total
end function

' The next part comes well before the last song that is here. A shuffled queue stays as it is.
function queueRunsOut(queue as object) as boolean
    return queueHasMore(queue) and queue.original = invalid and queue.index+10 >= queue.source.at
end function

sub extendQueue(queue as object, songs as object, received as integer)
    source = queue.source
    source.asked = false
    source.next += received
    if received = 0 then source.total = source.next
    putSongs(queue.items,songs,source.at)
    source.at += songs.count()
    if queue.items.count() <= 300 or queue.index < 150 then return
    for i = 1 to 100
        queue.items.shift()
    end for
    queue.index -= 100
    source.at -= 100
end sub

sub putSongs(items as object, songs as object, at as integer)
    after = []
    while items.count() > at
        after.unshift(items.pop())
    end while
    items.append(songs)
    items.append(after)
end sub

' Next, or at the end. When the queue is mixed, they stand at the end of its own order.
sub joinQueue(queue as object, songs as object, comesNext as boolean)
    at = queue.items.count()
    if comesNext then at = queue.index+1
    if queue.original <> invalid
        places = []
        for i = 0 to songs.count()-1
            places.push(queue.original.count()+i)
        end for
        queue.original.append(songs)
        putSongs(queue.order,places,at)
    else if comesNext and queue.source <> invalid and at <= queue.source.at
        queue.source.at += songs.count()
    end if
    putSongs(queue.items,songs,at)
end sub

function nextSongIndex(queue as object, by as integer, automatic = false as boolean,failed = false as boolean) as integer
    if automatic and queue.loop = 2 then return queue.index
    target = queue.index+by
    count = queue.items.count()
    if count = 0 then return -1
    if target < 0 or target >= count
        if (queue.loop = 0 and automatic) or (failed and queue.loop <> 1) then return -1
        return (target+count) mod count
    end if
    return target
end function

sub shuffleSongs(queue as object)
    if queue.original <> invalid
        queue.index = queue.order[queue.index]
        queue.items = queue.original
        queue.original = invalid
        queue.order = invalid
        return
    end if
    order = [queue.index]
    for i = 0 to queue.items.count()-1
        if i = queue.index then continue for
        j = rnd(order.count())
        order.push(i)
        order[order.count()-1] = order[j]
        order[j] = i
    end for
    queue.original = queue.items
    queue.order = order
    queue.items = []
    for each i in order
        queue.items.push(queue.original[i])
    end for
    queue.index = 0
end sub

function songLines(answer as dynamic) as object
    lines = []
    if not isMap(answer) then return lines
    for each part in itemsOf(answer.lyrics)
        if not isMap(part) or not usableText(part.text) then continue for
        line = {text:part.text}
        if part.start <> invalid then line.at = val(part.start.toStr())/10000000#
        lines.push(line)
    end for
    return lines
end function

function sungLine(lines as object, seconds as double) as integer
    current = 0
    for i = 0 to lines.count()-1
        if lines[i].at = invalid or lines[i].at > seconds then exit for
        current = i
    end for
    return current
end function
