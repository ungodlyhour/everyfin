sub ask(kind as string, path as string, body = invalid as dynamic, index = 0 as integer, extra = invalid as dynamic)
    if kind = "title" or kind = "stream" then m.retry = {kind:kind, path:path, body:body}
    request = {kind: kind, turn: m.turn, index: index, server: m.server, url: m.server + path, body: body, auth: authorization()}
    if extra <> invalid
        if kind = "mark" or kind = "videoMark" or kind = "songMark" or kind = "stationMark" or kind = "cardMark" or kind = "cardDrop" or kind = "cardForget" or kind = "cardGone" then libraryChanging(m.grid,extra.key,kind,m.turn)
        request.method = extra.method
        request.tag = extra.tag
        request.dial = extra.dial
        request.timer = extra.timer
    end if
    if kind = "probe" or kind = "entryServer"
        request.server = invalid
        request.url = m.candidates[index] + path
    end if
    if kind = "poll" then request.secret = m.door.numbers[index].secret
    if kind = "entryState" then request.secret = m.entry.word.secrets[index]
    m.top.request = request
    ' The port already owns the event. Do not leave credentials in the scene.
    if kind = "signIn" or kind = "poll" or kind = "guest" or kind = "redeem" or kind = "entryState" or kind = "entryIn" or kind = "ownPassword" then m.top.request = {}
end sub

' The place is where they signed in: its server, the ID and the name of that.
function newAccount(data as object, origin as object) as object
    account = {server:origin.server, token:data.accessToken, userId:data.user.id, serverId:origin.serverId}
    if knownServer(data.user) then account.serverId = data.user.serverId
    if knownServer(data) then account.serverId = data.serverId
    account.name = data.user.name
    account.serverName = origin.serverName
    account.face = data.user.primaryImageTag
    return account
end function

sub signedIn(account as object)
    if m.song <> invalid then stopSong()
    ' The sleep timer is for whoever set it.
    if m.current = invalid or m.current.userId <> account.userId then m.sleep = invalid
    m.lastStop = invalid
    m.guard = invalid
    m.door = invalid
    m.cameFrom = invalid
    m.peopleBehind = invalid
    m.naming = invalid
    m.typing = invalid
    m.server = account.server
    m.token = account.token
    m.user = account.userId
    m.find = invalid
    m.libraries = []
    m.grid = invalid
    m.memory = {lists:account.lists}
    forgetColours()
    m.gathering = invalid
    m.features = invalid
    m.policy = invalid
    m.unnoted = false
    m.collects = false
    m.subtitles = false
    m.searched = invalid
    m.awaited = []
    m.administers = false
    m.mayChange = false
    m.converts = invalid
    m.convertsSound = invalid
    m.away = invalid
    m.line = invalid
    m.testing = invalid
    m.configuration = invalid
    m.joining = invalid
    m.planning = invalid
    m.changing = {}
    m.face = account.face
    m.current = account
    readAs()
    m.sync = {serial:m.turn}
    m.options = invalid
    m.chosen = invalid
    m.profile = invalid
    m.languages = invalid
    m.wishes = trackWishes()
    m.guest = invalid
    m.approval = invalid
    m.own = invalid
    keepHere("last_person",markOf(account))
    beginJournal()
    if m.persist = true then readChoices()
    m.address = m.server
    if m.dialogOpen
        m.top.signalBeacon("AppDialogComplete")
        m.dialogOpen = false
    end if
    loadHome()
end sub

sub loadHome()
    m.turn++
    waiting()
    m.retry = invalid
    m.viewsTurn = invalid
    m.awaitingLibraries = false
    m.refresh = false
    m.parts = invalid
    m.rows = []
    m.trail = []
    m.details = invalid
    m.item = invalid
    m.headings = {
        continue_watching: m.words.continue_watching, next_up: m.words.next_up
        on_now: m.words.on_now, latest_in: m.words.latest_in
        films: m.words.films, episodes: m.words.episodes
    }
    m.renewing = m.turn
    ask("home", homePath(m.current))
end sub

