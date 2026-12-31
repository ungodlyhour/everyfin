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
    if ticks <= 0 or back = 0 then return ticks
    ticks -= back * 10000000&
    ' From the very beginning a film would start with its trailers.
    if ticks < 10000000& then return 10000000&
    return ticks
end function

function settingSubjects(words as object, server as string, version as string) as object
    return [
        {key:"profile",icon:"person",name:words.profile,detail:words.profile_detail}
        {key:"display",icon:"display",name:words.display,detail:words.roku_display}
        {key:"home",icon:"home",name:words.home,detail:words.home_detail}
        {key:"playback",icon:"play",name:words.playback,detail:words.roku_playback}
        {key:"subtitles",icon:"subtitles",name:words.subtitles,detail:words.subtitle_mode}
        {key:"music",icon:"music",name:words.music,detail:words.music_quality}
        {key:"server",icon:"server",name:words.server,detail:server}
        {key:"about",icon:"star",name:words.about+" Everyfin",detail:words.about_version.replace("{version}",version).replace("{name}","Roku")}
    ]
end function

' What stands above the rows of a page about the app, as in about_page.dart.
function aboutWords(page as string, words as object, version as string, facts as object) as dynamic
    if page = "privacy"
        address = "everyfin.org/privacy"
        return {details:[], address:address, text:words.privacy_text.replace("{app}","Everyfin").replace("{address}",address)}
    end if
    if page <> "about" then return invalid
    kinds = []
    if facts.dolbyVision then kinds.push("Dolby Vision")
    if facts.hdr10 then kinds.push("HDR10")
    if facts.hlg then kinds.push("HLG")
    hdr = words.no_hdr
    if kinds.count() > 0 then hdr = words.about_hdr.replace("{kinds}",kinds.join(", "))
    address = "github.com/ungodlyhour/everyfin"
    return {
        details:[words.about_version.replace("{version}",version).replace("{name}","Roku"), hdr.replace("{device}",words.device_on_tv)]
        address:address, text:words.about_text.replace("{app}","Everyfin").replace("{address}",address), notice:words.about_tmdb
    }
end function

' The files with the licences of what others made, in the folder of the fonts.
function licences() as object
    return [{name:"Atkinson Hyperlegible Next",file:"atkinson"},{name:"Figtree",file:"figtree"},{name:"Material Icons",file:"apache-2.0"}]
end function

function choiceRow(key as string, icon as dynamic, name as string, value as string, choices as object) as object
    row = {key:key,icon:icon,name:name,choices:choices,value:value,detail:value,index:0}
    for i = 0 to choices.count()-1
        if choices[i].value = value
            row.detail = choices[i].name
            row.index = i
        end if
    end for
    row.turns = choices[0].value = "on" or choices[0].value = "true"
    return row
end function

' One that the profile on the server keeps. Yes and no are texts here as everywhere in the settings, and nothing is an empty one.
function fieldRow(field as string, icon as dynamic, name as string, configuration as object, choices as object) as object
    value = configuration.lookupCI(field)
    text = ""
    if isYesOrNo(value)
        text = "off"
        if value then text = "on"
    else if usableText(value)
        text = value
    end if
    row = choiceRow("field",icon,name,text,choices)
    row.field = field
    return row
end function

function fieldValue(row as object, value as string) as dynamic
    if row.turns then return value = "on"
    if value = "" then return invalid
    return value
end function

' One that the official apps share, where everything is a text.
function sharedRow(name as string, icon as dynamic, caption as string, kept as object, usual as string, choices as object) as object
    value = kept[name]
    if not usableText(value) then value = usual
    row = choiceRow("shared",icon,caption,value,choices)
    row.shared = name
    return row
end function

' What goes for everybody at this TV, as the client keeps it for a device.
function hereDefaults() as object
    return {drawn_in_subtitles:"pictures", max_bitrate:"none", max_bitrate_away:"automatic", max_music_bitrate:"none", max_converted_width:"", max_width_for_all:"off",
        max_audio_channels:"", max_audio_channels_for_all:"off", converted_video_codec:"", converted_audio_codec:"", ask_who:"on", last_person:""}
end function

