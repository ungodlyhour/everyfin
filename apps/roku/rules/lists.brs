' The ways to look at a library, each a tab: a list that can be ordered and narrowed down, or rows.
function librarySections(view as object, words as object) as object
    kind = view.collection
    favorites = {key:"favorites",name:words.favorites,only:"IsFavorite",shape:"poster"}
    collections = {key:"collections",name:words.collections,kinds:"BoxSet",shape:"poster"}
    playlists = {key:"playlists",name:words.playlists,kinds:"Playlist",shape:"square"}
    suggestions = {key:"suggestions",name:words.suggestions,rows:true}
    genres = {key:"genres",name:words.genres,rows:true}
    if kind = "movies"
        favorites.kinds = "Movie"
        return [{key:"films",name:words.films,kinds:"Movie",shape:"poster"},suggestions,favorites,collections,genres,studioSection("Movie",words.studios),playlists]
    else if kind = "tvshows"
        favorites.kinds = "Series"
        upcoming = {key:"upcoming",name:words.upcoming,rows:true}
        episodes = {key:"episodes",name:words.episodes,kinds:"Episode",shape:"wide"}
        return [{key:"series",name:words.series,kinds:"Series",shape:"poster"},suggestions,upcoming,favorites,episodes,genres,studioSection("Series",words.networks),collections,playlists]
    else if kind = "boxsets"
        favorites.kinds = "BoxSet"
        return [collections,favorites,genres]
    else if kind = "playlists"
        favorites.kinds = "Playlist"
        favorites.shape = "square"
        return [playlists,favorites]
    else if kind = "music"
        artists = {key:"artists",name:words.artists,kinds:"MusicArtist",shape:"round",music:true}
        performers = {key:"albumartists",name:words.album_artists,kinds:"MusicArtist",shape:"round",music:true,albumArtists:true}
        tunes = {key:"playlists",name:words.playlists,kinds:"Playlist",shape:"square",music:true}
        return [suggestions,albumSection(words),performers,artists,tunes,songSection(words),{key:"genres",name:words.genres,kinds:"MusicGenre",shape:"wide",music:true}]
    end if
    mixed = {key:"mixed",name:words.films_and_series,kinds:"Movie,Series",shape:"poster"}
    return [folderSection(words.folders),suggestions,mixed,collections,playlists]
end function

' What lies in a folder, with the folders before the rest.
function folderSection(name as string) as object
    return {key:"folders",name:name,kinds:"",folders:true,shape:"poster"}
end function

' Everything of a genre or a studio that can be watched.
function subjectSection(name as string) as object
    return {key:"about",name:name,kinds:"Movie,Series,BoxSet,Video",shape:"poster"}
end function

function studioSection(containing as string, name as string) as object
    return {key:"studios",name:name,kinds:"Studio",shape:"wide",containing:containing}
end function

function albumSection(words as object) as object
    return {key:"albums",name:words.albums,kinds:"MusicAlbum",shape:"square",music:true}
end function

function songSection(words as object) as object
    return {key:"songs",name:words.songs,kinds:"Audio",shape:"songRows",music:true}
end function