sub jellyfinRows(includeNext as boolean)
    m.parts = [
        {kind: "continue_watching", path: "/UserItems/Resume?mediaTypes=Video&enableTotalRecordCount=false"}
        {kind: "next_up", path: "/Shows/NextUp?enableResumable=false&enableTotalRecordCount=false" + nextUpWishes(m.current, CreateObject("roDateTime").asSeconds())}
        {kind: "films", path: "/Items/Latest?includeItemTypes=Movie&groupItems=false"}
        {kind: "episodes", path: "/Items/Latest?includeItemTypes=Episode&groupItems=false"}
    ]
    if not includeNext then m.parts.delete(1)
    m.backgroundRows = m.pageName = "home"
    m.waitingNext = includeNext
    m.remaining = m.parts.count()
    m.received = 0
    for i = 0 to m.parts.count() - 1
        ask("row", m.parts[i].path + "&userId=" + m.user + "&limit=20&enableUserData=true&fields=Overview,MediaStreams", invalid, i)
    end for
end sub

sub askLibraries()
    m.lostViews = false
    m.viewsTurn = m.turn
    ask("views", "/UserViews?userId=" + m.user)
end sub

sub refreshAfterStop()
    renewContents()
    if m.refresh <> true or m.pageName <> "home" then return
    m.turn++
    m.renewing = m.turn
    ask("home", homePath(m.current))
end sub

' Whatever Home still lacks. Its rows stay meanwhile.
sub askHomeAgain()
    if m.pins <> invalid and m.pins.user = m.user then askPinsAgain()
    if m.suggested <> invalid and m.suggested.lost = true then fetchSuggested()
    if m.viewsTurn = invalid and m.lostViews = true then askLibraries()
    if m.renewing <> m.turn then refreshAfterStop()
end sub

sub useRows(lists as object, complete = true as boolean)
    rows = homeRows(lists, m.headings)
    if setting(m.current,"merged_next_up") = "on" then rows = watchingRows(rows,m.words.keep_watching)
    if complete and m.pins <> invalid and m.pins.user = m.user then rows = withOwnRows(rows)
    if complete then askWishes()
    if complete
        fetchPinned()
        fetchSuggested()
    end if
    m.refresh = not complete
    if complete then m.parts = invalid
    ' Somebody types the name of a list over Home.
    if m.naming <> invalid
        m.row = keepSelection(m.rows, m.row, rows)
        m.rows = rows
        return
    end if
    if rows.count() = 0
        if complete
            m.rows = []
            if m.viewsTurn <> invalid
                waiting()
                m.awaitingLibraries = true
                return
            end if
            if m.libraries <> invalid and m.libraries.count() > 0
                openLibrary(2)
            else
                trouble(m.words.nothing_to_play)
            end if
        end if
        return
    end if
    if m.pageName = "home"
        m.row = keepSelection(m.rows, m.row, rows)
        m.rows = rows
        bindAgain(m.shelves)
        refreshHome()
        return
    end if
    m.row = 0
    m.rows = rows
    m.bar = -1
    drawHome(true)
    beginLaunchClock()
end sub

sub openTitle(id as string, play as boolean, replaceEpisode = false as boolean)
    if m.pageName = "title" and not replaceEpisode
        m.details.loading = invalid
        m.details.enter = false
        if m.details.tabs <> invalid then m.details.tabs.column = m.details.chosen
        m.trail.push({item:m.item, details:m.details})
        if m.trail.count() > 8 then m.trail.shift()
    end if
    ' Keep only the episode order while opening the full item and its versions.
    order = invalid
    if play and m.details <> invalid and m.details.episodes <> invalid
        episodes = m.details.episodes
        for each episode in episodes.items
            if episode.id = id
                order = {episodes:episodes,rows:[episodes],playOnly:true}
                exit for
            end if
        end for
    end if
    m.item = invalid
    m.playItem = invalid
    m.outage = invalid
    m.details = order
    m.autoPlay = play
    m.playWay = ""
    m.turn++
    waiting()
    ask("title", "/Items/" + id + "?userId=" + m.user)
end sub

