' Same string values and per-setting UTC milliseconds as FollowingSettings.
function settingDefaults() as object
    return {lyrics:"on", audio_language_2:"", audio_language_3:"", audio_language_4:"", subtitle_language_2:"", subtitle_language_3:"", subtitle_language_4:"", backdrops:"on", clock_shown:"on", cinema_mode:"on", clock:"automatic", dates:"automatic", display_size:"100", file_badges:"on", home_suggestions:"off", merged_next_up:"off", next_up_days:"365", rewatching:"off", offer_next:"on", pause_step_back:"on", pinned_rows:"[]", resume_step_back:"0",
        segment_commercial:"none", segment_intro:"ask", segment_outro:"ask", segment_preview:"none", segment_recap:"none", still_watching:"long",
        subtitle_background:"none", subtitle_bold:"on", subtitle_color:"original", subtitle_edge:"shadow", subtitle_height:"0", subtitle_size:"100", typeface:"ordinary"}
end function

function timedChoice(pair as dynamic) as boolean
    if type(pair) <> "roArray" or pair.count() <> 2 then return false
    if pair[0] <> invalid and getInterface(pair[0],"ifString") = invalid then return false
    return getInterface(pair[1],"ifInt") <> invalid or getInterface(pair[1],"ifLongInt") <> invalid
end function

' On a tie keep the incoming value, including an explicit reset.
function newestChoices(local as dynamic, incoming as dynamic) as object
    merged = {}
    for each settings in [local,incoming]
        if not isMap(settings) then continue for
        for each key in settings
            pair = settings[key]
            if not timedChoice(pair) then continue for
            if merged[key] = invalid or pair[1] >= merged[key][1] then merged[key] = pair
        end for
    end for
    return merged
end function

function sameSource(a as string, b as string) as boolean
    return lcase(a.replace("-", "")) = lcase(b.replace("-", ""))
end function

function exchangeChoices(who as object, data as object) as boolean
    if not isMap(data.customPrefs) then return false
    saved = {}
    if data.customPrefs.settings <> invalid
        if not usableText(data.customPrefs.settings) or left(data.customPrefs.settings.trim(),1) <> "{" then return false
        saved = parseJson(data.customPrefs.settings)
        if not isMap(saved) then return false
    end if
    local = newestChoices(who.settings,invalid)
    merged = newestChoices(local,saved)
    changed = false
    for each key in settingDefaults()
        if merged[key] = invalid then continue for
        local[key] = merged[key]
        if not timedChoice(saved[key]) or merged[key][1] > saved[key][1]
            saved[key] = merged[key]
            changed = true
        end if
    end for
    who.settings = local
    if changed then data.customPrefs.settings = formatJson(saved)
    return changed
end function

function sectionDefaults() as object
    return ["none","resume","resumeaudio","resumebook","livetv","nextup","latestmedia","none","none","none"]
end function

function sectionAt(data as object, index as integer) as string
    value = data.customPrefs["homesection"+index.toStr()]
    if usableText(value) then return value
    return sectionDefaults()[index]
end function

sub swapSection(data as object, index as integer, value as string)
    before = sectionAt(data,index)
    for i = 0 to sectionDefaults().count()-1
        if i <> index and value <> "none" and sectionAt(data,i) = value then data.customPrefs["homesection"+i.toStr()] = before
    end for
    data.customPrefs["homesection"+index.toStr()] = value
end sub

' Whether an edit changes which libraries there are to go to.
function isArranged(edit as dynamic) as boolean
    if edit = invalid then return false
    return edit.name = "OrderedViews" or edit.name = "MyMediaExcludes" or edit.name = "GroupedFolders"
end function

' The profile has lists of libraries: those that are hidden, left out of what is new, or combined.
function listedIn(config as object, field as string, id as string) as boolean
    for each entry in itemsOf(config.lookupCI(field))
        if usableText(entry) and sameSource(entry,id) then return true
    end for
    return false
end function

sub toggleListed(config as object, field as string, id as string)
    kept = []
    for each entry in itemsOf(config.lookupCI(field))
        if usableText(entry) and not sameSource(entry,id) then kept.push(entry)
    end for
    if not listedIn(config,field,id) then kept.push(id)
    replaceField(config,field,kept)
end sub