' Every order there is. The first direction is the usual one of each.
function listOrder(key as string, words as object) as object
    if key = "added" then return {name:words.sort_added,fields:"DateCreated,SortName",descending:true}
    if key = "episode_added" then return {name:words.sort_episode_added,fields:"DateLastContentAdded,SortName",descending:true}
    if key = "released" then return {name:words.sort_released,fields:"ProductionYear,PremiereDate,SortName",descending:true}
    if key = "rating" then return {name:words.sort_rating,fields:"CommunityRating,SortName",descending:true}
    if key = "critics" then return {name:words.sort_critics,fields:"CriticRating,SortName",descending:true}
    if key = "played" then return {name:words.sort_played,fields:"DatePlayed,SortName",descending:true}
    if key = "plays" then return {name:words.sort_plays,fields:"PlayCount,SortName",descending:true}
    if key = "runtime" then return {name:words.sort_runtime,fields:"Runtime,SortName",descending:false}
    if key = "age_rating" then return {name:words.sort_age_rating,fields:"OfficialRating,SortName",descending:false}
    if key = "random" then return {name:words.sort_random,fields:"Random",descending:false}
    if key = "title" then return {name:words.sort_title,fields:"Name",descending:false}
    if key = "album" then return {name:words.sort_album,fields:"Album,SortName",descending:false}
    if key = "artist" then return {name:words.sort_artist,fields:"Artist,Album,SortName",descending:false}
    if key = "album_artist" then return {name:words.album_artist,fields:"AlbumArtist,Album,SortName",descending:false}
    if key = "heard" then return {name:words.sort_heard,fields:"DatePlayed,SortName",descending:true}
    if key = "most_heard" then return {name:words.sort_most_heard,fields:"PlayCount,SortName",descending:true}
    return {name:words.sort_name,fields:"SortName",descending:false}
end function

' The orders that say something about what is in a list, the usual one first.
function listOrders(section as object) as object
    kinds = section.kinds
    if section.contents <> invalid then return []
    if section.music = true
        if kinds = "MusicAlbum" then return ["name","album_artist","released","added","rating","critics","random"]
        if kinds = "Audio" then return ["album","title","artist","album_artist","added","heard","most_heard","released","runtime","random"]
        return []
    end if
    if kinds = "Movie" then return ["name","added","released","rating","critics","played","plays","runtime","age_rating","random"]
    if kinds = "Series" then return ["name","added","episode_added","released","rating","played","age_rating","random"]
    if kinds = "BoxSet" then return ["name","added","released","rating","age_rating","random"]
    if kinds = "Playlist" then return ["name","added","released","runtime","random"]
    if kinds = "Studio" then return []
    if left(kinds,12) = "Movie,Series" then return ["name","added","episode_added","released","rating","critics","played","plays","runtime","age_rating","random"]
    return ["name","added","released","rating","played","plays","runtime","age_rating","random"]
end function

' Episodes stay with their series, and a series was watched when one of its episodes was.
function orderFields(key as string, section as object, words as object) as string
    fields = listOrder(key,words).fields
    if section.kinds = "Series" and key = "played" then return "SeriesDatePlayed,SortName"
    if instr(1,section.kinds,"Episode") > 0 then fields = fields.replace("SortName","SeriesSortName,SortName")
    if section.kinds = "Audio" and key = "released" then return "ProductionYear,PremiereDate,Album,SortName"
    if section.kinds = "Audio" and key = "runtime" then return "Runtime,Album,SortName"
    return fields
end function

function filterGroups(section as object) as object
    subjects = ["genres","years","ratings","tags"]
    kinds = section.kinds
    if section.contents <> invalid then return []
    if section.music = true
        if kinds = "Playlist" or kinds = "MusicGenre" then return []
        groups = ["liked"]
        groups.append(subjects)
        return groups
    end if
    if kinds = "Studio" then return []
    if kinds = "Playlist" then return ["status"]
    if kinds = "Movie" then return ["status","features","video","genres","studios","years","ratings","tags","audio","subtitles"]
    if kinds = "Series" or left(kinds,12) = "Movie,Series" then return ["status","series_status","features","video","genres","studios","years","ratings","tags","audio","subtitles"]
    if kinds = "Episode" then return ["status","episodes","features","video","genres","studios","years","ratings","tags","audio","subtitles"]
    groups = ["status"]
    groups.append(subjects)
    return groups
end function

function filterGroupName(group as string, words as object) as string
    if group = "status" then return words.filter_status
    if group = "liked" then return words.filter_liked
    if group = "series_status" then return words.filter_series_status
    if group = "episodes" then return words.filter_episodes
    if group = "features" then return words.filter_features
    if group = "video" then return words.filter_video
    if group = "genres" then return words.filter_genres
    if group = "studios" then return words.filter_studios
    if group = "years" then return words.filter_years
    if group = "ratings" then return words.filter_ratings
    if group = "tags" then return words.filter_tags
    if group = "audio" then return words.filter_audio
    return words.filter_subtitles
