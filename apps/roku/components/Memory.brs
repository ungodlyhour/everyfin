' What the profile says about sounds and subtitles, and what the person may do. It is asked for once the first page is there, and until then all is kept.
sub askWishes()
    if m.sync = invalid or m.wishes.askedFor = m.sync.serial then return
    m.wishes.askedFor = m.sync.serial
    ask("wishes","/Users/Me",invalid,m.sync.serial)
    ask("place","/System/Endpoint",invalid,m.sync.serial)
    ask("kept","/DisplayPreferences/usersettings?userId=" + m.user + "&client=emby",invalid,m.sync.serial)
end sub

sub wishesReply(reply as object, ok as boolean)
    if not ok or m.sync = invalid or reply.index <> m.sync.serial then return
    knowPerson(reply.data)
    if (m.suggested = invalid or m.suggested.user <> m.user) and m.rows.count() > 0 then fetchSuggested()
end sub

' Where this TV is, seen from the server.
sub placeReply(reply as object, ok as boolean)
    if m.sync = invalid or reply.index <> m.sync.serial then return
    m.away = ok and isMap(reply.data) and reply.data.isInNetwork = false
end sub

sub knowPerson(data as object)
    m.profile = data.configuration
    renewWishes()
    m.configuration = invalid
    if completeConfiguration(data) then m.configuration = data.configuration
    policy = data.policy
    m.policy = policy
    checkUnnoted()
    m.converts = not isMap(policy) or policy.enableVideoPlaybackTranscoding <> false
    m.convertsSound = not isMap(policy) or policy.enableAudioPlaybackTranscoding <> false
    m.mayChange = isMap(policy) and (policy.isAdministrator = true or policy.enableUserPreferenceAccess = true)
    m.administers = isMap(policy) and policy.isAdministrator = true
    m.subtitles = m.administers or (isMap(policy) and policy.enableSubtitleManagement = true)
    m.collects = m.administers or (isMap(policy) and policy.enableCollectionManagement = true)
end sub

' Some of it is kept with our own settings.
sub renewWishes()
    asked = m.wishes.askedFor
    m.wishes = trackWishes(m.profile,m.current)
    m.wishes.askedFor = asked
end sub

' What was chosen for a series counts more than what was chosen just now in something else.
function chosenFor(item as object) as object
    ofSeries = seriesTracks(m.current,item.seriesId)
    if m.chosen = invalid then return ofSeries
    if item.seriesId = m.chosen.seriesId then return mergedTracks(m.chosen.tracks,ofSeries)
    return mergedTracks(ofSeries,m.chosen.tracks)
end function

' What was chosen for its series, or "chosen" where it follows something else. "own" has the numbers of those that are settled, as
' when somebody chose them by hand.
sub recallTracks(item as object, own = {} as object, chosen = invalid as dynamic)
    if item.picked <> invalid or not playable(item) then return
    if chosen = invalid then chosen = seriesTracks(m.current,item.seriesId)
    picked = recalledTracks(chosen,fileOf(item),m.wishes)
    ' The second one belongs to the first.
    if own.subtitle <> invalid then picked.delete("second")
    picked.append(own)
    wishTracks(picked,item,fileOf(item),m.wishes)
    item.recalled = {}
    for each key in picked
        if own[key] = invalid then item.recalled[key] = true
    end for
    if picked.count() > 0 then item.picked = picked
end sub

' What merely happened to be on is nobody's wish.
sub rememberTrack(item as object, option as object)
    traits = traitsOfOption(option,fileOf(item),m.wishes)
    if traits.count() = 0 then return
    m.chosen = {seriesId:item.seriesId, tracks:mergedTracks(traits,chosenFor(item))}
    if m.unnoted or not usableText(item.seriesId) then return
    keepSeriesTracks(m.current,item.seriesId,mergedTracks(traits,seriesTracks(m.current,item.seriesId)))
    cacheChoices()
end sub

' Somebody has asked for something else to play. What was picked on its page counts from now on, for what follows as well.
sub rememberPicks(item as object)
    m.chosen = invalid
    for each key in pickedOf(item)
        if isRecalled(item,key) then continue for
        rememberTrack(item,{pick:{audio:"audio",subtitle:"subtitles",second:"second"}[key],value:item.picked[key]})
    end for
end sub
