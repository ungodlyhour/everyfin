sub cacheChoices()
    if m.persist = true and m.change = invalid and personIndex(m.people,m.current) >= 0
        m.people = rememberPerson(m.people,m.current)
        m.top.request = {kind:"preferences",turn:m.turn,people:m.people}
    end if
end sub

' Read before writing. Coalesce edits during a POST, even across pages.
sub readChoices()
    if m.sync.busy
        m.sync.again = true
        return
    end if
    m.sync.busy = true
    m.sync.again = false
    m.sync.path = "/DisplayPreferences/settings?client=everyfin&userId="+m.user
    ask("choices",m.sync.path,invalid,m.sync.serial)
end sub

sub choicesReply(reply as object, ok as boolean)
    if m.sync = invalid or reply.index <> m.sync.serial or m.current = invalid then return
    if m.change <> invalid
        m.sync.busy = false
        return
    end if
    if reply.kind = "choices" and ok
        before = formatJson(m.current.settings)
        merged = setting(m.current,"merged_next_up")
        update = exchangeChoices(m.current,reply.data)
        if before <> formatJson(m.current.settings) and m.current.settings.count() > 0
            cacheChoices()
            if m.pageName = "home" and m.backdrop <> invalid
                m.backdrop.visible = setting(m.current,"backdrops") = "on"
                if m.overlay <> invalid then m.overlay.visible = m.backdrop.visible
                if m.backdrop.visible then loadBackdrop()
            end if
            if m.time <> invalid
                m.time.text = clockTime()
                m.time.visible = setting(m.current,"clock_shown") = "on"
            end if
            if m.pageName = "settings" and m.menu = invalid then drawSettings()
            if merged <> setting(m.current,"merged_next_up") and m.rows.count() > 0
                m.refresh = true
                refreshAfterStop()
            end if
        end if
        if update
            m.sync.again = false
            ask("saveChoices",m.sync.path,reply.data,m.sync.serial)
            return
        end if
    end if
    m.sync.busy = false
    if m.sync.again = true then readChoices()
end sub

sub saveChoice(key as string,value as string)
    if key = "musicRate"
        m.current.musicRate = value
    else
        stamp = CreateObject("roDateTime")
        setChoice(m.current,key,value,stamp.asSeconds()*1000& + stamp.getMilliseconds())
        if key = "merged_next_up" then m.refresh = true
        readChoices()
    end if
    cacheChoices()
end sub

function sectionsPath() as string
    return "/DisplayPreferences/usersettings?client=emby&userId="+m.user
end function

sub fetchOptions()
    o = m.options
    o.failed = false
    o.busy = true
    if o.page = "rows"
        ask("sections",sectionsPath())
    else
        ask("configuration","/Users/Me")
    end if
end sub

' Jellyfin writes the complete configuration. Only publish an acknowledged edit.
sub saveOption(row as object, value as string)
    o = m.options
    o.busy = true
    if o.page = "rows"
        data = parseJson(formatJson(o.sections))
        swapSection(data,row.slot,value)
        o.pending = data
        ask("saveSections",sectionsPath(),data,m.sync.serial)
    else
        config = parseJson(formatJson(o.configuration))
        if o.page = "libraries"
            toggleLibrary(config,row.key)
        else if row.key = "subtitleMode"
            config.addReplace("SubtitleMode",value)
        else
            config.addReplace("HidePlayedInLatest",value = "on")
        end if
        o.pending = config
        ask("saveConfiguration","/Users/Configuration?userId="+m.user,config,m.sync.serial)
    end if
end sub

sub settingsReply(reply as object,ok as boolean)
    o = m.options
    o.busy = false
    if reply.kind = "configuration"
        if ok and reply.data.id = m.user
            o.configuration = reply.data.configuration
        else
            o.failed = true
        end if
    else if reply.kind = "sections"
        if ok then o.sections = reply.data else o.failed = true
    else if not ok
        o.pending = invalid
        openMenu(m.words.page_failed,[])
        return
    else
        if reply.kind = "saveSections" then o.sections = o.pending else o.configuration = o.pending
        o.pending = invalid
        m.refresh = true
    end if
    drawSettings()
end sub
