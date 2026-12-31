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

' The pages of the settings in the groups in which they stand, as in settings_view.dart.
function settingSubjects(words as object) as object
    return [
        {key:"profile",icon:"person",name:words.profile}
        {key:"home",icon:"home",name:words.home,begins:""}
        {key:"display",icon:"display",name:words.display}
        {key:"screensaver",icon:"screensaver",name:words.screensaver}
        {key:"playback",icon:"play",name:words.playback,begins:""}
        {key:"subtitles",icon:"subtitles",name:words.subtitles}
        {key:"music",icon:"music",name:words.music}
        {key:"server",icon:"server",name:words.server,begins:""}
        {key:"about",icon:"info",name:words.about+" Everyfin",begins:""}
    ]
end function

' Settings about one thing stand on one card, with a heading that says what it is. An empty one is no heading, and nothing
' at all makes no card.
sub addGroup(rows as object, heading as string, group as object)
    if group.count() = 0 then return
    group[0].begins = heading
    rows.append(group)
end sub

function onThisTv(text as string, words as object) as string
    return text.replace("{device}",words.device_on_tv)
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

' What says yes or no is a switch, and everything else leads to its choices.
function choiceRow(key as string, name as string, value as string, choices as object, about = invalid as dynamic) as object
    row = {key:key,name:name,choices:choices,value:value,chosen:value,detail:about,index:0}
    for i = 0 to choices.count()-1
        if choices[i].value = value
            row.chosen = choices[i].name
            row.index = i
        end if
    end for
    row.turns = choices[0].value = "on" or choices[0].value = "true"
    if row.turns
        row.isOn = row.index = 0
        row.chosen = invalid
    else
        row.leadsOn = true
    end if
    return row
end function

' One that the profile on the server keeps. Yes and no are texts here as everywhere in the settings, and nothing is an empty one.
function fieldRow(field as string, name as string, configuration as object, choices as object, about = invalid as dynamic) as object
    value = configuration.lookupCI(field)
    text = ""
    if isYesOrNo(value)
        text = "off"
        if value then text = "on"
    else if usableText(value)
        text = value
    end if
    row = choiceRow("field",name,text,choices,about)
    row.field = field
    return row
end function

function fieldValue(row as object, value as string) as dynamic
    if row.turns then return value = "on"
    if value = "" then return invalid
    return value
end function

' One that the official apps share, where everything is a text.
function sharedRow(name as string, caption as string, kept as object, usual as string, choices as object, about = invalid as dynamic) as object
    value = kept[name]
    if not usableText(value) then value = usual
    row = choiceRow("shared",caption,value,choices,about)
    row.shared = name
    return row
end function

' What goes for everybody at this TV, as the client keeps it for a device.
function hereDefaults() as object
    return {drawn_in_subtitles:"pictures", max_bitrate:"none", max_bitrate_away:"automatic", max_music_bitrate:"none", max_converted_width:"", max_width_for_all:"off",
        max_audio_channels:"", max_audio_channels_for_all:"off", converted_video_codec:"", converted_audio_codec:"", ask_who:"on", last_person:"",
        screensaver:"pictures", screensaver_minutes:"5", screensaver_seconds:"30", screensaver_brightness:"100", screensaver_all_ages:"on"}
end function

function hereSetting(kept as dynamic, key as string) as string
    if isMap(kept) and usableText(kept[key]) then return kept[key]
    return hereDefaults()[key]
end function

function hereRow(name as string, caption as string, kept as dynamic, choices as object, about = invalid as dynamic) as object
    row = choiceRow("here",caption,hereSetting(kept,name),choices,about)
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
    row.language = true
    if row.value <> "" and row.chosen = row.value then row.chosen = nameOfLanguage(row.value,languages)
    return row
end function

' Leads to those that are looked for when a video does not have the first one. None as long as that is no language of its own.
function otherLanguageRows(first as dynamic, kind as string, who as object, languages as dynamic, words as object) as object
    if languageWishes(first).count() = 0 then return []
    names = []
    for each code in otherLanguages(who,kind)
        if code <> "" then names.push(nameOfLanguage(code,languages))
    end for
    row = {key:kind+"_languages",leadsOn:true,name:words.other_audio_languages,chosen:words.no_preference,text:words.other_audio_languages_text}
    if kind = "subtitle"
        row.name = words.other_subtitle_languages
        row.text = words.other_subtitle_languages_text
    end if
    if names.count() > 0 then row.chosen = names.join(", ")
    row.text = row.text.replace("{language}",nameOfLanguage(first,languages))
    return [row]
