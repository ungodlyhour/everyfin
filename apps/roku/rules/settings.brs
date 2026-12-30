' Same string values and per-setting UTC milliseconds as FollowingSettings.
function settingDefaults() as object
    return {backdrops:"on", clock_shown:"on", clock:"automatic", file_badges:"on", merged_next_up:"off", resume_step_back:"0", segment_intro:"ask"}
end function

function setting(who as dynamic, key as string) as string
    if isMap(who) and isMap(who.settings)
        pair = who.settings[key]
        if type(pair) = "roArray" and usableText(pair[0]) then return pair[0]
    end if
    return settingDefaults()[key]
end function

sub setChoice(who as object, key as string, value as dynamic, stamp as longinteger)
    if not isMap(who.settings) then who.settings = {}
    prior = who.settings[key]
    if prior <> invalid and prior[1] >= stamp then stamp = prior[1]+1&
    if value = settingDefaults()[key] then value = invalid
    who.settings[key] = [value,stamp]
end sub

function exchangeChoices(who as object, data as object) as boolean
    if not isMap(data.customPrefs) then return false
    saved = {}
    if data.customPrefs.settings <> invalid
        if not usableText(data.customPrefs.settings) or left(data.customPrefs.settings.trim(),1) <> "{" then return false
        saved = parseJson(data.customPrefs.settings)
        if not isMap(saved) then return false
    end if
    if not isMap(who.settings) then who.settings = {}
    changed = false
    for each key in settingDefaults()
        here = who.settings[key]
        there = saved[key]
        if there <> invalid
            if type(there) <> "roArray" or there.count() <> 2 then continue for
            if there[0] <> invalid and not usableText(there[0]) then continue for
            if getInterface(there[1],"ifInt") = invalid and getInterface(there[1],"ifLongInt") = invalid then continue for
            if here = invalid or there[1] >= here[1]
                who.settings[key] = there
                continue for
            end if
        end if
        if here <> invalid
            saved[key] = here
            changed = true
        end if
    end for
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

function libraryHidden(config as object, id as string) as boolean
    for each excluded in itemsOf(config.latestItemsExcludes)
        if usableText(excluded) and sameSource(excluded,id) then return true
    end for
    return false
end function

sub toggleLibrary(config as object,id as string)
    kept = []
    for each excluded in itemsOf(config.latestItemsExcludes)
        if usableText(excluded) and not sameSource(excluded,id) then kept.push(excluded)
    end for
    if not libraryHidden(config,id) then kept.push(id)
    config.addReplace("LatestItemsExcludes",kept)
end sub

' The small Home answer has order within each list but no last-played dates.
function watchingRows(rows as object, title as string) as object
    combined = {kind:"continue_watching",shape:"wide",title:title,column:0,first:0,items:[]}
    result = []
    seen = {}
    added = false
    for each row in rows
        if row.kind <> "continue_watching" and row.kind <> "next_up"
            result.push(row)
        else if not added
            result.push(combined)
            added = true
        end if
    end for
    for each kind in ["continue_watching","next_up"]
        for each row in rows
            if row.kind <> kind then continue for
            for each item in row.items
                id = item.id
                if usableText(item.seriesId) then id = item.seriesId
                if seen[id] <> invalid then continue for
                seen[id] = true
                combined.items.push(item)
            end for
        end for
    end for
    return result
end function

function resumeTicks(ticks as longinteger, seconds as string) as longinteger
    back = int(val(seconds))
    if back < 0 then return ticks
    ticks -= back * 10000000&
    if ticks < 0 then return 0
    return ticks
end function

function settingSubjects(words as object, server as string, version as string) as object
    return [
        {key:"profile",icon:"person",name:words.profile,detail:words.roku_profile}
        {key:"display",icon:"display",name:words.display,detail:words.roku_display}
        {key:"home",icon:"home",name:words.home,detail:words.home_detail}
        {key:"playback",icon:"play",name:words.playback,detail:words.roku_playback}
        {key:"subtitles",icon:"subtitles",name:words.subtitles,detail:words.subtitle_mode}
        {key:"music",icon:"music",name:words.music,detail:words.music_quality}
        {key:"server",icon:"server",name:words.server,detail:server}
        {key:"about",icon:"star",name:words.about+" Everyfin",detail:words.about_version.replace("{version}",version).replace("{name}","Roku")}
    ]
end function