sub onReply()
    reply = m.top.reply
    kind = reply.kind
    data = reply.data
    ok = reply.status >= 200 and reply.status < 300
    if librarySettled(m.grid,kind,reply.turn) and (m.pageName = "library" or m.pageName = "favorites") then refreshLibrary()
    if not ok or (kind <> "progress" and not acceptAnswer(kind,data))
        jotReply(kind, reply.status)
        m.refusal = reply.status
    end if
    if kind <> "progress" and (not ok or not acceptAnswer(kind,data))
        reply.data = invalid
        data = invalid
        ok = false
    end if
    if kind = "neighbour" or kind = "looked"
        if m.pageName = "servers" then neighbourReply(reply) else nearbyReply(reply)
        return
    end if
    if kind = "farewell" then return
    if m.leaving <> invalid and reply.turn = m.leaving.turn and (kind = "guest" or kind = "entryIn" or kind = "signIn")
        origin = m.leaving
        m.leaving = invalid
        if ok then leaveGuests([newAccount(data,origin)],false)
        ' What was asked with the sign-in from before is not answered any more.
        if m.current <> invalid and m.pageName = "loading" and origin.refused = true then askAnew()
        return
    end if
    if kind = "joinLists" or kind = "joinRight"
        joinReply(reply,ok)
        return
    end if
    if kind = "cardFacts"
        cardFactsReply(reply,ok)
        return
    end if
    if kind = "colours"
        coloursReply(reply,ok)
        return
    end if
    if kind = "found"
        foundReply(reply,ok)
        return
    end if
    if kind = "arrived"
        arrivedReply(reply,ok)
        return
    end if
    if kind = "cardMark" or kind = "cardDrop" or kind = "cardForget" or kind = "cardJoin" or kind = "cardLeave" or kind = "cardGone" or kind = "cardRefresh" or kind = "cardFile" or kind = "cardFileGone"
        cardChanged(reply,ok)
        return
    end if
    if kind = "timerDefaults" or kind = "timerChange" or kind = "timerRefresh"
        timerReply(reply,ok)
        return
    end if
    if kind = "plan"
        planSaved(reply,ok)
        return
    end if
    if kind = "kept"
        keptReply(reply,ok)
        return
    end if
    if kind = "cultures"
        languagesReply(reply,ok)
        return
    end if
    if kind = "wishes"
        wishesReply(reply,ok)
        return
    end if
    if kind = "place"
        placeReply(reply,ok)
        return
    end if
    if kind = "show"
        showReplied(reply,ok)
        return
    end if
    if kind = "speed"
        speedReply(reply,ok)
        return
    end if
    if kind = "latePoll" or kind = "lateIn"
        lateReply(reply,ok)
        return
    end if
    if kind = "entryCode" or kind = "entryOutdated" or kind = "entry"
        letterReply(reply)
        return
    end if
    if kind = "about" or kind = "debug"
        if kind = "about" then aboutReply(reply,ok) else debugReply(reply,ok)
        return
    end if
    if kind = "queue"
        queueReply(reply,ok)
        return
    end if
    if kind = "gather"
        gathered(reply,ok)
        return
    end if
    if kind = "songMark"
        songLiked(reply,ok)
        return
    end if
    if kind = "lyrics"
        songReply(reply,ok)
        return
    end if
    if kind = "choices" or kind = "configuration" or kind = "sections"
        if m.sync = invalid or reply.index <> m.sync.serial then return
        if reply.quiet = true
            if ok and reply.refused <> true then sharedTaken(reply.edit) else sharedLost(reply.edit,reply.status)
            return
        end if
        if kind = "choices"
            choicesReply(reply,ok)
        else
            if reply.edited = true
                m.refresh = true
                refreshAfterStop()
                ' The bar follows as well, also when the page is gone.
                if kind = "configuration" and ok and reply.arranged = true then askLibraries()
            end if
            if reply.turn = m.turn and m.pageName = "settings"
                settingsReply(reply,ok)
            else if kind = "configuration" and reply.edited = true
                ' The page is gone, but what was chosen there counts.
                if ok then knowPerson(data) else m.configuration = invalid
            end if
        end if
        return
    end if
    if kind = "progress"
        '@trial if not ok then recordError("progress", reply.status)
        m.sending = reply.busy
        if m.lastStop <> invalid and reply.turn = m.lastStop
            m.lastStop = invalid
            m.refresh = ok
            if m.pageName = "empty"
                loadHome()
            else
                refreshAfterStop()
            end if
        end if
        return
    end if
    '@trial if not acceptsTrialReply(m.stage) then return
    ' Library discovery outlives a page, but never a change of account.
    if kind = "views"
        if m.viewsTurn = invalid or reply.turn <> m.viewsTurn then return
        m.viewsTurn = invalid
        m.lostViews = isAway(reply.status)
        tryLater(reply.status)
        if ok
            m.libraries = rokuLibraries(data)
            if m.pageName = "home" and m.nav <> invalid
                drawPlaces()
                focusNavigation(m.bar)
            else if m.pageName = "settings" and m.nav <> invalid
                renewSettings()
            else if m.pageName = "search" and m.nav <> invalid
                drawPlaces()
                layoutResults()
            end if
        end if
        if m.awaitingLibraries = true
            m.awaitingLibraries = false
            useRows([])
            if m.plugin = true then askAboutOnce()
        end if
        return
    end if
    if kind = "pin" or kind = "pinned" or kind = "pinSections"
        pinReply(reply,ok)
        return
    end if
    if kind = "advice" or kind = "suggested"
        adviceReply(reply,ok)
        return
    end if
    if reply.turn <> m.turn then return
    if kind = "running" or kind = "activeTimers" or kind = "possibleVersions" or kind = "recordedVersion"
        recordingAnswer(reply)
        return
    end if
    if kind = "timerState"
        timerStateReply(reply,ok)
        return
    end if
    if kind = "liked"
        if m.pageName = "favorites" then favoriteReply(reply,ok)
        return
    end if
    if kind = "conversion"
        conversionReply(ok,data)
        return
    end if
    if kind = "arrangement" or kind = "folders"
        arrangementReply(reply,ok)
        return
    end if
    if kind = "software" or kind = "report"
        reportReply(reply,ok)
        return
    end if
    if m.tv <> invalid
        liveReply(reply,ok)
        return
    end if
    if kind = "preferencesFailed"
        if m.pageName = "search" or m.pageName = "settings" then openMenu(m.words.people_save_failed,[])
    else if kind = "library" or kind = "mixed" or kind = "beforeLetter" or kind = "ownLetter"
        if m.pageName = "library" then libraryReply(reply,ok)
    else if kind = "shelf" or kind = "genreRow" or kind = "offered" or kind = "playList" or kind = "surprise"
        if m.pageName = "library" then listReply(reply,ok)
    else if kind = "videoMark" or kind = "segments" or kind = "timeline" or kind = "following" or kind = "earlier"
        if m.pageName = "video" then playerReply(kind, reply, ok)
    else if kind = "captions"
        captionsReply(ok,data,reply.index)
    else if kind = "intros"
        introsReply(ok,data)
    else if kind = "pinIdentity"
        pinIdentityReply(data,ok)
    else if kind = "remember"
        savedPeople(ok)
    else if kind = "probe"
        chooseServer(reply)
    else if kind = "seek"
        seekReply(reply)
    else if kind = "entryServer" or kind = "entryState" or kind = "entryIn"
        entryReply(reply,ok)
    else if kind = "public" or kind = "branding" or kind = "code" or kind = "poll" or kind = "guest"
        doorReply(reply,ok)
    else if kind = "forgot" or kind = "redeem"
        resetReply(reply,ok)
    else if kind = "signIn" and not ok
        if m.door <> invalid
            signInFailed(reply.status)
        else
            pageFailed(reply.status)
        end if
    else if kind = "refuser"
        refuserReply(ok,data)
    else if reply.status = 401 and m.leaving <> invalid
        ' The sign-in that is on its way has ended this one.
        m.leaving.refused = true
    else if reply.status = 401 and isOutdated(reply) and m.pageName = "loading"
        askAnew()
    else if reply.status = 401 and m.token <> "" and reply.off <> true and not isOutdated(reply)
        if knownServer(m.current) then askWhoRefuses() else signedOut()
    else if left(kind,3) = "own" and kind <> "ownLetter"
        ownReply(reply,ok)
    else if kind = "find" or kind = "numbers" or kind = "hints"
        if m.pageName = "search" then searchReply(reply,ok)
    else if kind = "seasons" or kind = "nextEpisode" or kind = "seasonEpisodes" or kind = "shuffle"
        showReply(reply, ok)
    else if kind = "soon" or kind = "similar" or kind = "example" or kind = "mark"
        titleReply(reply, ok)
    else if kind = "entries" or kind = "entryRight" or kind = "lineup" or kind = "entryChange"
        if m.item <> invalid and entryList(m.item) then entriesReply(reply,ok)
    else if kind = "songs" or kind = "recordPart"
        if recordPage(m.item) then recordReply(reply,ok)
    else if kind = "work"
        if personPage(m.item) then workReply(reply,ok)
    else if kind = "subject"
        subjectReply(reply,ok)
    else if kind = "contents" or kind = "inside"
        if collectionPage(m.item) then contentsReply(reply,ok)
    else if kind = "home"
        m.awaitingLibraries = false
        '@trial m.report.plugin = ok and isMap(data) and type(data.rows) = "roArray"
        '@trial if not ok and reply.status <> 404 then recordError(kind, reply.status)
        tryLater(reply.status)
        if m.pageName = "home" and reply.status <> 404 and not ok
            m.renewing = 0
            return
        end if
        m.lacksRows = isAway(reply.status)
        m.plugin = ok
        if m.plugin and completePlaces(data)
            m.viewsTurn = invalid
            m.libraries = rokuLibraries(data.libraries)
            if m.pageName = "home" and m.nav <> invalid then drawPlaces()
        else if m.libraries = invalid or m.libraries.count() = 0
            askLibraries()
        end if
        if m.plugin
            if data.face <> invalid then m.face = data.face
            useRows(data.rows)
            if m.pageName <> "loading" then askAboutOnce()
        else
            jellyfinRows(reply.status = 404)
        end if
    else if kind = "row"
        '@trial if not ok then recordError(kind, reply.status)
        if m.parts = invalid then return
        m.remaining--
        if m.parts[reply.index].kind = "next_up" then m.waitingNext = false
        if ok
            m.parts[reply.index].items = itemsOf(data)
            m.received++
        else if isAway(reply.status)
            m.lacksRows = true
            tryLater(reply.status)
        end if
        if m.remaining = 1 and m.waitingNext and m.pageName <> "home"
            useRows(m.parts, false)
        else if m.remaining = 0
            m.renewing = 0
            if m.backgroundRows and m.received < m.parts.count()
                m.parts = invalid
            else if m.received = 0
                pageFailed(reply.status)
            else
                useRows(m.parts)
                m.refresh = m.lacksRows
            end if
        end if
    else if kind = "cut"
        if ok and isMap(data) and data.start <> invalid
            if isMap(data.version)
                m.item.sourceId = data.version.id
                m.item.runTimeTicks = data.version.runTimeTicks
                m.item.userData.playbackPositionTicks = data.version.positionTicks
                m.item.userData.played = data.version.played
            end if
            m.item.id = data.start
            m.versions = []
        end if
        finishTitle()
    else if kind = "versionPlace"
        if ok then placeOfVersion(data)
    else if kind = "version"
        if ok and isMap(data) and data.id <> invalid and sameSource(data.id, m.versions[m.versionIndex]) then chooseVersion(m.item, data)
        m.versionIndex++
        finishTitle()
    else if kind = "stream" and not ok and m.film <> invalid
        nextIntro()
    else if not ok or not isMap(data)
        '@trial recordError(kind, reply.status)
        pageFailed(reply.status)
    else if kind = "signIn"
        account = newAccount(data, m)
        if m.persist
            savePeople({account:account,login:true})
        else
            signedIn(account)
        end if
    else if kind = "title" and entryList(data)
        m.retry = invalid
        m.item = editableTitle(data)
        prepareEntries()
    else if kind = "title" and recordPage(data)
        m.retry = invalid
        m.item = editableTitle(data)
        prepareRecord()
    else if kind = "title" and personPage(data)
        m.retry = invalid
        m.item = editableTitle(data)
        preparePerson()
    else if kind = "title" and collectionPage(data)
        m.retry = invalid
        m.item = editableTitle(data)
        prepareContents()
    else if kind = "title" and isGrowing(data)
        ' The plugin calls it a film as well.
        m.retry = invalid
        enterLive(0,data)
    else if kind = "title" and (playable(data) or seriesTitle(data) or not onServer(data))
        m.retry = invalid
        m.item = editableTitle(data)
        m.versions = []
        m.versionIndex = 0
        if type(data.mediaSources) = "roArray" and data.mediaSources.count() > 1
            m.item.sourceId = data.id
            for each source in data.mediaSources
                if source.id <> invalid and not sameSource(source.id, data.id) then m.versions.push(source.id)
            end for
            if m.plugin
                ask("cut", "/everyfin/api/simple/1/start/" + data.id)
                return
            end if
        end if
        finishTitle()
    else if kind = "stream"
        beginVideo(data)
    else
        pageFailed(reply.status)
    end if