function hereSetting(kept as dynamic, key as string) as string
    if isMap(kept) and usableText(kept[key]) then return kept[key]
    return hereDefaults()[key]
end function

function hereRow(name as string, icon as dynamic, caption as string, kept as dynamic, choices as object) as object
    row = choiceRow("here",icon,caption,hereSetting(kept,name),choices)
    row.here = name
    return row
end function

' How far a press goes, in seconds. They are written in milliseconds.
function skipLength(kept as dynamic, name as string, usual as integer) as integer
    if not isMap(kept) or not usableText(kept[name]) then return usual
    length = int(val(kept[name])/1000)
    if length > 0 then return length
    return usual
end function

' The languages the server knows, by name. As getAll in languages.dart.
function languageList(answer as dynamic) as object
    all = []
    for each culture in itemsOf(answer)
        if not isMap(culture) or not usableText(culture.threeLetterISOLanguageName) then continue for
        name = culture.displayName
        if not usableText(name) then name = culture.threeLetterISOLanguageName
        all.push({value:culture.threeLetterISOLanguageName,name:name})
    end for
    all.sortBy("name")
    return all
end function

' There are hundreds, so the likely ones come first.
function languageChoices(fixed as object, languages as dynamic, likely as object) as object
    first = []
    others = []
    for each language in itemsOf(languages)
        isLikely = false
        for each code in likely
            if usableText(code) and shortLanguage(code) = shortLanguage(language.value) then isLikely = true
        end for
        if isLikely then first.push(language) else others.push(language)
    end for
    choices = []
    choices.append(fixed)
    choices.append(first)
    choices.append(others)
    return choices
end function

function nameOfLanguage(code as string, languages as dynamic) as string
    for each language in itemsOf(languages)
        if language.value = code then return language.name
    end for
    return code
end function

' Until the server has told their names there are only codes.
function languageRow(row as object, languages as dynamic) as object
    row.icon = "language"
    row.language = true
    if row.value <> "" and row.detail = row.value then row.detail = nameOfLanguage(row.value,languages)
    return row
end function

' Leads to those that are looked for when a video does not have the first one. None as long as that is no language of its own.
function otherLanguageRows(first as dynamic, kind as string, who as object, languages as dynamic, words as object) as object
    if languageWishes(first).count() = 0 then return []
    names = []
    for each code in otherLanguages(who,kind)
        if code <> "" then names.push(nameOfLanguage(code,languages))
    end for
    row = {key:kind+"_languages",icon:"language",name:words.other_audio_languages,detail:words.no_preference,text:words.other_audio_languages_text}
    if kind = "subtitle"
        row.name = words.other_subtitle_languages
        row.text = words.other_subtitle_languages_text
    end if
    if names.count() > 0 then row.detail = names.join(", ")
    row.text = row.text.replace("{language}",nameOfLanguage(first,languages))
    return [row]
end function

function otherLanguagePage(kind as string, who as object, languages as dynamic, words as object) as object
    rows = []
    captions = [words.second_language,words.third_language,words.fourth_language]
    for i = 0 to 2
        key = kind+"_language_"+(i+2).toStr()
        rows.push(languageRow(choiceRow(key,invalid,captions[i],setting(who,key),[{value:"",name:words.no_preference}]),languages))
    end for
    return rows
end function

function displayRows(o as object, who as object, words as object, flags as object) as object
    usual = {value:"automatic",name:words.as_on_device.replace("{device}",words.device_on_tv)}
    clocks = [usual,{value:"hours24",name:"18:30"},{value:"hours12",name:words.time_pm.replace("{time}","6:30")}]
    orders = [usual]
    for each order in ["dayFirst","monthFirst","yearFirst"]
        orders.push({value:order,name:releaseDate(o.today,words,order)})
    end for
    rows = [
        choiceRow("typeface","typeface",words.typeface,setting(who,"typeface"),[{value:"ordinary",name:words.typeface_ordinary},{value:"readable",name:words.typeface_readable}])
        choiceRow("clock","timer",words.clock_format,setting(who,"clock"),clocks)
        choiceRow("dates","date",words.date_format,setting(who,"dates"),orders)
        choiceRow("clock_shown","schedule",words.clock_shown,setting(who,"clock_shown"),flags)
        choiceRow("backdrops","photo",words.backdrops,setting(who,"backdrops"),flags)
        choiceRow("file_badges","quality",words.file_badges,setting(who,"file_badges"),flags)
    ]
    if o.mayChange and o.configuration <> invalid then rows.push(fieldRow("DisplayMissingEpisodes","visibility",words.missing_episodes,o.configuration,flags))
    if isMap(o.kept) then rows.push(sharedRow("useEpisodeImagesInNextUpAndResume","movie",words.episode_pictures,o.kept,"false",[{name:words.on,value:"true"},{name:words.off,value:"false"}]))
    return rows
