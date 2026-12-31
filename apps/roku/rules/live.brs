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

' The whole height of the rows can be more than is in sight. The highlighted one is at the top until the end.
function shelfOffset(index as integer, count as integer, extent as float, height as float) as float
    offset = index*extent
    most = count*extent-height
    if offset > most then offset = most
    if offset < 0 then return 0
    return offset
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
function channelSounds(source as object, words as object, languages as object) as object
    rows = soundChoices(source, words, languages)
    for each row in rows
        row.pick = "channelSound"
    end for
    return rows
end function

function channelSubtitles(source as object, words as object, languages as object) as object
    rows = []
    for each row in subtitleChoices(source, words, languages)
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