end function

function otherLanguagePage(kind as string, who as object, languages as dynamic, words as object) as object
    rows = []
    captions = [words.second_language,words.third_language,words.fourth_language]
    for i = 0 to 2
        key = kind+"_language_"+(i+2).toStr()
        rows.push(languageRow(choiceRow(key,captions[i],setting(who,key),[{value:"",name:words.no_preference}]),languages))
    end for
    return rows
end function

function displayRows(o as object, who as object, words as object, flags as object) as object
    usual = {value:"automatic",name:onThisTv(words.as_on_device,words)}
    clocks = [usual,{value:"hours24",name:"18:30"},{value:"hours12",name:words.time_pm.replace("{time}","6:30")}]
    orders = [usual]
    for each order in ["dayFirst","monthFirst","yearFirst"]
        orders.push({value:order,name:releaseDate(o.today,words,order)})
    end for
    size = displayPercent(setting(who,"display_size"),o.bounds.displayLevels)
    sizes = []
    for each level in o.bounds.displayLevels
        sizes.push({value:level[0],name:words.percent.replace("{number}",level[1].toStr())})
        if level[1] = size then chosen = level[0]
    end for
    rows = []
    addGroup(rows,words.display_text,[
        choiceRow("display_size",words.display_size,chosen,sizes)
        choiceRow("typeface",words.typeface,setting(who,"typeface"),[{value:"ordinary",name:words.typeface_ordinary},{value:"readable",name:words.typeface_readable}])
    ])
    addGroup(rows,words.display_time,[
        choiceRow("clock",words.clock_format,setting(who,"clock"),clocks)
        choiceRow("dates",words.date_format,setting(who,"dates"),orders)
        choiceRow("clock_shown",words.clock_shown,setting(who,"clock_shown"),flags)
    ])
    addGroup(rows,words.display_titles,[
        choiceRow("backdrops",words.backdrops,setting(who,"backdrops"),flags,words.backdrops_about)
        choiceRow("file_badges",words.file_badges,setting(who,"file_badges"),flags,words.file_badges_about)
    ])
    episodes = []
    if o.mayChange and o.configuration <> invalid then episodes.push(fieldRow("DisplayMissingEpisodes",words.missing_episodes,o.configuration,flags,words.missing_episodes_about))
    if isMap(o.kept) then episodes.push(sharedRow("useEpisodeImagesInNextUpAndResume",words.episode_pictures,o.kept,"false",[{name:words.on,value:"true"},{name:words.off,value:"false"}],words.episode_pictures_about))
    addGroup(rows,words.episodes,episodes)
    return rows
end function

function restRows(here as dynamic, words as object, flags as object) as object
    rows = []
    kind = hereSetting(here,"screensaver")
    kinds = [{value:"pictures",name:words.screensaver_pictures},{value:"clock",name:words.screensaver_clock},{value:"black",name:words.screensaver_black},{value:"off",name:onThisTv(words.screensaver_off,words)}]
    first = [hereRow("screensaver",words.screensaver_kind,here,kinds)]
    if kind <> "off" then first.push(hereRow("screensaver_minutes",words.screensaver_after,here,spansOf([1,2,5,10,20,30],60,words)))
    if kind = "pictures" or kind = "clock"
        levels = []
        for each level in ["100","60","30"]
            levels.push({value:level,name:level+" %"})
        end for
        first.push(hereRow("screensaver_brightness",words.brightness,here,levels))
    end if
    addGroup(rows,"",first)
    if kind = "pictures"
        addGroup(rows,words.pictures,[
            hereRow("screensaver_seconds",words.screensaver_every,here,spansOf([10,30,60,300],1,words))
            hereRow("screensaver_all_ages",words.screensaver_all_ages,here,flags,words.screensaver_all_ages_about)
        ])
    end if
    if kind <> "off" then addGroup(rows,"",[{key:"rest",name:words.screensaver_now}])
    return rows
end function

' Choices of so many minutes or seconds. Each is worth its own number.
function spansOf(counts as object, unit as integer, words as object) as object
    choices = []
    for each count in counts
        seconds = count*unit
        if seconds < 60
            name = words.seconds_other.replace("{count}",seconds.toStr())
        else if seconds = 60
            name = words.minutes_one.replace("{count}","1")
        else
            name = words.minutes_other.replace("{count}",int(seconds/60).toStr())
        end if
        choices.push({value:count.toStr(),name:name})
    end for
    return choices
end function