end function

function skipRows(kept as object, words as object) as object
    lengths = []
    for each length in ["5","10","15","20","25","30"]
        lengths.push({value:length+"000",name:words.seconds_other.replace("{count}",length)})
    end for
    return [sharedRow("skipBackLength","schedule",words.skip_back,kept,"10000",lengths),sharedRow("skipForwardLength","schedule",words.skip_forward,kept,"30000",lengths)]
end function

' How subtitles look, for the page of settings as well as during a video.
function subtitleLookRows(who as object, words as object, flags as object) as object
    sizes = []
    for each size in ["60","80","100","120","140","170","200"]
        sizes.push({value:size,name:size+" %"})
    end for
    colors = [{value:"original",name:words.color_original},{value:"white",name:words.color_white},{value:"grey",name:words.color_grey}
        {value:"yellow",name:words.color_yellow},{value:"green",name:words.color_green},{value:"cyan",name:words.color_cyan}]
    grounds = [{value:"none",name:words.background_none},{value:"shaded",name:words.background_shaded},{value:"solid",name:words.background_solid}]
    edges = [{value:"shadow",name:words.edge_shadow},{value:"outline",name:words.edge_outline},{value:"raised",name:words.edge_raised}
        {value:"depressed",name:words.edge_depressed},{value:"none",name:words.edge_none}]
    heights = [{value:"0",name:words.position_bottom}]
    for each height in ["5","10","15","20","30"]
        heights.push({value:height,name:words.position_higher.replace("{percent}",height)})
    end for
    heights.append([{value:"50",name:words.position_middle},{value:"100",name:words.position_top}])
    return [
        choiceRow("subtitle_size","zoomIn",words.subtitle_size,setting(who,"subtitle_size"),sizes)
        choiceRow("subtitle_color","edit",words.subtitle_color,setting(who,"subtitle_color"),colors)
        choiceRow("subtitle_background","photo",words.subtitle_background,setting(who,"subtitle_background"),grounds)
        choiceRow("subtitle_edge","filter",words.subtitle_edge,setting(who,"subtitle_edge"),edges)
        choiceRow("subtitle_bold","edit",words.subtitle_bold,setting(who,"subtitle_bold"),flags)
        choiceRow("subtitle_height","sort",words.subtitle_position,setting(who,"subtitle_height"),heights)
    ]
end function

function skippingRows(who as object, words as object) as object
    actions = [{value:"ask",name:words.segment_ask},{value:"skip",name:words.segment_skip},{value:"none",name:words.segment_nothing}]
    names = {Intro:words.segment_intro,Outro:words.segment_credits,Recap:words.segment_recap,Preview:words.segment_preview,Commercial:words.segment_commercial}
    rows = []
    for each kind in partKinds()
        key = partSetting(kind)
        rows.push(choiceRow(key,invalid,names[kind],setting(who,key),actions))
    end for
    return rows
end function

