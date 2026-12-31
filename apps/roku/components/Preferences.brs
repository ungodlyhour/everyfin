sub cacheChoices()
    if m.persist = true and m.change = invalid and personIndex(m.people,m.current) >= 0
        m.people = rememberPerson(m.people,m.current)
        m.top.request = {kind:"preferences",turn:m.turn,people:m.people}
    end if
end sub

' What goes for everybody at this TV and for no other.
sub keepHere(key as string, value as string)
    m.here[key] = value
    if value = hereDefaults()[key] then m.here.delete(key)
    m.top.request = {kind:"here", settings:m.here}
end sub

sub requestDocument(kind as string,edit = invalid as dynamic)
    job = {kind:"document",document:kind,turn:m.turn,index:m.sync.serial,auth:authorization(),
        server:m.server,serverId:m.current.serverId,user:m.user,edit:edit}
    if kind = "choices" then job.settings = m.current.settings
    m.top.request = job
end sub

sub readChoices()
    requestDocument("choices")
end sub

sub choicesReply(reply as object, ok as boolean)
    if not ok or m.current = invalid or m.change <> invalid then return
    before = formatJson(m.current.settings)
    merged = setting(m.current,"merged_next_up")
    pins = setting(m.current,"pinned_rows")
    suggests = setting(m.current,"home_suggestions")
    size = setting(m.current,"display_size")
    exchangeChoices(m.current,reply.data)
    renewWishes()
    readable = m.readable
    readAs()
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
            signBeside(m.beside, m.time, m.t.fact, m.s.signGap)
        end if
        if m.pageName = "home" and (readable <> m.readable or size <> setting(m.current,"display_size")) then drawHome()
        if m.pageName = "settings" and m.menu = invalid then drawSettings()
        if pins <> setting(m.current,"pinned_rows") and m.rows.count() > 0
            fetchPinned()
            placePinned()
        end if
        if suggests <> setting(m.current,"home_suggestions") and m.rows.count() > 0
            fetchSuggested()
            placePinned()
        end if
        if merged <> setting(m.current,"merged_next_up") and m.rows.count() > 0
            m.refresh = true
            refreshAfterStop()
        end if
    end if
end sub

sub saveChoice(key as string,value as string)
    stamp = CreateObject("roDateTime")
    setChoice(m.current,key,value,stamp.asSeconds()*1000& + stamp.getMilliseconds())
    if key = "merged_next_up" or key = "next_up_days" or key = "rewatching" or key = "home_suggestions" then m.refresh = true
    renewWishes()
    readAs()
    readChoices()
    cacheChoices()
end sub

' How the person reads: the order of a date and the shape of the letters. As TypefaceScope and `reading` in the client.
sub readAs()
    m.words["dateOrder"] = dateOrder(setting(m.current,"dates"),m.region)
    readable = setting(m.current,"typeface") = "readable"
    if m.readable = readable then return
    m.readable = readable
    renewLetters()
end sub

' How large the person has everything. A page has one size for as long as it is there.
sub fitSize()
    percent = displayPercent(setting(m.current,"display_size"),m.look.limits.displayLevels)
    if m.percent = percent then return
    m.percent = percent
    m.s = sizesAt(m.look.sizes,percent)
    m.scale = percent / 100
    if m.top.currentDesignResolution <> invalid then m.scale = m.top.currentDesignResolution.width / m.s.canvas.w
    m.density = "hd"
    if m.scale > 1 then m.density = "fhd"
    renewLetters()
end sub

' Another shape or size for all of them. The sign of a song stays while pages come and go.
sub renewLetters()
    m.fonts = {}
    if m.song <> invalid and m.song.sign <> invalid
        earlier = {visible:m.song.sign.visible, text:m.song.indicator.text}
        m.top.removeChild(m.song.sign)
        songSign()
        m.song.sign.visible = earlier.visible
        m.song.indicator.text = earlier.text
    end if
end sub

sub fetchOptions()
    m.options.failed = false
    askOptions()
end sub

' The page says that the server is away until there is an answer.
sub askSettingsAgain()
    o = m.options
    if o.failed <> true or not isAway(o.status) or o.asked = m.turn then return
    o.asked = m.turn
    askWholePage()
    o.busy = false
end sub

sub askWholePage()
    o = m.options
    if o.page = "libraries" then askViews()
    if o.page = "combine" then askFolders()
    askOptions()
end sub

sub askOptions()
    o = m.options
    o.busy = true
    if o.page = "rows"
        o.sections = invalid
        requestDocument("sections")
    else
        ' What is known already can be used until the server says otherwise.
        o.configuration = m.configuration
        o.busy = o.configuration = invalid
        requestDocument("configuration")
    end if
end sub

sub saveOption(row as object, value as string)
    o = m.options
    o.busy = true
    if o.page = "rows"
        requestDocument("sections",{key:"section",id:o.sections.id,slot:row.slot,value:value})
    else if row.ids <> invalid
        requestDocument("configuration",{key:"field",name:row.field,value:row.ids})
    else if row.key = "listed"
        requestDocument("configuration",{key:"listed",name:row.field,id:row.listed,value:value = "on"})
    else
        requestDocument("configuration",{key:"field",name:row.field,value:fieldValue(row,value)})
    end if
end sub

sub settingsReply(reply as object,ok as boolean)
    o = m.options
    o.busy = false
    isKnown = o.failed = true and isStillAway(o.status,reply.status)
    o.asked = invalid
    o.failed = not ok
    o.status = reply.status
    tryLater(reply.status)
    before = o[reply.kind]
    allowed = m.mayChange
    o[reply.kind] = invalid
    if reply.kind = "configuration" then m.configuration = invalid
    if ok
        if reply.kind = "configuration"
            o.configuration = reply.data.configuration
            knowPerson(reply.data)
            if reply.edited <> true and allowed = m.mayChange and formatJson(before) = formatJson(o.configuration) then return
        else
            o.sections = reply.data
        end if
    end if
    if reply.refused = true and o.page = "libraries" then askViews()
    if not isKnown then renewSettings()
    if reply.refused = true then sayRefused(reply.status)
end sub