function skipRows(kept as object, words as object) as object
    lengths = []
    for each length in ["5","10","15","20","25","30"]
        lengths.push({value:length+"000",name:words.seconds_other.replace("{count}",length)})
    end for
    return [sharedRow("skipBackLength",words.skip_back,kept,"10000",lengths),sharedRow("skipForwardLength",words.skip_forward,kept,"30000",lengths)]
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
        choiceRow("subtitle_size",words.subtitle_size,setting(who,"subtitle_size"),sizes)
        choiceRow("subtitle_color",words.subtitle_color,setting(who,"subtitle_color"),colors)
        choiceRow("subtitle_background",words.subtitle_background,setting(who,"subtitle_background"),grounds)
        choiceRow("subtitle_edge",words.subtitle_edge,setting(who,"subtitle_edge"),edges)
        choiceRow("subtitle_bold",words.subtitle_bold,setting(who,"subtitle_bold"),flags)
        choiceRow("subtitle_height",words.subtitle_position,setting(who,"subtitle_height"),heights)
    ]
end function

function skippingRows(who as object, words as object) as object
    actions = [{value:"ask",name:words.segment_ask},{value:"skip",name:words.segment_skip},{value:"none",name:words.segment_nothing}]
    names = {Intro:words.segment_intro,Outro:words.segment_credits,Recap:words.segment_recap,Preview:words.segment_preview,Commercial:words.segment_commercial}
    rows = []
    for each kind in partKinds()
        key = partSetting(kind)
        rows.push(choiceRow(key,names[kind],setting(who,key),actions))
    end for
    return rows
end function

function playbackRows(o as object, who as object, words as object, flags as object) as object
    rows = []
    files = []
    if o.converts <> false
        for each line in [{key:"max_bitrate", name:words.quality_home}, {key:"max_bitrate_away", name:words.quality_away}]
            files.push(hereRow(line.key, line.name, o.here, qualityChoices(words, o.bounds.qualitySteps, hereSetting(o.here, line.key))))
        end for
        files.push({key:"converting", leadsOn:true, name:words.converting, detail:onThisTv(words.converting_about,words), text:onThisTv(words.converting_text,words)})
    end if
    files.push({key:"formats", leadsOn:true, name:onThisTv(words.device_formats,words), detail:words.device_formats_about})
    addGroup(rows,words.quality,files)

    going = []
    if o.mayChange and o.configuration <> invalid then going.push(fieldRow("EnableNextEpisodeAutoPlay",words.autoplay,o.configuration,flags))
    going.push(choiceRow("offer_next",words.offer_next,setting(who,"offer_next"),flags,words.offer_next_about))
    limits = [{value:"never",name:words.never}]
    minutes = silentMinutes()
    for each limit in ["short","medium","long","veryLong"]
        limits.push({value:limit,name:words.after_time.replace("{time}",words.minutes_other.replace("{count}",minutes[limit].toStr()))})
    end for
    going.push(choiceRow("still_watching",words.ask_still_watching,setting(who,"still_watching"),limits,words.ask_still_watching_about))
    addGroup(rows,words.next_episode,going)

    sound = []
    if o.configuration <> invalid
        if o.mayChange
            fixed = [{value:"",name:words.no_preference},{value:"OriginalLanguage",name:words.original_language}]
            sound.push(languageRow(fieldRow("AudioLanguagePreference",words.audio_language,o.configuration,fixed),o.languages))
        end if
        sound.append(otherLanguageRows(o.configuration.audioLanguagePreference,"audio",who,o.languages,words))
        if o.mayChange
            sound.push(fieldRow("PlayDefaultAudioTrack",words.play_default_audio,o.configuration,flags,words.play_default_audio_about))
            sound.push(fieldRow("RememberAudioSelections",words.remember_audio,o.configuration,flags))
        end if
    end if
    addGroup(rows,words.audio,sound)

    skips = [
        choiceRow("cinema_mode",words.cinema_mode,setting(who,"cinema_mode"),flags,words.cinema_mode_about)
        {key:"skipping",leadsOn:true,name:words.skipping,detail:words.skipping_about}
    ]
    if isMap(o.kept) then skips.append(skipRows(o.kept,words))
    addGroup(rows,words.playback_skipping,skips)

    delays = [{value:"0",name:words.off}]
    for each delay in ["5","10","30"]
        delays.push({value:delay,name:words.seconds_other.replace("{count}",delay)})
    end for
    addGroup(rows,words.playback_resuming,[
        choiceRow("pause_step_back",words.pause_step_back,setting(who,"pause_step_back"),flags,words.pause_step_back_about.replace("{time}",words.seconds_other.replace("{count}","10")))
        choiceRow("resume_step_back",words.resume_step_back,setting(who,"resume_step_back"),delays)
    ])
    return rows
