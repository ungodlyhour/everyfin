' MusicLibrary.getSuggestions uses the same order on every screen.
function musicQueries(view as string, user as string) as object
    options = "userId="+user+"&imageTypeLimit=1&enableImageTypes=Primary&recursive=true&parentId="+view
    songs = "/Items?includeItemTypes=Audio&"+options
    played = songs+"&filters=IsPlayed&sortOrder=Descending&sortBy="
    fav = "&isFavorite=true&sortBy=SortName"
    paths = ["/Items/Latest?includeItemTypes=Audio&"+options,played+"DatePlayed",played+"PlayCount","/Artists?"+options+fav,"/Items?includeItemTypes=MusicAlbum&"+options+fav,songs+fav]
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

' The next part comes well before the last song that is here. What stands behind the place where it goes in has no use for it. A
' shuffled queue stays as it is.
function queueRunsOut(queue as object) as boolean
    return queueHasMore(queue) and queue.original = invalid and queue.index < queue.source.at and queue.index+10 >= queue.source.at
end function

' Where an entry of the queue is by now. A song can be in it more than once.
function nearestEntry(items as object, serial as dynamic, near as integer) as integer
    found = -1
    if serial = invalid then return found
    for i = 0 to items.count()-1
        if items[i].serial <> invalid and items[i].serial = serial and (found < 0 or abs(i-near) < abs(found-near)) then found = i
    end for
    return found
end function

' Another order. [carriedFrom] says the same about a list that is only shown so.
function carriedTo(items as object, first as integer, last as integer) as object
    moved = []
    for i = 0 to items.count()-1
        moved.push(items[carriedFrom(i,{first:first,last:last})])
    end for
    return moved
end function

' Where the one at [index] is, once another was moved past it.
function placeAfter(index as integer, first as integer, last as integer) as integer
    if index = first then return last
    if first < index and last >= index then return index-1
    if first > index and last <= index then return index+1
    return index
end function

' Mixed songs keep the order of their own.
sub moveSong(queue as object, first as integer, last as integer)
    queue.items = carriedTo(queue.items,first,last)
    queue.index = placeAfter(queue.index,first,last)
    if queue.original <> invalid
        queue.order = carriedTo(queue.order,first,last)
    else if queue.source <> invalid
        if first < queue.source.at and last >= queue.source.at then queue.source.at--
        if first >= queue.source.at and last < queue.source.at then queue.source.at++
    end if
end sub

' One that is carried knows where it was. Which side of the place where parts go in that was, its number alone does not say.
function liftedSong(queue as object, index as integer) as object
    lifted = {first:index,last:index,from:index,behind:false}
    if queue.source <> invalid and queue.original = invalid then lifted.behind = index >= queue.source.at
    return lifted
end function

sub putSongBack(queue as object, lifted as object)
    lifted.from = lesser(lifted.from,queue.items.count()-1)
    moveSong(queue,lifted.last,lifted.from)
    if queue.source = invalid or queue.original <> invalid then return
    if lifted.behind and queue.source.at > lifted.from then queue.source.at = lifted.from
    if not lifted.behind and queue.source.at <= lifted.from then queue.source.at = lifted.from+1
end sub

' The one that plays stays.
sub dropSong(queue as object, index as integer)
    if index = queue.index then return
    at = index
    queue.items.delete(index)
    if index < queue.index then queue.index--
    if queue.original <> invalid
        at = queue.order[index]
        queue.order.delete(index)
        queue.original.delete(at)
        for i = 0 to queue.order.count()-1
            if queue.order[i] > at then queue.order[i]--
        end for
    end if
    if queue.source <> invalid and at < queue.source.at then queue.source.at--
end sub

' Only what plays now is left. Parts that are still on their way belong to the queue as it was.
sub keepOnlyCurrent(queue as object)
    queue.items = [queue.items[queue.index]]
    queue.index = 0
    queue.source = invalid
    queue.serial = invalid
    if queue.original = invalid then return
    queue.original = [queue.items[0]]
    queue.order = [0]
end sub

sub extendQueue(queue as object, songs as object, received as integer, lifted = invalid as dynamic)
    source = queue.source
    source.asked = false
    source.next += received
    if received = 0 then source.total = source.next
    if queue.original <> invalid
        joinQueue(queue,songs,false)
        source.at = queue.original.count()
        return
    end if
    if queue.index >= source.at then queue.index += songs.count()
    if lifted <> invalid and lifted.behind then lifted.from += songs.count()
    putSongs(queue.items,songs,source.at)
    source.at += songs.count()
    if queue.items.count() <= 300 or queue.index < 150 then return
    for i = 1 to 100
        queue.items.shift()
    end for
    queue.index -= 100
    source.at = intAtLeast(source.at-100,0)
    if lifted <> invalid then lifted.from = intAtLeast(lifted.from-100,0)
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

function nextSongIndex(queue as object, by as integer, automatic = false as boolean) as integer
    if automatic and queue.loop = 2 then return queue.index
    target = queue.index+by
    count = queue.items.count()
    if count = 0 then return -1
    if target >= 0 and target < count then return target
    if queue.loop <> 1 then return -1
    return (target+count) mod count
end function

' A line with round ends as _TrackPainter in transport.dart draws it, in pixels: how wide an end is, how much between the ends is over
' and how much is still to come, and the colour of either end.
function roundLine(width as integer, height as integer, share as double) as object
    cap = int((height+1)/2)
    played = width*share
    over = lesser(intAtLeast(int(played+.5)-cap,0),width-2*cap)
    line = {cap:cap,over:over,ahead:width-2*cap-over,first:"ahead",last:"ahead"}
    if played*2 >= cap then line.first = "accent"
    if (width-played)*2 <= cap then line.last = "accent"
    return line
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

' Whether they can follow the song.
function isTimed(lines as object) as boolean
    return lines.count() > 0 and lines[0].at <> invalid
end function

function sungLine(lines as object, seconds as double) as integer
    current = 0
    for i = 0 to lines.count()-1
        if lines[i].at = invalid or lines[i].at > seconds then exit for
        current = i
    end for
    return current
end function
