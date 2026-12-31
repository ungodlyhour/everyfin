' What is in a playlist, in its order.
function entryList(item as dynamic) as boolean
    return validCard(item) and item.type = "Playlist"
end function

' Songs beside square covers, everything else beside wide pictures.
function heardList(item as object) as boolean
    return item.mediaType = "Audio"
end function

function entriesPath(id as string, user as string) as string
    return "/Playlists/"+id+"/Items?userId="+user+"&enableImageTypes=Primary,Thumb,Backdrop&imageTypeLimit=1"
end function

function partOf(path as string, start as integer, limit as integer) as string
    return path+"&startIndex="+start.toStr()+"&limit="+limit.toStr()
end function

function entryBook(index = 0 as integer) as object
    return {size:50,columns:1,index:index,pages:{},total:invalid}
end function

function entryFacts(total as integer, item as object, words as object) as string
    facts = words.items_other.replace("{count}",total.toStr())
    if total = 1 then facts = words.items_one.replace("{count}","1")
    if item.runTimeTicks <> invalid and item.runTimeTicks > 0 then facts += " · "+durationText(item.runTimeTicks,words)
    return facts
end function

function entryWords(item as object, heard as boolean, words as object) as object
    entry = {name:item.name,detail:"",length:""}
    if item.runTimeTicks <> invalid and item.runTimeTicks > 0
        entry.length = durationText(item.runTimeTicks,words)
        if heard then entry.length = clockLabel(int(item.runTimeTicks/10000000#))
    end if
    facts = []
    if item.type = "Audio"
        for each name in itemsOf(item.artists)
            if usableText(name) and facts.count() < 2 then facts.push(name)
        end for
        if usableText(item.album) then facts.push(item.album)
    else if item.type = "Episode"
        if usableText(item.seriesName) then entry.name = item.seriesName
        if seasonPart(item) <> "" then facts.push(seasonPart(item))
        facts.push(item.name)
    else if item.productionYear <> invalid
        facts.push(item.productionYear.toStr())
    end if
    entry.detail = facts.join(" · ")
    return entry
end function

' The songs that are here already, as far as they stand in a row around the chosen one, and where the rest begins.
function loadedSongs(book as object, index as integer) as object
    first = int(index/book.size)
    last = first
    while first > 0 and itemsOf(book.pages[(first-1).toStr()]).count() > 0
        first--
    end while
    while itemsOf(book.pages[(last+1).toStr()]).count() > 0
        last++
    end while
    result = {items:[],index:0,next:(last+1)*book.size}
    for i = first to last
        items = itemsOf(book.pages[i.toStr()])
        for j = 0 to items.count()-1
            if i*book.size+j = index then result.index = result.items.count()
            if validCard(items[j]) and items[j].type = "Audio" then result.items.push(items[j])
        end for
    end for
    return result
end function

' While an entry is carried, the others make room for it.
function carriedFrom(spot as integer, carried as dynamic) as integer
    if carried = invalid then return spot
    if spot = carried.last then return carried.first
    if spot >= carried.first and spot < carried.last then return spot+1
    if spot <= carried.first and spot > carried.last then return spot-1
    return spot
end function

' In a list longer than ten, one of its ends is too many presses away.
function entryChoices(index as integer, total as integer, canEdit as boolean, words as object) as object
    choices = [{act:"entry",entry:"play",name:words.play_from_here,icon:"playlist"}]
    if not canEdit then return choices
    if total > 1 then choices.push({act:"entry",entry:"carry",name:words.move,icon:"move"})
    if total > 10 and index > 0 then choices.push({act:"entry",entry:"first",name:words.move_to_top,icon:"moveToTop"})
    if total > 10 and index < total-1 then choices.push({act:"entry",entry:"last",name:words.move_to_end,icon:"moveToEnd"})
    choices.push({act:"entry",entry:"remove",name:words.remove_from_playlist,icon:"playlistRemove"})
    return choices
end function
