' The libraries in their order and what can be set about each: libraries_page.dart and library_arrangement.dart. The server keeps
' it for every app.
function placeKind(view as object) as string
    if usableText(view.collectionType) then return lcase(view.collectionType)
    return ""
end function

' In collections and the like are only things that are new elsewhere.
function hasNews(view as object) as boolean
    if view.type = "Channel" then return false
    kind = placeKind(view)
    return kind <> "playlists" and kind <> "livetv" and kind <> "boxsets" and kind <> "folders"
end function

function landingKey(view as object) as string
    if placeKind(view) = "livetv" then return "landing-livetv"
    return "landing-"+view.id
end function

' The tabs of a library by the names of the official apps. The first one is written as nothing there.
function landingChoices(view as object, words as object) as object
    choices = []
    if placeKind(view) = "livetv"
        for each entry in [["guide",words.guide],["programs",words.programmes],["channels",words.channels],["recordings",words.recordings],["schedule",words.schedule],["seriestimers",words.series]]
            choices.push({value:entry[0],name:entry[1]})
        end for
        return choices
    end if
    places = rokuLibraries({items:[view]})
    if places.count() = 0 then return choices
    for each section in librarySections(places[0],words)
        key = section.key
        if key = "films" then key = "movies"
        if choices.count() = 0 then key = ""
        choices.push({value:key,name:section.name})
    end for
    return choices
end function

' Nothing where it opens as usual.
function landingName(view as object, kept as dynamic, words as object) as string
    if not isMap(kept) then return ""
    choices = landingChoices(view,words)
    for i = 1 to choices.count()-1
        if choices[i].value = kept[landingKey(view)] then return choices[i].name
    end for
    return ""
end function

function libraryDetail(view as object, configuration as object, kept as dynamic, words as object) as string
    if listedIn(configuration,"MyMediaExcludes",view.id) then return words.library_hidden
    facts = []
    name = landingName(view,kept,words)
    if name <> "" then facts.push(words.library_starts_on.replace("{tab}",name))
    if listedIn(configuration,"LatestItemsExcludes",view.id) then facts.push(words.library_left_out)
    return facts.join(" · ")
end function

function listedRow(field as string, id as string, icon as dynamic, name as string, configuration as object, flags as object) as object
    value = "off"
    if listedIn(configuration,field,id) then value = "on"
    row = choiceRow("listed",icon,name,value,flags)
    row.field = field
    row.listed = id
    return row
end function

function libraryRows(o as object, words as object, flags as object) as object
    rows = []
    view = o.view
    if o.mayChange
        if o.views.count() > 1 then rows.push({key:"move",icon:"move",name:words.move})
        rows.push(listedRow("MyMediaExcludes",view.id,"hidePicture",words.library_hide,o.configuration,flags))
        if hasNews(view) then rows.push(listedRow("LatestItemsExcludes",view.id,"home",words.library_leave_out,o.configuration,flags))
    end if
    choices = landingChoices(view,words)
    if isMap(o.kept) and choices.count() > 1 then rows.push(sharedRow(landingKey(view),"look",words.library_start,o.kept,choices[0].value,choices))
    return rows
end function

' Films, or series, of several folders can stand in one library.
function combineRows(folders as dynamic, configuration as object, flags as object) as object
    rows = []
    for each folder in itemsOf(folders)
        if isMap(folder) and usableText(folder.id) then rows.push(listedRow("GroupedFolders",folder.id,invalid,folder.name,configuration,flags))
    end for
    return rows
end function

' With one taken from its place and put where it is now.
function orderedIds(views as object, carried as object) as object
    ids = []
    for i = 0 to views.count()-1
        ids.push(views[carriedFrom(i,carried)].id)
    end for
    return ids
end function

' The sign of a library without a picture: iconOf in item_card.dart.
function viewIcon(view as object) as string
    signs = {movies:"movie", tvshows:"liveTv", livetv:"liveTv", boxsets:"collection", playlists:"queue", music:"music", musicvideos:"music", books:"book", homevideos:"photo", photos:"photo"}
    sign = signs[placeKind(view)]
    if sign = invalid then return "folder"
    return sign
end function

' Where live TV opens.
function landingTab(memory as dynamic) as string
    if not isMap(memory) or not isMap(memory.kept) then return "guide"
    tabs = {programs:"programmes", channels:"channels", recordings:"recordings", schedule:"schedule", seriestimers:"series"}
    chosen = memory.kept["landing-livetv"]
    if usableText(chosen) and tabs[chosen] <> invalid then return tabs[chosen]
    return "guide"
end function

' What somebody wants of Next up. Our plugin works out the day by itself.
function homePath(who as dynamic) as string
    again = "false"
    if setting(who,"rewatching") = "on" then again = "true"
    return "/everyfin/api/home/1?nextUpDays=" + setting(who,"next_up_days") + "&rewatching=" + again
end function

function nextUpWishes(who as dynamic, now as integer) as string
    wishes = ""
    days = val(setting(who,"next_up_days"),10)
    if days > 0
        since = CreateObject("roDateTime")
        since.fromSeconds(now - days * 86400)
        wishes = "&nextUpDateCutoff=" + left(since.toISOString(),19) + "Z"
    end if
    if setting(who,"rewatching") = "on" then wishes += "&enableRewatching=true"
    return wishes
end function