end function

' The choices that are the same on every server. Nothing can be both of two that rule each other out.
function fixedChoices(group as string, words as object) as object
    if group = "status"
        return [
            {value:"IsPlayed",name:words.filter_is_played,part:"filters",without:"IsUnplayed"}
            {value:"IsUnplayed",name:words.filter_is_unplayed,part:"filters",without:"IsPlayed"}
            {value:"IsFavorite",name:words.filter_is_favorite,part:"filters"}
            {value:"IsResumable",name:words.filter_is_resumable,part:"filters"}
        ]
    else if group = "liked"
        return [{value:"IsFavorite",name:words.filter_is_liked,part:"filters"}]
    else if group = "series_status"
        return [
            {value:"Continuing",name:words.filter_is_continuing,part:"seriesStatus"}
            {value:"Ended",name:words.filter_is_ended,part:"seriesStatus"}
            {value:"Unreleased",name:words.filter_is_unreleased,part:"seriesStatus"}
        ]
    else if group = "episodes"
        return [
            {value:"special",name:words.filter_is_special,query:"parentIndexNumber=0"}
            {value:"missing",name:words.filter_is_missing}
            {value:"unaired",name:words.filter_is_unaired}
        ]
    else if group = "features"
        return [
            {value:"subtitles",name:words.filter_is_subtitles,query:"hasSubtitles=true"}
            {value:"trailers",name:words.filter_is_trailers,query:"hasTrailer=true"}
            {value:"extras",name:words.filter_is_extras,query:"hasSpecialFeature=true"}
            {value:"songs",name:words.filter_is_theme_songs,query:"hasThemeSong=true"}
            {value:"videos",name:words.filter_is_theme_videos,query:"hasThemeVideo=true"}
        ]
    else if group = "video"
        return [
            {value:"sd",name:words.filter_is_sd,query:"isHd=false",without:"hd"}
            {value:"hd",name:words.filter_is_hd,query:"isHd=true",without:"sd"}
            {value:"uhd",name:words.filter_is_uhd,query:"is4K=true"}
            {value:"depth",name:words.filter_is_three_d,query:"is3D=true"}
            {value:"Dvd",name:words.filter_is_dvd,part:"videoTypes"}
            {value:"BluRay",name:words.filter_is_blu_ray,part:"videoTypes"}
            {value:"Iso",name:words.filter_is_iso,part:"videoTypes"}
        ]
    end if
    return []
end function

' Chooses something in a group, or takes it away again. A group without choices is gone.
function toggleChoice(choices as object, group as string, value as string, without = "" as dynamic) as object
    result = {}
    result.append(choices)
    kept = []
    had = false
    for each other in itemsOf(choices[group])
        if other = value then had = true
        if other <> value and other <> without then kept.push(other)
    end for
    if not had then kept.push(value)
    result.delete(group)
    if kept.count() > 0 then result[group] = kept
    return result
end function

function chosenWords(choices as object, group as string, names as object, words as object) as string
    chosen = []
    fixed = {}
    for each choice in fixedChoices(group,words)
        fixed[choice.value] = choice.name
    end for
    for each value in itemsOf(choices[group])
        if fixed[value] <> invalid
            chosen.push(fixed[value])
        else if names[value] <> invalid
            chosen.push(names[value])
        else
            chosen.push(value)
        end if
    end for
    if chosen.count() = 0 then return words.any
    return chosen.join(", ")
end function