function choiceRow(key as string, icon as string, name as string, value as string, choices as object) as object
    row = {key:key,icon:icon,name:name,choices:choices,detail:value,index:0}
    for i = 0 to choices.count()-1
        if choices[i].value = value
            row.detail = choices[i].name
            row.index = i
        end if
    end for
    return row
end function

function settingsRows(o as object, who as object, libraries as object, words as object) as object
    flags = [{name:words.on,value:"on"},{name:words.off,value:"off"}]
    if o.page = "main" then return o.subjects
    if o.page = "display"
        clocks = [{value:"automatic",name:words.automatic},{value:"hours24",name:"18:30"},{value:"hours12",name:words.time_pm.replace("{time}","6:30")}]
        return [
            choiceRow("clock","schedule",words.clock_format,setting(who,"clock"),clocks)
            choiceRow("clock_shown","schedule",words.clock_shown,setting(who,"clock_shown"),flags)
            choiceRow("file_badges","quality",words.file_badges,setting(who,"file_badges"),flags)
            choiceRow("backdrops","photo",words.backdrops,setting(who,"backdrops"),flags)
        ]
    end if
    if o.page = "playback"
        steps = [{value:"0",name:words.off}]
        for each delay in ["5","10","30"]
            steps.push({value:delay,name:words.seconds_other.replace("{count}",delay)})
        end for
        skips = [{value:"none",name:words.segment_nothing},{value:"ask",name:words.segment_ask},{value:"skip",name:words.segment_skip}]
        return [choiceRow("resume_step_back","replay",words.resume_step_back,setting(who,"resume_step_back"),steps),choiceRow("segment_intro","next",words.segment_intro,setting(who,"segment_intro"),skips)]
    end if
    if o.page = "music"
        rates = []
        for each rate in ["128","192","320"]
            rates.push({value:rate+"000",name:words.roku_rate.replace("{rate}",rate)})
        end for
        selected = who.musicRate
        if selected = invalid then selected = "320000"
        return [choiceRow("musicRate","music",words.music_quality,selected,rates)]
    end if
    rows = []
    if o.page = "home"
        merged = choiceRow("merged_next_up","collection",words.home_merged,setting(who,"merged_next_up"),flags)
        if o.plugin <> true then return [merged]
        rows.push({key:"rows",name:words.home_rows,icon:"look"})
        for each lib in libraries
            if lib.live <> true and lib.music <> true and lib.kind = invalid and lib.mixed <> true
                rows.push({key:"libraries",name:words.libraries,icon:"folder",detail:words.roku_libraries})
                exit for
            end if
        end for
        rows.push(merged)
    end if
    if o.failed
        rows.push({key:"retry",icon:"refresh",name:words.try_again,detail:words.error_server_unreachable})
    else if o.page = "rows" and o.sections <> invalid
        options = [
            {value:"none",name:words.home_row_none}
            {value:"resume",name:words.continue_watching}
            {value:"resumeaudio",name:words.continue_listening}
            {value:"resumebook",name:words.continue_reading}
            {value:"livetv",name:words.on_now}
            {value:"nextup",name:words.next_up}
            {value:"latestmedia",name:words.home_row_latest}
        ]
        for i = 0 to sectionDefaults().count()-1
            row = choiceRow("section","look",words.home_row.replace("{number}",(i+1).toStr()),sectionAt(o.sections,i),options)
            row.slot = i
            rows.push(row)
        end for
    else if o.configuration <> invalid
        if o.page = "home"
            played = "off"
            if o.configuration.hidePlayedInLatest = true then played = "on"
            rows.push(choiceRow("latest","watched",words.latest_hides_watched,played,flags))
        else if o.page = "libraries"
            for each lib in libraries
                if lib.live = true or lib.music = true or lib.kind <> invalid or lib.mixed = true then continue for
                icon = "ticked"
                if libraryHidden(o.configuration,lib.id) then icon = "unticked"
                rows.push({key:lib.id,icon:icon,name:lib.name})
            end for
        else if o.page = "subtitles"
            modes = [
                {value:"Default",name:words.subtitle_mode_default}
                {value:"Always",name:words.subtitle_mode_always}
                {value:"Smart",name:words.subtitle_mode_smart}
                {value:"OnlyForced",name:words.subtitle_mode_forced}
                {value:"None",name:words.subtitle_mode_none}
            ]
            mode = o.configuration.subtitleMode
            if not usableText(mode) then mode = "Default"
            rows.push(choiceRow("subtitleMode","subtitles",words.subtitle_mode,mode,modes))
        end if
    end if
    return rows
end function
