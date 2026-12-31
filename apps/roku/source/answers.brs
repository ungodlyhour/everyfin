function isMap(value as dynamic) as boolean
    return type(value) = "roAssociativeArray"
end function

function itemsOf(answer as dynamic) as object
    if isMap(answer) then answer = answer.items
    if type(answer) = "roArray" then return answer
    return []
end function

function usableText(value as dynamic) as boolean
    return getInterface(value,"ifString") <> invalid and value.trim() <> ""
end function

function validCard(item as dynamic) as boolean
    return isMap(item) and usableText(item.id) and usableText(item.name)
end function

function libraryTitle(item as dynamic) as boolean
    return validCard(item) and (item.type = "Movie" or item.type = "Series")
end function

function libraryCard(item as dynamic) as boolean
    if not validCard(item) then return false
    kind = item.type
    if kind = "Movie" or kind = "Series" or kind = "Season" or kind = "Episode" or kind = "Recording" or kind = "Video" or kind = "MusicVideo" or kind = "Person" then return true
    if kind = "MusicAlbum" or kind = "MusicArtist" or kind = "MusicGenre" or kind = "Audio" then return true
    return kind = "BoxSet" or kind = "Playlist" or kind = "Studio" or kind = "Folder" or kind = "CollectionFolder"
end function

function validLibraryPage(cards as dynamic) as boolean
    if type(cards) <> "roArray" then return false
    for each card in cards
        if not validCard(card) or not usableText(card.type) then return false
    end for
    return true
end function

' Parsed JSON finds a key only as it is written, except through a dot or lookupCI.
sub replaceField(data as object,key as string,value as dynamic)
    for each field in data
        if lcase(field) = lcase(key)
            data.addReplace(field,value)
            return
        end if
    end for
end sub

' Anybody in the network can answer as a server, and Roku ends an app that takes one type for another.
sub keepUsable(data as object, key as string)
    if data.lookupCI(key) <> invalid and not usableText(data.lookupCI(key)) then replaceField(data,key,invalid)
end sub

function isYesOrNo(value as dynamic) as boolean
    return getInterface(value,"ifBoolean") <> invalid
end function

' Keep optional metadata optional. Drop a broken child without shifting a
' paged collection or mistaking an empty success for a lost connection.
sub cleanChildren(parent as object, field as string, required as string)
    list = parent.lookupCI(field)
    if list = invalid then return
    if type(list) <> "roArray"
        replaceField(parent,field,[])
        return
    end if
    for i = list.count()-1 to 0 step -1
        child = list[i]
        if required = "text"
            good = usableText(child)
        else
            good = isMap(child) and (required = "" or usableText(child.lookupCI(required)))
        end if
        if not good then list.delete(i)
    end for
end sub

function openedStream(answer as dynamic) as dynamic
    if type(answer) <> "roAssociativeArray" or type(answer.mediaSources) <> "roArray" then return invalid
    for each source in answer.mediaSources
        if isMap(source) and usableText(source.liveStreamId) then return source
    end for
    return invalid
end function

function playableLiveSource(answer as dynamic) as dynamic
    source = openedStream(answer)
    if source = invalid or not usableText(answer.playSessionId) or not usableText(source.id) then return invalid
    if not usableText(source.transcodingUrl) or left(source.transcodingUrl,1) <> "/" then return invalid
    return source
end function

function recordingSource(answer as dynamic) as dynamic
    if not isMap(answer) or not usableText(answer.playSessionId) then return invalid
    for each source in itemsOf(answer.mediaSources)
        if not isMap(source) or not usableText(source.id) or usableText(source.liveStreamId) then continue for
        if usableText(source.transcodingUrl) and left(source.transcodingUrl,1) = "/" then return source
    end for
    return invalid
end function

sub cleanMedia(item as object)
    cleanChildren(item,"mediaSources","id")
    cleanChildren(item,"mediaStreams","type")
    for each source in itemsOf(item.mediaSources)
        cleanChildren(source,"mediaStreams","type")
    end for
    cleanChildren(item,"chapters","")
end sub

function requiredFlags(data as object, keys as object) as boolean
    for each key in keys
        if type(data.lookupCI(key)) <> "Boolean" and type(data.lookupCI(key)) <> "roBoolean" then return false
    end for
    return true
end function

