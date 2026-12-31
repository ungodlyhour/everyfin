sub enterSettings()
    m.options = {page:"main",plugin:m.plugin,index:-1,trail:[],busy:false,failed:false,subjects:settingSubjects(m.words,serverHere(),m.boot.version)}
    drawSettings()
end sub

sub drawSettings()
    newPage("settings")
    o = m.options
    s = m.s
    width = s.optionWidth
    x = (s.canvas.w - width)/2
    if o.page = "formats"
        titleFace(m.page)
        drawFormats()
        o.rows = []
        o.list = invalid
        return
    end if
    if o.page = "main"
        drawNavigation()
        y = s.topBar
        o.extent = s.subjectHeight
        shape = "subject"
    else
        titleFace(m.page)
        o.extent = s.optionHeight
        shape = "option"
        if o.page = "subtitles"
            shape = "lookList"
            width = s.lookList
            x = s.canvas.w - s.gutter - width
            y = exampleBeside(x)
        else if o.page = "profile"
            y = profileHead(x)
        else
            y = settingsHead(x)
        end if
    end if
    if o.page = "about" then o.sharing = sharingWords()
    o.mayChange = m.mayChange = true
    o.account = {administers:m.administers = true, face:m.face, count:m.people.count()}
    o.converts = m.converts <> false
    o.here = m.here
    o.bounds = m.look.limits
    o.facts = capabilities(m.info)
    o.kept = m.memory.kept
    now = CreateObject("roDateTime")
    now.toLocalTime()
    o.today = now.toISOString()
    o.languages = m.languages
    o.agenda = invalid
    if librariesThere(o)
        o.rows = []
        o.list = invalid
        drawLibraries(x,y+s.overlap/2)
        return
    end if
    o.rows = settingsRows(o,m.current,m.libraries,m.words)
    if o.index >= o.rows.count() then o.index = 0
    o.list = newOptions(m.page,x,y,shape,width,o.extent)
    if o.page = "combine" and o.folders <> invalid and o.folders.count() = 0
        label(m.page,m.words.libraries_combine_none,x,y,s.optionWidth,m.t.heading)
    else if o.rows.count() = 0 and o.page <> "privacy"
        label(m.page,m.words.connecting+"…",x,y,s.optionWidth,m.t.label)
    end if
    paintSettings()
end sub

' What the TV said that it plays: device_formats.dart on the page for reading.
sub drawFormats()
    s = m.s
    formats = deviceFormats(capabilities(m.info),m.words)
    x = (s.canvas.w-s.readingWidth)/2
    y = s.readingTop
    label(m.page,m.options.name,x,y,s.readingWidth,m.t.title)
    y += m.t.title.height*m.t.title.fontSize+s.readingGap
    for each line in storyLines(formats.intro,s.readingWidth,9,m.t.body)
        label(m.page,line,x,y,s.readingWidth+s.gap,m.t.body)
        y += m.t.body.height*m.t.body.fontSize
    end for
    y = formatHeading(m.words.video,x,y+s.readingGap)
    for each video in formats.videos
        label(m.page,video.name,x,y,s.formatName,m.t.body)
        label(m.page,video.text,x+s.formatName,y,s.readingWidth-s.formatName,m.t.body).color = m.c.textMuted
        y += m.t.body.height*m.t.body.fontSize+s.readingGap
    end for
    y = formatHeading(m.words.audio,x,y)
    label(m.page,formats.sounds,x,y,s.readingWidth,m.t.body).color = m.c.textMuted
end sub

function formatHeading(name as string, x as float, y as float) as float
    label(m.page,name,x,y,m.s.readingWidth,m.t.heading)
    return y+m.t.heading.height*m.t.heading.fontSize+m.s.readingGap
end function

' What subtitles will look like, on a small screen beside the list. Says where the rows begin.
function exampleBeside(x as float) as float
    s = m.s
    screen = picture(m.page,s.gutter,s.lookTop+s.exampleTop,s.example.w,s.example.h,"example-"+m.density)
    drawn = screen.createChild("Group")
    drawn.scale = [s.example.w/s.canvas.w,s.example.w/s.canvas.w]
    drawSubtitles(drawn,{top:[],main:readWords(m.words.subtitle_example)},subtitleLook(m.current,m.look),{bottom:0,beside:false})
    label(m.page,m.options.name,x+s.lookInset,s.lookTop,s.lookList-s.lookInset,m.t.title)
    return s.lookTop+m.t.title.height*m.t.title.fontSize+s.lookBelow
end function