end sub

' Whoever is watching has signed in anew since this was asked, which has ended the sign-in from before.
' Something else can live at the old address by now, and refuses everybody.
sub askWhoRefuses()
    m.turn++
    m.top.request = {kind:"refuser", turn:m.turn, index:0, url:m.server + "/System/Info/Public", auth:authorization("")}
end sub

' It may refuse this as well. Only the server itself ends a sign-in, and a page that is there already stays.
sub refuserReply(ok as boolean, data as dynamic)
    if ok and data.id = m.current.serverId
        signedOut()
    else if isPageThere()
        m.parts = invalid
    else
        trouble(m.words.error_signed_out,{finds:true})
    end if
end sub

function isPageThere() as boolean
    if m.pageName = "home" or m.pageName = "video" then return true
    return m.pageName = "title" and not (personPage(m.item) and m.details.parts <> invalid and m.details.missing = invalid)
end function

sub signedOut()
    index = personIndex(m.people, m.current)
    forgetAccount()
    if m.persist and index >= 0
        savePeople({remove:index, expired:true})
    else
        trouble(m.words.error_signed_out)
    end if
end sub

function isOutdated(reply as object) as boolean
    return reply.auth <> invalid and reply.auth <> authorization()
end function

' What a page that is loading waits for was refused, or is of no use any more.
sub askAnew()
    if m.playItem = invalid and m.retry = invalid then m.details = invalid
    tryAgain()
