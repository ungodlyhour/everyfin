' The names of the pages stand at the left with the one that is open beside them, as in settings_view.dart. The remote is
' on the bar, on a name or on the page. What a page leads to is a page by itself.
sub enterSettings()
    m.options = {plugin:m.plugin,side:true,above:true,place:0,trail:[],busy:false,failed:false,subjects:settingSubjects(m.words)}
    openSubject(0)
    drawSettings()
end sub

' Those about sound and lyrics, for whoever comes from a song and goes back to it.
sub openMusicSettings(behind as object)
    m.options = {plugin:m.plugin,trail:[{page:"song",behind:behind}],busy:false,failed:false,subjects:settingSubjects(m.words)}
    for i = 0 to m.options.subjects.count() - 1
        if m.options.subjects[i].key = "music" then openSubject(i)
    end for
    drawSettings()
end sub

function isBeside() as boolean
    return m.options.trail.count() = 0
end function

' The page of one of the names. Nobody has gone to it yet.
sub openSubject(index as integer)
    o = m.options
    o.place = index
    o.open = index
    o.page = o.subjects[index].key
    o.name = o.subjects[index].name
    o.view = invalid
    o.text = invalid
    o.index = 0
    askForPage()
end sub

' What the page that is open now needs from the server.
sub askForPage()
    o = m.options
    o.failed = false
    o.busy = false
    m.turn++
    if o.page = "playback" or o.page = "subtitles" then askLanguages()
    if o.page = "libraries" then askViews()
    if o.page = "combine" then askFolders()
    if asksForOptions(o.page) then fetchOptions()
end sub

function asksForOptions(page as string) as boolean
    return page = "display" or page = "rows" or page = "libraries" or page = "combine" or page = "home" or page = "subtitles" or page = "playback"
end function

sub drawSettings()
    newPage("settings")
    o = m.options
    o.stale = false
    o.names = invalid
    o.calm = invalid
    o.width = m.s.optionWidth
    if isBeside()
        drawNavigation()
        drawNames()
        o.width = lesser(o.width,m.s.canvas.w-2*m.s.gutter+m.s.optionInset-m.s.namesWidth-m.s.namesGap)
        o.pane = place(m.page,"Group",0,0)
    else
        titleFace(m.page)
        o.pane = m.page
    end if
    drawPane()
end sub

' What is behind a menu changes once that is closed.
sub renewSettings()
    if m.menu = invalid then drawSettings() else m.options.stale = true
end sub

sub drawNames()
    o = m.options
    s = m.s
    window = place(m.page,"Group",s.gutter-s.optionInset,s.topBar)
    window.clippingRect = [0,0,s.namesWidth*m.scale,(s.canvas.h-s.topBar)*m.scale]
    list = {names:true,root:place(window,"Group",0,0),slots:[]}
    list.open = raisedBox(list.root,0,0,s.namesWidth,s.nameRow-s.smallGap,"surfaceRaised")
    list.edges = raisedBox(list.root,0,0,s.namesWidth,s.nameRow-s.smallGap,"focus")
    y = 0
    for each subject in o.subjects
        if subject.begins <> invalid then y += s.cardSpace
        slot = {y:y+s.smallGap/2}
        slot.glyph = label(list.root,chr(m.icons[subject.icon]),s.optionInset,y+(s.nameRow-s.optionIcon)/2,s.optionIcon,m.t.optionIcon)
        x = s.optionInset+s.optionIcon+s.optionGap
        slot.name = label(list.root,subject.name,x,y+(s.nameRow-m.t.label.height*m.t.label.fontSize)/2,s.namesWidth-x,m.t.label)
        list.slots.push(slot)
        y += s.nameRow
    end for
    list.height = y
    o.names = list
    o.calm = m.page.createChild("Timer")
    o.calm.duration = s.namesCalm/1000
    o.calm.observeField("fire","settingsCalm")
    if o.open <> o.place then o.calm.control = "start"
end sub

' Whoever goes through the names sees a page once they stay on it.
sub settingsCalm()
    o = m.options
    if m.pageName <> "settings" or o = invalid or o.open = o.place or not isBeside() then return
    openSubject(o.place)
    drawPane()
end sub