' These fields are present even at their defaults on both supported servers.
' Language preferences and custom display values can legitimately be null.
function completeConfiguration(data as object) as boolean
    config = data.configuration
    if not usableText(data.id) or not isMap(config) or not usableText(config.subtitleMode) then return false
    for each key in ["GroupedFolders","LatestItemsExcludes","MyMediaExcludes","OrderedViews"]
        if type(config.lookupCI(key)) <> "roArray" then return false
        for each id in config.lookupCI(key)
            if not usableText(id) then return false
        end for
    end for
    for each key in ["AudioLanguagePreference","SubtitleLanguagePreference","CastReceiverId"]
        if config.lookupCI(key) <> invalid and getInterface(config.lookupCI(key),"ifString") = invalid then return false
    end for
    return requiredFlags(config,["PlayDefaultAudioTrack","DisplayMissingEpisodes","DisplayCollectionsView","EnableLocalPassword",
        "HidePlayedInLatest","RememberAudioSelections","RememberSubtitleSelections","EnableNextEpisodeAutoPlay"])
end function

function completePreferences(data as object, client as string) as boolean
    if not usableText(data.id) or data.client <> client or not isMap(data.customPrefs) then return false
    if not usableText(data.sortBy) or not usableText(data.sortOrder) or not usableText(data.scrollDirection) then return false
    for each key in ["PrimaryImageWidth","PrimaryImageHeight"]
        if getInterface(data.lookupCI(key),"ifInt") = invalid then return false
    end for
    for each key in data.customPrefs
        if data.customPrefs[key] <> invalid and getInterface(data.customPrefs[key],"ifString") = invalid then return false
    end for
    return requiredFlags(data,["RememberIndexing","RememberSorting","ShowBackdrop","ShowSidebar"])
end function

' Jellyfin replaces a whole timer or rule, so one without its usual fields is not written back.
function completePlan(data as object) as boolean
    if not usableText(data.id) then return false
    for each key in ["PrePaddingSeconds","PostPaddingSeconds"]
        if getInterface(data.lookupCI(key),"ifInt") = invalid then return false
    end for
    return true
end function

