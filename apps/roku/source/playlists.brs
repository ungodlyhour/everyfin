' One change to a playlist, as Playlists.move and remove in the other clients. The server names an entry after its title
' and leaves out what this person may not see, so the whole order is read before anything is changed.
function playlistRequest(job as object) as object
    base = "/Playlists/"+job.edit.list
    if job.stage = invalid then return {path:base}
    if job.stage = "count" then return {path:base+"/Items?limit=0&userId="+job.user}
    if job.stage = "seen" then return {path:base+"/Items?enableImages=false&enableUserData=false&userId="+job.user}
    return job.steps[0]
end function

' Invalid as long as there is more to do, then the answer for the page.
function playlistAnswer(job as object, status as integer, data as dynamic) as dynamic
    if job.steps <> invalid
        if status < 200 or status >= 300 then return brokenStatus(status)
        job.steps.shift()
        if job.steps.count() = 0 then return 200
        return invalid
    end if
    if status <> 200 or not isMap(data) then return brokenStatus(status)
    if job.stage = invalid
        job.ids = []
        for each id in itemsOf(data.lookupCI("itemIds"))
            if not usableText(id) then return brokenStatus(status)
            job.ids.push(id)
        end for
        job.stage = "count"
        return invalid
    end if
    if job.stage = "count" and data.totalRecordCount <> job.ids.count()
        job.stage = "seen"
        return invalid
    end if
    seen = []
    known = invalid
    if job.stage = "seen"
        known = {}
        for each entry in itemsOf(data)
            if isMap(entry) and usableText(entry.id) then known[lcase(entry.id)] = true
        end for
    end if
    for i = 0 to job.ids.count()-1
        if known = invalid or known.doesExist(lcase(job.ids[i])) then seen.push(i)
    end for
    job.steps = playlistSteps(job.edit,job.ids,seen,known = invalid)
    if job.steps = invalid then return 409
    if job.steps.count() = 0 then return 200
    job.stage = "change"
    return invalid
end function

' Nothing to do when someone else took the entry out. Invalid when it cannot be told from another one and
' something in the list is hidden: writing the whole order would take that out for everyone.
function playlistSteps(edit as object, ids as object, seen as object, whole as boolean) as dynamic
    here = -1
    copies = 0
    for i = 0 to ids.count()-1
        if sameSource(ids[i],edit.item) then copies++
    end for
    for i = 0 to seen.count()-1
        if sameSource(ids[seen[i]],edit.item) and (here < 0 or abs(i-edit.first) < abs(here-edit.first)) then here = i
    end for
    if here < 0 then return []
    base = "/Playlists/"+edit.list
    if edit.last = invalid
        if copies = 1 then return [{path:base+"/Items?entryIds="+edit.item,method:"DELETE"}]
        if not whole then return invalid
        ids.delete(seen[here])
        return [{path:base,body:playlistOrder(ids)}]
    end if
    target = edit.last
    if target > seen.count()-1 then target = seen.count()-1
    if target = here then return []
    beside = target-1
    if beside < 0 then beside = 0
    clear = copies = 1
    for i = 0 to seen[beside]-1
        if sameSource(ids[i],ids[seen[beside]]) then clear = false
    end for
    if clear
        steps = []
        count = 1
        if target > here then count = seen[target]-seen[beside]
        for i = 1 to count
            steps.push({path:base+"/Items/"+edit.item+"/Move/"+target.toStr(),body:{}})
        end for
        return steps
    end if
    if not whole then return invalid
    moved = ids[seen[here]]
    ids.delete(seen[here])
    order = []
    for i = 0 to ids.count()
        if i = target then order.push(moved)
        if i < ids.count() then order.push(ids[i])
    end for
    return [{path:base,body:playlistOrder(order)}]
end function

function playlistOrder(ids as object) as object
    body = {}
    body["Ids"] = ids
    return body
end function