end function

' After how long without a touch of the remote somebody is asked whether they are still there: still_watching.dart.
function silentMinutes() as object
    return {short:60,medium:90,long:150,veryLong:240}
end function

function profileRows(o as object, words as object, flags as object) as object
    rows = []
    own = []
    if o.mayChange
        own.push({key:"password", leadsOn:true, name:words.password_change})
        ' The server never lets an administrator go without one.
        if not o.account.administers then own.push({key:"passwordless", name:words.password_remove})
        if o.account.face <> invalid then own.push({key:"pictureless", name:words.picture_remove})
    end if
    addGroup(rows,words.profile_own,own)
    here = [{key:"people", leadsOn:true, name:words.manage_people, detail:words.manage_people_about}]
    if o.account.count > 1 then here.push(hereRow("ask_who", words.ask_who, o.here, flags))
    addGroup(rows,onThisTv(words.this_device,words),here)
    others = [{key:"approve", leadsOn:true, name:words.approve_device, detail:words.approve_device_detail}]
    if o.mayChange then others.push({key:"elsewhere", leadsOn:true, name:words.sign_out_elsewhere, detail:words.sign_out_elsewhere_about})
    addGroup(rows,words.profile_elsewhere,others)
    addGroup(rows,"",[{key:"leave", name:words.sign_out}])
    return rows
end function

function retryRow(words as object) as object
    return {key:"retry",name:words.try_again,detail:words.error_server_unreachable,begins:""}
end function

function homeSettings(o as object, who as object, words as object, flags as object) as object
    rows = []
    screen = []
    ' Without our plugin the rows are fixed.
    if o.plugin = true then screen.push({key:"rows",leadsOn:true,name:words.home_rows,detail:words.home_rows_about,text:words.home_rows_text})
    screen.push(choiceRow("home_suggestions",words.home_suggestions,setting(who,"home_suggestions"),flags,words.home_suggestions_about))
    mayChange = o.mayChange = true and o.configuration <> invalid
    if mayChange then screen.push(fieldRow("HidePlayedInLatest",words.latest_hides_watched,o.configuration,flags))
    addGroup(rows,words.home_screen,screen)
    lengths = []
    for each days in ["30","90","180","365"]
        lengths.push({value:days,name:words.next_up_within.replace("{time}",words.days_other.replace("{count}",days))})
    end for
    lengths.push({value:"0",name:words.next_up_always})
    addGroup(rows,words.home_going_on,[
        choiceRow("merged_next_up",words.home_merged,setting(who,"merged_next_up"),flags)
        choiceRow("next_up_days",words.next_up_days,setting(who,"next_up_days"),lengths)
        choiceRow("rewatching",words.next_up_rewatching,setting(who,"rewatching"),flags,words.next_up_rewatching_about)
    ])
    places = [{key:"libraries",leadsOn:true,name:words.libraries_arrange,detail:words.libraries_detail}]
    if mayChange then places.push({key:"combine",leadsOn:true,name:words.libraries_combine,detail:words.libraries_combine_about,text:words.libraries_combine_text})
    addGroup(rows,words.libraries,places)
    return rows
end function

function subtitleRows(o as object, who as object, words as object, flags as object) as object
    rows = []
    modes = [
        {value:"Default",name:words.subtitle_mode_default}
        {value:"Smart",name:words.subtitle_mode_smart}
        {value:"OnlyForced",name:words.subtitle_mode_forced}
        {value:"Always",name:words.subtitle_mode_always}
        {value:"None",name:words.subtitle_mode_none}
    ]
    choice = []
    if o.mayChange
        choice.push(fieldRow("SubtitleMode",words.subtitle_mode,o.configuration,modes))
        choice.push(languageRow(fieldRow("SubtitleLanguagePreference",words.subtitle_language,o.configuration,[{value:"",name:words.no_preference}]),o.languages))
    end if
    choice.append(otherLanguageRows(o.configuration.subtitleLanguagePreference,"subtitle",who,o.languages,words))
    if o.mayChange then choice.push(fieldRow("RememberSubtitleSelections",words.remember_subtitles,o.configuration,flags))
    addGroup(rows,words.subtitles_when,choice)
    addGroup(rows,words.subtitles_look,subtitleLookRows(who,words,flags))
    if o.converts <> false
        drawn = [{value:"pictures",name:words.drawn_in_pictures},{value:"styled",name:words.drawn_in_styled},{value:"all",name:words.drawn_in_all}]
        addGroup(rows,words.from_server,[hereRow("drawn_in_subtitles",words.drawn_in_subtitles,o.here,drawn,onThisTv(words.drawn_in_subtitles_about,words))])
    end if
    return rows