function playbackRows(o as object, who as object, words as object, flags as object) as object
    rows = []
    if o.converts <> false
        for each line in [{key:"max_bitrate", name:words.quality_home}, {key:"max_bitrate_away", name:words.quality_away}]
            rows.push(hereRow(line.key, "quality", line.name, o.here, qualityChoices(words, o.bounds.qualitySteps, hereSetting(o.here, line.key))))
        end for
        rows.push({key:"converting", icon:"settings", name:words.converting})
    end if
    if o.mayChange and o.configuration <> invalid then rows.push(fieldRow("EnableNextEpisodeAutoPlay","play",words.autoplay,o.configuration,flags))
    rows.push(choiceRow("offer_next","next",words.offer_next,setting(who,"offer_next"),flags))
    limits = [{value:"never",name:words.never}]
    minutes = silentMinutes()
    for each limit in ["short","medium","long","veryLong"]
        limits.push({value:limit,name:words.after_time.replace("{time}",words.minutes_other.replace("{count}",minutes[limit].toStr()))})
    end for
    rows.push(choiceRow("still_watching","visibility",words.ask_still_watching,setting(who,"still_watching"),limits))
    rows.push(choiceRow("cinema_mode","movie",words.cinema_mode,setting(who,"cinema_mode"),flags))
    rows.push({key:"skipping",icon:"schedule",name:words.skipping})
    if o.configuration <> invalid
        if o.mayChange
            fixed = [{value:"",name:words.no_preference},{value:"OriginalLanguage",name:words.original_language}]
            rows.push(languageRow(fieldRow("AudioLanguagePreference",invalid,words.audio_language,o.configuration,fixed),o.languages))
        end if
        rows.append(otherLanguageRows(o.configuration.audioLanguagePreference,"audio",who,o.languages,words))
        if o.mayChange
            rows.push(fieldRow("PlayDefaultAudioTrack","audio",words.play_default_audio,o.configuration,flags))
            rows.push(fieldRow("RememberAudioSelections","audio",words.remember_audio,o.configuration,flags))
        end if
    end if
    if isMap(o.kept) then rows.append(skipRows(o.kept,words))
    row = choiceRow("pause_step_back","pause",words.pause_step_back,setting(who,"pause_step_back"),flags)
    row.detail += "  ·  "+words.pause_step_back_about.replace("{time}",words.seconds_other.replace("{count}","10"))
    rows.push(row)
    steps = [{value:"0",name:words.off}]
    for each delay in ["5","10","30"]
        steps.push({value:delay,name:words.seconds_other.replace("{count}",delay)})
    end for
    rows.push(choiceRow("resume_step_back","replay",words.resume_step_back,setting(who,"resume_step_back"),steps))
    rows.push({key:"formats", icon:"display", name:words.device_formats.replace("{device}", "TV")})
    return rows
end function

' After how long without a touch of the remote somebody is asked whether they are still there: still_watching.dart.
function silentMinutes() as object
    return {short:60,medium:90,long:150,veryLong:240}
end function

function profileRows(o as object, words as object, flags as object) as object
    rows = []
    if o.mayChange
        rows.push({key:"password", icon:"password", name:words.password_change})
        ' The server never lets an administrator go without one.
        if not o.account.administers then rows.push({key:"passwordless", icon:"lockOpen", name:words.password_remove})
        if o.account.face <> invalid then rows.push({key:"pictureless", icon:"hidePicture", name:words.picture_remove})
    end if
    rows.push({key:"approve", icon:"devices", name:words.approve_device, detail:words.approve_device_detail})
    rows.push({key:"people", icon:"group", name:words.manage_people})
    if o.account.count > 1 then rows.push(hereRow("ask_who", "switchPerson", words.ask_who, o.here, flags))
    if o.mayChange then rows.push({key:"elsewhere", icon:"signOutAll", name:words.sign_out_elsewhere})
    rows.push({key:"leave", icon:"signOut", name:words.sign_out})
    return rows
end function

function retryRow(words as object) as object
    return {key:"retry",icon:"refresh",name:words.try_again,detail:words.error_server_unreachable}
end function