function acceptAnswer(kind as string, data as dynamic) as boolean
    if kind = "ownPassword" or kind = "ownPicture" then return true
    if kind = "ownApproval" or kind = "ownApprove" then return isYesOrNo(data)
    if kind = "ownPeople" then return type(data) = "roArray"
    if kind = "songMark" or kind = "cardMark" or kind = "cardDrop" or kind = "cardForget" or kind = "cardJoin" or kind = "cardLeave" or kind = "cardGone" or kind = "cardRefresh" or kind = "cardFile" or kind = "cardFileGone" or kind = "entryChange" or kind = "neighbour" or kind = "looked" or kind = "entryCode" or kind = "entryOutdated" or kind = "entry" or kind = "farewell" then return true
    if kind = "lyrics" then return isMap(data) and type(data.lyrics) = "roArray"
    if kind = "queue" or kind = "show" or kind = "gather" or kind = "songs" or kind = "recordPart" or kind = "shelf" or kind = "advice" or kind = "genreRow" or kind = "mixed" or kind = "surprise" or kind = "playList" or kind = "public" or kind = "row" or kind = "segments" or kind = "following" or kind = "earlier" or kind = "intros" or kind = "cultures" or kind = "found" or kind = "conversion" or kind = "folders"
        if type(data) = "roArray" then return true
        return isMap(data) and type(data.items) = "roArray"
    end if
    if kind = "configuration" then return isMap(data) and completeConfiguration(data)
    if kind = "choices" then return isMap(data) and completePreferences(data,"everyfin")
    if kind = "sections" or kind = "kept" then return isMap(data) and completePreferences(data,"emby")
    if kind = "mark" or kind = "videoMark" or kind = "recordMark" or kind = "stationMark" or kind = "timerChange" or kind = "remember" or kind = "liveStart" or kind = "livePulse" then return true
    if not isMap(data) then return false
    if kind = "offered" or kind = "pinSections" or kind = "redeem" then return true
    if kind = "place" or kind = "colours" then return true
    if kind = "speed" then return data.bits <> invalid
    if kind = "captions" then return type(data.from) = "roArray"
    if kind = "forgot" then return usableText(data.action)
    if kind = "about" then return isMap(data.features)
    if kind = "wishes" then return isMap(data.configuration)
    if kind = "debug" then return usableText(data.state)
    if kind = "software" then return usableText(data.version)
    if kind = "report" then return usableText(data.fileName)
    if kind = "pin" then return usableText(data.id)
    if kind = "cardFacts" then return validCard(data) and usableText(data.type)
    if kind = "probe" or kind = "seek" or kind = "refuser" or kind = "entryServer"
        keepUsable(data,"serverName")
        if not isYesOrNo(data.startupWizardCompleted) then replaceField(data,"startupWizardCompleted",false)
        return usableText(data.id) and usableText(data.version)
    end if
    if kind = "pinIdentity" then return usableText(data.id) and usableText(data.serverId)
    if kind = "poll" or kind = "latePoll" or kind = "entryState" then return isYesOrNo(data.authenticated)
    if kind = "tvAccess" or kind = "hints" then return isMap(data.policy)
    if kind = "tvClock" then return usableText(data.responseTransmissionTime)
    if kind = "tvEnd" then return usableText(data.endDate)
    if kind = "arrangement" or kind = "onShelf" or kind = "plans" or kind = "filled" or kind = "rulePlans" or kind = "coming" or kind = "running" or kind = "activeTimers" or kind = "possibleVersions" or kind = "joinLists" or kind = "work" or kind = "subject" then return type(data.items) = "roArray"
    if kind = "recordedVersion" then return usableText(data.id) and usableText(data.timerId)
    if kind = "recordOpen" then return recordingSource(data) <> invalid
    if kind = "liveList" then return data.length <> invalid and data.first <> invalid
    if kind = "synopsis" or kind = "timerRefresh" then return usableText(data.id)
    if kind = "timerState" or kind = "rule" then return usableText(data.id)
    if kind = "plan" then return completePlan(data)
    if kind = "signIn" or kind = "guest" or kind = "lateIn" or kind = "entryIn"
        if not validCard(data.user) then return false
        keepUsable(data.user,"primaryImageTag")
        return usableText(data.accessToken)
    end if
    if kind = "branding" then return isMap(data)
    if kind = "code" then return usableText(data.code) and usableText(data.secret)
    if kind = "home" then return type(data.rows) = "roArray"
    if kind = "entryRight" or kind = "joinRight" then return data.canEdit <> invalid
    if kind = "library" or kind = "entries" or kind = "contents" then return data.totalRecordCount <> invalid and validLibraryPage(data.items)
    if kind = "beforeLetter" or kind = "ownLetter" then return data.totalRecordCount <> invalid
    if kind = "lineup" or kind = "inside" or kind = "liked" or kind = "find" or kind = "numbers" or kind = "views" or kind = "stations" or kind = "schedule" or kind = "seasons" or kind = "nextEpisode" or kind = "seasonEpisodes" or kind = "shuffle" or kind = "soon" or kind = "similar" or kind = "example" or kind = "suggested" or kind = "pinned"
        return type(data.items) = "roArray"
    end if
    if kind = "title" or kind = "arrived"
        if not validCard(data) or not usableText(data.type) then return false
        if data.type = "Season" and not usableText(data.seriesId) then return false
        for each key in ["people","studios","genreItems","albumArtists","artistItems"]
            cleanChildren(data,key,"name")
        end for
        for each key in ["taglines","genres","productionLocations","tags"]
            cleanChildren(data,key,"text")
        end for
        cleanMedia(data)
        return true
    else if kind = "liveOpen"
        source = playableLiveSource(data)
        if source = invalid then return false
        data.mediaSources = [source]
        cleanMedia(data)
        return true
    else if kind = "stream"
        cleanMedia(data)
        ' Without any the server says why.
        return itemsOf(data.mediaSources).count() > 0 or usableText(data.errorCode)
    else if kind = "timeline" or kind = "version" or kind = "versionPlace"
        cleanMedia(data)
        cleanChildren(data,"people","name")
        return usableText(data.id)
    else if kind = "cut"
        return usableText(data.start) and (data.version = invalid or (isMap(data.version) and usableText(data.version.id)))
    else if kind = "programmeInfo" or kind = "showing"
        return validCard(data) and usableText(data.channelId)
    else if kind = "timerDefaults"
        return usableText(data.programId)
    end if
    return false
end function