end function

function aboutRows(o as object, words as object) as object
    rows = []
    help = [{key:"report",name:words.report_send,detail:words.report_send_detail}]
    if usableText(o.sharing) then help.unshift({key:"sharing",name:o.sharing,detail:words.debug_off_here})
    addGroup(rows,words.about_help,help)
    addGroup(rows,words.about_papers,[
        {key:"privacy",leadsOn:true,name:words.privacy,detail:"everyfin.org/privacy"}
        {key:"licences",leadsOn:true,name:words.licences,detail:words.licences_detail}
    ])
    return rows
end function

' The rows of the home screen: what stands where.
function sectionRows(o as object, who as object, words as object) as object
    rows = []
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
        row = choiceRow("section",words.home_row.replace("{number}",(entry.slot+1).toStr()),sectionAt(o.sections,entry.slot),options)
        row.slot = entry.slot
        rows.push(row)
    end for
    return rows
end function

' Everything on the page that is open, from the top. Without what the server has to say there is less of it.
' Where a row of the page went that has others now, such as after the server refused a change. "Try again" is what is left to
' do when it has gone.
function placeOfRow(rows as object, row as dynamic, index as integer) as integer
    if row <> invalid
        for i = 0 to rows.count()-1
            if settingMark(rows[i]) = settingMark(row) then return i
        end for
    end if
    if rows.count() > 0 and rows.peek().key = "retry" then return rows.count()-1
    return intAtLeast(lesser(index,rows.count()-1),0)
end function

function settingMark(row as object) as string
    return formatJson([row.key,row.field,row.shared,row.here,row.slot,row.pin,row.listed,row.file])
end function

function settingsRows(o as object, who as object, words as object) as object
    flags = [{name:words.on,value:"on"},{name:words.off,value:"off"}]
    if o.failed = true
        ' What is still there from an earlier page may be another by now.
        known = o
        o = {}
        o.append(known)
        o.configuration = invalid
    end if
    page = o.page
    rows = []
    if page = "profile"
        rows = profileRows(o,words,flags)
    else if page = "about"
        rows = aboutRows(o,words)
    else if page = "display"
        rows = displayRows(o,who,words,flags)
    else if page = "playback"
        rows = playbackRows(o,who,words,flags)
    else if page = "home"
        rows = homeSettings(o,who,words,flags)
    else if page = "server"
        addGroup(rows,words.server_connection,[{key:"address",name:words.server_address,detail:o.address}])
    else if page = "converting"
        rows = convertingRows(o.facts,o.here,words,flags)
    else if page = "music"
        sound = []
        ' Songs come as MP3, which has no more than this.
        if o.convertsSound <> false then sound.push(hereRow("max_music_bitrate",words.music_quality,o.here,qualityChoices(words,o.bounds.musicQualitySteps,hereSetting(o.here,"max_music_bitrate"),320000)))
        sound.push(choiceRow("lyrics",words.lyrics_shown,setting(who,"lyrics"),flags))
        addGroup(rows,"",sound)
    else if page = "screensaver"
        rows = restRows(o.here,words,flags)
    else if page = "licences"
        files = []
        for each licence in licences()
            files.push({key:"licence",name:licence.name,file:licence.file})
        end for
        addGroup(rows,"",files)
    else if page = "skipping"
        addGroup(rows,"",skippingRows(who,words))
    else if page = "audio_languages" or page = "subtitle_languages"
        addGroup(rows,"",otherLanguagePage(page.split("_")[0],who,o.languages,words))
    else if o.failed = true
        return [retryRow(words)]
    else if page = "rows" and o.sections <> invalid
        addGroup(rows,"",sectionRows(o,who,words))
    else if page = "library" and o.configuration <> invalid
        addGroup(rows,"",libraryRows(o,words,flags))
    else if page = "combine" and o.configuration <> invalid
        addGroup(rows,"",combineRows(o.folders,o.configuration,flags))
    else if page = "subtitles" and o.configuration <> invalid
        rows = subtitleRows(o,who,words,flags)
    end if
    if o.failed = true and (page = "display" or page = "playback" or page = "home") then rows.push(retryRow(words))
    return rows
end function