' The page itself, in place of the one before.
sub drawPane()
    o = m.options
    s = m.s
    endFins()
    if isBeside() and o.pane.getChildCount() > 0 then o.pane.removeChildrenIndex(o.pane.getChildCount(),0)
    held = invalid
    if o.shown = o.page and o.rows <> invalid then held = o.rows[o.index]
    o.shown = o.page
    o.list = invalid
    o.agenda = invalid
    o.rows = []
    if o.page = "formats"
        drawFormats()
        return
    end if
    if o.page = "about" then o.sharing = sharingWords()
    o.mayChange = m.mayChange = true
    o.account = {administers:m.administers = true, face:m.face, count:m.people.count()}
    o.converts = m.converts <> false
    o.convertsSound = m.convertsSound <> false
    o.here = m.here
    o.bounds = m.look.limits
    o.facts = capabilities(m.info)
    o.kept = m.memory.kept
    o.address = m.server
    now = CreateObject("roDateTime")
    now.toLocalTime()
    o.today = now.toISOString()
    o.languages = m.languages
    if isBeside()
        x = s.gutter-s.optionInset+s.namesWidth+s.namesGap
        if o.page = "subtitles"
            ' The example stays while the settings go on below it.
            y = settingsHead(o.pane,x,s.topBar)
            y += subtitleExample(o.pane,x,y)
            o.list = newCards(o.pane,x,y,o.width)
        else
            o.list = newCards(o.pane,x,s.topBar,o.width)
            o.list.head = settingsHead(o.list.sheet,0,0)
        end if
    else
        x = (s.canvas.w-o.width)/2
        y = settingsHead(o.pane,x,s.settingsAlone)
        if librariesThere(o)
            drawLibraries(x,y+s.overlap/2)
            return
        end if
        o.list = newCards(o.pane,x,y,o.width)
    end if
    o.rows = settingsRows(o,m.current,m.words)
    if held <> invalid then o.index = placeOfRow(o.rows,held,o.index)
    if o.index >= o.rows.count() then o.index = 0
    if o.page = "combine" and o.folders <> invalid and o.folders.count() = 0
        label(o.list.sheet,m.words.libraries_combine_none,0,o.list.head,o.width,m.t.heading)
    else if o.rows.count() = 0 and o.page <> "privacy"
        drawFins(o.list.sheet,(o.width-s.fins)/2,(o.list.head+o.list.room+s.cardsFoot-s.fins)/2,"fins")
    end if
    fillCards(o.list,o.rows)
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

' What subtitles will look like, on a small screen above the list. Says how much room it takes.
function subtitleExample(parent as object, x as float, y as float) as float
    s = m.s
    screen = picture(parent,x,y,s.example.w,s.example.h,"example-"+m.density)
    drawn = screen.createChild("Group")
    drawn.scale = [s.example.w/s.canvas.w,s.example.w/s.canvas.w]
    drawSubtitles(drawn,{top:[],main:readWords(m.words.subtitle_example)},subtitleLook(m.current,m.look),{bottom:0,beside:false})
    return s.example.h+s.exampleBelow
end function

' The title and what the page is about, as the head of SettingsPage in the client. Says where the rows begin.
function settingsHead(parent as object, x as float, y as float) as float
    o = m.options
    s = m.s
    gap = s.settingsBelow
    if isBeside() then gap = s.settingsGap
    if o.page = "profile" then return profileHead(parent,x,y)+gap
    name = o.name
    if o.page = "about" then name = "Everyfin"
    if o.page = "server" then name = serverHere()
    label(parent,name,x,y,o.width,m.t.title)
    y += m.t.title.height*m.t.title.fontSize
    if o.text <> invalid
        y += gap
        y += drawParagraphs(parent,[o.text],x,y,o.width)
    end if
    about = aboutWords(o.page,m.words,m.boot.version,capabilities(m.info))
    if about <> invalid
        for each detail in about.details
            label(parent,detail,x,y,o.width,m.t.small)
            y += m.t.small.height*m.t.small.fontSize
        end for
        y += gap
        high = drawParagraphs(parent,[about.text],x,y,o.width-s.asideGap-s.aboutCode)
        drawQr(parent,x+o.width-s.aboutCode,y,"aboutCode","https://"+about.address)
        if high < s.aboutCode then high = s.aboutCode
        y += high
        if about.notice <> invalid
            y += gap+s.noticeGap
            high = s.logoWide*13/100
            picture(parent,x,y,s.logoWide,high,"tmdb-"+m.density)
            y += high+s.logoSpace
            y += drawParagraphs(parent,[about.notice],x,y,o.width,m.t.small)
        end if
    end if
    return y+gap
end function

sub paintSettings()
    o = m.options
    if isBeside()
        active = -1
        if o.above then active = m.nav.places.count()
        focusNavigation(active)
        paintNames()
    end if
    if o.list = invalid then return
    index = o.index
    if isBeside() and o.side then index = -1
    paintCards(o.list,index)
end sub

sub paintNames()
    o = m.options
    list = o.names
    list.lit = o.side and not o.above
    if list.lit then m.lit = list
    lit = list.lit and m.menu = invalid
    list.edges.visible = lit
    list.edges.translation = [0,list.slots[o.place].y*m.scale]
    list.open.visible = not (lit and o.open = o.place)
    list.open.translation = [0,list.slots[o.open].y*m.scale]
    ' With everything larger they are more than there is room for. The next one can always be seen.
    room = m.s.canvas.h-m.s.topBar-m.s.cardsFoot
    low = lesser(list.slots[o.place].y+2*m.s.nameRow+m.s.cardSpace,list.height)
    list.root.translation = [0,-intAtLeast(low-room,0)*m.scale]
    for i = 0 to list.slots.count()-1
        ink = m.c.text
        if lit and i = o.place then ink = m.c.onFocus
        list.slots[i].glyph.color = ink
        list.slots[i].name.color = ink
    end for
end sub

' From the names to the page beside them.
sub goToPage()
    o = m.options
    if o.open <> o.place
        openSubject(o.place)
        drawPane()
    end if
    if o.rows.count() = 0 then return
    o.above = false
    o.side = false
    paintSettings()