function settingsRows(o as object, who as object, libraries as object, words as object) as object
    flags = [{name:words.on,value:"on"},{name:words.off,value:"off"}]
    if o.page = "main" then return o.subjects
    if o.page = "profile" then return profileRows(o,words,flags)
    if o.page = "privacy" then return []
    if o.page = "about"
        rows = [
            {key:"report",icon:"send",name:words.report_send,detail:words.report_send_detail}
            {key:"privacy",icon:"lock",name:words.privacy,detail:"everyfin.org/privacy"}
            {key:"licences",icon:"book",name:words.licences,detail:words.licences_detail}
        ]
        if usableText(o.sharing) then rows.unshift({key:"sharing",icon:"send",name:o.sharing,detail:words.debug_off_here})
        return rows
    end if
    if o.page = "licences"
        rows = []
        for each licence in licences()
            rows.push({key:"licence",name:licence.name,file:licence.file})
        end for
        return rows
    end if
    if o.page = "display"
        rows = displayRows(o,who,words,flags)
        if o.failed = true then rows.push(retryRow(words))
        return rows
    end if
    if o.page = "playback"
        rows = playbackRows(o,who,words,flags)
        if o.failed = true then rows.push(retryRow(words))
        return rows
    end if
    if o.page = "converting" then return convertingRows(o.facts,o.here,words,flags)
    if o.page = "formats" then return []
    if o.page = "skipping" then return skippingRows(who,words)
    if o.page = "audio_languages" or o.page = "subtitle_languages" then return otherLanguagePage(o.page.split("_")[0],who,o.languages,words)
    if o.page = "music"
        ' Songs come as MP3, which has no more than this.
        return [hereRow("max_music_bitrate","quality",words.music_quality,o.here,qualityChoices(words,o.bounds.musicQualitySteps,hereSetting(o.here,"max_music_bitrate"),320000))]
    end if
    rows = []
    if o.page = "home"
        ' Without our plugin the rows are fixed.
        if o.plugin = true then rows.push({key:"rows",name:words.home_rows,icon:"look"})
        rows.push({key:"libraries",name:words.libraries,icon:"folder",detail:words.libraries_detail})
        lengths = []
        for each days in ["30","90","180","365"]
            lengths.push({value:days,name:words.next_up_within.replace("{time}",words.days_other.replace("{count}",days))})
        end for
        lengths.push({value:"0",name:words.next_up_always})
        rows.push(choiceRow("next_up_days","next",words.next_up_days,setting(who,"next_up_days"),lengths))
        rows.push(choiceRow("merged_next_up","collection",words.home_merged,setting(who,"merged_next_up"),flags))
        rows.push(choiceRow("rewatching","replay",words.next_up_rewatching,setting(who,"rewatching"),flags))
    end if
    if o.failed
        rows.push(retryRow(words))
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
        for each entry in wholeOrder(pinnedRows(who))
            if entry.pin <> invalid
                rows.push(pinnedRow(entry.pin,who,o.sections,options,words))
                continue for
            end if
            row = choiceRow("section","look",words.home_row.replace("{number}",(entry.slot+1).toStr()),sectionAt(o.sections,entry.slot),options)
            row.slot = entry.slot
            rows.push(row)
        end for
    else if o.configuration <> invalid
        if o.page = "home"
            if o.mayChange
                rows.push(fieldRow("HidePlayedInLatest","watched",words.latest_hides_watched,o.configuration,flags))
                rows.push({key:"combine",icon:"collection",name:words.libraries_combine,text:words.libraries_combine_text})
            end if
        else if o.page = "library"
            rows = libraryRows(o,words,flags)
        else if o.page = "combine"
            rows = combineRows(o.folders,o.configuration,flags)
        else if o.page = "subtitles"
            modes = [
                {value:"Default",name:words.subtitle_mode_default}
                {value:"Smart",name:words.subtitle_mode_smart}
                {value:"OnlyForced",name:words.subtitle_mode_forced}
                {value:"Always",name:words.subtitle_mode_always}
                {value:"None",name:words.subtitle_mode_none}
            ]
            if o.mayChange
                rows.push(fieldRow("SubtitleMode","subtitles",words.subtitle_mode,o.configuration,modes))
                rows.push(languageRow(fieldRow("SubtitleLanguagePreference",invalid,words.subtitle_language,o.configuration,[{value:"",name:words.no_preference}]),o.languages))
            end if
            rows.append(otherLanguageRows(o.configuration.subtitleLanguagePreference,"subtitle",who,o.languages,words))
            if o.mayChange then rows.push(fieldRow("RememberSubtitleSelections","replay",words.remember_subtitles,o.configuration,flags))
            rows.append(subtitleLookRows(who,words,flags))
            if o.converts <> false
                drawn = [{value:"pictures",name:words.drawn_in_pictures},{value:"styled",name:words.drawn_in_styled},{value:"all",name:words.drawn_in_all}]
                rows.push(hereRow("drawn_in_subtitles","server",words.drawn_in_subtitles,o.here,drawn))
            end if
        end if
    end if
    return rows
end function