' A single queue owns the whole read, edit, write and (if needed) read-back.
' Navigation cannot abandon a write or start a second edit from an old copy.
function nextDocument(d as object) as dynamic
    if d.inFlight = true or d.documents.count() = 0 then return invalid
    job = d.documents[0]
    d.inFlight = true
    if job.document = "playlist"
        request = playlistRequest(job)
        return {kind:"document",turn:job.turn,url:job.server+request.path,auth:job.auth,body:request.body,method:request.method}
    end if
    if job.document = "plan"
        path = job.edit.path
    else if job.document = "configuration"
        path = "/Users/Me"
        if job.stage = "write" then path = "/Users/Configuration?userId="+job.user
    else if job.document = "sections"
        path = "/DisplayPreferences/usersettings?client=emby&userId="+job.user
    else
        path = "/DisplayPreferences/settings?client=everyfin&userId="+job.user
    end if
    request = {kind:"document",turn:job.turn,url:job.server+path,auth:job.auth}
    if job.stage = "write"
        request.body = job.fresh
        if job.document = "configuration" then request.body = job.fresh.configuration
    end if
    return request
end function

function matchesDocument(job as object,data as dynamic) as boolean
    if not acceptAnswer(job.document,data) then return false
    if job.document = "configuration" and not sameSource(data.id,job.user) then return false
    if data.userId <> invalid and (not usableText(data.userId) or not sameSource(data.userId,job.user)) then return false
    if job.serverId <> invalid and data.serverId <> invalid and data.serverId <> job.serverId then return false
    if job.document = "sections" and job.edit <> invalid and data.id <> job.edit.id then return false
    if job.document = "plan" and (data.id <> job.edit.id or data.lookupCI(job.edit.field) = invalid) then return false
    return true
end function

function needsEdit(job as object,data as object) as boolean
    edit = job.edit
    if edit = invalid then return false
    if job.document = "plan" then return data.lookupCI(edit.field) <> edit.value
    if edit.key = "section" then return sectionAt(data,edit.slot) <> edit.value
    if edit.key = "custom" then return data.customPrefs[edit.name] = invalid or data.customPrefs[edit.name] <> edit.value
    config = data.configuration
    if edit.key = "listed" then return listedIn(config,edit.name,edit.id) <> edit.value
    return not sameField(config.lookupCI(edit.name),edit.value)
end function

' The server leaves out what nobody has chosen.
function sameField(before as dynamic, after as dynamic) as boolean
    if before = invalid or after = invalid then return before = invalid and after = invalid
    return formatJson(before) = formatJson(after)
end function

function applyEdit(job as object,data as object) as boolean
    if job.document = "choices" then return exchangeChoices(job,data)
    if not needsEdit(job,data) then return false
    edit = job.edit
    if job.document = "plan"
        replaceField(data,edit.field,edit.value)
    else if edit.key = "section"
        swapSection(data,edit.slot,edit.value)
    else if edit.key = "custom"
        data.customPrefs[edit.name] = edit.value
    else if edit.key = "listed"
        toggleListed(data.configuration,edit.name,edit.id)
    else if data.configuration.lookupCI(edit.name) = invalid
        data.configuration[edit.name] = edit.value
    else
        replaceField(data.configuration,edit.name,edit.value)
    end if
    return true
end function

' For one that answered, but not with what was asked for.
function brokenStatus(status as integer) as integer
    if status >= 200 and status < 300 then return 500
    return status
end function

function documentAnswer(d as object,status as integer,data as dynamic) as dynamic
    d.inFlight = false
    job = d.documents[0]
    refused = false
    if job.document = "playlist"
        result = playlistAnswer(job,status,data)
        if result = invalid then return invalid
        d.documents.shift()
        return {kind:"entryChange",turn:job.turn,index:job.index,status:result}
    end if
    if job.stage = "write"
        if status < 200 or status >= 300
            job.stage = "check"
            job.fresh = invalid
            return invalid
        end if
        data = job.fresh
        status = 200
    else if status <> 200 or not matchesDocument(job,data)
        status = brokenStatus(status)
        data = invalid
    else if job.stage = "check"
        refused = needsEdit(job,data)
    else if applyEdit(job,data)
        job.fresh = data
        job.stage = "write"
        return invalid
    end if
    d.documents.shift()
    return {kind:job.document,turn:job.turn,index:job.index,status:status,data:data,edited:job.edit <> invalid,refused:refused,quiet:job.edit <> invalid and job.edit.key = "custom",arranged:isArranged(job.edit),edit:job.edit}
end function
