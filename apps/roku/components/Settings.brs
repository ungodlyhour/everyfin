sub enterSettings()
    server = m.current.serverName
    if not usableText(server) then server = m.server
    m.options = {page:"main",plugin:m.plugin,index:-1,trail:[],busy:false,failed:false,subjects:settingSubjects(m.words,server,m.boot.version)}
    drawSettings()
end sub

sub drawSettings()
    newPage("settings")
    o = m.options
    s = m.s
    x = (s.canvas.w - s.optionWidth)/2
    if o.page = "main"
        drawNavigation()
        y = s.topBar
        o.extent = s.subjectHeight
        shape = "subject"
    else
        titleFace(m.page)
        label(m.page,o.name,x,s.gutter+s.smallGap,s.optionWidth,m.t.title)
        y = s.topBar+s.optionHeight/2-s.overlap
        o.extent = s.optionHeight
        shape = "option"
    end if
    o.rows = settingsRows(o,m.current,m.libraries,m.words)
    if o.index >= o.rows.count() then o.index = 0
    o.list = newOptions(m.page,x,y,shape,s.optionWidth,o.extent)
    if o.rows.count() = 0 then label(m.page,m.words.connecting+"…",x,y,s.optionWidth,m.t.label)
    paintSettings()
end sub

sub paintSettings()
    o = m.options
    if o.page = "main"
        active = -1
        if o.index < 0 then active = m.nav.places.count()
        focusNavigation(active)
    end if
    paintOptions(o.list,o.rows,o.index)
end sub

sub settingsPage(row as object)
    o = m.options
    o.trail.push({page:o.page,name:o.name,index:o.index})
    o.page = row.key
    o.name = row.name
    o.index = 0
    o.failed = false
    m.turn++
    if o.page = "rows" or o.page = "libraries" or (o.page = "home" and o.plugin = true) or o.page = "subtitles" then fetchOptions()
    drawSettings()
end sub

sub chooseSetting(row as object)
    o = m.options
    if row.key = "profile"
        showPeople()
    else if row.key = "server"
        openMenu(m.words.server_address,[{name:m.server}])
    else if row.key = "about"
        openMenu(row.name,[{name:row.detail},{name:"Mozilla Public License 2.0"}])
    else if row.key = "retry"
        fetchOptions()
    else if o.page = "libraries"
        saveOption(row,"")
    else if row.choices = invalid
        settingsPage(row)
    else
        openMenu(row.name,row.choices,row.index)
        m.menu.setting = row
    end if
end sub

function settingsKey(key as string) as boolean
    o = m.options
    if m.menu <> invalid
        if key = "OK"
            menu = m.menu
            closeMenu()
            row = menu.setting
            if row <> invalid and row.value <> menu.choices[menu.index].value
                value = menu.choices[menu.index].value
                if row.key = "pinned"
                    movePinned(row.pin,value)
                    drawSettings()
                else if row.key = "section" or row.key = "subtitleMode" or row.key = "latest"
                    saveOption(row,value)
                else
                    saveChoice(row.key,value)
                    drawSettings()
                end if
            end if
            return true
        end if
        return menuKey(key)
    end if
    if key = "back"
        if o.trail.count() > 0
            m.turn++
            o.append(o.trail.pop())
            o.failed = false
            o.busy = false
            if o.page = "home" and o.plugin = true then fetchOptions()
            drawSettings()
        else if o.index >= 0
            o.index = -1
            paintSettings()
        else
            openLibrary(1)
        end if
        return true
    end if
    if key = "left" and o.index = -1
        openLibrary(m.libraries.count()+2)
    else if (key = "down" or (key = "OK" and o.index < 0)) and o.index+1 < o.rows.count()
        o.index++
        paintSettings()
    else if key = "up" and (o.index > 0 or (o.page = "main" and o.index = 0))
        o.index--
        paintSettings()
    else if key = "OK" and o.index >= 0 and o.index < o.rows.count() and not o.busy
        chooseSetting(o.rows[o.index])
    end if
    return true
end function
