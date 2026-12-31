' What Home suggests: home_suggestions.dart and suggestions.dart in packages/core. Films and series in turns, like those that
' somebody watched last.

' What the suggestions are for: the day, which begins at four in the morning, the libraries and those that have no part in them.
function suggestionBasis(now as integer, libraries as object, leftOut as object) as string
    day = CreateObject("roDateTime")
    day.fromSeconds(now - 4 * 3600)
    day.toLocalTime()
    parts = [left(day.toISOString(), 10)]
    for each library in libraries
        if usableText(library.id) then parts.push(library.id)
    end for
    parts.push("-")
    parts.append(leftOut)
    return parts.join(" ")
end function

' Libraries that are hidden, or left out of the rows with what is new.
function leftOutOfHome(configuration as object) as object
    ids = []
    for each list in [configuration.myMediaExcludes, configuration.latestItemsExcludes]
        for each id in itemsOf(list)
            ids.push(id.replace("-", ""))
        end for
    end for
    return ids
end function

' A library without a kind can have both. The server looks for likeness in all of them, so what is in those that are left out
' has to be known as well.
function suggestionParts(views as dynamic, leftOut as object, user as string) as object
    parts = []
    out = {}
    for each id in leftOut
        out[id] = true
    end for
    listed = "/Items?recursive=true&enableImages=false&enableTotalRecordCount=false&userId=" + user + "&parentId="
    for each view in itemsOf(views)
        if not isMap(view) or not usableText(view.id) or view.type = "Channel" then continue for
        isOut = out.doesExist(view.id)
        if not isOut and (view.collectionType = invalid or view.collectionType = "movies")
            parts.push({kind:"advice", path:"/Movies/Recommendations?userId=" + user + "&parentId=" + view.id + "&categoryLimit=6&itemLimit=20"})
        end if
        if view.collectionType <> invalid and view.collectionType <> "tvshows" then continue for
        if isOut
            parts.push({kind:"others", path:listed + view.id + "&includeItemTypes=Series&enableUserData=false"})
        else
            parts.push({kind:"watched", path:listed + view.id + "&includeItemTypes=Episode&filters=IsPlayed&sortBy=DatePlayed&sortOrder=Descending&limit=200"})
        end if
    end for
    return parts
end function

' The first of each list, then the second of each, and so on.
function takingTurns(lists as object) as object
    result = []
    at = 0
    isLeft = true
    while isLeft
        isLeft = false
        for each list in lists
            if at < list.count()
                result.push(list[at])
                isLeft = true
            end if
        end for
        at++
    end while
    return result
end function

' The three series watched last, one library after the other.
function similarParts(parts as object, user as string, words as object) as object
    lists = []
    for each part in parts
        if part.kind = "watched" then lists.push(part.last)
    end for
    similar = []
    for each series in takingTurns(lists)
        if similar.count() < 3 then similar.push({kind:"like", title:words.because_watched.replace("{name}", series.name), path:pictured("/Items/" + series.id + "/Similar?limit=20", user)})
    end for
    return similar
end function

' The four rows that are left, as titles and IDs.
function chosenSuggestions(parts as object, known as object) as object
    lists = []
    series = []
    for each part in parts
        if part.kind = "advice" then lists.push(part.rows)
        if part.kind = "like" then series.append(part.rows)
    end for
    lists.push(siftRows(series, known))
    chosen = []
    for each row in siftRows(takingTurns(lists), {})
        ids = []
        for each item in row.items
            ids.push(item.id)
        end for
        if chosen.count() < 4 then chosen.push({title:row.title, ids:ids})
    end for
    return chosen
end function

function suggestedPath(chosen as object, user as string) as string
    ids = []
    for each row in chosen
        ids.append(row.ids)
    end for
    return "/Items?userId=" + user + "&ids=" + ids.join(",") + "&enableTotalRecordCount=false&enableUserData=true&fields=Overview,MediaStreams&enableImageTypes=Primary,Thumb,Backdrop&imageTypeLimit=1"
end function

' Without those that are gone.
function suggestedRows(chosen as object, data as dynamic) as object
    found = {}
    for each item in itemsOf(data)
        if validCard(item) then found[item.id] = item
    end for
    rows = []
    for each row in chosen
        cards = []
        for each id in row.ids
            if found[id] <> invalid then cards.push(found[id])
        end for
        if cards.count() > 0 then rows.push({kind:"suggested", title:row.title, shape:"poster", items:cards, column:0, first:0})
    end for
    return rows
end function