' What someone chose, as the server takes it. Names can have a comma in them, so those are parted by a bar.
function choicesQuery(choices as object, only as dynamic, words as object) as string
    parts = {filters:[],seriesStatus:[],videoTypes:[]}
    if usableText(only) then parts.filters.push(only)
    query = ""
    for each group in ["status","liked","series_status","episodes","features","video"]
        for each choice in fixedChoices(group,words)
            for each value in itemsOf(choices[group])
                if value = choice.value
                    if choice.part = invalid
                        if choice.query <> invalid then query += "&"+choice.query
                    else
                        known = false
                        for each other in parts[choice.part]
                            if other = value then known = true
                        end for
                        if not known then parts[choice.part].push(value)
                    end if
                end if
            end for
        end for
    end for
    for each part in ["filters","seriesStatus","videoTypes"]
        if parts[part].count() > 0 then query += "&"+part+"="+parts[part].join(",")
    end for
    for each pair in [["genres","genres"],["studios","studios"],["ratings","officialRatings"],["tags","tags"],["audio","audioLanguages"],["subtitles","subtitleLanguages"]]
        values = []
        for each value in itemsOf(choices[pair[0]])
            values.push(value.encodeUriComponent())
        end for
        glue = "%7C"
        if pair[0] = "audio" or pair[0] = "subtitles" then glue = ","
        if values.count() > 0 then query += "&"+pair[1]+"="+values.join(glue)
    end for
    if itemsOf(choices.years).count() > 0 then query += "&years="+choices.years.join(",")
    return query
end function

' Episodes the server only knows of are left out unless someone asks for them.
function missingQuery(choices as object) as string
    missing = false
    unaired = false
    for each value in itemsOf(choices.episodes)
        if value = "missing" then missing = true
        if value = "unaired" then unaired = true
    end for
    if missing and unaired then return "&isMissing=true"
    if missing then return "&isMissing=true&isUnaired=false"
    if unaired then return "&isUnaired=true"
    return "&isMissing=false"
end function

' Where what can be chosen in a group comes from. One answer has it for four of them.
function choicesPath(grid as object, group as string, user as string) as string
    section = grid.sections[grid.section]
    path = "?userId="+user
    if section.kinds <> "" then path += "&includeItemTypes="+section.kinds
    if grid.view.id <> invalid then path += "&parentId="+grid.view.id
    if group = "studios" then return "/Studios"+path+"&enableImages=false&enableUserData=false&enableTotalRecordCount=false"
    if group = "audio" or group = "subtitles" then return "/Items/Filters2"+path
    return "/Items/Filters"+path
end function

' The names in such an answer, the newest years first, as those are looked for most.
function offeredChoices(group as string, data as dynamic) as object
    offered = []
    if not isMap(data) then return offered
    list = data.lookupCI(group)
    if group = "ratings" then list = data.officialRatings
    if group = "studios" then list = data.items
    if group = "audio" then list = data.audioLanguages
    if group = "subtitles" then list = data.subtitleLanguages
    for each entry in itemsOf(list)
        if isMap(entry)
            if group = "studios" and usableText(entry.name)
                offered.push({value:entry.name,name:entry.name})
            else if usableText(entry.value)
                name = entry.value
                if usableText(entry.name) then name = entry.name
                offered.push({value:entry.value,name:name})
            end if
        else if group = "years"
            offered.unshift({value:entry.toStr(),name:entry.toStr()})
        else if usableText(entry)
            offered.push({value:entry,name:entry})
        end if
    end for
    return offered
end function

' How a list was left. "here" is what only this TV knows of that.
function listMemory(section as object, words as object, kept = invalid as dynamic, name = "" as string, here = {} as object) as object
    usual = listOrders(section)
    order = "name"
    if usual.count() > 0 then order = usual[0]
    state = {order:order,choices:recalledChoices(here.choices,section),names:here.bare <> true,wide:section.shape = "wide"}
    if section.music = true
        for each key in usual
            if key = here.order then state.order = key
        end for
        if here.turned = true then state.descending = not listOrder(state.order,words).descending
    end if
    if name = "" or not isMap(kept) then return state
    if usableText(kept[name + "-_view"])
        ' The official apps add Card for the same picture with a border.
        look = kept[name + "-_view"].replace("Card","")
        if look = "Thumb" then state.wide = true
        if look = "Poster" then state.wide = false
    end if
    if not usableText(kept[name]) or left(kept[name].trim(),1) <> "{" then return state
    answer = parseJson(kept[name])
    if not isMap(answer) or not usableText(answer.sortBy) or not usableText(answer.sortOrder) then return state
    first = answer.sortBy.split(",")[0]
    for each key in usual
        if orderFields(key,section,words).split(",")[0] = first
            state.order = key
            state.descending = answer.sortOrder = "Descending"
        end if
    end for
    return state