end sub

sub goToName(index as integer)
    o = m.options
    o.place = index
    paintNames()
    o.calm.control = "stop"
    o.calm.control = "start"
end sub

sub settingsPage(row as object)
    o = m.options
    o.trail.push({page:o.page,name:o.name,index:o.index,text:o.text})
    o.view = row.view
    o.text = row.text
    o.page = row.key
    o.name = row.name
    o.index = 0
    askForPage()
    drawSettings()
end sub

sub chooseSetting(row as object)
    o = m.options
    if chosenInProfile(row) then return
    if row.key = "address"
        openMenu(m.words.server_address,[{name:m.server}])
    else if row.key = "sharing"
        declineDebug()
    else if row.key = "report"
        askForReport()
    else if row.key = "rest"
        beginRest()
    else if row.key = "licence"
        tellInPanel(row.name,readAsciiFile("pkg:/fonts/"+row.file+".txt").split(chr(10)+chr(10)))
    else if row.key = "retry"
        o.failed = false
        askWholePage()
    else if row.key = "move"
        settingsBack()
        o.carried = {first:o.index,last:o.index}
        drawSettings()
    else if row.choices = invalid
        settingsPage(row)
    else if row.language = true
        chooseLanguage(row)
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
    request = languagesRequest()
    ask(request.kind,request.path,invalid,request.index)
end sub

function languagesRequest() as object
    return {kind:"cultures",path:"/Localization/Cultures",index:m.sync.serial}
end function

sub languagesReply(reply as object, ok as boolean)
    if m.languages <> invalid or m.sync = invalid or reply.index <> m.sync.serial then return
    waits = m.menu <> invalid and m.menu.request <> invalid and m.menu.request.kind = "cultures"
    if ok
        m.languages = languageList(reply.data)
        if waits and m.menu.finding <> invalid
            offerSearch()
        else if waits
            pickLanguage()
            m.options.stale = true
        else if m.pageName = "settings" and m.menu = invalid
            drawSettings()
        end if
    else if waits
        menuFailed(reply.status)
    end if
end sub

sub chooseLanguage(row as object)
    if m.languages = invalid then loadMenu(row.name,languagesRequest()) else openMenu(row.name,[])
    m.menu.setting = row
    if m.languages <> invalid then pickLanguage()
end sub

function likelyLanguages(fixed as object) as object
    likely = [m.locale]
    if m.profile <> invalid then likely = [m.profile.audioLanguagePreference,m.profile.subtitleLanguagePreference,m.locale]
    return languageChoices(fixed,m.languages,likely)
end function

' The remote starts on the one in force.
sub pickLanguage()
    choices = likelyLanguages(m.menu.setting.choices)
    fillMenu(choices,intAtLeast(placeIn(choices,m.menu.setting.value),0))
end sub

sub useSetting(row as object, value as dynamic)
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
    ' After a change that failed nothing is known any more.
    if o.configuration = invalid and asksForOptions(o.page) then fetchOptions()
end sub

function settingsMenuKey(key as string) as boolean
    if questionKey(key) or emptyMenuKey(key) then return true
    if key <> "OK" then return menuKey(key)
    menu = m.menu
    closeMenu()
    if menu.answers <> invalid
        profileAnswered(menu.action,menu.index)
        return true
    end if
    row = menu.setting
    if row <> invalid and row.value <> menu.choices[menu.index].value then useSetting(row,menu.choices[menu.index].value)
    return true
end function

function settingsKey(key as string) as boolean
    o = m.options
    if m.menu <> invalid
        used = settingsMenuKey(key)
        ' Something behind the menu may be another by now.
        if m.menu = invalid and m.pageName = "settings" and m.options.stale = true then drawSettings()
        return used
    end if
    if librariesKey(key) then return true
    if isBeside() and o.side then return namesKey(key)
    if key = "back" or (key = "left" and isBeside())
        if isBeside()
            o.side = true
            paintSettings()
        else
            settingsBack()
            if o.page = "song" then backToSong(o.behind) else drawSettings()
        end if
    else if key = "down" and o.index+1 < o.rows.count()
        o.index++
        paintSettings()
    else if key = "up" and o.index > 0
        o.index--
        paintSettings()
    else if key = "OK" and o.index >= 0 and o.index < o.rows.count() and not o.busy
        chooseSetting(o.rows[o.index])
    end if
    return true
end function

' On the names, and on the bar above them.
function namesKey(key as string) as boolean
    o = m.options
    if key = "back" and o.above
        openLibrary(1)
    else if key = "back" or (key = "up" and o.place = 0 and not o.above)
        o.above = true
        paintSettings()
    else if o.above
        if key = "left" then openLibrary(m.libraries.count()+2)
        if key = "down" or key = "OK"
            o.above = false
            paintSettings()
        end if
    else if key = "up"
        goToName(o.place-1)
    else if key = "down" and o.place+1 < o.subjects.count()
        goToName(o.place+1)
    else if key = "right" or key = "OK"
        goToPage()
    end if
    return true
end function