end sub

sub finishTitle()
    if m.versionIndex < m.versions.count()
        ask("version", "/Items/" + m.versions[m.versionIndex] + "?userId=" + m.user)
        return
    end if
    recallTracks(m.item)
    if seriesTitle(m.item) or (not m.autoPlay and m.item.type = "Episode" and m.item.seriesId <> invalid)
        prepareShow()
    else if m.autoPlay
        startFilm(m.playWay = "restart")
    else
        showTitle()
    end if
end sub

' What was to come after a video, and what came before it.
sub forgetQueue()
    m.queue = invalid
    m.film = invalid
    m.opening = invalid
    m.earlier = []
    m.earliest = invalid
    m.playItem = invalid
    m.outage = invalid
    ' With music on there was no video that is over now.
    if m.song = invalid then forgetPast()
end sub

sub returnToTitle()
    m.retry = invalid
    forgetQueue()
    m.autoPlay = false
    ' What was played from a list has no page to go back to.
    if m.item = invalid
        leaveTitle()
        return
    end if
    if m.details <> invalid and m.details.playOnly = true then m.details = invalid
    if (seriesTitle(m.item) or (m.item.type = "Episode" and m.item.seriesId <> invalid)) and (m.details = invalid or m.details.loading <> invalid)
        waiting()
        m.turn++
        prepareShow()
    else if m.details = invalid and (entryList(m.item) or recordPage(m.item) or collectionPage(m.item) or personPage(m.item))
        ' What is in it did not come.
        waiting()
        m.turn++
        if entryList(m.item)
            prepareEntries()
        else if recordPage(m.item)
            prepareRecord()
        else if personPage(m.item)
            preparePerson()
        else
            prepareContents()
        end if
    else
        showTitle()
    end if
end sub