end function

' What the choices for a list are kept under on the server, as in the official apps. Lists without a library have none.
function keptName(view as object, section as object) as string
    if not usableText(view.id) or section.music = true or section.key = "about" then return ""
    key = section.key
    if key = "films" then key = "movies"
    if key = "collections" and view.collection = "movies" then key = "moviecollections"
    return view.id + "-" + key
end function

function recalledChoices(kept as dynamic, section as object) as object
    choices = {}
    if not isMap(kept) then return choices
    for each group in filterGroups(section)
        values = []
        for each value in itemsOf(kept[group])
            if usableText(value) then values.push(value)
        end for
        if values.count() > 0 then choices[group] = values
    end for
    return choices
end function

' What this TV keeps how a list was left under. Some music belongs to no library. The page of a folder keeps nothing.
function ownName(grid as object) as string
    section = grid.sections[grid.section]
    if section.key = "about" then return ""
    if section.music = true and usableText(grid.view.id) then return grid.view.id + "-" + section.key
    if section.music = true then return section.key
    if grid.heading <> invalid then return ""
    return keptName(grid.view,section)
end function

' What the server does not keep: filters, whether there are names, and the order of music. Only what is unlike the usual.
function leftHere(grid as object, words as object) as object
    left = grid.left
    section = grid.sections[grid.section]
    here = {}
    if left.choices.count() > 0 and usableText(grid.view.id) then here.choices = left.choices
    if not left.names then here.bare = true
    if section.music <> true then return here
    orders = listOrders(section)
    if orders.count() > 0 and left.order <> orders[0] then here.order = left.order
    if isTurned(grid,words) <> listOrder(left.order,words).descending then here.turned = true
    return here
end function

function keptOrder(grid as object, words as object) as string
    way = "Ascending"
    if isTurned(grid,words) then way = "Descending"
    q = chr(34)
    return "{" + q + "SortBy" + q + ":" + q + orderFields(grid.left.order,grid.sections[grid.section],words) + q + "," + q + "SortOrder" + q + ":" + q + way + q + "}"
end function

' The tab that a library opens with.
function startSection(view as object, sections as object, kept as dynamic) as integer
    if not isMap(kept) or not usableText(view.id) then return 0
    for i = 0 to sections.count() - 1
        key = sections[i].key
        if key = "films" then key = "movies"
        if kept["landing-" + view.id] = key then return i
    end for
    return 0
end function

sub useSection(grid as object, index as integer)
    grid.section = index
    section = grid.sections[index]
    grid.pages = {}
    grid.total = invalid
    grid.ids = invalid
    grid.starts = invalid
    grid.index = 0
    grid.row = 0
    grid.tool = 0
    if section.rows = true then return
    key = section.key
    if grid.view.id <> invalid then key = grid.view.id+key
    if grid.memory[key] = invalid then grid.memory[key] = listMemory(section,m.words,grid.memory.kept,keptName(grid.view,section),keptUnder(grid.memory.lists,ownName(grid)))
    grid.left = grid.memory[key]
end sub

function isTurned(grid as object, words as object) as boolean
    if grid.left.descending <> invalid then return grid.left.descending
    return listOrder(grid.left.order,words).descending
end function

' The same order once more turns it around.
sub chooseOrder(grid as object, order as string, words as object)
    if grid.left.order <> order
        grid.left.order = order
        grid.left.descending = invalid
    else if order <> "random"
        grid.left.descending = not isTurned(grid,words)
    end if
    grid.starts = invalid
end sub

function isNarrowed(grid as object) as boolean
    return grid.starts <> invalid or grid.left.choices.count() > 0
end function

