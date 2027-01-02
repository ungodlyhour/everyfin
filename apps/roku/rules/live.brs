' The places of live TV. Those about recordings are for whoever may record or has something in
' them, and never cover a picture that plays.
function liveTabs(tv as object) as object
    words = tv.words
    tabs = [{key:"guide",label:words.guide},{key:"programmes",label:words.programmes},{key:"channels",label:words.channels}]
    if tv.player <> invalid or tv.place = 0 then return tabs
    for each entry in [{key:"recordings",label:words.recordings},{key:"schedule",label:words.schedule},{key:"series",label:words.series}]
        filled = tv.filled <> invalid and tv.filled[entry.key] = true
        if tv.canRecord = true or tv.tab = entry.key or filled then tabs.push(entry)
    end for
    return tabs
end function

function tabIndex(tabs as object, key as string) as integer
    for i = 0 to tabs.count()-1
        if tabs[i].key = key then return i
    end for
    return 0
end function

' A programme is in the first of these rows that fits. On now has what a person watches first.
function programmeShelves(user as string, now as integer) as object
    base = "/LiveTv/Programs?userId="+user+"&hasAired=false&minEndDate="+guideIso(now)+"&maxStartDate="+guideIso(now+86400)
    base += "&sortBy=StartDate,SortName&sortOrder=Ascending&limit=20&fields=ChannelInfo&enableImageTypes=Primary,Thumb&imageTypeLimit=1&enableUserData=false&enableTotalRecordCount=false"
    paths = ["/LiveTv/Programs/Recommended?userId="+user+"&isAiring=true&limit=20&fields=ChannelInfo&enableImageTypes=Primary,Thumb&imageTypeLimit=1&enableUserData=false&enableTotalRecordCount=false"]
    for each kind in ["&isMovie=false&isSports=false&isKids=false&isNews=false&isSeries=true","&isMovie=true","&isSports=true","&isKids=true","&isNews=true"]
        paths.push(base+kind)
    end for
    return paths
end function

function tuneReady(millis as integer) as boolean
    return millis >= 400
end function

function liveTarget(position as double, earliest as double, latest as double, by as double) as double
    target = position + by
    if target > latest - 3
        target = latest - 3
        if position > target then target = position
    end if
    if target < earliest then target = earliest
    return target
end function

function channelRequest(facts as object, user as string, convert as boolean, picked = {} as object) as object
    plain = {}
    plain.append(facts)
    plain.isStereo = true
    ' A tuner only hands out TS, and there H.264 is all that every TV plays.
    plain.choices = {}
    if facts.choices <> invalid then plain.choices.append(facts.choices)
    plain.choices.video = invalid
    body = playbackRequest(plain,user,0,{},"original",true)
    body.autoOpenLiveStream = true
    body.enableDirectPlay = false
    body.enableDirectStream = false
    body.allowAudioStreamCopy = false
    body.allowVideoStreamCopy = not convert
    ' The server only listens to these for a source that is named.
    if picked.audio <> invalid or picked.subtitle <> invalid then body.mediaSourceId = picked.source
    if picked.audio <> invalid then body.audioStreamIndex = picked.audio
    if picked.subtitle <> invalid then body.subtitleStreamIndex = picked.subtitle
    return body
end function

' The tracks of a channel that somebody can choose from. Its words cannot come on their own, so only those count that the server
' can draw into the picture.
function channelSounds(source as object, words as object, languages as object, facts = invalid as dynamic) as object
    rows = soundChoices(source, words, languages, facts)
    for each row in rows
        row.pick = "channelSound"
    end for
    return rows
end function

function channelSubtitles(source as object, words as object, languages as object, facts = invalid as dynamic) as object
    rows = []
    for each row in subtitleChoices(source, words, languages, facts)
        row.pick = "channelSubtitle"
        if row.value < 0 or isDrawn(source, row.value) then rows.push(row)
    end for
    return rows
end function

function channelTrack(source as object, asked as dynamic, usual as dynamic, kind as string) as integer
    if asked <> invalid then return asked
    if usual <> invalid then return usual
    if kind = "Subtitle" then return -1
    sound = streamOf(source, kind)
    if sound = invalid or sound.index = invalid then return -1
    return sound.index
end function

function liveAddress(path as string, convert as boolean) as string
    parts = streamPath(path).split("?")
    kept = []
    if parts.count() > 1
        for each pair in parts[1].split("&")
            key = lcase(pair.split("=")[0])
            if key <> "allowaudiostreamcopy" and key <> "allowvideostreamcopy" then kept.push(pair)
        end for
    end if
    kept.push("AllowAudioStreamCopy=false")
    if convert then kept.push("AllowVideoStreamCopy=false")
    return parts[0] + "?" + kept.join("&")
end function

' What is wrong with a channel or a running recording that does not come, from what the server answers. Without a status it is the
' picture itself. One that [isOpen], and has nothing in it, comes from nobody: PlaybackProblem.channelSilent.
function channelProblem(status as dynamic, isOpen = false as boolean) as string
    if status = invalid then return "unplayable"
    if status = 401 or status = 403 then return "refused"
    if status <= 0 then return "away"
    if isOpen and status >= 400 then return "silent"
    return "unplayable"
end function

' What it says in the middle, and what can be done about it: _buildCover and _describe in player_screen.dart.
function channelMessage(problem as string, about as object, words as object) as object
    said = {text:words.player_error_channel, actions:[{key:"again",label:words.try_again}]}
    if about.growing = true then said.text = words.player_error_unplayable
    if problem = "refused" then said.text = words.player_error_not_allowed
    if problem = "away" then said.text = words.error_server_unreachable
    if problem = "silent" then said.text = words.player_error_channel_silent
    if problem <> "unplayable" then return said
    if about.converts <> false then said.actions.push({key:"way",label:words.play_another_way})
    said.actions.push({key:"report",label:words.report_send})
    return said
end function