' The title and what the page is about, as the head of SettingsPage in the client. Says where the rows begin.
function settingsHead(x as float) as float
    o = m.options
    s = m.s
    name = o.name
    if o.page = "about" then name = "Everyfin"
    y = s.settingsTop
    label(m.page,name,x,y,s.optionWidth,m.t.title)
    y += m.t.title.height*m.t.title.fontSize
    if o.text <> invalid
        y += s.settingsGap
        y += drawParagraphs(m.page,[o.text],x,y,s.optionWidth)
    end if
    about = aboutWords(o.page,m.words,m.boot.version,capabilities(m.info))
    if about <> invalid
        for each detail in about.details
            label(m.page,detail,x,y,s.optionWidth,m.t.small)
            y += m.t.small.height*m.t.small.fontSize
        end for
        y += s.settingsGap
        high = drawParagraphs(m.page,[about.text],x,y,s.optionWidth-s.asideGap-s.aboutCode)
        drawQr(m.page,x+s.optionWidth-s.aboutCode,y,"aboutCode","https://"+about.address)
        if high < s.aboutCode then high = s.aboutCode
        y += high
        if about.notice <> invalid
            y += s.settingsGap+s.noticeGap
            high = s.logoWide*13/100
            picture(m.page,x,y,s.logoWide,high,"tmdb-"+m.density)
            y += high+s.logoSpace
            y += drawParagraphs(m.page,[about.notice],x,y,s.optionWidth,m.t.small)
        end if
    end if
    return y+s.settingsGap-s.overlap/2
end function

sub paintSettings()
    o = m.options
    if o.list = invalid then return
    if o.page = "main"
        active = -1
        if o.index < 0 then active = m.nav.places.count()
        focusNavigation(active)
    end if
    paintOptions(o.list,o.rows,o.index)
end sub

sub settingsPage(row as object)
    o = m.options
    o.trail.push({page:o.page,name:o.name,index:o.index,text:o.text})
    o.view = row.view
    o.text = row.text
    o.page = row.key
    o.name = row.name
    o.index = 0
    o.failed = false
    m.turn++
    if o.page = "playback" or o.page = "subtitles" then askLanguages()
    if o.page = "libraries" then askViews()
    if o.page = "combine" then askFolders()
    if o.page = "display" or o.page = "rows" or o.page = "libraries" or o.page = "combine" or o.page = "home" or o.page = "subtitles" or o.page = "playback" then fetchOptions()
    drawSettings()
end sub

sub chooseSetting(row as object)
    o = m.options
    if chosenInProfile(row) then return
    if row.key = "server"
        openMenu(m.words.server_address,[{name:m.server}])
    else if row.key = "sharing"
        declineDebug()
    else if row.key = "report"
        ask("software","/System/Info/Public")
    else if row.key = "licence"
        tellInPanel(row.name,readAsciiFile("pkg:/fonts/"+row.file+".txt").split(chr(10)+chr(10)))
    else if row.key = "retry"
        if o.page = "libraries" then askViews()
        if o.page = "combine" then askFolders()
        fetchOptions()
    else if row.key = "move"
        settingsBack()
        o.carried = {first:o.index,last:o.index}
        drawSettings()
    else if row.choices = invalid
        settingsPage(row)
    else if row.language = true
        openMenu(row.name,languagesFor(row))
        m.menu.setting = row
        pickLanguage()
    else if row.turns
        ' Yes and no need no menu.
        useSetting(row,row.choices[1-row.index].value)
    else
        openMenu(row.name,row.choices,row.index)
        m.menu.setting = row
    end if
end sub

sub askLanguages()
    if m.languages <> invalid or m.sync = invalid then return
    ask("cultures","/Localization/Cultures",invalid,m.sync.serial)
end sub

sub languagesReply(reply as object, ok as boolean)
    if not ok or m.sync = invalid or reply.index <> m.sync.serial then return
    m.languages = languageList(reply.data)
    if m.pageName <> "settings" then return
    if m.menu = invalid
        drawSettings()
    else if m.menu.setting <> invalid and m.menu.setting.language = true
        m.menu.choices = languagesFor(m.menu.setting)
        pickLanguage()
    end if
end sub

function languagesFor(row as object) as object
    likely = [m.locale]
    if m.profile <> invalid then likely = [m.profile.audioLanguagePreference,m.profile.subtitleLanguagePreference,m.locale]
    return languageChoices(row.choices,m.languages,likely)
end function

' The remote starts on the one in force.
sub pickLanguage()
    menu = m.menu
    menu.selected = 0
    for i = 0 to menu.choices.count()-1
        if menu.choices[i].value = menu.setting.value then menu.selected = i
    end for
    menu.index = menu.selected
    paintMenu()
end sub

sub useSetting(row as object, value as string)
    if row.key = "section" or row.key = "field" or row.key = "listed"
        saveOption(row,value)
        return
    end if
    if row.key = "pinned"
        movePinned(row.pin,value)
    else if row.key = "shared"
        keepShared(row.shared,value)
    else if row.key = "here"
        keepHere(row.here,value)
    else
        saveChoice(row.key,value)
    end if
    drawSettings()
end sub

sub settingsBack()
    o = m.options
    m.turn++
    o.append(o.trail.pop())
    o.failed = false
    o.busy = false
    o.configuration = m.configuration
end sub

function settingsKey(key as string) as boolean
    o = m.options
    if m.menu <> invalid
        if questionKey(key) then return true
        if key = "OK"
            menu = m.menu
            closeMenu()
            if menu.answers <> invalid
                profileAnswered(menu.action,menu.index)
                return true
            end if
            row = menu.setting
            if row <> invalid and row.value <> menu.choices[menu.index].value then useSetting(row,menu.choices[menu.index].value)
            return true
        end if
        return menuKey(key)
    end if
    if librariesKey(key) then return true
    if key = "back"
        if o.trail.count() > 0
            settingsBack()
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