' In that order each letter has one place in the list. With folders before the rest it has two.
function inNameOrder(grid as object) as boolean
    return grid.left.order = "name" and grid.sections[grid.section].folders <> true
end function

function hasLetters(grid as object, least as integer) as boolean
    section = grid.sections[grid.section]
    if section.contents <> invalid then return false
    if section.rows = true or section.kinds = "Episode" or section.kinds = "Audio" or section.kinds = "MusicGenre" then return false
    if section.music = true and section.kinds = "Playlist" then return false
    return grid.starts <> invalid or (grid.total <> invalid and grid.total >= least)
end function

function listShape(grid as object) as string
    section = grid.sections[grid.section]
    if section.rows = true then return "poster"
    if section.music = true then return section.shape
    if grid.left.wide then return "wide"
    if section.shape = "wide" then return "poster"
    return section.shape
end function

' A list has one source, some kinds of which the server keeps apart from what lies in a library.
function sectionPath(grid as object, user as string, words as object) as string
    section = grid.sections[grid.section]
    if section.contents = "Recordings" then return "/LiveTv/Recordings?userId="+user+"&isInProgress=false"
    path = "/Items"
    if section.kinds = "Studio" then path = "/Studios"
    if section.kinds = "MusicGenre" then path = "/Genres"
    if section.kinds = "MusicArtist" then path = "/Artists"
    if section.albumArtists = true then path = "/Artists/AlbumArtists"
    apart = path <> "/Items"
    path += "?userId="+user
    if grid.view.id <> invalid and not (section.music = true and section.kinds = "Playlist") then path += "&parentId="+grid.view.id
    if section.kinds = "Studio" then path += "&includeItemTypes="+section.containing
    if section.kinds = "Episode" then path += missingQuery(grid.left.choices)
    if section.music = true and section.kinds = "Playlist" then path += "&mediaTypes=Audio"
    if usableText(grid.about) then path += "&"+grid.about+"&collapseBoxSetItems=false"
    if not apart and section.folders <> true then path += "&recursive=true&includeItemTypes="+section.kinds
    return path+choicesQuery(grid.left.choices,section.only,words)
end function

function startsQuery(letter as dynamic) as string
    if letter = invalid then return ""
    if letter = "#" then return "&nameLessThan=A"
    return "&nameStartsWith="+letter
end function

function orderQuery(grid as object, words as object) as string
    section = grid.sections[grid.section]
    if listOrders(section).count() = 0
        if section.music = true then return "&sortBy=SortName"
        return ""
    end if
    direction = "Ascending"
    if isTurned(grid,words) then direction = "Descending"
    fields = orderFields(grid.left.order,section,words)
    if section.folders = true then return "&sortBy=IsFolder,"+fields+"&sortOrder=Ascending,"+direction
    return "&sortBy="+fields+"&sortOrder="+direction
end function

function pagingQuery(start as integer, limit as integer) as string
    return "&enableTotalRecordCount=true&enableUserData=true&enableImageTypes=Primary,Thumb,Backdrop&imageTypeLimit=1&startIndex="+start.toStr()+"&limit="+limit.toStr()
end function

' The server mixes again for every page. So a random list asks once for the whole order, and each page by its names.
function mixedPath(grid as object, user as string, words as object) as string
    return sectionPath(grid,user,words)+startsQuery(grid.starts)+"&sortBy=Random&enableImages=false&enableUserData=false&enableTotalRecordCount=false"
end function

' Everything of a list that can be played, or nothing where that makes no sense.
function playablePath(grid as object, user as string, words as object, mixed as boolean) as string
    section = grid.sections[grid.section]
    order = orderQuery(grid,words)
    limit = "&limit=300"
    if mixed then order = "&sortBy=Random"
    tail = "&enableTotalRecordCount=false&enableImageTypes=Primary,Thumb,Backdrop&imageTypeLimit=1"+limit
    if section.contents <> invalid then return ""
    if section.kinds = "Movie" or section.kinds = "Episode" or section.kinds = "Audio" then return sectionPath(grid,user,words)+startsQuery(grid.starts)+order+tail
    if grid.view.id = invalid or usableText(grid.about) or usableText(section.only) or isNarrowed(grid) then return ""
    if section.kinds = "Series"
        if not mixed then order = "&sortBy=SeriesSortName,ParentIndexNumber,IndexNumber"
        return "/Items?userId="+user+"&parentId="+grid.view.id+"&recursive=true&includeItemTypes=Episode&isMissing=false"+order+tail
    end if
    if section.kinds = "MusicAlbum" and mixed then return "/Items?userId="+user+"&parentId="+grid.view.id+"&recursive=true&includeItemTypes=Audio"+order+tail
    return ""
end function

function listTools(grid as object, words as object) as object
    section = grid.sections[grid.section]
    tools = []
    if section.contents = "Recordings" then return tools
    orders = listOrders(section)
    hasItems = grid.total <> invalid and grid.total > 0
    if section.music = true
        if hasItems
            whole = isMap(grid.whole) and not isNarrowed(grid)
            if section.kinds = "Audio" or whole then tools.push({key:"play",label:words.play,icon:"play"})
            if section.kinds = "Audio" or whole or (section.kinds = "MusicAlbum" and not isNarrowed(grid)) then tools.push({key:"shuffle",label:words.shuffle,icon:"shuffle"})
            if whole then tools.push({key:"mix",label:words.instant_mix,icon:"mix"})
        end if
    end if
    if orders.count() > 0
        arrow = "ascending"
        if isTurned(grid,words) then arrow = "descending"
        if grid.left.order = "random" then arrow = "sort"
        tools.push({key:"order",label:words.sort+": "+listOrder(grid.left.order,words).name,icon:arrow})
    end if
    if filterGroups(section).count() > 0
        name = words.filter
        count = grid.left.choices.count()
        if count > 0 then name = words.filter_count.replace("{count}",count.toStr())
        tools.push({key:"filter",label:name,icon:"filter"})
    end if
    if section.music = true then return tools
    tools.push({key:"look",label:"",icon:"look"})
    if hasItems and playablePath(grid,"",words,false) <> ""
        tools.push({key:"play",label:"",icon:"play"})
        tools.push({key:"shuffle",label:"",icon:"shuffle"})
    end if
    if hasItems and grid.total > 1 and (section.kinds = "Movie" or section.kinds = "Series" or section.kinds = "Movie,Series") then tools.push({key:"surprise",label:"",icon:"surprise"})
    if grid.heading = invalid and section.contents = invalid then tools.push({key:"search",label:"",icon:"search"})
    return tools
end function

' Something this person has not seen, or anything at all once there is no more of that.
function surprisePath(grid as object, user as string, words as object, seen as boolean) as string
    choices = grid.left.choices
    decided = false
    for each value in itemsOf(choices.status)
        if value = "IsPlayed" or value = "IsUnplayed" then decided = true
    end for
    if seen and decided then return ""
    if not decided
        state = "IsUnplayed"
        if seen then state = "IsPlayed"
        grid.left.choices = toggleChoice(choices,"status",state)
    end if
    path = sectionPath(grid,user,words)+startsQuery(grid.starts)+"&sortBy=Random&limit=2&enableTotalRecordCount=false&enableImages=false"
    grid.left.choices = choices
    return path
end function

' A page that was opened from a list, with its name where the places are otherwise.
' The titles of a random page come in the order of the server, and some may be gone since.
function inOrder(ids as object, start as integer, size as integer, items as object) as object
    found = {}
    for each item in items
        found[item.id] = item
    end for
    ordered = []
    for i = start to start+size-1
        if i < ids.count() then ordered.push(found[ids[i]])
    end for
    return ordered
end function

function listPage(parent as dynamic, view as object, section as object, memory as object) as object
    grid = {view:view,sections:[section],memory:memory,focus:"cards",place:1,heading:view.name}
    if parent <> invalid
        grid.parent = parent
        grid.place = parent.place
    end if
    useSection(grid,0)
    return grid
end function
