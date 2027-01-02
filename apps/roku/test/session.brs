' Use the actual event handlers with a mailbox in place of a screen.
sub main()
    m.failed = 0
    m.total = 0
    m.turn = 1
    m.server = "server"
    m.token = "test"
    m.user = "one"
    m.boot = {device:"test",version:"1"}
    m.beat = {control:""}
    m.again = {control:""}
    m.current = {userId:"one",name:"One"}
    m.top = {}
    m.words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    m.words.append({people_save_failed:"save", page_failed:"failed", error_signed_out:"expired"})
    m.look = clientLook()
    m.s = m.look.sizes
    m.c = m.look.palette
    m.t = m.look.styles
    m.icons = m.look.icons
    m.scale = 1
    m.density = "hd"
    m.smooth = false
    m.tileSerial = 0
    m.menuSerial = 0
    m.page = anyNode()
    m.shelves = []
    m.trail = []
    m.launched = true
    m.wishes = trackWishes()
    m.earlier = []
    m.earliest = invalid
    m.seen = CreateObject("roTimespan")
    m.idle = anyNode()
    m.signs = []
    m.likes = {}
    m.unnoted = false
    retryChecks()
    homeChecks()
    discoveryChecks()
    for each kind in ["find","numbers","hints"]
        call = {kind:kind,turn:9}
        for each background in ["timerChange","liveOpen","livePulse","claim","document","find"]
            check(not supersedesSearch({kind:background,turn:8},call),"an old "+background+" cannot cancel a new "+kind)
        end for
        check(supersedesSearch({kind:"find",turn:10},call),"a later search cancels obsolete "+kind)
    end for
    list = {kind:"liveList",timeout:8000}
    check(transferExpired(list,8000) and not transferExpired(list,7999),"a stalled playlist has a deadline on the message port")
    deliveryChecks()
    programmeChecks()
    peopleChecks()
    registryChecks()
    controlChecks()
    identityChecks()
    legacyChecks()
    m.current = {userId:"one",name:"One"}
    searchSessionChecks()
    directEpisodeChecks()
    filteredLibraryChecks()
    focusChecks()
    searchFailureChecks()
    liveChecks()
    liveExitChecks()
    channelKeyChecks()
    recordingChecks()
    songChecks()
    recoveryChecks()
    rowChoiceChecks()
    preferenceChecks()
    planEditChecks()
    livePageChecks()
    liveRowChecks()
    growingCardChecks()
    broadcastChecks()
    programmeRowChecks()
    wayBackChecks()
    wayBackToPlaceChecks()
    entryPageChecks()
    longQueueChecks()
    recordPageChecks()
    recordLeftEarlyChecks()
    listPageChecks()
    listMenuChecks()
    aboutListChecks()
    collectionChecks()
    failedPageChecks()
    favoritePageChecks()
    rowPageChecks()
    songListChecks()
    titleChoiceChecks()
    pinnedChecks()
    suggestedChecks()
    doorChecks()
    debugChecks()
    connectChecks()
    leadChecks()
    entryChecks()
    guestChecks()
    typingChecks()
    resetChecks()
    finsChecks()
    cardMenuChecks()
    personChecks()
    keptListChecks()
    leavingChecks()
    memoryChecks()
    sameVersionChecks()
    afterDeletionChecks()
    cardMendChecks()
    playingChecks()
    introChecks()
    playerMendChecks()
    moreMenuChecks()
    storyPanelChecks()
    wordTimeChecks()
    insightPanelChecks()
    liveMoreChecks()
    unopenedChecks()
    refusalChecks()
    qualityLineChecks()
    captionChecks()
    playbackPageChecks()
    displayPageChecks()
    libraryPageChecks()
    playerThirdChecks()
    menuMendChecks()
    profilePageChecks()
    seasonPageChecks()
    screensaverChecks()
    songOverScreenChecks()
    songMenuChecks()
    songQueueChecks()
    videoQueueChecks()
    stayingChecks()
    colourChecks()
    passingChecks()
    guideSettingChecks()
    cornerPageChecks()
    cornerInLiveChecks()
    personMenuChecks()
    unnotedChecks()
    lostChangeChecks()
    subtitleFileChecks()
    subtitleNumberChecks()
    againChecks()
    againOnTitleChecks()
    othersOnTheirWayChecks()
    withoutSeasonsChecks()
    wishToPlayChecks()
    slowServerChecks()
    menuOverChangeChecks()
    againOnHomeChecks()
    seekChecks()
    againInLiveChecks()
    print m.total; " checks,"; m.failed; " failures"
end sub

sub liveChecks()
    check(channelKey("Lit_9") = "9" and channelKey(".") = "." and channelKey("play") = "", "channel numbers accept a remote digit and a point")
    p = {ticket:3,pending:true,played:true,paused:false,position:17,edge:26,first:0}
    m.tv = {player:p,watch:{now:0,totalMilliseconds:keyTime}}
    m.top.request = {}
    watchReply({kind:"liveOpen",index:3,data:{mediaSources:[{id:"a",liveStreamId:"x",transcodingUrl:"/play"}]}},true)
    check(m.top.request.kind = invalid, "a reply for a channel passed while scrolling cannot start it")
    p.pending = false
    watchReply({kind:"liveOpen",index:2,data:{}},false)
    check(p.ticket = 3 and m.top.request.kind = invalid, "a failed earlier tune cannot stop the new one")
    p.plan = {session:"session",source:"channel",method:"Transcode",liveStreamId:"tuner"}
    p.tuned = {id:"channel"}
    for each first in [true,false]
        liveReport(first)
        body = m.top.request.body
        check(body.playSessionId = "session" and body.liveStreamId = invalid,"the video reports playback without taking the tuner from the conversion")
    end for
    p.video = {position:17,duration:26}
    p.seek = 5
    p.seekAt = 400
    p.last = 0
    p.drawn = 390
    watchTick(399)
    check(p.video.seek = invalid,"another press can move the mark without moving the picture")
    watchTick(400)
    check(p.video.seek = 5 and p.seek = invalid,"the picture follows the mark after the last press")
    p.video.position = 20
    p.bar = {root:{visible:false}}
    p.probing = false
    p.video.seek = -1
    watchTick(2500)
    check(p.video.seek = 5 and p.landing <> invalid,"a refused seek into a growing list is tried again")
    p.video.position = 5
    watchTick(4500)
    check(p.landing = invalid and p.behind = 18,"the strip follows the picture when the seek arrives")
    p.recording = {id:"file",dateCreated:guideIso(10000)}
    p.plan = {session:"only",source:"file",method:"Transcode"}
    p.firstPlay = 0
    p.media = "playlist"
    p.lastList = 4000
    p.complete = false
    m.tv.now = 10300
    p.landing = 7000
    p.paused = true
    goLive()
    check(p.seek = 23 and p.landing = invalid and p.video.control = "resume","Go to live supersedes an earlier jump and resumes")
    watchTick(5000)
    p.video.position = 23
    watchReply({kind:"liveList",index:3,data:{length:150,first:0}},true)
    watchTick(7100)
    check(p.seek = 147 and p.catchUp,"Go to live follows new segments while the first video catches up")
    p.video.position = 147
    watchTick(7500)
    watchTick(9600)
    watchReply({kind:"liveList",index:3,data:{length:300,first:0,finished:true}},true)
    check(p.complete and not p.catchUp and p.edge = 300,"only an end marker turns the growing video into a finished one")
    p.note = {item:p.recording,begun:true}
    liveReport(false)
    check(m.top.request.body.itemId = "file" and m.top.request.body.liveStreamId = invalid,"progress belongs to the recording alone")
    m.tv = invalid
end sub

sub liveExitChecks()
    m.page = anyNode()
    m.look = {durations:{controlsTimeout:1000},advances:m.look.advances}
    m.top = {setFocus:ignoreFocus,request:{}}
    node = {state:"stopped",isSameNode:sameNode,unobserveField:ignoreField}
    p = {video:node,position:0,played:true,ticket:77,attempt:0,changed:0,pending:false,bar:{root:{}}}
    m.tv = {player:p,list:{},watch:{now:100,totalMilliseconds:keyTime}}
    event = {getRoSGNode:eventNode,node:node}
    stationState(event)
    check(m.top.request.kind = "liveLeave" and m.top.request.index = 77 and not p.played,"a stopped picture gives its tuner back and ends its progress")
    m.top.request = {}
    stationState(event)
    check(m.top.request.kind = invalid,"a second stop on the detached picture does nothing")
    m.rows = [{}]
    m.libraries = [{live:true},{id:"films"}]
    for each failed in [false,true]
        m.tv = {tick:{unobserveField:ignoreField},place:2,error:failed}
        liveKey("left")
        check(m.tv = invalid,"the bar works while channels are loading and when they fail")
    end for
    m.tv = {tick:{unobserveField:ignoreField},place:0,origin:"title",cursor:1,lookup:true}
    liveKey("back")
    check(m.tv = invalid and m.pageName = "title","Back leaves an unanswered programme lookup")
    for each ok in [true,false]
        m.tv = {all:[],card:{id:"old"},player:{ticket:88},hold:{},summaries:{},lookup:false,play:true}
        liveReply({kind:"programmeInfo",data:{id:"old",channelId:"one"}},ok)
        check(m.tv.error <> true and m.tv.player.ticket = 88,"a late programme reply cannot replace or cover a newer channel")
    end for
    m.tv = invalid
end sub

sub channelKeyChecks()
    m.look = clientLook()
    m.s = m.look.sizes
    m.c = m.look.palette
    m.words.channel_number_unknown = "unknown"
    stations = [{number:"101",id:"a",name:"A"},{number:"102",id:"b",name:"B"}]
    m.tv = {filter:false,watch:{now:0,totalMilliseconds:keyTime},all:stations,channels:stations,top:0,row:0,now:900,blocks:{},requests:{a:{},b:{}}}
    tv = m.tv
    dial = {root:{},pad:false,text:"",index:0,pick:0,buttons:[],logo:{},parts:{},name:{},number:{}}
    tv.dial = dial
    numberKey("1")
    numberKey("0")
    check(dial.matches.count() = 0 and dial.due = 2000,"10 waits for more digits without offering 101")
    if dial.matches.count() = 0
        numberKey("OK")
        check(tv.dial <> invalid and dial.name.text = "unknown" and tv.row = 0,"confirming a prefix leaves the channel alone")
        tv.watch.now = 1100
        numberKey("1")
        check(dial.text = "1","after reading unknown the next digit starts over")
    end if
    tv.player = {station:stations[0],behind:0}
    tv.side = {y:102,rows:[]}
    for i = 0 to 6
        tv.side.rows.push({root:{},number:{},outer:{},name:{},title:{},back:{},played:{},logo:{}})
    end for
    tv.dial = dial
    dial.matches = [1]
    acceptNumber()
    check(tv.row = 1 and tv.side <> invalid and tv.side.rows[1].outer.visible and tv.player.station.id = "a","typing in the drawer moves the highlight and leaves the picture alone")
    m.tv = invalid
end sub

sub recordingChecks()
    m.tv = {canRecord:true,now:10,words:m.words}
    cell = {id:"news",first:20,last:30}
    requestTimer(cell)
    request = m.top.request
    check(request.kind = "timerDefaults","Record asks Jellyfin for its recording preferences")
    m.tv = invalid
    m.turn++
    delivery = {reports:[]}
    deliver(invalid,delivery,request,200,{programId:"news",prePaddingSeconds:25})
    post = delivery.recording
    check(post <> invalid and post.kind = "timerChange" and post.body.prePaddingSeconds = 25,"leaving before the answer still saves the recording with Jellyfin's choices")
    if post <> invalid
        check(post.url = m.server+"/LiveTv/Timers" and post.turn = request.turn and post.auth = request.auth,"the person who chose Record owns the request")
        delivery.recording = invalid
        deliver(invalid,delivery,request,200,{programId:"different"})
        check(delivery.recording = invalid,"a reply for a different programme cannot create a timer")
        deliver(invalid,delivery,request,503,{programId:"news"})
        check(delivery.recording = invalid,"a failed answer does not create a recording")
        for each kind in ["timerDefaults","timerChange","stationMark","songMark","mark","videoMark","document"]
            check(waitingForChanges({one:{kind:kind}}),"closing waits for "+kind)
        end for
        check(not waitingForChanges({one:{kind:"schedule"}}),"the guide cannot keep the app open")
    end if
end sub

sub ignoreFocus(value as boolean)
end sub

sub retryChecks()
    m.rows = [{kind:"films", column:0, items:[{id:"film", type:"Movie", name:"Film"}]}]
    m.row = 0
    m.pageName = "home"
    openTitle("film", true)
    turn = m.turn
    answer("title", 503)
    onKeyEvent("OK", true)
    check(m.top.request.kind = "title" and m.top.request.url = "server/Items/film?userId=one" and m.turn > turn and m.autoPlay and m.rows.count() = 1, "Try again asks for the selected film and keeps Play and the row")

    answer("title", 503)
    onKeyEvent("back", true)
    check(m.pageName = "home" and m.retry = invalid, "Back from a failed title keeps Home")

    m.item = {id:"film", type:"Movie", name:"Film"}
    m.item.sourceId = "other"
    m.info = deviceFixture()
    m.here = {}
    m.memory = {kept:{}}
    startFilm(true)
    answer("stream", 500)
    check(troubleNames() = "again report","what nobody expected can be told to whoever runs the server")
    answer("intros", 200, {items:[]})
    turn = m.turn
    onKeyEvent("OK", true)
    check(m.top.request.kind = "stream" and m.top.request.body.startTimeTicks = 0 and m.top.request.body.mediaSourceId = "other" and m.turn > turn, "a stream retry keeps the cut and Play from the start")
    answer("stream", 503)
    onKeyEvent("back", true)
    check(m.pageName = "title" and m.retry = invalid, "Back from failed playback keeps the film")

    ' The page about a failure.
    m.playItem = invalid
    m.item = invalid
    m.rows = []
    pageFailed(0)
    check(m.trouble.message = m.words.error_server_unreachable and troubleNames() = "again people","without a server there is nothing to report, but somebody else may be there")
    onKeyEvent("right", true)
    onKeyEvent("right", true)
    check(m.trouble.index = 1 and m.trouble.buttons[1].lit and not m.trouble.buttons[0].lit,"Right goes to the last one")
    onKeyEvent("left", true)
    check(m.trouble.index = 0,"and Left back")
    pageFailed(403)
    check(m.trouble.message = m.words.error_server_forbids and troubleNames() = "again people","a server that does not allow it is no surprise")
    m.rows = [{}]
    pageFailed(500)
    onKeyEvent("right", true)
    onKeyEvent("OK", true)
    check(m.top.request.kind = "software" and m.pageName = "error","a report asks for the server's version first")
    answer("report", 200, {fileName:"log_1"})
    check(m.menu.title = m.words.report_sent,"it says where it is")
    onKeyEvent("back", true)
    check(m.menu = invalid and m.pageName = "error","Back leads to the page again")
    m.rows = []
end sub

function troubleNames() as string
    return keysOf(m.trouble.buttons)
end function

function buttonsSaid() as string
    return keysOf(m.menu.said.buttons)
end function

function keysOf(buttons as object) as string
    names = []
    for each b in buttons
        names.push(b.key)
    end for
    return names.join(" ")
end function

sub homeChecks()
    m.item = invalid
    m.playItem = invalid
    m.rows = []
    m.headings = {films:"Films", next_up:"Next"}
    jellyfinRows(true)
    check(instr(1, m.parts[1].path, "enableTotalRecordCount=false") > 0, "Next up skips the count")
    m.pageName = "loading"
    answer("row", 200, [], 0)
    answer("row", 200, [{id:"film",type:"Movie",name:"Film"}], 2)
    answer("row", 200, [], 3)
    check(m.pageName = "home", "a slow Next up does not hold back Films")
    answer("row", 200, {items:[{id:"next",type:"Episode",name:"Next"}]}, 1)
    check(m.rows.count() = 2 and m.row = 1, "late Next up keeps Films selected")

    m.rows = [{kind:"continue_watching",column:0,items:[{id:"f",type:"Movie",name:"Film"}]}, m.rows[0], m.rows[1]]
    m.row = 2
    syncCard({id:"f",type:"Movie",userData:{played:true,playbackPositionTicks:0}})
    check(m.rows.count() = 2 and m.row = 1, "a finished film leaves Continue watching without losing the row")
    syncCard({id:"next",type:"Episode",userData:{played:true,playbackPositionTicks:0}})
    check(m.rows.count() = 1 and m.row = 0, "a finished episode leaves Next up at once")
    syncCard({id:"film",type:"Movie",userData:{playbackPositionTicks:27},runTimeTicks:90})
    check(resumeAt(m.rows[0].items[0]) = 27 and m.rows[0].items[0].runTimeTicks = 90, "a partly watched cut updates the cached card before the reply")
    m.lastStop = m.turn
    m.top.reply = {kind:"progress",turn:m.lastStop - 1,status:204}
    onReply()
    check(m.lastStop = m.turn, "an old stop cannot refresh Home")
    answer("progress", 204)
    check(m.top.request.kind = "home" and m.lastStop = invalid, "a settled stop refreshes Home")
    fresh = {kind:"films",items:[{id:"other",type:"Movie",name:"Other"}, {id:"film",type:"Movie",name:"Film"}]}
    answer("home", 200, {rows:[{kind:"next_up",items:[{id:"two",type:"Episode",name:"Two"}]},fresh]})
    check(m.row = 1 and m.rows[1].column = 1, "refresh keeps the selected title when a row and a film arrive ahead of it")
    previous = m.turn
    m.turn++
    m.top.reply = {kind:"home",turn:previous,status:200,data:{rows:[]}}
    onReply()
    check(m.rows.count() = 2 and m.row = 1, "a late refresh cannot replace the rows of another page")
    m.lastStop = m.turn
    signedIn({server:"server", userId:"two", token:"test"})
    turn = m.turn
    m.top.reply = {kind:"progress",turn:turn - 1,status:204}
    onReply()
    check(m.turn = turn and not m.refresh and m.rows.count() = 0, "another person's stop cannot refresh this Home")
    m.words.nothing_to_play = "empty"
    answer("home", 200, {rows:[]})
    check(m.pageName = "loading" and m.awaitingLibraries and m.wishes.askedFor = m.sync.serial, "an empty Home waits for the list of libraries on older servers, and the person is known all the same")
    answer("views", 503)
    check(m.pageName = "error", "an empty Home offers a retry when the libraries fail too")
end sub

sub deliveryChecks()
    finalReport = {kind:"progress", path:"/Stopped", url:"server/Stopped", body:{positionTicks:4}}
    clock = {}
    clock.totalMilliseconds = function()
        return 0
    end function
    delivery = {reports:[], sending:false, clock:clock}
    rememberPlayback(delivery, finalReport)
    call = nextReport(delivery, 0)
    deliver(m.top, delivery, call, 503, invalid)
    check(not mayLeave(delivery, 100), "a failed stop is still owed")
    rememberPlayback(delivery, {kind:"progress",path:"",url:"server",body:{}})
    check(nextReport(delivery, 100) = invalid and nextReport(delivery, 500).body.positionTicks = 4, "retry waits and keeps the position ahead of the next play")
    check(not reportSettled(delivery, -1, 500) and nextReport(delivery, 900).path = "/Stopped", "a transport error gets a second retry")
    check(reportSettled(delivery, 503, 1000) and nextReport(delivery, 1000).path = "", "retries end and the new film starts")
    check(reportSettled(delivery, 204, 1050) and mayLeave(delivery, 1050), "no reports left after success")
    rememberPlayback(delivery, {kind:"progress",path:"/Stopped"})
    nextReport(delivery, 1100)
    check(reportSettled(delivery, 403, 1150) and mayLeave(delivery, 1150), "a rejected stop is not retried")
    rememberPlayback(delivery, {kind:"progress",path:"/Stopped"})
    nextReport(delivery, 1200)
    check(not reportSettled(delivery, 429, 1200) and mayLeave(delivery, 2200), "the exit deadline still holds during backoff")
    nextReport(delivery, 1400)
    check(reportSettled(delivery, 204, 1500) and mayLeave(delivery, 1500), "a stop that succeeds on retry is sent no more")
end sub

sub programmeChecks()
    for each programme in [{type:"Program"}, {type:"Program", startDate:"2026-12-30T09:00:00Z"}, {type:"Program", endDate:"2026-12-30T10:00:00Z"}]
        check(elapsedShare(programme) = 0 and airing(programme) = "", "missing programme times have no progress")
    end for
    check(airing({startDate:"2026-12-30T09:00:00Z", endDate:"2026-12-30T10:00:00Z"}) <> "", "a complete programme still shows its times")
end sub

sub peopleChecks()
    ' A real Roku finds the keys of parsed JSON only as they are written.
    known = [parseJson("{""server"":""here"",""userid"":""a"",""serverid"":""one"",""servername"":""Home""}")]
    again = identityFor(known,{server:"here",userId:"a"})
    check(again.serverId = "one" and again.serverName = "Home","signing in again keeps what is known about the server")
    film = parseJson("{""Id"":""f"",""Name"":""Film"",""Type"":""Movie"",""People"":[{""Name"":""Ada""},{""Role"":""Nobody""}],""Genres"":[""Drama"",3]}")
    check(acceptAnswer("title",film) and film.people.count() = 1 and film.genres.count() = 1,"a broken entry in an answer from Jellyfin is left out")
    m.current = invalid
    m.persist = true
    m.people = []
    m.token = ""
    m.pageName = "loading"
    answer("signIn", 200, {accessToken:"test", user:{id:"one", name:"Viewer"}})
    check(m.people.count() = 0 and m.top.request.kind = "remember", "a sign-in waits for a successful write")
    answer("remember", 500)
    check(m.pageName = "error" and m.people.count() = 0, "an unsuccessful save leaves the previous people in place")
    onKeyEvent("OK", true)
    check(m.top.request.kind = "remember", "Try again repeats the save")
    answer("remember", 204)
    check(m.people.count() = 1 and m.top.request.kind = "home", "a confirmed sign-in opens Home")
    m.pageName = "remove"
    m.person = 0
    m.selected = 1
    peopleKey("OK")
    answer("remember", 500)
    check(m.people.count() = 1 and m.current <> invalid and m.pageName = "error", "a failed removal keeps the person and the sign-in")
    m.change = invalid
    answer("home", 401)
    check(m.token = "" and m.people.count() = 1 and m.top.request.kind = "remember", "an expired account stops immediately and waits for removal")
    answer("remember", 500)
    check(m.people.count() = 1 and m.pageName = "error", "a failed save of an expired account is visible")
    onKeyEvent("OK", true)
    answer("remember", 204)
    check(m.people.count() = 0 and m.change = invalid, "a retried save removes only the expired person")
end sub

sub answer(kind as string, status as integer, data = invalid as dynamic, index = 0 as integer)
    m.top.reply = {kind:kind, turn:m.turn, status:status, data:data, index:index}
    onReply()
end sub

sub drawHome(initial = false as boolean)
    if m.homes = invalid then m.homes = 0
    m.homes++
    m.pageName = "home"
end sub

sub refreshHome()
end sub

sub check(value as boolean, description as string)
    if not value
        print "FAIL "; description
        m.failed++
    end if
    m.total++
end sub

sub registryChecks()
    registry = {saved:"", legacy:true, writable:false, commits:false, suggested:""}
    registry.read = function(key)
        if key = "people" then return m.saved
        if key = "suggested" then return m.suggested
        if m.legacy then return "old"
        return ""
    end function
    registry.write = function(key, value)
        if m.suggested <> "" and m.isFull = true then return false
        if key = "people" and m.writable then m.saved = value
        if key = "account" and m.writable then m.legacy = true
        return m.writable
    end function
    registry.flush = function()
        return m.commits
    end function
    registry.delete = function(key)
        if key = "account" then m.legacy = false
        if key = "people" then m.saved = ""
        if key = "suggested" then m.suggested = ""
        return true
    end function
    check(not storePeople(registry, []) and registry.legacy, "a full registry keeps the original account")
    registry.writable = true
    check(not storePeople(registry, []) and registry.legacy and registry.saved = "", "a failed flush leaves the legacy account readable")
    registry.saved = "previous"
    check(not storePeople(registry, []) and registry.saved = "previous", "a failed flush restores the last list")
    registry.commits = true
    check(storePeople(registry, []) and not registry.legacy and registry.saved = "[]", "the new list takes over only once stored")
    registry.suggested = formatJson({user:"a"})
    check(storePeople(registry, [{userId:"a"}]) and registry.suggested <> "", "suggestions stay with the one they are for")
    registry.isFull = true
    check(storePeople(registry, [{userId:"a"},{userId:"b"}]) and registry.suggested = "", "and make room for people")
    registry.isFull = false
    registry.suggested = formatJson({user:"a"})
    check(storePeople(registry, [{userId:"b"}]) and registry.suggested = "", "nothing of somebody stays who is gone")
end sub

function keyTime() as integer
    return m.now
end function

sub controlChecks()
    m.pageName = "video"
    m.icons = clientLook().icons
    m.video = {}
    line = seekLine(100, true, [])
    watch = {now:100,totalMilliseconds:keyTime}
    bar = {watch:watch,line:line,root:{visible:true},sign:{},tick:{},timeout:{},index:-1,paused:true,offers:newOffers()}
    m.controls = bar
    m.position = 41
    moveMark(line, m.position, -1, 0)
    line.length = 0
    videoKey("back",true)
    check(line.place = invalid and m.video.seek = invalid and bar.root.visible, "Back cancels a pending jump without hiding the line")
    videoKey("left",true)
    check(line.place = invalid and bar.ignore = -1, "repeats after Back are ignored")
    watch.now = 650
    videoKey("left",true)
    check(bar.ignore = invalid, "a missing release after Back cannot disable that arrow forever")
    videoKey("left",false)
    line.length = 100
    moveMark(line, m.position, 1, 200)
    watch.now = 235
    line.length = 0
    videoKey("OK",true)
    check(m.video.seek = 71 and line.place = invalid and bar.jump = 71, "OK commits exactly one jump while the arrow is still held")
    videoKey("right",false)
    videoKey("back",true)
    check(not bar.root.visible and bar.ignore = invalid, "Back hides the controls before leaving playback")
    check(not videoKey("options",true) and not videoKey("volumeup",true), "the star and volume keys stay with Roku")
    m.menu = {}
    check(not videoKey("options",true) and not videoKey("volumeup",true), "Roku still receives its own keys while a track panel is open")
    m.menu = invalid
    bar.root.visible = true
    m.playing = true
    bar.wanted = false
    stateChanged("paused")
    check(m.video.control = "resume", "Play during a jump is honoured even when the video lands paused")
    stateChanged("playing")
    check(bar.wanted = invalid, "the player stops asking once playback resumes")
    m.plan = {source:"episode",file:{},shown:-1}
    m.scale = 1
    m.s = clientLook().sizes
    m.s.playerPreview = 250
    m.playItem = {id:"episode",type:"Episode",userData:{}}
    bar.row = anyNode()
    bar.y = 600
    bar.layers = []
    bar.dot = {}
    info = {Width:320,Height:180,TileWidth:4,TileHeight:3,ThumbnailCount:17,Interval:5000}
    playerReply("timeline",{data:{Id:"episode",Chapters:[{StartPositionTicks:90000000}],Trickplay:{episode:{"320":info}}}},true)
    check(bar.sheet <> invalid and bar.line.edges.count() = 1, "a play from the season gains preview pictures and chapters after the stream starts")
end sub

sub identityChecks()
    m.words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    person = {userId:"a",name:"Viewer",server:"one",serverId:"stable",salt:"first",pin:pinMark("first","4186")}
    person.pad = true
    person.searches = ["film"]
    fresh = identityFor([person],{userId:"a",server:"other",serverId:"stable"})
    check(fresh.pad = true and fresh.searches[0] = "film", "signing back into the same server keeps the keyboard and earlier searches")
    check(fresh.pin = person.pin and fresh.salt = person.salt, "the same server at a second address still asks for the PIN")
    check(personIndex([person],{userId:"a",server:"other",serverId:"different"}) = -1, "another server is a different person")
    check(pinMark(person.salt,"4187") <> person.pin and pinMark("second","4186") <> person.pin, "a PIN is checked with its own salt")
    check(moveDigit(6,"down") = 9 and moveDigit(7,"down") = 10 and moveDigit(8,"down") = 10 and moveDigit(10,"up") = 7 and moveDigit(9,"up") = 6, "below the nine digits are the zero and a wide key")
    check(moveDigit(9,"right") = 10 and moveDigit(10,"right") = 10 and moveDigit(10,"left") = 9 and moveDigit(9,"left") = 9 and moveDigit(10,"down") = 10, "and nothing beside them")
    check(digitsAfter("12","OK",8) = "129" and digitsAfter("12","OK",9) = "120" and digitsAfter("12","OK",10) = "1" and digitsAfter("","backspace",0) = "" and digitsAfter("1","Lit_7",0) = "17" and digitsAfter("1","up",0) = invalid and digitsAfter("1","Lit_x",0) = invalid, "every key types or takes away")
    check(manageActions(person,m.words).count() = 3 and manageActions({},m.words).count() = 2, "only a locked person can remove a PIN")
    m.people = [person]
    m.persist = true
    m.current = invalid
    m.guard = {person:person,action:"clear"}
    allowPerson()
    check(m.people[0].pin <> invalid and m.top.request.people[0].pin = invalid, "a change to a PIN waits until the list is saved")
    answer("remember",500)
    check(m.people[0].pin = person.pin and m.pageName = "error", "a failed write leaves the existing PIN in force")
    m.change = invalid
    m.door = {username:"Viewer",proof:false,people:[],code:"",index:0}
    m.server = "one"
    m.token = ""
    submitLogin("temporary")
    check(m.door.proof and m.top.request.body = invalid and m.top.request.kind = invalid, "the sign-in request leaves no password in the scene while waiting for the server")
    answer("signIn",200,{user:{name:"Viewer",id:"a"},accessToken:"new"})
    check(m.change.account.pin = person.pin and m.change.account.token = "new", "a password sign-in refreshes the session and keeps the PIN")
    m.change = invalid
    m.door = {username:"Viewer",proof:true,people:[],code:"",index:0}
    submitLogin("")
    check(not m.door.proof, "a blank password cannot stand in for a PIN")
    m.door = {username:"Viewer",code:"",people:[],index:0}
    submitLogin("temporary")
    m.turn++
    m.top.reply = {kind:"signIn",turn:m.turn-1,status:401}
    onReply()
    check(m.top.request.body = invalid, "cancelling a sign-in with Quick Connect off leaves no password for a late failure")
    m.door.numbers = [{open:true,secret:"sample"}]
    old = m.turn
    m.turn++
    m.top.reply = {kind:"poll",turn:old,status:200,data:{authenticated:true}}
    onReply()
    check(m.door.numbers[0].open, "a late Quick Connect reply cannot replace a password sign-in")
end sub

sub searchSessionChecks()
    m.pageName = "search"
    m.server = "test"
    m.user = "one"
    m.token = "fake"
    m.find = {term:"wa",mask:"ll",loaded:false,scope:invalid,selected:0,history:[],focus:"keys",rows:[]}
    startSearch()
    check(m.top.request.index = 2 and m.top.request.tag = "wa", "only the first three kinds are asked for at once, with the term for URL escaping")
    count = m.find.waiting
    m.top.reply = {kind:"find",turn:m.turn-1,index:0,status:200,data:{items:[]}}
    onReply()
    check(m.find.waiting = count, "an answer for earlier letters cannot take a slot from a new search")
    answer("find",200,{items:[]},1)
    check(m.top.request.index = 3 and m.find.waiting = count-1, "the next kind starts as soon as a request finishes")
    answer("find",200,{items:[]},1)
    check(m.find.waiting = count-1, "the same answer cannot finish another row")
    m.find = {term:"9",mask:"d",scope:invalid}
    startSearch()
    check(m.top.request.kind = "numbers" and m.top.request.dial.term = "9", "a pad digit asks for a page to match on the network thread")
    answer("numbers",200,{items:[],more:true})
    check(m.top.request.index = 150, "a later page can name the title without keeping the first page")
end sub

sub searchFailureChecks()
    m.pageName = "search"
    m.find = {term:"94",mask:"dd",focus:"words",choice:1,choices:["wing","white"],failed:true,history:[],loaded:false,started:true,rows:[],waiting:2}
    f = m.find
    before = m.turn
    enterResults()
    check(f.choice = 1 and f.choices.count() = 2 and f.waiting = 2 and f.enter,"a partial failure keeps the last word usable while other rows load")
    f.loaded = true
    f.failed = true
    f.waiting = 0
    f.status = 503
    enterResults()
    check(m.turn = before and f.focus = "failure","a search that failed says why, with the light on its button")
    m.keyboardView = {top:0,stack:anyNode(),note:anyNode(),shelves:[]}
    f.library = {id:"l",name:"Library"}
    searchKey("left")
    check(f.focus = "keys" and m.keyboardView.said.message = m.words.error_server_unreachable,"Left leads back to the letters")
    enterResults()
    searchKey("OK")
    check(m.keyboardView.said = invalid and m.turn > before and f.focus = "keys" and f.choices.count() = 0,"retry leaves the word strip and ignores answers from the failed search")
    m.top.reply = {turn:before,kind:"find",index:0,status:200,data:{items:[]}}
    onReply()
    check(f.parts.count() = 0 and f.waiting = 0,"a late answer cannot fill a row during a new number search")
end sub

sub legacyChecks()
    legacy = {server:"first",userId:"a",name:"Viewer",token:"original"}
    m.people = [legacy]
    m.server = "second"
    m.persist = true
    m.door = {proof:true}
    answer("signIn",200,{serverId:"stable",user:{id:"a",name:"Viewer"},accessToken:"replacement"})
    check(m.top.request.kind = "pinIdentity" and m.top.request.url = "first/Users/Me","an unlocked legacy face is checked before another address is saved")
    if m.top.request.kind = "pinIdentity" then answer("pinIdentity",200,{id:"a",serverId:"stable"})
    check(m.change.people.count() = 1 and m.change.people[0].token = "replacement","unlocking at another address leaves one face before a PIN is set")
    second = {server:"second",serverId:"stable",userId:"a",token:"replacement",name:"Viewer"}
    m.people = [legacy,second]
    m.guard = {person:legacy,action:"save",mark:"lock",salt:"salt"}
    allowPerson()
    if m.top.request.kind = "pinIdentity" then answer("pinIdentity",200,{id:"a",serverId:"stable"})
    check(m.change.people.count() = 1 and m.change.people[0].pin = "lock","setting a PIN leaves no unlocked duplicate at another address")
    check(identityFor([second,m.change.people[0]],{serverId:"stable",server:"third",userId:"a"}).pin = "lock","a locked record wins even when an unlocked alias comes first")
    m.change = invalid
    old = {userId:"a",server:"old",token:"oldSession",name:"Viewer"}
    m.people = [old]
    m.current = invalid
    m.change = invalid
    m.persist = true
    m.guard = {person:old,action:"save",mark:"mark",salt:"salt"}
    allowPerson()
    check(m.top.request.kind = "pinIdentity" and m.top.request.url = "old/Users/Me", "a PIN on an old sign-in first checks that person's server")
    if m.top.request.kind = "pinIdentity"
        answer("pinIdentity",200,{id:"other",serverId:"stable"})
        check(m.pageName = "error" and old.pin = invalid and old.serverId = invalid, "a different viewer cannot confirm the saved account")
        onKeyEvent("OK",true)
        answer("pinIdentity",200,{id:"a"})
        check(m.pageName = "error" and old.pin = invalid, "a missing server identity leaves the previous list intact")
        onKeyEvent("OK",true)
        answer("pinIdentity",200,{id:"a",serverId:"stable"})
        check(m.top.request.kind = "remember" and m.top.request.people[0].serverId = "stable" and old.pin = invalid, "the PIN and server identity are saved together")
    end if
    saved = m.top.request.people
    alias = identityFor(saved,{server:"new",serverId:"stable",userId:"a"})
    check(alias.pin = "mark" and alias.salt = "salt", "a second address of the same server still needs the PIN set after an upgrade")
    m.change = invalid
    m.people = [{server:"old",userId:"a",pin:"mark",salt:"salt",token:"saved"}]
    m.server = "other"
    m.door = {proof:true}
    answer("signIn",200,{serverId:"stable",user:{id:"a",name:"Viewer"},accessToken:"fresh"})
    check(m.top.request.kind = "pinIdentity" and m.top.request.url = "old/Users/Me", "even a previously locked legacy record gets checked at the saved address")
    answer("pinIdentity",200,{id:"a",serverId:"stable"})
    check(m.change.people.count() = 1 and m.change.account.pin = "mark", "after verification a sign-in replaces the legacy record without dropping its PIN")
    m.change = invalid
end sub

sub discoveryChecks()
    m.libraries = []
    m.pageName = "loading"
    m.headings = {films:"Films"}
    films = {kind:"films",items:[{id:"film",name:"Film",type:"Movie"}]}
    answer("home",200,{rows:[films]})
    first = m.turn
    openTitle("film",false)
    m.top.reply = {kind:"views",turn:first,status:200,data:{items:[{id:"a",name:"Films",collectionType:"movies"}]}}
    onReply()
    check(m.libraries.count() = 1 and m.pageName = "loading", "opening a title early still leaves libraries for the return to Home")
    m.libraries = []
    answer("home",200,{rows:[films]})
    m.turn++
    answer("home",200,{rows:[]})
    check(m.pageName = "loading" and m.awaitingLibraries, "an empty refresh hides the old cards until libraries arrive")
    if m.pageName = "loading"
        onKeyEvent("OK",true)
        check(m.top.request.kind = "views", "OK while waiting for libraries cannot select a vanished card")
    end if
    old = m.turn
    signedIn({server:"other",userId:"next",token:"fake"})
    m.top.reply = {kind:"views",turn:old,status:200,data:{items:[{id:"a",name:"Films",collectionType:"movies"}]}}
    onReply()
    check(m.libraries.count() = 0 and m.pageName = "loading", "pending libraries cannot cross a change of person")
end sub

sub directEpisodeChecks()
    first = {id:"a",type:"Episode",name:"One"}
    second = {id:"b",type:"Episode",name:"Two"}
    for each kind in ["Series","Season"]
        m.item = {id:"show",type:kind,name:"Show"}
        m.pageName = "title"
        row = titleRow("episodes_in_season","Episodes","wide",[first,second])
        m.details = {episodes:row,rows:[row]}
        openRelated(first,true)
        check(m.autoPlay, "Play from " + kind + " opens the stream at once")
    end for
    m.trail = []
    m.item = {id:"film",type:"Movie",name:"Film"}
    returnToTitle()
    check(m.details.episodes = invalid, "a directly played title cannot reuse a temporary episode row as its page")
end sub

sub filteredLibraryChecks()
    m.find = invalid
    m.rows = []
    for each origin in ["mark","videoMark","songMark","stationMark"]
        m.grid = {heart:true,pages:{},index:0,size:7}
        ask(origin,"/item",invalid,0,markRequest({id:"a"},"favorite"))
        check(pageWindow(m.grid).count() = 0 and librarySettled(m.grid,origin,m.turn),"the heart waits for the "+origin+" change after Back")
    end for
    for each kind in ["favorite","watched","playback"]
        films = {id:"films",name:"Films",collection:"movies"}
        g = libraryList(films,librarySections(films,m.words),{})
        g.columns = 1
        g.size = 3
        m.grid = g
        if kind = "favorite" then useSection(g,2) else g.left.choices = {status:["IsUnplayed"]}
        g.total = 5
        g.index = 3
        g.pages["0"] = {items:[]}
        item = {id:"d",type:"Movie",name:"D",userData:{isFavorite:true,played:false}}
        g.pages["1"] = {items:[item,{id:"e",type:"Movie",name:"E"}]}
        if kind = "playback"
            m.lastStop = m.turn
            syncCard(item)
        else
            ask("mark","/item",invalid,0,markRequest(item,kind))
        end if
        check(g.pages.count() = 0 and g.total = invalid and g.index = 3, kind + " drops every offset in the filtered library and keeps the selected position")
        check(pageWindow(g).count() = 0, "the changed library waits for " + kind + " before fetching fresh pages")
        earlier = m.turn
        m.turn++
        m.pageName = "title"
        reply = "mark"
        if kind = "playback" then reply = "progress"
        m.top.reply = {kind:reply,turn:earlier,status:204}
        onReply()
        check(pageWindow(g)[0] = 3, "even after Back the settled " + kind + " fetches the page starting at the old position")
    end for
    m.grid = invalid
end sub

sub focusChecks()
    m.video = {}
    m.video.setFocus = sub(active)
        m.focused = active
    end sub
    m.position = 17
    startVideo()
    check(m.video.focused = true and m.video.control = "play" and m.video.seek = 17, "the Video node owns focus for Roku Options during playback")
end sub

function eventNode() as object
    return m.node
end function

function sameNode(node as object) as boolean
    return true
end function

sub ignoreField(field as string)
end sub

sub removeSound(node as object)
end sub

sub songChecks()
    m.song = {item:{id:"b"},lines:[]}
    m.trackSerial = 2
    answer = {kind:"lyrics",index:1,data:{lyrics:[{text:"Verse",start:10000000}]}}
    songReply(answer,true)
    check(m.song.lines.count() = 0,"late words do not replace the new song")
    answer.index = 2
    songReply(answer,true)
    check(m.song.lines.count() = 1 and m.song.lines[0].at = 1,"the playing song gets its own words")
    for each reason in ["finished","replacement","person","video","exit"]
        node = {state:"playing",position:0,isSameNode:sameNode,unobserveField:ignoreField}
        event = {getRoSGNode:eventNode,node:node}
        m.top = {removeChild:removeSound,request:{}}
        m.menu = invalid
        m.song = {item:{id:"song"},node:node,server:"original",auth:"owner",plan:{session:"session",source:"song",method:"Transcode"}}
        m.server = "another"
        songState(event)
        first = m.top.request
        check(first.path = "" and first.auth = "owner" and first.url = "original/Sessions/Playing","a song has an owner before "+reason)
        if first.path = invalid then continue for
        d = {reports:[]}
        rememberPlayback(d,first)
        m.top.request = {}
        songState(event)
        check(m.top.request.kind = invalid,"playing twice sends only one start")
        m.song.offset = 5
        node.position = 2
        songPosition(event)
        check(m.top.request.path = "/Progress" and m.top.request.body.positionTicks = positionTicks(7),"a song reports its position")
        node.state = "paused"
        songState(event)
        check(m.top.request.body.isPaused,"a song reports pause")
        node.state = "playing"
        songState(event)
        check(not m.top.request.body.isPaused,"a song reports carrying on")
        m.song.offset = 0
        node.position = 8
        songPosition(event)
        rememberPlayback(d,m.top.request)
        if reason = "exit"
            closePlayback(d)
        else
            if reason = "finished"
                node.state = "finished"
                node.position = 0
                songPosition(event)
                songState(event)
            else if reason = "person"
                forgetAccount()
            else
                stopSong()
            end if
            rememberPlayback(d,m.top.request)
            m.top.request = {}
            stopSong()
            check(m.top.request.kind = invalid,"a song can be stopped only once")
            closePlayback(d)
        end if
        check(d.reports.count() = 2 and d.reports[1].path = "/Stopped" and d.reports[1].body.itemId = "song" and d.reports[1].auth = "owner" and d.reports[1].body.positionTicks = positionTicks(8),"one final report for the old person on "+reason)
    end for
end sub

sub newPage(name as string)
    m.pageName = name
    if m.drawnPages = invalid then m.drawnPages = 0
    m.drawnPages++
    m.corner = invalid
    m.detailsView = invalid
    if m.menu <> invalid and m.menu.ofSong <> true then m.menu = invalid
end sub

function centred(words as string,y as integer,style as object) as object
    return {}
end function

function button(words as string,x as float,y as float) as object
    return {}
end function

sub selectButton(index as integer)
    m.selected = index
end sub

function cutOut(parent as object,x as float,y as float,w as float,h as float,shape as string) as object
    return anyNode()
end function

sub cutAs(frame as object,w as float,h as float,shape as string)
end sub

function picture(parent as object,x as float,y as float,w as float,h as float,path = "" as string) as object
    node = anyNode()
    node.width = w
    node.height = h
    return node
end function

function raisedBox(parent as object,x as float,y as float,w as float,h as float,tone = "" as string,radius = -1 as float) as object
    return anyNode()
end function

function panel(parent as object,x as float,y as float,w as float,h as float) as object
    return anyNode()
end function

function anyNode() as object
    return {setFocus:ignoreFocus,createChild:childNode,getChildCount:noChildren,subtype:plainKind,setHttpAgent:ignoreFields,unobserveField:ignoreField,position:0,removeChild:removeSound,appendChild:removeSound,insertChild:putChild,addFields:ignoreFields,observeField:ignoreFields2,visible:true,translation:[0,0],getParent:anyNode,boundingRect:noBounds}
end function

function noBounds() as object
    return {width:0}
end function

function noChildren() as integer
    return 0
end function

function plainKind() as string
    return "Group"
end function

function childNode(kind as string) as object
    return anyNode()
end function

sub ignoreFields(fields as object)
end sub

sub putChild(child as object,index as integer)
end sub

sub ignoreFields2(field as string,handler as string)
end sub

function place(parent as object,kind as string,x as float,y as float) as object
    return anyNode()
end function

function motion(name as string) as dynamic
    if m.smooth <> true then return invalid
    return {animation:anyNode(),slide:{}}
end function

sub glide(node as object,effect as dynamic,dx as float,dy as float)
end sub

sub backdropFades()
end sub

function capsule(parent as object,x as float,y as float,width as float,height as float,radius as float,tone as string) as object
    return {group:anyNode(),middle:{},first:{},last:{}}
end function

function storyLabels(parent as object,width as integer,count as integer) as object
    return []
end function

sub putStory(labels as object,lines as object,y as integer)
end sub

function drawParagraphs(parent as object,paragraphs as object,x as float,y as float,width as integer,style = invalid as dynamic,color = invalid as dynamic) as float
    m.paragraphs = paragraphs
    return 0
end function

sub loadPicture(poster as object,path as string,transparent = false as boolean)
end sub

function actionButton(parent as object,action as object,x as integer,y as integer,quiet = false as boolean) as object
    return {key:action.key,label:action.label,width:50,caption:{},glyph:{},first:{},middle:{},last:{},background:{}}
end function

sub paintCapsule(action as object,tone as string)
end sub

function newShelf(parent as object,index as integer) as object
    return {area:{},tiles:[]}
end function

sub along(row as object, previous as integer, shelf = invalid as dynamic)
end sub

sub layoutShelf(shelf as object,row as object,index as integer,y as integer,active as boolean)
    shelf.row = index
    shelf.active = active
    shelf.isBehind = m.menu <> invalid
end sub

sub drawSubtitles(parent as object, said as object, look as object, room as object)
    m.drawn = {main:plainWords(said.main),top:plainWords(said.top),room:room,said:said}
end sub

sub write(node as object, words as string)
    node.text = words
end sub

function label(parent as object,words as string,x as float,y as float,w as float,style as object,lines = 1 as integer) as object
    node = anyNode()
    node.text = words
    m.written = words
    node.width = w
    node.translation = [x,y]
    node.visible = true
    return node
end function

sub highlight(action as object,selected as boolean)
end sub

sub recoveryChecks()
    m.persist = true
    look = clientLook()
    m.s = look.sizes
    m.t = look.styles
    m.c = look.palette
    m.icons = look.icons
    m.page = anyNode()
    m.density = "hd"
    m.words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    legacy = {server:"gone",userId:"me",name:"Viewer",token:"expired"}
    good = {server:"here",userId:"me",serverId:"known",name:"Viewer",pin:"lock",salt:"salt"}
    m.people = [legacy,good]
    m.person = 0
    m.top = {}
    m.change = invalid
    choosePerson("remove")
    check(m.pageName = "remove" and m.change = invalid and m.top.request = invalid,"removing the expired face does not contact either server")
    if m.pageName = "remove"
        peopleKey("right")
        peopleKey("OK")
        check(m.top.request.kind = "remember" and m.top.request.people.count() = 1 and m.top.request.people[0].pin = "lock","removing one face leaves the other face and its PIN untouched")
    end if
    m.change = invalid
    m.person = 1
    m.top = {}
    choosePerson("remove")
    check(m.pageName = "pin" and m.guard.stage = "verify" and m.top.request = invalid,"even offline the locked face asks for its own PIN before removal")
    m.guard = invalid
    choosePerson("watch")
    check(m.top.request.kind = "pinIdentity","watching through another address still checks for a lock")
    m.change = invalid
end sub

sub rowChoiceChecks()
    m.current = {userId:"a"}
    m.page = anyNode()
    m.user = "a"
    m.sync = {serial:77}
    for each value in ["smalllibrarytiles","librarybuttons","activerecordings","future","none"]
        m.top = {}
        m.options = {page:"rows",trail:[{}],failed:false,sections:{id:"display",customPrefs:{homesection0:value}}}
        row = settingsRows(m.options,{},m.words)[0]
        m.menu = {setting:row,choices:row.choices,index:0,root:{}}
        settingsKey("OK")
        check((m.top.request <> invalid) = (value <> "none"),"choosing Nothing clears "+value+" only when it is different")
    end for
end sub

function configurationFixture() as object
    config = parseJson("{""HidePlayedInLatest"":true,""SubtitleMode"":""Always""}")
    config.append({groupedFolders:["g"],latestItemsExcludes:["x"],myMediaExcludes:[],orderedViews:["x"],
        playDefaultAudioTrack:true,displayMissingEpisodes:false,displayCollectionsView:false,enableLocalPassword:false,
        rememberAudioSelections:true,rememberSubtitleSelections:false,enableNextEpisodeAutoPlay:true,extra:"future"})
    return {id:"a",serverId:"srv",configuration:config}
end function

function preferencesFixture(client as string) as object
    return {id:"display",client:client,sortBy:"SortName",sortOrder:"Ascending",scrollDirection:"Horizontal",
        primaryImageWidth:200,primaryImageHeight:300,rememberIndexing:true,rememberSorting:false,showBackdrop:true,
        showSidebar:false,customPrefs:{other:"unchanged",empty:invalid}}
end function

sub preferenceChecks()
    m.persist = false
    m.pageName = "home"
    m.time = invalid
    m.user = "a"
    m.server = "here"
    m.sync = {serial:77}
    m.current = {userId:"a",serverId:"srv"}
    m.rows = []
    m.top = {}
    readChoices()
    data = preferencesFixture("everyfin")
    data.customPrefs.settings = formatJson({clock:["hours12",1830000000000&],other:["keep",1]})
    m.top.reply = {index:76,kind:"choices",status:200,data:data}
    onReply()
    check(setting(m.current,"clock") = "automatic","the previous person's clock never reaches this Home")
    m.top.reply.index = 77
    onReply()
    check(setting(m.current,"clock") = "hours12","this person's newer clock reaches the TV")
    saveChoice("clock","hours24")
    d = {documents:[parseJson(formatJson(m.top.request))]}
    request = nextDocument(d)
    check(request.body = invalid and request.url = "here/DisplayPreferences/settings?client=everyfin&userId=a","a clock change first reads the other settings")
    saveChoice("backdrops","off")
    d.documents.push(m.top.request)
    check(nextDocument(d) = invalid,"no second read overtakes a clock change")
    result = documentAnswer(d,200,data)
    request = nextDocument(d)
    synced = parseJson(request.body.customPrefs.settings)
    check(synced.clock[0] = "hours24" and synced.other[0] = "keep" and synced.backdrops = invalid,"the first write keeps other clients' choices")
    check(nextDocument(d) = invalid,"the second read waits during the write too")
    result = documentAnswer(d,204,invalid)
    choicesReply(result,true)
    request = nextDocument(d)
    check(request.body = invalid and setting(m.current,"backdrops") = "off","the next edit refreshes other devices' changes without losing a newer local choice")
    result = documentAnswer(d,503,invalid)
    choicesReply(result,false)
    check(d.documents.count() = 0 and setting(m.current,"backdrops") = "off","a failed sync leaves local settings in force")
    for each key in configurationFixture().configuration
        if key = "extra" then continue for
        partial = configurationFixture()
        partial.configuration.delete(key)
        check(not acceptAnswer("configuration",partial),"no replacement configuration without "+key)
    end for
    for each key in preferencesFixture("emby")
        partial = preferencesFixture("emby")
        partial.delete(key)
        check(not acceptAnswer("sections",partial),"no replacement display preferences without "+key)
    end for
    configurationChecks()
    sectionChecks()
end sub

sub configurationChecks()
    m.options = {page:"home",name:"Home",index:0,trail:[{}],configuration:{hidePlayedInLatest:true,subtitleMode:"Smart"}}
    saveOption({field:"HidePlayedInLatest",turns:true},"off")
    check(m.top.request.body = invalid,"a save reads the current server document before posting an edit")
    d = {documents:[m.top.request]}
    first = nextDocument(d)
    check(first.url = "here/Users/Me" and first.body = invalid,"the fresh read belongs to the signed-in person")
    fresh = configurationFixture()
    size = fresh.configuration.count()
    deliver(m.top,d,first,200,fresh)
    posted = nextDocument(d)
    body = posted.body
    check(posted.url = "here/Users/Configuration?userId=a" and body.count() = size and not body.hidePlayedInLatest,"only one copy of the changed field goes to Jellyfin")
    check(body.subtitleMode = "Always" and body.groupedFolders[0] = "g" and body.extra = "future","other devices' changes since opening the page survive")
    check(m.options.configuration.hidePlayedInLatest,"no confirmation means the old choice is still visible")
    m.turn++
    m.options.page = "subtitles"
    saveOption({field:"SubtitleMode",turns:false},"None")
    d.documents.push(m.top.request)
    check(nextDocument(d) = invalid,"Back and opening another page cannot overtake the previous write")
    deliver(m.top,d,posted,0,invalid)
    reread = nextDocument(d)
    check(reread.turn = first.turn and reread.body = invalid and nextDocument(d) = invalid,"a timed out write is checked before any further edit")
    deliver(m.top,d,reread,200,fresh)
    check(m.top.reply.edited and not m.top.reply.refused,"a committed edit with a lost reply is recognised")
    m.pageName = "settings"
    m.refresh = false
    onReply()
    check(m.refresh and m.options.busy,"a late save refreshes Home without releasing another page's controls")
    second = nextDocument(d)
    fresh.configuration.orderedViews.push("more")
    deliver(m.top,d,second,200,fresh)
    posted = nextDocument(d)
    check(second.body = invalid and posted.body.subtitleMode = "None" and not posted.body.hidePlayedInLatest and posted.body.orderedViews[1] = "more","a later save preserves both the timed out edit and a new change elsewhere")
    deliver(invalid,d,posted,500,invalid)
    reread = nextDocument(d)
    deliver(m.top,d,reread,200,configurationFixture())
    check(m.top.reply.refused and m.top.reply.data.configuration.subtitleMode = "Always" and nextDocument(d) = invalid,"an uncommitted edit shows the actual value without repeating the write")
    m.options.page = "libraries"
    saveOption({key:"listed",field:"LatestItemsExcludes",listed:"x"},"on")
    d.documents.push(parseJson(formatJson(m.top.request)))
    get = nextDocument(d)
    deliver(m.top,d,get,200,configurationFixture())
    check(nextDocument(d) = invalid and m.top.reply.status = 200,"another device has already hidden the same library so it stays hidden")
    saveOption({key:"listed",field:"LatestItemsExcludes",listed:"y"},"on")
    d.documents.push(parseJson(formatJson(m.top.request)))
    get = nextDocument(d)
    deliver(invalid,d,get,200,configurationFixture())
    posted = nextDocument(d)
    check(listedIn(posted.body,"LatestItemsExcludes","x") and listedIn(posted.body,"LatestItemsExcludes","y"),"leaving out another library keeps the latest exclusions even after leaving")
    deliver(invalid,d,posted,204,invalid)
    for each bad in ["partial","other user","other server","bad list","wrong flag"]
        data = configurationFixture()
        if bad = "partial" then data.configuration = {subtitleMode:"Default"}
        if bad = "other user" then data.id = "b"
        if bad = "other server" then data.serverId = "different"
        if bad = "bad list" then replaceField(data.configuration,"OrderedViews",[1])
        if bad = "wrong flag" then replaceField(data.configuration,"RememberAudioSelections","yes")
        d.documents.push(parseJson(formatJson(m.top.request)))
        get = nextDocument(d)
        deliver(m.top,d,get,200,data)
        check(m.top.reply.status >= 400 and nextDocument(d) = invalid,"no configuration write after "+bad)
    end for
    m.configuration = invalid
    fetchOptions()
    check(m.options.configuration = invalid and m.top.request.edit = invalid,"retry discards the old exclusions and asks for a new copy")
    d.documents.push(m.top.request)
    get = nextDocument(d)
    deliver(m.top,d,get,200,configurationFixture())
    check(m.top.reply.status = 200 and not m.top.reply.edited and nextDocument(d) = invalid,"retry reads without changing any preferences")
    m.refresh = false
    m.top.reply.edited = true
    m.top.reply.index = 76
    onReply()
    check(not m.refresh and m.options.busy,"the previous person's library edit cannot replace the current person's page")
end sub

sub sectionChecks()
    m.options = {page:"rows",name:"Rows",index:0,trail:[{}],sections:{id:"display",customPrefs:{homesection0:"old"}}}
    saveOption({key:"section",slot:0},"nextup")
    d = {documents:[parseJson(formatJson(m.top.request))]}
    get = nextDocument(d)
    data = preferencesFixture("emby")
    data.customPrefs.homesection0 = "resume"
    data.customPrefs.homesection5 = "nextup"
    deliver(invalid,d,get,200,data)
    post = nextDocument(d)
    check(post.body.customPrefs.homesection0 = "nextup" and post.body.customPrefs.homesection5 = "resume" and post.body.customPrefs.other = "unchanged","Home swaps rows using the latest order, preserving unrelated settings")
    deliver(invalid,d,post,204,invalid)
    m.options.sections.customPrefs.homesection0 = "unsupported"
    saveOption({key:"section",slot:0},"none")
    d.documents.push(parseJson(formatJson(m.top.request)))
    get = nextDocument(d)
    data = preferencesFixture("emby")
    data.customPrefs.homesection0 = "unsupported"
    deliver(m.top,d,get,200,data)
    post = nextDocument(d)
    check(post.body.customPrefs.homesection0 = "none","clearing an unfamiliar row sends Nothing to Jellyfin")
    deliver(m.top,d,post,0,invalid)
    reread = nextDocument(d)
    deliver(m.top,d,reread,200,{customPrefs:{}})
    check(m.top.reply.data = invalid and m.top.reply.status >= 400 and nextDocument(d) = invalid,"an incomplete read after a lost reply cannot be used or replayed")
    for each bad in ["wrong id","wrong client","wrong user","bad width","bad preference","missing sort"]
        data = preferencesFixture("emby")
        if bad = "wrong id" then data.id = "other"
        if bad = "wrong client" then data.client = "everyfin"
        if bad = "wrong user" then data.userId = "b"
        if bad = "bad width" then replaceField(data,"PrimaryImageWidth","wide")
        if bad = "bad preference" then data.customPrefs.extra = [1]
        if bad = "missing sort" then data.delete("sortBy")
        d.documents.push(parseJson(formatJson(m.top.request)))
        get = nextDocument(d)
        deliver(m.top,d,get,200,data)
        check(m.top.reply.status >= 400 and nextDocument(d) = invalid,"no Home rows write after "+bad)
    end for
end sub

function planFixture(id as string) as object
    return parseJson("{""Id"":"""+id+""",""Name"":""Boats"",""ChannelId"":""c"",""PrePaddingSeconds"":60,""PostPaddingSeconds"":0,""KeepUpTo"":3,""RecordAnyTime"":false,""ProgramInfo"":{""Overview"":""Kept""},""Priority"":7}")
end function

' One choice goes into the newest version of a timer or rule, and everything else stays as it is.
sub planEditChecks()
    m.tv = {pages:[],changes:0,version:0,blocks:{}}
    timer = planFixture("t")
    savePlan("PrePaddingSeconds",300,timer)
    request = m.top.request
    check(timer.prePaddingSeconds = 300 and request.body = invalid and request.edit.path = "/LiveTv/Timers/t","a choice shows at once and names only the one field")
    d = {documents:[request]}
    get = nextDocument(d)
    check(get.url = m.server+"/LiveTv/Timers/t" and get.body = invalid,"the newest version is read first")
    fresh = planFixture("t")
    replaceField(fresh,"PostPaddingSeconds",600)
    deliver(m.top,d,get,200,fresh)
    post = nextDocument(d)
    sent = formatJson(post.body)
    check(post.url = get.url and post.body.prePaddingSeconds = 300 and post.body.postPaddingSeconds = 600 and post.body.priority = 7 and post.body.programInfo.overview = "Kept","what someone else changed meanwhile and what the TV does not know survive")
    check(instr(1,sent,"""PrePaddingSeconds""") > 0 and instr(1,sent,"""prepaddingseconds""") = 0,"the field keeps the name that Jellyfin gave it")
    deliver(m.top,d,post,204,invalid)
    check(m.top.reply.kind = "plan" and m.top.reply.status = 200 and nextDocument(d) = invalid,"a saved choice is confirmed")
    page = {kind:"rule",id:"r",rule:planFixture("r")}
    for each bad in ["other id","no padding","no such field"]
        edit = {id:"r",path:"/LiveTv/SeriesTimers/r",field:"KeepUpTo",value:5}
        data = page.rule
        if bad = "other id" then data = planFixture("elsewhere")
        if bad = "no padding" then data = {id:"r",keepUpTo:3}
        if bad = "no such field" then edit.field = "Unknown"
        d.documents.push({kind:"document",document:"plan",turn:m.turn,index:0,server:"here",user:"a",edit:edit})
        get = nextDocument(d)
        deliver(m.top,d,get,200,data)
        check(m.top.reply.status >= 400 and nextDocument(d) = invalid,"nothing is written back after "+bad)
    end for
    d.documents.push({kind:"document",document:"plan",turn:m.turn,index:0,server:"here",user:"a",edit:{id:"r",path:"/LiveTv/SeriesTimers/r",field:"RecordAnyTime",value:true}})
    get = nextDocument(d)
    deliver(m.top,d,get,200,planFixture("r"))
    post = nextDocument(d)
    deliver(m.top,d,post,500,invalid)
    again = nextDocument(d)
    check(again.body = invalid,"after a failure the rule is read once more and not sent again")
    deliver(m.top,d,again,200,planFixture("r"))
    check(m.top.reply.refused,"a choice that Jellyfin did not keep is reported")
    m.tv = invalid
end sub

' Live TV with two channels, and nothing on the screen yet.
sub openLiveFixture(allowed as boolean)
    m.words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    m.look = clientLook()
    m.s = m.look.sizes
    m.c = m.look.palette
    m.t = m.look.styles
    m.icons = m.look.icons
    m.scale = 1
    m.density = "hd"
    m.smooth = false
    m.tileSerial = 0
    m.menuSerial = 0
    m.changeSerial = 0
    m.planning = invalid
    m.song = invalid
    m.rows = [{items:[],column:0}]
    m.menu = invalid
    m.current = {}
    m.page = anyNode()
    m.time = label(m.page,"",0,0,100,m.t.fact)
    m.beside = label(m.page,"",0,0,24,m.t.icon)
    m.avatarEdge = anyNode()
    m.nav = {places:[],search:actionButton(anyNode(),{key:"search",icon:"search",label:""},0,0,true),strip:anyNode(),width:0,offset:0}
    m.top.request = {}
    m.top.removeChild = removeSound
    stations = [{id:"one",name:"One",number:"1",favorite:false},{id:"two",name:"Two",number:"2",favorite:false}]
    m.tv = {words:m.words,place:2,tab:"guide",focus:"cells",pages:[],changes:0,places:{},filled:{},blocks:{},requests:{},serial:0,version:0,tool:0,
        channels:stations,all:stations,filter:false,row:0,top:0,now:1767100000,canRecord:allowed,showNew:true,showLive:true,summaries:{},origin:"home",
        watch:{now:0,totalMilliseconds:keyTime},tick:{unobserveField:ignoreField}}
end sub

function showingFixture(first as integer, more as object) as object
    item = {id:"p",name:"Boats",type:"Program",channelId:"two",startDate:guideIso(first),endDate:guideIso(first+3600),isSeries:true}
    item.append(more)
    return item
end function

sub livePageChecks()
    openLiveFixture(true)
    tv = m.tv
    later = tv.now+7200
    programmePage(programmeCell(showingFixture(later,{})))
    page = topPage()
    check(page.kind = "programme" and m.top.request.kind = "showing" and m.top.request.index = page.serial,"a programme opens with what is known and asks for the rest")
    check(page.buttons[0].key = "record" and page.buttons[1].key = "recordSeries" and page.buttons[2].key = "channel","an episode still to come can be recorded alone or with its series")
    liveReply({kind:"showing",index:page.serial,data:showingFixture(later,{overview:"On the sea",genres:["Drama","Crime","More"],officialRating:"12"})},true)
    check(page.story = "On the sea" and page.genres = "12   Drama, Crime","the page tells the story, the rating and two genres")
    overKey("OK")
    check(m.top.request.kind = "timerDefaults" and m.planning <> invalid,"Record asks for the defaults")
    m.top.request = {}
    overKey("OK")
    check(m.top.request.kind = invalid,"a second press while it is being planned does nothing")
    onReplyOf("timerChange",{})
    check(m.notice <> invalid and m.planning = invalid and tv.changes = 1 and m.top.request.kind = "showing","the page says that it worked and looks again")
    liveReply({kind:"showing",index:page.serial,data:showingFixture(later,{timerId:"t",seriesTimerId:"r"})},true)
    check(page.buttons[0].key = "cancel" and page.buttons[1].key = "options" and page.buttons[2].key = "rule","what is planned can be called off or changed")
    overKey("OK")
    check(m.top.request.kind = "timerState","whether it runs already is asked before calling it off")
    onReplyOf("timerState",{id:"t",status:"InProgress"},m.changeSerial)
    check(m.menu <> invalid and m.menu.action = "endRecording","a recording that runs is only stopped after a question")
    listingMenuKey("back")
    overKey("OK")
    onReplyOf("timerState",{id:"t",status:"New"},m.changeSerial)
    check(m.menu = invalid and m.top.request.method = "DELETE","a planned one is called off at once")
    timerReply({kind:"timerChange",index:0,status:500},false)
    check(m.planning = invalid and tv.changes = 2 and m.top.request.kind = "showing","after a failure the page looks how things are")
    page.action = page.buttons.count()-1
    overKey("OK")
    channel = topPage()
    check(channel.kind = "channel" and channel.station.id = "two" and not page.root.visible,"the page of its own channel opens over it")
    check(m.fins <> invalid,"while it asks what comes there, the fins turn")
    comingReply(channel,{status:500},false)
    check(m.fins = invalid and channel.side and buttonsBelow(channel) = "again report","without an answer it says so beside what the channel can do")
    overKey("right")
    overKey("right")
    check(not channel.side and channel.said.index = 1,"the remote gets to the buttons")
    overKey("OK")
    check(m.top.request.kind = "software","a report can be sent from there")
    onReplyOf("report",invalid)
    check(m.menu = invalid and m.notice <> invalid,"and what became of that is told")
    onReplyOf("report",{fileName:"upload_1.log"})
    check(m.menu.title = m.words.report_sent,"also where to find it")
    tv.append({cursor:tv.now,start:tv.now,limit:tv.now+3600})
    onKeyEvent("OK",true)
    check(m.menu = invalid and tv.list = invalid and topPage().serial = channel.serial,"OK closes that and nothing opens over the page")
    overKey("left")
    overKey("left")
    check(channel.side,"left leads back")
    overKey("right")
    overKey("OK")
    check(m.top.request.kind = "coming" and channel.said = invalid and m.fins <> invalid,"OK asks again")
    comingReply(channel,{status:0},false)
    check(channel.said.message = m.words.error_server_unreachable and buttonsBelow(channel) = "again","there is nothing to report when no server answers")
    channel.asked = 0
    comingReply(channel,{data:{items:[]}},true)
    check(channel.said = invalid and channel.list.entries.count() = 0,"an empty list is no failure")
    channel.asked = 0
    comingReply(channel,{data:{totalRecordCount:120,items:[showingFixture(tv.now-60,{id:"now"}),showingFixture(later,{})]}},true)
    check(channel.list.entries.count() = 2 and channel.next = 2,"a channel lists what is on and what comes, page by page")
    overKey("right")
    overKey("down")
    check(not channel.side and channel.list.index = 1 and m.top.request.kind = "coming" and channel.asked = 2,"near the end more of the list is asked for")
    comingReply(channel,{data:{totalRecordCount:120,items:[showingFixture(later+3600,{id:"p3"})]}},true)
    check(channel.list.entries.count() = 3 and channel.list.index = 1,"more of the list leaves the highlight alone")
    overKey("OK")
    check(tv.pages.count() = 3 and topPage().cell.id = "p","something still to come opens its page")
    m.top.request = {}
    overKey("back")
    overKey("back")
    check(topPage().serial = page.serial and page.root.visible and m.top.request.kind = invalid,"Back returns through the pages as they were")
    serial = page.serial
    overKey("back")
    check(m.tv = invalid,"Back from the last page leaves when there is no guide below it")
    openLiveFixture(false)
    tv = m.tv
    liveReply({kind:"showing",index:serial,data:showingFixture(later,{})},true)
    check(tv.pages.count() = 0,"a late answer for a closed page opens nothing")
    programmePage(programmeCell(showingFixture(later,{})))
    check(topPage().buttons.count() = 1 and topPage().buttons[0].key = "channel","whoever may not record finds no buttons for it")
    liveReply({kind:"showing",index:topPage().serial,status:404},false)
    check(topPage().buttons.count() = 1 and topPage().buttons[0].key = "again","a programme that is gone can only be looked for once more")
    overKey("OK")
    rulePageChecks()
end sub

function buttonsBelow(page as object) as string
    names = []
    for each button in page.said.buttons
        names.push(button.key)
    end for
    return names.join(" ")
end function

sub favoritePageChecks()
    openLibraryFixture("movies")
    openLibrary(m.libraries.count()+2)
    check(m.pageName = "favorites" and m.fins <> invalid,"favourites load with the fins")
    for i = 0 to m.grid.parts.count()-1
        onReplyOf("liked",{items:[]},i)
    end for
    check(m.fins = invalid and m.catalog.quiet.message = m.words.favorites_hint_on_tv and m.catalog.quiet.action = invalid,"without any it says how to get some")
    check(m.catalog.quiet.lines[0].color = m.c.textMuted,"quietly")
    favoritesKey("down")
    check(m.catalog.quiet.lines[0].color = m.c.text,"until the remote is on it")
    favoritesKey("OK")
    check(m.grid.remaining > 0 and m.fins <> invalid,"OK looks again")
    for i = 0 to m.grid.parts.count()-1
        m.top.reply = {kind:"liked",turn:m.turn,status:0,index:i}
        onReply()
    end for
    check(m.catalog.quiet.message = m.words.error_server_unreachable and m.catalog.quiet.action.caption.color = m.c.onFocus,"a server that is away is named, with the button lit")
    favoritesKey("up")
    check(m.grid.focus = "bar" and m.catalog.quiet.action.caption.color = m.c.text,"and dark once the bar has the remote")
    favoritesKey("down")
    favoritesKey("OK")
    onReplyOf("liked",{items:[{id:"a",type:"Movie",name:"A"}]},0)
    for i = 1 to m.grid.parts.count()-1
        onReplyOf("liked",invalid,i)
    end for
    check(m.grid.rows.count() = 1 and m.catalog.quiet.message = "" and m.fins = invalid,"favourites that did come are shown")
    m.grid = invalid
end sub

sub rulePageChecks()
    openLiveFixture(true)
    tv = m.tv
    tv.list = {root:anyNode(),y:100,tabs:[],tools:[],rows:[],message:{},changes:0}
    tv.channels = []
    rulePage("r","Boats")
    page = topPage()
    ruleReply(page,{kind:"rulePlans",data:{items:[]}},true)
    check(page.rows.count() = 0 and m.fins <> invalid,"the page waits for the rule itself")
    ruleReply(page,{kind:"rule",status:403},false)
    check(page.said.message = m.words.error_server_forbids and buttonsBelow(page) = "again" and m.fins = invalid,"it says why it has none")
    overKey("OK")
    check(m.top.request.kind = "rulePlans" and page.said = invalid and m.fins <> invalid,"and asks again")
    m.top.request = {}
    overKey("OK")
    check(m.top.request.kind = invalid and page.side and m.fins <> invalid,"a second press while it asks does nothing")
    ruleReply(page,{kind:"rulePlans",data:{items:[]}},true)
    ruleReply(page,{kind:"rule",data:planFixture("r")},true)
    check(page.rows.count() = 8 and page.side,"the options of a series are there also when no episode is planned")
    ruleReply(page,{kind:"rulePlans",data:{items:[{id:"t",programInfo:showingFixture(tv.now+7200,{})}]}},true)
    overKey("right")
    check(not page.side and page.list.entries.count() = 1,"what is planned stands beside them")
    renewPage(page)
    ruleReply(page,{kind:"rulePlans",data:{items:[]}},true)
    m.top.request = {}
    overKey("OK")
    check(m.top.request.kind = invalid,"what is not planned any more cannot be opened before the rule has come")
    ruleReply(page,{kind:"rule",data:planFixture("r")},true)
    page.index = 4
    overKey("OK")
    check(m.menu.action = "planChoice" and m.menu.choices[m.menu.selected].value = 3,"the number in force has the tick")
    check(m.menu.list.edges.visible and not page.options.edges.visible and page.options.slots[4].name.color = m.c.text,"only the panel is lit")
    paintLit()
    check(not page.options.edges.visible,"a page renewed behind the panel stays unlit")
    m.menu.index = 0
    listingMenuKey("OK")
    check(m.top.request.edit.field = "KeepUpTo" and m.top.request.edit.value = 0 and page.rows[4].detail = m.words.rule_keep_all,"a choice shows at once and is saved")
    page.index = 1
    overKey("OK")
    check(page.options.edges.visible and page.options.slots[1].name.color = m.c.onFocus,"without the panel the page is lit again")
    check(m.menu = invalid and m.top.request.edit.field = "SkipEpisodesInLibrary" and m.top.request.edit.value = true,"what is on or off changes without a menu")
    page.index = 7
    overKey("OK")
    check(m.menu.action = "cancelRule","calling off a series asks first")
    listingMenuKey("right")
    listingMenuKey("OK")
    check(m.top.request.method = "DELETE" and instr(1,m.top.request.url,"/LiveTv/SeriesTimers/r") > 0,"the rule is called off and not a single timer")
    tv.tab = "channels"
    tv.player = {station:tv.all[0],pending:true,bar:{root:{visible:false}}}
    onReplyOf("timerChange",{})
    check(tv.pages.count() = 0 and m.notice <> invalid,"the page of a rule closes with it")
    timerPanel(planFixture("t"))
    check(m.menu.choices.count() = 3 and m.menu.choices[0].detail = m.words.minutes_one.replace("{count}","1"),"a single recording shows how early it starts")
    listingMenuKey("OK")
    check(m.menu.action = "planChoice","its choices are one step further")
    listingMenuKey("back")
    check(m.menu.action = "timerPanel","Back from there leads to the options again")
    tool = actionButton(anyNode(),{key:"options",label:"Options"},0,0)
    other = actionButton(anyNode(),{key:"other",label:"Other"},0,0)
    focusAction(tool,true)
    check(tool.caption.color = m.c.text,"a button behind a panel is not lit")
    listingMenuKey("back")
    check(m.menu = invalid and tool.caption.color = m.c.onFocus,"and then to the page, whose button is lit again")
    focusAction(tool,false)
    openMenu("Menu",[])
    closeMenu()
    check(tool.caption.color = m.c.text and other.caption.color <> m.c.onFocus,"a button that had lost the focus stays unlit")
    m.tv = invalid
end sub

function cardsFixture(ids as object, last as integer) as object
    items = []
    for each id in ids
        items.push(showingFixture(last-3600,{id:id}))
    end for
    return {items:items}
end function

' Answers what the page has asked for last, as the server would for a list with these entries.
sub giveEntries(names as object, kind = "Movie" as string)
    items = []
    for each name in names
        items.push({id:lcase(name),name:name,type:kind,runTimeTicks:600000000#})
    end for
    entriesReply({kind:"entries",index:m.top.request.index,data:{items:items,totalRecordCount:items.count()}},true)
    if m.details.agenda = invalid then drawEntries()
end sub

function placesOf(list as object) as string
    names = []
    for i = 0 to agendaCount(list)-1
        names.push(agendaEntry(list,i).name)
    end for
    return names.join(" ")
end function

sub openEntries(mediaType as string)
    openLiveFixture(true)
    m.tv = invalid
    m.pageName = "loading"
    m.user = "one"
    m.autoPlay = false
    m.mix = invalid
    m.nowPlaying = invalid
    m.item = editableTitle({id:"list",name:"Evening",type:"Playlist",mediaType:mediaType,runTimeTicks:1800000000#})
    prepareEntries()
end sub

sub entryPageChecks()
    openEntries("Video")
    check(m.top.request.kind = "entryRight" and instr(1,m.top.request.url,"/Playlists/list/Users/one") > 0,"the page asks whether the list may be changed")
    m.top.request = {index:0}
    giveEntries(["A","B","C","D"])
    page = m.details
    list = page.agenda
    check(not page.side and page.choices.count() = 3 and placesOf(list) = "A B C D","the entries are chosen first, beside what can be done with all of them")
    check(page.facts.text = "4 "+m.words.items_other.replace("{count} ","")+" · "+durationText(1800000000#,m.words),"it says how many there are and how long they are")
    entriesKey("down")
    entryHeld()
    check(menuNames() = "Play, Play from here, Details, Mark as watched, Add to favourites, Add to a playlist","someone who may not change it is offered no change")
    entriesKey("back")
    m.top.reply = {kind:"entryRight",turn:m.turn,index:0,status:404}
    onReply()
    check(m.pageName = "title" and not page.canEdit,"a list of someone else stays open")
    entriesReply({kind:"entryRight",index:0,data:{canEdit:true}},true)
    entryHeld()
    check(menuNames() = "Play, Play from here, Move, Remove from this playlist, Details, Mark as watched, Add to favourites, Add to a playlist" and not list.edges.visible,"with the right to it, an entry can be moved and taken out")
    picks("Move")
    check(m.menu = invalid and list.carried <> invalid and list.edges.visible,"Move takes the entry up")
    entriesKey("down")
    entriesKey("down")
    check(placesOf(list) = "A C D B" and list.index = 3,"the others make room for it")
    entriesKey("back")
    check(placesOf(list) = "A B C D" and list.index = 1 and list.carried = invalid,"Back puts it where it came from")
    useEntry(page,"carry")
    entriesKey("up")
    entriesKey("OK")
    edit = m.top.request.edit
    check(m.top.request.document = "playlist" and edit.item = "b" and edit.first = 1 and edit.last = 0 and page.placing,"OK sends its new place")
    check(placesOf(list) = "B A C D","it stays there while the server hears of it")
    m.top.request = {}
    playEntries(0)
    check(m.top.request.kind = invalid,"nothing plays while its place is uncertain")
    m.top.reply = {kind:"entryChange",turn:m.turn,index:0,status:200}
    onReply()
    check(m.pageName = "title" and m.top.request.kind = "entries" and placesOf(list) = "B A C D","the old page stays in sight until the new one is here")
    giveEntries(["B","A","C","D"])
    check(placesOf(list) = "B A C D" and list.carried = invalid and not page.placing,"then the server's order counts")
    list.index = 3
    useEntry(page,"remove")
    check(m.top.request.edit.last = invalid and m.top.request.edit.first = 3,"taking out names the entry and its place")
    entriesReply({kind:"entryChange",index:0},true)
    giveEntries(["B","A","C"])
    check(agendaCount(list) = 3 and list.index = 2,"the highlight moves to the entry before")
    useEntry(page,"carry")
    entriesKey("up")
    entriesKey("OK")
    entriesReply({kind:"entryChange",index:0,status:500},false)
    check(m.notice <> invalid and placesOf(list) = "B C A","a refused change is told")
    giveEntries(["B","A","C"])
    check(placesOf(list) = "B A C","and the order is as it was")
    closeMenu()
    list.index = 0
    entriesKey("up")
    check(inCorner() and not list.lit,"above the first entry is the way to other people")
    cornerKey("down")
    check(not inCorner() and list.lit and not page.side,"from which Down leads back")
    entriesKey("left")
    entriesKey("up")
    check(inCorner() and page.side,"and so it is above Play")
    cornerKey("left")
    check(not inCorner() and page.side,"with Left back to that")
    entriesKey("right")
    playEntries(1)
    check(m.top.request.kind = "lineup" and instr(1,m.top.request.url,"startIndex=1&limit=100") > 0,"films play from the chosen one on")
    entriesKey("left")
    entriesKey("down")
    page.lining = false
    entriesKey("OK")
    check(instr(1,m.top.request.url,"startIndex=0&limit=300") > 0 and page.mixed,"Shuffle takes the whole list")
    openEntries("Video")
    m.top.request = {index:0}
    giveEntries([])
    check(m.details.side and m.details.choices.count() = 1 and m.details.empty.text = m.words.nothing_in_it,"an empty list has only More")
    m.item = invalid
    m.details = invalid
end sub

sub openAlbum(kind as string)
    openLiveFixture(false)
    m.tv = invalid
    m.top.removeChild = removeSound
    m.top.createChild = childNode
    m.info = {getRandomUUID:oneSession}
    m.item = invalid
    m.trail = []
    m.find = invalid
    m.memory = {}
    openLibraryFixture("music")
    m.opened = invalid
    openTitle("x",false)
    onReplyOf("title",{id:"x",name:"X",type:kind,albumArtists:[{id:"a",name:"Ann"}],genres:["Folk"]})
end sub

function oneSession() as string
    return "a-session"
end function

sub onReplyOf(kind as string, data as dynamic, index = 0 as integer)
    status = 200
    if data = invalid then status = 500
    m.top.reply = {kind:kind,turn:m.turn,status:status,index:index,data:data}
    onReply()
end sub

function songsFixture(count as integer) as object
    songs = []
    for i = 1 to count
        songs.push({id:"s"+i.toStr(),name:"S"+i.toStr(),type:"Audio",albumId:"x",artistItems:[{id:"a",name:"Ann"}]})
    end for
    return {items:songs}
end function

' What the page would do with a song, without a player.
function queued() as string
    if m.mix = invalid then return ""
    names = []
    for each song in m.mix.items
        names.push(song.id)
    end for
    return names.join(" ")+" @"+m.mix.index.toStr()
end function

' Up from the buttons of an album, first in silence and then with a song.
sub cornerChecks()
    page = m.details
    view = m.detailsView
    page.inSongs = false
    m.current.name = "One"
    m.people = [m.current]
    m.nowPlaying = invalid
    highlightTitle()
    onKeyEvent("up",true)
    check(m.corner.spot = "person" and view.buttons[page.action].tone <> "focus","Up from the buttons leads to the way to other people")
    for each key in ["up","right","options"]
        onKeyEvent(key,true)
    end for
    check(m.corner.spot = "person" and m.menu = invalid,"which is all there is while nothing plays")
    onKeyEvent("OK",true)
    check(m.menu.title = m.current.name,"OK opens the menu of the person")
    onKeyEvent("back",true)
    check(m.menu = invalid and inCorner(),"Back leads to the face again")
    onKeyEvent("back",true)
    check(m.pageName = "title" and not inCorner(),"and from there to the page")

    info = m.info
    m.info = deviceFixture()
    m.here = {}
    m.naming = invalid
    m.sleep = invalid
    startQueue(musicCards(songsFixture(1),true),0,true)
    onKeyEvent("back",true)
    sign = m.song.sign
    check(sign.visible and sign.translation[1] < 100 and sign.blendColor = m.c.surface,"the song that plays stands beside the face")
    onKeyEvent("up",true)
    check(m.corner.spot = "song" and sign.blendColor = m.c.focus and m.song.words[0].color = m.c.onFocus and not m.corner.ground.visible,"and is the first that Up leads to")
    onKeyEvent("right",true)
    check(m.corner.spot = "person" and sign.blendColor = m.c.surface,"Right leads on to the face")
    onKeyEvent("OK",true)
    check(not sign.visible,"no sign lies over a panel")
    onKeyEvent("back",true)
    onKeyEvent("left",true)
    check(sign.visible and m.corner.spot = "song","Left leads back to the song")
    onKeyEvent("left",true)
    check(not inCorner(),"and from there to the page")
    page.section = 1
    layoutTitle()
    check(sign.visible = (view.offset <= 0),"it goes with the top of the page")
    view.offset = 200
    placeSign()
    check(not sign.visible,"so that nothing below is behind it")
    page.section = 0
    layoutTitle()
    check(sign.visible,"and comes back with it")
    onKeyEvent("up",true)
    onKeyEvent("OK",true)
    check(m.nowPlaying <> invalid and not sign.visible,"OK opens the page of the song")
    onKeyEvent("back",true)
    check(m.nowPlaying = invalid and m.corner.spot = "song" and sign.visible,"Back leads to its sign")
    stopSong()
    check(not inCorner() and m.song = invalid,"when the music is over, the remote is on the page again")
    m.corner = invalid
    startQueue(musicCards(songsFixture(1),true),0,true)
    onKeyEvent("back",true)
    check(m.song.sign.translation[1] > 400 and m.song.sign.visible,"on other pages it stands below")
    stopSong()
    m.info = info
    titleFace(view.content)
    page.inSongs = true
    highlightTitle()
end sub

' What the corner has to do with the page below it.
sub cornerPageChecks()
    ' A list of its own, which moves while the page stays.
    openAlbum("MusicAlbum")
    onReplyOf("songs",songsFixture(24))
    for i = 1 to 3
        onReplyOf("recordPart",invalid,i)
    end for
    m.info = deviceFixture()
    m.here = {}
    m.naming = invalid
    m.sleep = invalid
    m.people = [m.current]
    m.details.inSongs = true
    startQueue(musicCards(songsFixture(1),true),0,true)
    onKeyEvent("back",true)
    sign = m.song.sign
    onKeyEvent("down",true)
    check(sign.visible and m.corner.face.visible,"the song and the face stand over the first songs of an album")
    songKeys("down down down down down down down down down down")
    check(m.detailsView.list.offset > 0 and m.detailsView.offset <= 0,"later the songs move, and the page does not")
    check(not sign.visible and not m.corner.face.visible,"so that nothing lies on them")
    m.details.inSongs = false
    highlightTitle()
    onKeyEvent("up",true)
    check(inCorner() and sign.visible and m.corner.face.visible,"whoever goes there from the buttons sees where they are")
    onKeyEvent("down",true)
    check(not sign.visible,"until they are back")
    m.details.inSongs = true
    songKeys("up up up up up up up up up up up up")
    check(inCorner() and sign.visible and m.corner.face.visible,"and at the first song both are there again")
    onKeyEvent("down",true)
    m.detailsView = {}
    m.details.agenda = {offset:200}
    placeSign()
    check(not sign.visible and not m.corner.face.visible,"with the episodes of a season and with a playlist it is the same")
    stopSong()

    ' Everybody, and the way back.
    household()
    m.memory = {kept:{}}
    filmPage("one")
    filmPage("two")
    personFromCorner("Manage people")
    check(watching() = "people, Ann","from the face of a page there is the way to everybody")
    onKeyEvent("back",true)
    check(m.pageName = "title" and m.item.id = "two" and m.trail.count() = 1 and m.corner.spot = "person","from which Back leads to that page, with the remote where it was")
    personFromCorner("Cleo")
    check(m.pageName = "pin","somebody with a PIN has to enter it")
    onKeyEvent("back",true)
    check(m.pageName = "title" and m.item.id = "two","and Back leads there as well")
    personFromCorner("Add someone")
    check(m.pageName = "servers" and m.item = invalid,"somebody new has to sign in")
    onKeyEvent("back",true)
    check(watching() = "title, Ann" and m.item.id = "two" and m.details <> invalid,"and when nobody comes, the page is there again")
    personFromCorner("Manage people")
    songKeys("right right OK back back")
    check(watching() = "title, Ann" and m.item.id = "two","also after everybody was looked at first")
    presses("down")
    presses("back")
    check(m.pageName = "title" and m.item.id = "one" and m.trail.count() = 0,"behind it is what was behind it")
    presses("back")
    check(watching() = "home, Ann" and m.rows.count() = 1,"and then Home")
    filmPage("one")
    personFromCorner("Bo")
    check(m.current.name = "Bo" and m.trail.count() = 0 and m.item = invalid and m.peopleBehind = invalid,"somebody else finds nothing of it")

    ' What somebody is in comes while the remote is there.
    household()
    m.memory = {kept:{}}
    openTitle("p",false)
    onReplyOf("title",{id:"p",type:"Person",name:"Alex",userData:{}})
    songKeys("up")
    check(inCorner() and m.details.parts <> invalid,"the corner is there before the films are")
    worksCome()
    check(m.details.parts = invalid and m.details.rows.count() > 0 and m.corner.spot = "person" and m.corner.ground.visible,"and keeps the remote when they come")
    onKeyEvent("down",true)
    leaveTitle()
    openTitle("p",false)
    onReplyOf("title",{id:"p",type:"Person",name:"Alex",userData:{}})
    songKeys("right OK")
    menu = m.menu
    menu.index = 1
    worksCome()
    check(m.menu <> invalid and m.menu.serial = menu.serial and m.menu.index = 1,"a menu stays open")
    check(m.detailsView.buttons.count() = 3 and m.detailsView.buttons[m.details.action].key = "more","over the button that it was opened from")
    onKeyEvent("back",true)
    leaveTitle()
    openTitle("p",false)
    onReplyOf("title",{id:"p",type:"Person",name:"Alex",userData:{}})
    personFromCorner("Manage people")
    onKeyEvent("back",true)
    check(m.pageName = "title" and m.top.request.kind = "work" and m.top.request.turn = m.turn,"what did not come before somebody left is asked for again")
    leaveTitle()

    ' Something else is in a collection by now.
    openCollection(heldFixture("Movie Movie"))
    m.people = [m.current]
    songKeys("up")
    goToCorner("person")
    m.details.stale = true
    renewContents()
    giveContents(heldFixture("Movie Series"))
    check(m.details.rows.count() = 2 and m.corner.spot = "person","a collection that is drawn anew leaves the remote there, too")
    leaveTitle()

    ' The sign that nothing is noted.
    household()
    filmPage("one")
    startQueue(musicCards(songsFixture(3),true),0,true)
    onKeyEvent("back",true)
    x = m.song.sign.translation[0]
    setUnnoted(true)
    check(m.song.sign.translation[0] < x,"the song makes room for the sign that nothing is noted")
    setUnnoted(false)
    check(m.song.sign.translation[0] = x,"and takes it back")
    stopSong()
    m.people = []
end sub

' The pages over live TV have it as well.
sub cornerInLiveChecks()
    household()
    m.memory = {kept:{}}
    openLiveFixture(true)
    m.current = m.people[1]
    m.info = deviceFixture()
    m.here = {}
    m.naming = invalid
    m.sleep = invalid
    m.pageName = "live"
    tv = m.tv
    tv.limit = tv.now+90000
    liveNow(tv)
    showListing()
    startQueue(musicCards(songsFixture(1),true),0,true)
    onKeyEvent("back",true)
    sign = m.song.sign
    check(sign.visible and sign.translation[1] > 400,"over the guide the song that plays stands below")
    aboveFilm(tv.now+7200)
    page = topPage()
    page.section = 0
    layoutProgramme(page)
    check(sign.visible and sign.translation[1] < 100,"on the page of a programme it stands beside the face")
    onKeyEvent("up",true)
    check(m.corner.spot = "song" and not page.buttons[page.action].lit,"where Up leads")
    onKeyEvent("OK",true)
    check(m.nowPlaying <> invalid,"to its page")
    onKeyEvent("back",true)
    onKeyEvent("right",true)
    check(m.corner.spot = "person","and on to the face")
    onKeyEvent("back",true)
    check(topPage() <> invalid and not inCorner() and page.buttons[page.action].lit,"Back leads to the page again")
    onKeyEvent("down",true)
    check(page.section = 1 and not sign.visible,"nothing lies on the rows")
    onKeyEvent("up",true)
    channelPage(tv.all[1])
    over = m.corner
    songKeys("up")
    check(m.corner.spot = "song" and m.tv.pages.count() = 2,"the page of a channel has a corner of its own")
    songKeys("down back")
    check(m.corner <> invalid and m.corner.x = over.x and topPage().kind = "programme" and sign.translation[1] < 100,"and the one below it has its own again")
    songKeys("up right OK")
    picks("Manage people")
    check(watching() = "people, Ann" and m.tv = invalid,"from there is the way to everybody")
    onKeyEvent("back",true)
    liveIsBack(tv)
    check(topPage() <> invalid and topPage().kind = "programme","from which Back leads to that page")
    onKeyEvent("back",true)
    startQueue(musicCards(songsFixture(1),true),0,true)
    onKeyEvent("back",true)
    check(m.corner = invalid and m.song.sign.translation[1] > 400,"the guide has none")
    rulePage("r","Boats")
    onReplyOf("rule",{id:"r",name:"Boats",recordAnyTime:true,recordAnyChannel:false,recordNewOnly:false},topPage().serial)
    onReplyOf("rulePlans",{items:[]},topPage().serial)
    songKeys("up")
    check(m.corner.spot = "song","a series that is recorded has one too")
    exitLive()
    check(m.corner = invalid,"it goes with live TV")
    stopSong()
    m.people = []
    m.tv = invalid
end sub

sub filmPage(id as string)
    openTitle(id,false)
    onReplyOf("title",{id:id,type:"Movie",name:id,userData:{},runTimeTicks:27000000000&,mediaSources:[{id:id,mediaStreams:[]}]})
end sub

' Up from the buttons, and something from the menu of the person.
sub personFromCorner(name as string)
    songKeys("up up")
    if m.corner.spot = "song" then onKeyEvent("right",true)
    onKeyEvent("OK",true)
    picks(name)
end sub

sub worksCome()
    for i = 0 to m.details.parts.count()-1
        onReplyOf("work",{items:[{id:"w"+i.toStr(),type:"Movie",name:"W"}],totalRecordCount:1},i)
    end for
end sub

sub recordPageChecks()
    openAlbum("MusicAlbum")
    check(m.top.request.kind = "recordPart" and m.pageName = "loading","an album asks for its songs and for what stands below them")
    onReplyOf("recordPart",{items:[{id:"y",name:"Y",type:"MusicAlbum"}]},1)
    onReplyOf("songs",songsFixture(3))
    page = m.details
    view = m.detailsView
    check(m.pageName = "title" and page.rows.count() = 0 and view.buttons.count() = 5,"the page comes with its songs")
    onReplyOf("recordPart",{items:[]},2)
    onReplyOf("recordPart",invalid,3)
    check(page.rows.count() = 1 and page.rows[0].items[0].id = "y","the rows below come together, without those that are empty or lost")
    titleKey("down")
    check(page.section = 1,"down leads from the buttons to the rows")
    titleKey("up")
    for i = 1 to 5
        titleKey("right")
    end for
    check(page.inSongs and view.list.lit and view.list.index = 0,"right of the last button are the songs")
    onKeyEvent("up",true)
    check(page.section = 0 and page.inSongs and m.corner.spot = "person" and m.corner.ground.visible and not view.list.lit,"above the first one is the way to other people")
    onKeyEvent("down",true)
    check(not inCorner() and page.at = 0 and view.list.lit,"from which Down leads back to the song")
    titleKey("down")
    titleKey("down")
    check(page.at = 2,"down goes through them")
    titleKey("down")
    check(page.section = 1 and not view.list.lit,"and on to what stands below")
    titleKey("up")
    check(page.inSongs and page.at = 2 and view.list.lit,"up leads back to the same song")
    cornerChecks()
    titleKey("options")
    check(menuNames() = "Play, Instant mix, Add to favourites, Add to a playlist, Go to Ann" and m.menu.card.id = "s3","a song has a menu")
    m.top.request = {}
    picks("Add to favourites")
    check(m.top.request.url = m.server+"/UserFavoriteItems/s3?userId=one" and m.top.request.method = "POST","the heart of a song goes to the server")
    before = page.songs[2].serial
    onReplyOf("mark",{})
    check(page.songs[2].userData.isFavorite and page.songs[2].serial <> before and m.item.userData.isFavorite = invalid,"only that song has it then")
    holdOK()
    letGo("OK")
    check(queued() = "s1 s2 s3 @2" and m.song.item.id = "s3","OK plays the album from there")
    songHeld()
    check(menuNames() = "Play, Play next, Add to the queue, Instant mix, Remove from favourites, Add to a playlist, Go to Ann","while it plays, more songs can join")
    picks("Play next")
    check(queued() = "s1 s2 s3 s3 @2" and m.notice <> invalid,"one of them does")
    titleKey("left")
    check(not page.inSongs and m.details.action = 4,"left leads back to the buttons")
    titleKey("OK")
    check(menuNames() = "Play next, Add to the queue, Add to a playlist, Go to Ann","More has the queue, the lists and the artist")
    menuKey("down")
    menuKey("OK")
    onReplyOf("gather",songsFixture(2),m.gatherSerial)
    check(queued() = "s1 s2 s3 s3 s1 s2 @2","all of an album joins at the end")
    m.menu = invalid
    page.action = 2
    titleKey("OK")
    check(m.top.request.kind = "gather" and instr(1,m.top.request.url,"/Items/x/InstantMix") > 0,"a mix begins with this album")
    serial = m.gatherSerial
    recordAction("mix")
    onReplyOf("gather",songsFixture(1),serial)
    check(m.mix.items.count() = 6,"an older request is forgotten")
    m.turn++
    onReplyOf("gather",songsFixture(1),m.gatherSerial)
    check(queued() = "s1 @0","the mix plays, on whatever page someone is by then")
    recordAction("mix")
    onReplyOf("gather",invalid,m.gatherSerial)
    check(queued() = "s1 @0" and m.gathering = invalid,"music goes on when that fails")
    recordAction("shuffle")
    check(m.mix.items.count() = 3 and m.mix.index = 0 and m.mix.original <> invalid,"Shuffle mixes the album")
    openTitle("y",false)
    check(m.trail.count() = 1,"another album comes over this one")
    m.item = invalid
    leaveTitle()
    check(m.item.id = "x" and m.details.section = 0 and m.pageName = "title","Back leads to this one")
    leaveTitle()
    check(m.pageName = "library" and m.grid.view.collection = "music","and then to the music")
    openAlbum("MusicAlbum")
    onReplyOf("songs",invalid)
    check(m.pageName = "error","an album without its songs is an error")
    openAlbum("MusicArtist")
    onReplyOf("songs",songsFixture(9))
    page = m.details
    view = m.detailsView
    check(page.rows[0].kind = "songs" and page.rows[0].items.count() = 5 and view.buttons.count() = 6,"an artist shows five songs")
    titleKey("down")
    check(page.section = 1 and view.list.lit,"they are below the buttons")
    titleKey("left")
    titleKey("right")
    titleKey("down")
    check(page.section = 1 and page.at = 1,"the highlight moves in them")
    titleKey("play")
    check(m.mix.items.count() = 9 and m.mix.index = 1,"one of them plays, and the others after it")
    titleKey("up")
    titleKey("up")
    check(page.section = 0,"up leads to the buttons again")
    m.top.request = {}
    titleKey("play")
    check(instr(1,m.top.request.url,"artistIds=x&sortBy=Album") > 0,"Play takes everything of an artist")
    recordAction("songs")
    check(m.pageName = "library" and m.grid.heading = "X" and m.catalog.list <> invalid and instr(1,m.top.request.url,"artistIds=x") > 0,"all songs of an artist are a list")
    libraryKey("back")
    check(m.pageName = "title" and m.item.id = "x","Back leads to the artist")
    openAlbum("MusicArtist")
    onReplyOf("songs",invalid)
    check(m.pageName = "title" and m.detailsView.buttons.count() = 2,"an artist without songs still has a page")
    openAlbum("MusicAlbum")
    m.autoPlay = true
    onReplyOf("songs",songsFixture(2))
    check(queued() = "s1 s2 @0","the play key plays an album at once")
    m.mix = invalid
    m.song = invalid
    m.item = invalid
    m.details = invalid
    m.detailsView = invalid
    m.grid = invalid
end sub

' Somebody goes on before the rows of an artist or an album are there.
sub recordLeftEarlyChecks()
    for each kind in ["MusicArtist","MusicAlbum"]
        openAlbum(kind)
        m.info = deviceFixture()
        onReplyOf("songs",songsFixture(6))
        onReplyOf("recordPart",{items:[{id:"al1",name:"Al",type:"MusicAlbum"}]},1)
        page = m.details
        waits = page.remaining
        was = m.turn
        openTitle("y",false)
        onReplyOf("title",{id:"y",name:"Y",type:"Movie",userData:{}})
        m.top.reply = {kind:"recordPart",turn:was,status:200,index:2,data:{items:[]}}
        onReply()
        m.top.request = {}
        onKeyEvent("back",true)
        check(m.item.id = "x" and m.top.request.kind = "recordPart" and page.remaining = waits,"what was on its way for a "+kind+" is asked for anew")
        for i = 2 to waits+1
            inside_ = "MusicAlbum"
            if page.parts[i].kind = "clips" then inside_ = "MusicVideo"
            onReplyOf("recordPart",{items:[{id:"n"+i.toStr(),name:"N",type:inside_}]},i)
        end for
        ids = ""
        for each row in page.rows
            ids += row.items[0].id+" "
        end for
        check(page.remaining = 0 and instr(1,ids,"al1 n2") > 0,"and comes with what was there before")
        m.top.request = {}
        showTitle()
        check(m.top.request.kind = invalid,"once")
    end for
    m.item = invalid
    m.details = invalid
    m.trail = []
    m.grid = invalid
end sub

sub longQueueChecks()
    openEntries("Audio")
    m.top.request = {index:0}
    names = []
    for i = 0 to 49
        names.push("S"+i.toStr())
    end for
    giveEntries(names,"Audio")
    m.details.book.total = 400
    songs = loadedSongs(m.details.book,45)
    queue = songQueue(songs.items,songs.index,{path:"/list?a=1",next:songs.next,total:400})
    check(queue.index = 45 and queue.items.count() = 50 and queueRunsOut(queue),"the rest of a long list is asked for before the songs run out")
    queue.index = 20
    check(not queueRunsOut(queue),"but not long before")
    m.mix = queue
    m.trackSerial = 1
    askQueue(50)
    check(m.top.request.url = m.server+"/list?a=1&startIndex=50&limit=50" and not queueRunsOut(queue),"each part is asked for once")
    part = {items:[]}
    for i = 50 to 99
        part.items.push({id:i.toStr(),name:i.toStr(),type:"Audio"})
    end for
    queueReply({index:m.mix.serial-1,data:part},true)
    check(queue.items.count() = 50,"a part for an older queue is left out")
    queueReply({index:m.mix.serial,data:part},true)
    check(queue.items.count() = 100 and queue.source.next = 100,"the songs that came play after the others")
    queue.index = 95
    askQueue(50)
    queueReply({index:m.mix.serial},false)
    check(queueRunsOut(queue),"a lost part is asked for again at the next song")
    mixSongs()
    check(m.mix.shuffling and instr(1,m.top.request.url,"limit=200") > 0,"Shuffle takes three hundred songs of a long list")
    part = {items:[]}
    for i = 100 to 299
        part.items.push({id:i.toStr(),name:i.toStr(),type:"Audio"})
    end for
    queueReply({index:m.mix.serial,data:part},true)
    check(queue.items.count() = 300 and queue.original <> invalid and queue.index = 0 and not queueRunsOut(queue),"and mixes them all, with the one that plays first")
    mixSongs()
    check(queue.original = invalid and queue.index = 95,"turned off, the old order is back")
    queue.index = 290
    extendQueue(queue,part.items,200)
    check(queue.items.count() = 400 and queue.index = 190 and queue.items[190].id = "290","songs from long ago make room for new ones")
    m.mix = invalid
    m.item = invalid
    m.details = invalid
end sub

sub openLibraryFixture(collection as string)
    m.libraries = [{id:"l",name:"Library",collection:collection}]
    m.pageName = "home"
    m.menu = invalid
    m.detailsView = invalid
    openLibrary(2)
end sub

' A page of titles, with a number for all of them.
sub givePage(first as string, count as integer, total as integer, kind = "Movie" as string, start = 0 as integer)
    items = []
    for i = 0 to count-1
        items.push({id:first+i.toStr(),name:first+i.toStr(),type:kind,userData:{},imageTags:{}})
    end for
    onReplyOf("library",{items:items,totalRecordCount:total},start)
end sub

sub pressAll(keys as string)
    for each key in keys.split(" ")
        libraryKey(key)
    end for
end sub

sub useKey(key as string)
    for i = 0 to m.catalog.buttons.count()-1
        if m.catalog.buttons[i].key = key then m.grid.tool = i
    end for
    m.grid.focus = "tools"
    libraryKey("OK")
end sub

function asked() as string
    if m.top.request.url = invalid then return ""
    return m.top.request.url
end function

sub listPageChecks()
    m.memory = {}
    openLibraryFixture("movies")
    g = m.grid
    check(m.pageName = "library" and m.catalog.tabs.count() = 7 and g.focus = "bar" and m.catalog.buttons.count() = 4,"a library opens with its tabs and tools")
    givePage("f",14,60)
    check(m.catalog.buttons.count() = 7 and m.catalog.count.text = "60 items" and m.catalog.rail.visible,"the other tools and the letters come with the titles")
    pressAll("down down")
    check(g.focus = "tools" and g.tool = 0,"down leads past the tabs to the tools")
    pressAll("down right down")
    check(g.focus = "cards" and g.index = 8,"and to the titles")
    pressAll("up up")
    check(g.focus = "tools","up leads back to the tools")
    pressAll("up right right")
    check(g.focus = "tabs" and g.sections[g.section].key = "favorites" and instr(1,asked(),"filters=IsFavorite") > 0,"the tabs change as the highlight moves")
    givePage("x",0,0)
    check(m.catalog.quiet.message = m.words.library_empty and m.catalog.quiet.action = invalid,"an empty list says so")
    pressAll("down down")
    check(g.focus = "tools","there is nothing below the tools then")
    onReplyOf("library",invalid)
    check(m.catalog.quiet.message = m.words.error_unexpected and m.catalog.quiet.action <> invalid,"a failure can be tried again")
    g.total = invalid
    pressAll("down OK")
    check(instr(1,asked(),"startIndex=0") > 0 and m.grid.pages["0"].pending = true,"OK does that")
    pressAll("back back")
    check(m.pageName = "home" or m.pageName = "people","Back leads to the places and then to Home")
    openLibraryFixture("movies")
    givePage("f",14,14)
    pressAll("down down down")
    openLibraryCard({id:"b",name:"Group",type:"Folder"},false)
    check(m.grid.heading = "Group" and m.grid.focus = "cards" and instr(1,asked(),"parentId=b") > 0,"a folder has its name above its titles")
    givePage("s",2,2)
    libraryKey("back")
    check(m.grid.view.id = "l" and m.grid.focus = "cards" and m.grid.pages.count() = 1,"Back leads to the same place in the list")
    m.grid = invalid
end sub

' A device that plays what there is.
function deviceFixture() as object
    return {getRandomUUID:oneSession,getDisplayProperties:plainScreen,canDecodeVideo:canDecodeAny,canDecodeAudio:canDecodeAny,getVideoMode:plainMode}
end function

function plainScreen() as object
    return {}
end function

function plainMode() as string
    return "1080p"
end function

function canDecodeAny(question as object) as object
    return {result:true}
end function

sub drawKeys(top as float)
end sub

sub focusReadings()
end sub

sub focusKeys()
end sub

sub paintSearchLine()
end sub

sub keyHints()
end sub

sub aboutListChecks()
    m.memory = {}
    m.info = deviceFixture()
    openLibraryFixture("movies")
    givePage("f",14,14)
    m.item = {id:"film",type:"Movie",name:"Film",userData:{},people:[],genres:[]}
    m.details = invalid
    showTitle()
    openRelated({id:"g",name:"Drama",type:"Genre"},false)
    check(m.grid.heading = "Drama" and instr(1,asked(),"genreIds=g") > 0,"a genre leads to everything in it")
    openRelated({id:"tag",name:"R&B",type:"Group",query:"tags=",tag:"R&B"},false)
    check(instr(1,asked(),"tags=R%26B&") > 0,"a tag keeps its signs")
    libraryKey("back")
    check(m.pageName = "library" and m.grid.heading = "Drama","Back leads through the lists")
    libraryKey("back")
    check(m.pageName = "title" and m.item.id = "film" and m.trail.count() = 0,"and to the film")
    leaveTitle()
    check(m.pageName = "library" and m.grid.view.id = "l","and to where it was opened")
    m.grid = invalid
    openSearch()
    openRelated({id:"s",name:"Works",type:"Studio"},false)
    check(m.grid.heading = "Works" and m.find = invalid,"a studio opens from the search")
    libraryKey("back")
    check(m.pageName = "search" and m.grid = invalid,"and leads back there")
    m.find = invalid
    m.item = invalid
    m.details = invalid
end sub

sub openCollection(items as object, total = -1 as integer, play = false as boolean)
    m.memory = {}
    m.info = deviceFixture()
    m.trail = []
    m.find = invalid
    m.item = invalid
    m.details = invalid
    m.mix = invalid
    m.opened = invalid
    m.lastStop = invalid
    m.rows = []
    openLibraryFixture("movies")
    givePage("f",14,14)
    openLibraryCard({id:"set",name:"Set",type:"BoxSet"},play)
    onReplyOf("title",{id:"set",name:"Set",type:"BoxSet",childCount:items.count(),userData:{}})
    giveContents(items,total)
end sub

sub giveContents(items as object, total = -1 as integer, start = -1 as integer)
    if total < 0 then total = items.count()
    onReplyOf("contents",{items:items,totalRecordCount:total},start)
    m.opened = invalid
end sub

' One title for each word, such as Movie or Series, with the number of its place as its ID.
function heldFixture(kinds as string, start = 0 as integer) as object
    items = []
    for each kind in kinds.split(" ")
        number = (start+items.count()).toStr()
        items.push({id:number,name:kind+number,type:kind,seriesId:"show",userData:{},imageTags:{}})
    end for
    return items
end function

function manyFilms(count as integer, start = 0 as integer) as object
    items = []
    for i = start to start+count-1
        items.push({id:i.toStr(),name:"F"+i.toStr(),type:"Movie",userData:{},imageTags:{}})
    end for
    return items
end function

' What the page asked to be played, and what comes after it.
function lined() as string
    if m.playItem = invalid then return ""
    ids = [m.playItem.id]
    for each item in itemsOf(m.queue)
        ids.push(item.id)
    end for
    return ids.join(" ")
end function

function homeTitles() as string
    names = []
    for each row in m.rows
        names.push(row.title)
    end for
    return names.join(" ")
end function

' The answers to these count on every page, so they have a number of their own.
sub pinAnswer(kind as string, place as integer, data as dynamic, status = 200 as integer)
    m.top.reply = {kind:kind,turn:-1,status:status,index:m.pins.serial*100+place,data:data}
    onReply()
end sub

sub adviceAnswer(kind as string, place as integer, data as dynamic)
    onReplyOf(kind,data,m.suggested.serial*100+place)
end sub

function threeOf(name as string, kind = "Movie" as string) as object
    items = []
    for i = 1 to 3
        items.push({id:name+i.toStr(),type:kind,name:name,userData:{}})
    end for
    return items
end function

sub suggestedChecks()
    blankSession()
    m.pins = invalid
    m.suggested = invalid
    m.boot = {device:"test",version:"1"}
    m.plugin = true
    m.debug.askedAt = 0
    m.headings = {next_up:"Next"}
    next_ = {kind:"next_up",items:[{id:"n",type:"Episode",name:"N"}]}
    signedIn({server:"server",userId:"two",token:"test",serverId:"s",settings:{home_suggestions:["on",5&]}})
    m.configuration = invalid
    onReplyOf("home",{libraries:[],allLibraries:true,rows:[next_]})
    check(homeTitles() = "Next up" and m.suggested = invalid,"suggestions wait until it is known what is left out")
    data = configurationFixture()
    data.configuration.append({latestItemsExcludes:["o-ld"]})
    onReplyOf("wishes",data,m.sync.serial)
    check(m.top.request.kind = "advice" and asked().instr("includeHidden=true") > 0,"then the libraries come first")
    adviceAnswer("advice",0,{items:[{id:"f",collectionType:"movies"},{id:"s",collectionType:"tvshows"},{id:"old",collectionType:"tvshows"},{id:"m",collectionType:"music"}]})
    check(m.suggested.waiting = 3 and asked().instr("parentId=old") > 0 and asked().instr("includeItemTypes=Series") > 0,"of one that is left out only the names are asked for")
    adviceAnswer("advice",1,[{baselineItemName:"Alpha",recommendationType:"SimilarToRecentlyPlayed",items:threeOf("a")},{baselineItemName:"Beta",recommendationType:"SimilarToLikedItem",items:threeOf("b")}])
    adviceAnswer("advice",3,{items:[{id:"c9"}]})
    adviceAnswer("advice",2,{items:[{seriesId:"x",seriesName:"Xeno"},{seriesId:"x",seriesName:"Xeno"},{seriesId:"y",seriesName:"Yarn"}]})
    check(m.suggested.waiting = 2 and asked().instr("/Items/y/Similar") > 0,"what is like the series watched last")
    similar = threeOf("c","Series")
    similar.push({id:"c9",type:"Series",name:"Out",userData:{}})
    adviceAnswer("advice",4,{items:similar})
    check(homeTitles() = "Next up","nothing shows before all is there")
    adviceAnswer("advice",5,{items:threeOf("d","Series")})
    check(m.top.request.kind = "suggested" and asked().instr("ids=a1,a2,a3,c1,c2,c3,b1,b2,b3,d1,d2,d3&") > 0,"films and series take turns, without what is left out")
    items = threeOf("d","Series")
    items.append(threeOf("a"))
    items.append(threeOf("c","Series"))
    items.append(threeOf("b"))
    adviceAnswer("suggested",0,{items:items})
    check(homeTitles() = "Next up Because you watched Alpha Because you watched Xeno Because you like Beta Because you watched Yarn","they are below everything else")
    check(m.rows[1].items[0].id = "a1" and m.rows[1].shape = "poster" and m.boot.suggested.chosen.count() = 4,"in their order, and kept for the day")

    m.refresh = true
    refreshAfterStop()
    onReplyOf("home",{libraries:[],allLibraries:true,rows:[next_]})
    check(m.rows.count() = 5 and m.top.request.kind = "suggested","the same ones stay, and only their marks are asked for")
    adviceAnswer("suggested",0,{items:threeOf("a")})
    check(homeTitles() = "Next up Because you watched Alpha","one that is gone takes its row along")

    ' The app starts again.
    kept = m.boot.suggested
    m.suggested = invalid
    fetchSuggested()
    check(m.top.request.kind = "suggested","after a start they are those from before")
    m.boot.suggested = invalid
    m.suggested = invalid
    fetchSuggested()
    onReplyOf("advice",invalid,m.suggested.serial*100)
    check(m.suggested.basis = invalid,"a server that does not answer is asked again the next time")
    fetchSuggested()
    adviceAnswer("advice",0,{items:[]})
    check(m.suggested.chosen.count() = 0 and m.boot.suggested = invalid,"somebody new has none, and that is not kept")
    saveChoice("home_suggestions","off")
    m.boot.suggested = kept
    refreshAfterStop()
    onReplyOf("home",{libraries:[],allLibraries:true,rows:[next_]})
    check(homeTitles() = "Next up" and m.suggested = invalid,"and they can be turned off")
    m.pins = invalid
    suggestedForTwo(next_)
end sub

' Two people at one TV have them both.
sub suggestedForTwo(next_ as object)
    lists = {libraries:[],allLibraries:true,rows:[next_]}
    films = {items:[{id:"f",collectionType:"movies"}]}
    first = {server:"server",userId:"two",token:"test",serverId:"s",settings:{home_suggestions:["on",5&]}}
    second = {server:"server",userId:"three",token:"other",serverId:"s",settings:{home_suggestions:["on",5&]}}
    m.boot.suggested = invalid
    signedIn(first)
    onReplyOf("home",lists)
    onReplyOf("wishes",configurationFixture(),m.sync.serial)
    adviceAnswer("advice",0,films)
    adviceAnswer("advice",1,[{baselineItemName:"Alpha",recommendationType:"SimilarToRecentlyPlayed",items:threeOf("a")}])
    adviceAnswer("suggested",0,{items:threeOf("a")})
    check(homeTitles() = "Next up Because you watched Alpha","the first person has theirs")
    saveChoice("home_suggestions","off")
    refreshAfterStop()
    onReplyOf("home",lists)
    check(homeTitles() = "Next up","turned off, they are gone the next time Home is there")
    signedIn(second)
    onReplyOf("home",lists)
    m.top.request = {}
    onReplyOf("wishes",configurationFixture(),m.sync.serial)
    check(m.top.request.kind = "advice" and m.suggested.user = "three","somebody who is chosen next gets their own")

    adviceAnswer("advice",0,films)
    late = m.suggested.serial*100+1
    forgetAccount()
    m.boot.suggested = invalid
    first.settings = {home_suggestions:["on",5&]}
    signedIn(first)
    onReplyOf("home",lists)
    onReplyOf("wishes",configurationFixture(),m.sync.serial)
    adviceAnswer("advice",0,films)
    m.top.request = {}
    onReplyOf("advice",[{baselineItemName:"Theirs",recommendationType:"SimilarToRecentlyPlayed",items:threeOf("b")}],late)
    check(m.top.request.kind = invalid and m.boot.suggested = invalid,"what comes late for the one before is nobody else's")
    adviceAnswer("advice",1,[{baselineItemName:"Own",recommendationType:"SimilarToRecentlyPlayed",items:threeOf("c")}])
    check(m.boot.suggested.user = "two" and m.boot.suggested.chosen[0].title = "Because you watched Own","and does not get in the way")
    onReplyOf("advice",[],m.suggested.serial*100+1)
    check(m.boot.suggested.chosen.count() = 1,"the same answer once more is left alone")

    ' Another size, chosen at another TV.
    m.menu = invalid
    m.pageName = "home"
    m.homes = 0
    choicesReply({data:{customPrefs:{settings:formatJson({display_size:["largest",9999999999999&]})}}},true)
    check(setting(m.current,"display_size") = "largest" and m.homes = 1,"Home is there anew in the size chosen at another TV")
    m.pins = invalid
    m.suggested = invalid
end sub

sub pinnedChecks()
    m.item = invalid
    m.details = invalid
    m.grid = invalid
    m.tv = invalid
    m.pins = invalid
    m.menu = invalid
    m.libraries = []
    m.plugin = true
    m.words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    pins = [{id:"set",type:"BoxSet",name:"Old name",above:0},{id:"gone",type:"Playlist",name:"Gone",above:10},{id:"g",type:"Genre",name:"Drama",above:10}]
    signedIn({server:"server",userId:"two",token:"test",serverId:"s",settings:{pinned_rows:[formatJson(pins),5&]}})
    m.debug.askedAt = 0
    m.headings = {next_up:"Next"}
    onReplyOf("home",{libraries:[],allLibraries:true,rows:[{kind:"next_up",items:[{id:"n",type:"Episode",name:"N"}]}]})
    check(homeTitles() = "Next" and m.pins.rows.count() = 3 and m.top.request.kind = "pin","Home is there before anything that was pinned")
    pinAnswer("pinSections",0,{customPrefs:{}})
    pinAnswer("pin",0,{id:"set",name:"New name"})
    check(m.top.request.kind = "pinned" and asked().instr("parentId=set") > 0,"only of what is still there the server is asked what is in it")
    pinAnswer("pinned",0,{items:[{id:"f",type:"Movie",name:"F"}]})
    check(homeTitles() = "New name Next" and m.row = 1,"a row that comes in above leaves the highlight where it is")
    pinAnswer("pin",1,invalid,404)
    check(pinAt(pinnedRows(m.current),"gone") = -1 and pinnedRows(m.current).count() = 2,"what was deleted is forgotten")
    m.pageName = "title"
    pinAnswer("pin",2,{id:"g",name:"Drama"})
    pinAnswer("pinned",2,{items:[{id:"a",type:"Movie",name:"A"},{id:"b",type:"Series",name:"B"}]})
    check(homeTitles() = "New name Next Drama" and m.pageName = "title","an answer that comes while a title is open waits on Home")
    m.pageName = "home"
    m.refresh = true
    refreshAfterStop()
    onReplyOf("home",{libraries:[],allLibraries:true,rows:[{kind:"next_up",items:[{id:"o",type:"Episode",name:"O"}]}]})
    check(homeTitles() = "New name Next Drama","they stay where they are while Home is asked again")
    check(m.top.request.kind = "pin" and asked().instr("/Items/set?") > 0,"a genre keeps what it had")
    before = m.pins.serial
    pinAnswer("pinned",-100,{items:[]})
    check(homeTitles() = "New name Next Drama" and m.pins.serial = before,"an answer from before that is too late")
    togglePin({id:"g",type:"Genre",name:"Drama"})
    check(homeTitles() = "New name Next" and pinnedRows(m.current).count() = 1,"what is taken away goes at once")
    togglePin({id:"p",type:"Playlist",name:"P"})
    check(pinnedRows(m.current).count() = 2 and pinnedRows(m.current)[1].above = 10 and m.menu.lines.join(" ") = m.words.home_pinned,"something new goes to the bottom, and the page says so")
    m.menu = invalid
    pinAnswer("pin",1,{id:"p",name:"P"})
    pinAnswer("pinned",1,{items:[{id:"s",type:"Audio",name:"S"}]})
    check(homeTitles() = "New name Next P" and m.rows[2].shape = "square","and is there when Home comes back")
    movePinned("p",-1)
    check(homeTitles() = "P New name Next","it goes where the settings put it")
    movePinned("set","remove")
    check(homeTitles() = "P Next","or away")
    m.current = {userId:"three"}
    m.user = "three"
    pinAnswer("pinned",0,{items:[]})
    check(homeTitles() = "P Next","nobody gets what somebody else has pinned")
end sub

function tracksFixture() as object
    return [{type:"Video",index:0,codec:"h264"},{type:"Audio",index:1,language:"eng",localizedLanguage:"English",codec:"aac",channels:2},
        {type:"Audio",index:2,language:"ger",localizedLanguage:"German",codec:"aac",channels:2},{type:"Subtitle",index:3,language:"eng",localizedLanguage:"English",codec:"srt",isTextSubtitleStream:true},
        {type:"Subtitle",index:4,language:"ger",localizedLanguage:"German",codec:"pgssub"}]
end function

function sourceFixture(id as string) as object
    return {id:id,name:id,container:"mkv",runTimeTicks:6000000000&,defaultAudioStreamIndex:1,supportsDirectPlay:true,mediaStreams:tracksFixture()}
end function

function choiceLabels() as string
    labels = []
    for each choice in m.details.choices
        labels.push(choice.label)
    end for
    return labels.join(" | ")
end function

sub titleChoiceChecks()
    openCollection([],0)
    m.trail = []
    m.item = invalid
    m.details = invalid
    m.pageName = "library"
    openLibraryCard({id:"film",name:"Film",type:"Movie"},false)
    film = {id:"film",name:"Film",type:"Movie",userData:{},people:[{id:"p",name:"P",type:"Actor"}],mediaSources:[sourceFixture("film"),sourceFixture("cut")]}
    onReplyOf("title",film)
    onReplyOf("cut",invalid)
    onReplyOf("version",{id:"cut",userData:{}})
    page = m.details
    check(m.pageName = "title" and choiceLabels() = "Version: film | Audio: English, stereo | Subtitles: Off","the page says what will play")
    check(m.detailsView.head = m.s.headingHeight+m.s.actionHeight+m.s.choicesHeight+m.s.sectionGap,"the rows make room for the line")
    titleKeys("down")
    check(page.inChoices and page.section = 0 and m.menu = invalid,"below the buttons are the choices")
    titleKeys("right right right left")
    check(page.choice = 1 and page.action = 0,"the arrows go along that line only")
    titleKeys("down")
    check(not page.inChoices and page.section = 1,"below them are the rows")
    titleKeys("up")
    check(page.inChoices and page.section = 0 and page.choice = 1,"the way back up leads through the line")
    titleKeys("OK down OK")
    check(m.menu = invalid and m.item.picked.audio = 2 and choiceLabels() = "Version: film | Audio: German, stereo | Subtitles: Off" and page.inChoices,"a menu changes what stands there")
    titleKeys("right OK down down OK play")
    check(m.top.request.body.audioStreamIndex = 2 and m.top.request.body.subtitleStreamIndex = 4 and m.top.request.body.mediaSourceId = "film","Play asks for just that")
    source = sourceFixture("film")
    source.supportsDirectPlay = false
    source.transcodingUrl = "/Videos/film/master.m3u8"
    onReplyOf("intros",{items:[]})
    onReplyOf("stream",{playSessionId:"one",mediaSources:[source]})
    onReplyOf("stream",{playSessionId:"one",mediaSources:[source]})
    check(m.pageName = "video" and m.plan.heard = 2 and m.plan.shown = 4,"the player knows what it plays")
    m.playing = true
    m.video.position = 71
    useChoice({pick:"subtitles",value:3,name:"English"})
    check(m.pageName = "loading" and m.position = 71 and m.top.request.body.subtitleStreamIndex = 3 and m.top.request.body.startTimeTicks = 710000000&,"words that were drawn into the picture only go with a new stream, from the same place")
    onReplyOf("stream",{playSessionId:"two",mediaSources:[sourceFixture("film")]})
    m.video.availableAudioTracks = [{track:"a"},{track:"b"}]
    startTracks()
    check(m.video.audioTrack = "b" and m.captions.wanted = 3 and m.video.suppressCaptions and m.video.globalCaptionMode = invalid,"the player starts with what was chosen, and leaves the TV's own subtitles as they are")
    session = m.plan.session
    useChoice({pick:"audio",value:1,name:"English"})
    useChoice({pick:"subtitles",value:-1,name:"Off"})
    check(m.pageName = "video" and m.video.audioTrack = "a" and m.captions.wanted = invalid and m.captions.cues = invalid and m.plan.session = session,"what is in the file changes without a new stream")
    m.playing = false
    stopFilm(false)
    check(m.pageName = "title" and choiceLabels() = "Version: film | Audio: English, stereo | Subtitles: Off","the page has what was chosen in the player")
    page = m.details
    useChoice({pick:"audio",value:2,name:"German"})
    page.inChoices = true
    page.choice = 0
    titleKeys("OK down OK")
    check(m.item.sourceId = "cut" and asked().instr("/Items/cut?userId=") > 0,"another version is asked where somebody left it")
    check(m.item.picked = invalid and choiceLabels() = "Version: cut | Audio: English, stereo | Subtitles: Off","it forgets the tracks that were chosen for the other one")
    onReplyOf("versionPlace",{id:"cut",runTimeTicks:9000000000&,userData:{playbackPositionTicks:3000000000&}})
    check(m.item.runTimeTicks = 9000000000& and resumeAt(m.item) = 3000000000& and buttonKeys().startsWith("play restart"),"it goes on from its own place")
    titleKeys("up")
    check(not page.inChoices and page.section = 0,"above the line are the buttons")
end sub

sub titleKeys(keys as string)
    for each key in keys.split(" ")
        m.opened = invalid
        titleKey(key)
    end for
end sub

function buttonKeys() as string
    keys = []
    buttons = m.detailsView.buttons
    if m.item.type = "Season" then buttons = m.details.choices
    for each button in buttons
        keys.push(button.key)
    end for
    return keys.join(" ")
end function

sub collectionChecks()
    m.playItem = invalid
    openCollection(heldFixture("Movie MusicAlbum Episode Movie"))
    rows = m.details.rows
    check(m.pageName = "title" and rows.count() = 3 and rows[0].title = m.words.films and rows[1].shape = "wide" and rows[2].shape = "square","a collection has a row for each kind")
    check(buttonKeys() = "play shuffle watched favorite more","and the buttons of a title")
    titleKeys("down right down down OK")
    check(instr(1,asked(),"/Items/1?") > 0 and m.trail.count() = 1,"a card opens its page")
    leaveTitle()
    check(m.item.id = "set" and m.details.section = 3 and m.details.rows[0].column = 1,"Back finds the same card")
    leaveTitle()
    check(m.pageName = "library" and m.trail.count() = 0,"and then the list it was opened from")

    openCollection(manyFilms(23))
    book = m.details.book
    check(m.details.rows.count() = 1 and book.columns = 7 and book.total = 23,"one kind stands in rows below each other")
    titleKeys("down down right down down down")
    check(m.details.section = 1 and book.index = 22 and m.detailsView.shelves[0].first > 0,"the highlight moves through them to the end")
    titleKeys("channelup up")
    check(book.index = 1 and m.detailsView.shelves[0].first = 0,"and in larger steps")
    titleKeys("up")
    check(m.details.section = 0 and book.index = 1,"the buttons are above the first row")
    titleKeys("down OK")
    check(instr(1,asked(),"/Items/1?") > 0,"a card there opens its page as well")
    leaveTitle()
    check(m.details.section = 1 and m.details.book.index = 1,"and Back finds it again")

    m.top.request = {}
    openCollection(manyFilms(500),700)
    book = m.details.book
    check(book.size = 21 and book.total = 700 and instr(1,asked(),"startIndex=21&limit=21") > 0,"of a long one, the next page is asked for ahead")
    giveContents(manyFilms(21,21),700,21)
    check(gridCard(book,30).id = "30","and takes its place")
    titleKeys("down down down down")
    check(instr(1,asked(),"startIndex=42") > 0,"the next follows on the way")
    onReplyOf("contents",invalid,42)
    check(m.pageName = "title" and book.pages["2"].failed,"one that fails leaves the rest in sight")
    titleKeys("down down down OK")
    check(book.pages["2"].pending = true,"OK on an empty place asks again")
    leaveTitle()

    openCollection([])
    check(m.details.rows.count() = 0 and buttonKeys() = "favorite more","an empty one offers nothing to play")
    titleKeys("down play")
    check(m.details.section = 0 and m.details.shuffling <> true,"and nothing below the buttons")
    leaveTitle()
    collectionPlayChecks()
    collectionMarkChecks()
    leavingCollectionChecks()
end sub

sub collectionPlayChecks()
    openCollection(heldFixture("Movie Series MusicAlbum Movie"))
    titleKeys("OK")
    check(instr(1,asked(),"/Shows/1/Episodes") > 0 and m.details.shuffling,"Play asks for the episodes of a series")
    special = {id:"extra",name:"Extra",type:"Episode",seriesId:"1",parentIndexNumber:0}
    onReplyOf("inside",{items:[special,{id:"e1",name:"E1",type:"Episode",seriesId:"1",parentIndexNumber:1},{id:"e2",name:"E2",type:"Episode",seriesId:"1",parentIndexNumber:1}]})
    check(m.top.request.kind = "stream" and lined() = "0 e1 e2 3","everything to watch plays in the order of the collection")
    returnToTitle()
    check(m.pageName = "title" and m.item.id = "set" and m.details.shuffling = false,"and leads back to it")
    titleKeys("right OK")
    check(instr(1,asked(),"parentId=set") > 0 and instr(1,asked(),"sortBy=Random") > 0,"Shuffle lets the server mix it")
    onReplyOf("inside",{items:manyFilms(2,5)})
    check(lined() = "5 6","and plays that order")
    returnToTitle()
    titleKeys("OK")
    onReplyOf("inside",invalid)
    check(m.menu = invalid and tells(m.words.error_unexpected) and m.details.shuffling = false,"a failure is told")
    closeMenu()
    leaveTitle()

    m.playItem = invalid
    openCollection(manyFilms(3),3,true)
    check(m.top.request.kind = "stream" and lined() = "0 1 2","the Play key on its card starts it")
    returnToTitle()
    leaveTitle()

    m.playItem = invalid
    openCollection(heldFixture("MusicAlbum MusicAlbum"))
    titleKeys("play")
    check(instr(1,asked(),"includeItemTypes=Audio&parentId=0") > 0,"with nothing to watch, its songs play")
    onReplyOf("inside",songsFixture(2))
    check(instr(1,asked(),"parentId=1") > 0,"one album after the other")
    onReplyOf("inside",{items:[{id:"t",name:"T",type:"Audio"}]})
    check(queued() = "s1 s2 t @0" and lined() = "","in the order of the collection")
    stopSong()
    m.item = invalid
    m.details = invalid
    m.trail = []
end sub

' Whoever may change collections takes a title out where it stands.
sub leavingCollectionChecks()
    m.changeSerial = 0
    m.changing = {}
    openCollection(heldFixture("Movie Movie Movie Series"))
    page = m.details
    page.section = 1
    page.rows[0].column = 1
    m.collects = false
    onKeyEvent("options",true)
    check(menuNames().startsWith("Play, Details"),"nobody else is offered to")
    closeMenu()
    m.collects = true
    onKeyEvent("options",true)
    check(menuNames().startsWith("Play, Remove from this collection, Details"),"a title can be taken out of its collection")
    onReplyOf("cardFacts",{id:"1",name:"Movie1",type:"Movie",userData:{}},m.menu.serial)
    check(instr(1,menuNames(),"Remove from this collection") > 0,"also once the server has said more about it")
    m.top.request = {}
    picks("Remove from this collection")
    check(m.top.request.method = "DELETE" and asked().endsWith("/Collections/set/Items?ids=1") and page.rows[0].items.count() = 3,"the server is asked to")
    hears("cardLeave",403)
    check(page.rows[0].items.count() = 3 and tells(failureWords(403,m.words)),"it says why when it does not")
    onKeyEvent("options",true)
    picks("Remove from this collection")
    hears("cardLeave")
    check(m.top.request.kind = "contents" and m.pageName = "title","then what is in it is asked for again")
    items = heldFixture("Movie Movie Movie Series")
    items.delete(1)
    giveContents(items)
    row = m.details.rows[0]
    check(row.items.count() = 2 and row.items[row.column].id = "2" and m.details.section = 1,"with the highlight on the next one")
    check(m.item.childCount = 3,"and the heading counts one less")
    onKeyEvent("options",true)
    picks("Remove from this collection")
    openTitle("elsewhere",false)
    hears("cardLeave")
    check(m.trail.peek().details.stale = true,"a page that somebody has left meanwhile is asked for again on the way back")

    openCollection(heldFixture("Movie Series Video"))
    m.collects = true
    m.details.section = 1
    onKeyEvent("options",true)
    picks("Remove from this collection")
    hears("cardLeave")
    giveContents(heldFixture("Series Video",1))
    check(m.details.section = 1 and cardHere().id = "1","when the last of a kind goes the highlight is on the next kind")

    openCollection(manyFilms(20))
    m.collects = true
    m.details.section = 1
    m.details.book.index = 19
    onKeyEvent("options",true)
    picks("Remove from this collection")
    check(asked().endsWith("ids=19"),"so can one of a long list")
    hears("cardLeave")
    giveContents(manyFilms(19))
    check(m.details.book.total = 19 and m.details.book.index = 18,"which is one shorter then")

    openCollection(manyFilms(1))
    m.collects = true
    m.details.section = 1
    onKeyEvent("options",true)
    picks("Remove from this collection")
    hears("cardLeave")
    giveContents([])
    check(m.details.rows.count() = 0 and m.details.section = 0 and m.detailsView.empty.text = m.words.collection_empty_on_tv,"an empty one says how to add something")
    m.collects = false
    m.menu = invalid
end sub

sub collectionMarkChecks()
    openCollection(heldFixture("Movie Series"))
    m.top.request = {}
    titleKeys("right right OK")
    check(m.top.request.kind = "mark" and instr(1,asked(),"/UserPlayedItems/set") > 0,"Watched counts for all of it")
    onReplyOf("mark",{})
    check(m.top.request.kind = "contents" and m.item.userData.played,"then its titles are asked for again")
    titleKeys("down")
    seen = heldFixture("Movie Series")
    seen[0].userData.played = true
    giveContents(seen)
    check(m.details.section = 1 and m.details.rows[0].items[0].userData.played,"and get their marks where they stand")
    giveContents(heldFixture("Series"))
    check(m.details.rows.count() = 1 and m.details.book <> invalid and m.pageName = "title","fewer kinds change the page")

    m.top.request = {}
    m.lastStop = 7
    syncCard({id:"0",type:"Movie",name:"F",userData:{played:true}})
    renewContents()
    check(m.top.request.kind = invalid,"after a film the server hears of its end first")
    m.top.reply = {kind:"progress",turn:7,status:204,busy:false}
    onReply()
    check(m.top.request.kind = "contents","and then says what is left")
    m.item = invalid
    m.details = invalid
    m.trail = []
end sub

' Try again after the title came and what is in it did not.
sub failedPageChecks()
    for each kind in ["Playlist","MusicAlbum","BoxSet"]
        openLibraryFixture("movies")
        m.item = invalid
        m.details = invalid
        m.trail = []
        openTitle("x",false)
        onReplyOf("title",{id:"x",name:"X",type:kind,seriesId:"show",userData:{}})
        first = "contents"
        if kind = "Playlist" then first = "entries"
        if kind = "MusicAlbum" then first = "songs"
        if kind = "BoxSet" then onReplyOf(first,invalid,-1) else onReplyOf(first,invalid)
        check(m.pageName = "error",kind+": a failure has a page of its own")
        m.top.request = {}
        returnToTitle()
        check(m.top.request.kind <> invalid and m.pageName = "loading","Try again asks for a "+kind+" once more")
        m.item = invalid
        m.details = invalid
    end for
end sub

sub listMenuChecks()
    m.memory = {}
    m.info = deviceFixture()
    openLibraryFixture("movies")
    givePage("f",14,60)
    g = m.grid
    useKey("order")
    check(m.menu.title = m.words.sort and m.menu.index = 0 and m.menu.choices[0].detail = m.words.sort_turn,"the order in force is ticked and can turn around")
    pressAll("down OK")
    check(m.menu = invalid and g.left.order = "added" and instr(1,asked(),"sortBy=DateCreated,SortName&sortOrder=Descending") > 0,"another one orders the list")
    givePage("f",14,60)
    useKey("order")
    check(m.menu.index = 1,"the menu begins there next time")
    pressAll("up")
    pressAll("up OK")
    givePage("f",14,60)
    useKey("order")
    for i = 1 to 9
        libraryKey("down")
    end for
    libraryKey("OK")
    check(m.top.request.kind = "mixed","a random list asks for its order first")
    onReplyOf("mixed",{items:[{id:"c"},{id:"a"},{id:"b"}]})
    check(instr(1,asked(),"ids=c,a,b") > 0 and g.total = 3,"and then for its titles")
    onReplyOf("library",{items:[{id:"a",name:"A",type:"Movie"},{id:"c",name:"C",type:"Movie"}],totalRecordCount:2})
    check(gridCard(g,0).id = "c" and gridCard(g,1).id = "a" and gridCard(g,2) = invalid,"which keep that order")
    chooseOrder(g,"name",m.words)
    reloadLibrary()
    givePage("f",14,60)
    useKey("filter")
    check(m.menu.choices.count() = 10 and m.menu.choices[0].detail = m.words.any,"each group says what was chosen in it")
    pressAll("OK down OK")
    check(m.menu.within.group = "status" and m.menu.choices[1].ticked and not m.menu.choices[0].ticked,"a group stays open while someone chooses")
    m.top.request = {}
    libraryKey("back")
    check(instr(1,asked(),"filters=IsUnplayed") > 0 and m.menu.title = m.words.filter and m.menu.choices[0].detail = m.words.filter_is_unplayed and m.menu.choices.peek().reset = true,"the list follows once the group is left")
    pressAll("down down down OK")
    serial = m.menuSerial
    check(m.top.request.kind = "offered" and m.menu.fins <> invalid and m.menu.choices.count() = 0,"genres come from the server")
    libraryKey("OK")
    check(m.menu <> invalid and m.menu.fins <> invalid,"until then there is nothing to choose")
    onReplyOf("offered",{Genres:["Drama","Comedy"]},serial-1)
    check(m.menu.fins <> invalid and m.menu.choices.count() = 0,"an answer for an earlier menu is left alone")
    m.top.reply = {kind:"offered",turn:m.turn,index:serial,status:500}
    onReply()
    check(m.menu.fins = invalid and m.menu.said.message = m.words.error_unexpected and buttonsSaid() = "again report","when they do not come it says so")
    m.top.request = {}
    libraryKey("OK")
    check(m.top.request.kind = "offered" and m.top.request.index = serial and m.menu.said = invalid and m.menu.fins <> invalid,"and asks again")
    m.top.reply = {kind:"offered",turn:m.turn,index:serial,status:0}
    onReply()
    check(m.menu.said.message = m.words.error_server_unreachable and buttonsSaid() = "again","a server that is away gets no report")
    libraryKey("OK")
    onReplyOf("offered",{Genres:["Drama","Comedy"]},serial)
    check(m.menu.choices.count() = 2 and m.menu.within.index = 3 and m.menu.fins = invalid,"then they can be chosen")
    pressAll("OK back")
    check(m.menu.index = 3 and m.menu.choices[3].detail = "Drama" and instr(1,asked(),"genres=Drama") > 0,"both groups count")
    m.top.request = {}
    pressAll("OK back")
    check(m.top.request.url = invalid,"looking changes nothing")
    libraryKey("back")
    check(m.menu = invalid and m.grid.focus = "tools","Back leads to the tools")
    givePage("f",0,0)
    check(m.catalog.quiet.action <> invalid and m.catalog.buttons[1].label = m.words.filter_count.replace("{count}","2"),"nothing matches")
    pressAll("down OK")
    check(g.left.choices.count() = 0 and instr(1,asked(),"genres=") = 0,"which OK clears")
    g.offered = {}
    openGroup("genres",3)
    onReplyOf("offered",{},m.menuSerial)
    libraryKey("OK")
    check(m.menu.said.message = m.words.filter_nothing and buttonsSaid() = "" and m.menu.within.group = "genres","a group can be empty")
    pressAll("back back")
    givePage("f",14,60)
    useKey("look")
    libraryKey("OK")
    check(g.left.wide and listShape(g) = "wide" and m.menu.choices[0].detail = m.words.on,"wide pictures are a choice")
    pressAll("down OK")
    check(not g.left.names and m.menu.index = 1,"and so are the names below them")
    libraryKey("back")
    g.left.wide = false
    drawList()
    givePage("f",14,60)
    g.index = 2
    refreshLibrary()
    check(m.catalog.named.text = "f2","without those the highlighted one is named above")
    useKey("shuffle")
    check(m.top.request.kind = "playList" and instr(1,asked(),"sortBy=Random") > 0,"Shuffle asks for a mixed list")
    onReplyOf("playList",{items:[{id:"p",name:"P",type:"Movie",userData:{}},{id:"o",name:"O",type:"Folder"},{id:"q",name:"Q",type:"Movie",userData:{}}]})
    check(m.top.request.kind = "stream" and m.playItem.id = "p" and m.queue.count() = 1,"and plays what can be played")
    returnToTitle()
    check(m.pageName = "library" and m.queue = invalid and m.grid.index = 2,"afterwards the list is there again")
    useKey("play")
    onReplyOf("playList",{items:[]})
    check(m.pageName = "library" and m.notice <> invalid,"a list without films says so")
    useKey("surprise")
    onReplyOf("surprise",{items:[]},0)
    check(instr(1,asked(),"filters=IsPlayed") > 0,"with everything seen, a surprise is something seen")
    onReplyOf("surprise",{items:[{id:"z",name:"Z"}]},1)
    check(m.top.request.kind = "title" and instr(1,asked(),"/Items/z?") > 0,"it opens")
    m.grid.focus = "letters"
    m.grid.letter = 3
    m.pageName = "library"
    goToLetter()
    check(m.top.request.kind = "beforeLetter" and instr(1,asked(),"nameLessThan=C") > 0,"a letter is a place in the order of names")
    onReplyOf("beforeLetter",{totalRecordCount:20},m.grid.jump.serial)
    check(m.grid.index = 20 and m.grid.focus = "cards","the list goes there")
    chooseOrder(m.grid,"added",m.words)
    m.grid.letter = 3
    goToLetter()
    check(m.grid.starts = "C" and instr(1,asked(),"nameStartsWith=C") > 0,"in any other order it is a choice")
    goToLetter()
    check(m.grid.starts = invalid,"which the same letter takes back")
    m.grid = invalid
    m.item = invalid
end sub

sub rowPageChecks()
    m.memory = {}
    m.launched = false
    m.beacon = {}
    m.beaconClock = invalid
    m.posters = []
    openLibraryFixture("tvshows")
    pressAll("down right")
    g = m.grid
    check(g.sections[g.section].key = "suggestions" and g.waiting = 4 and m.catalog.quiet.message = m.words.connecting,"suggestions come in rows")
    onReplyOf("shelf",[{id:"n",name:"N",type:"Series"}],2)
    onReplyOf("shelf",{items:[]},0)
    onReplyOf("shelf",invalid,1)
    onReplyOf("shelf",{items:[{seriesId:"1",seriesName:"One"}]},3)
    check(g.waiting = 1 and g.rows = invalid and instr(1,asked(),"/Items/1/Similar") > 0,"what was watched leads to what is alike")
    onReplyOf("shelf",{items:[{id:"a",name:"A",type:"Series"},{id:"b",name:"B",type:"Series"},{id:"c",name:"C",type:"Series"}]},4)
    check(g.rows.count() = 2 and g.rows[1].title = m.words.because_watched.replace("{name}","One"),"rows without anything stay away")
    check(m.beacon.control = "start","a library without a Home before it counts as shown with its first rows")
    m.launched = true
    pressAll("down")
    check(g.focus = "cards" and g.row = 0,"there are no tools between")
    pressAll("down right")
    check(g.row = 1 and g.rows[1].column = 1 and m.catalog.shelves[0].row = 1 and m.catalog.shelves[0].active,"the row moves to the top")
    libraryKey("OK")
    check(m.top.request.kind = "title" and instr(1,asked(),"/Items/b?") > 0,"OK opens it")
    m.lastStop = 77
    libraryChanging(m.grid,"watched","progress",77)
    m.item = invalid
    leaveTitle()
    check(m.pageName = "library" and g.rows.count() = 2 and g.parts = invalid,"the rows wait for what the server keeps")
    m.top.reply = {kind:"progress",turn:77,status:204}
    onReply()
    check(g.rows.count() = 2 and g.waiting = 4,"and are asked for again while the old ones stay")
    onReplyOf("shelf",{items:[]},0)
    onReplyOf("shelf",{items:[]},1)
    onReplyOf("shelf",{items:[]},2)
    onReplyOf("shelf",{items:[]},3)
    check(g.rows.count() = 0 and g.focus = "tabs" and m.catalog.quiet.message = m.words.suggestions_empty,"nothing to suggest is no failure")
    pressAll("right")
    onReplyOf("shelf",{items:[{id:"e",name:"E",type:"Episode",premiereDate:CreateObject("roDateTime").toISOString()}]},0)
    check(g.rows.count() = 1 and g.rows[0].title = m.words.today,"what is expected stands below its day")
    chooseSection(5)
    onReplyOf("shelf",{items:[{id:"g",name:"Drama"},{id:"h",name:"Crime"}]},0)
    check(m.top.request.kind = "genreRow" and g.rows[0].items.count() = 1,"a genre asks for a few titles once it is near")
    onReplyOf("genreRow",{items:[{id:"t",name:"T",type:"Series"}]},0)
    check(g.rows[0].items.count() = 2 and g.rows[0].path = invalid,"and shows them after the way to all")
    g.focus = "cards"
    libraryKey("OK")
    check(m.grid.heading = "Drama" and instr(1,asked(),"genreIds=g") > 0 and m.grid.view.id = "l","that is a list of its own")
    libraryKey("back")
    check(m.grid.sections[m.grid.section].key = "genres" and m.grid.rows.count() = 2,"Back leads to the genres")
    chooseSection(1)
    for i = 0 to 3
        onReplyOf("shelf",invalid,i)
    end for
    check(m.catalog.quiet.message = m.words.error_unexpected and g.failed = 4,"without any answer it is a failure")
    pressAll("down OK")
    check(g.waiting = 4 and g.failed = 0,"which OK tries again")
    playsSongs(1)
    hideSong()
    openLibraryFixture("tvshows")
    pressAll("down right")
    for i = 0 to 3
        onReplyOf("shelf",invalid,i)
    end for
    leadsBack("library")
    pressAll("down OK")
    check(m.grid.waiting = 4,"and can be tried again")
    playsSongs(1)
    hideSong()
    openLibraryFixture("movies")
    openLibrary(m.libraries.count()+2)
    for i = 0 to m.grid.parts.count()-1
        onReplyOf("liked",invalid,i)
    end for
    onKeyEvent("options",true)
    songButton(7)
    check(m.top.request.kind = "songMark" and m.grid.changes.count() = 1,"a like is on its way")
    hideSong()
    leadsBack("favorites")
    blankSession()
end sub

' From the page of a song to its artist and back.
sub leadsBack(page as string)
    onKeyEvent("options",true)
    useCard({act:"open",id:"ann"},m.song.item)
    onReplyOf("title",{id:"ann",name:"Ann",type:"Person"})
    onKeyEvent("back",true)
    check(m.pageName = page and m.nowPlaying <> invalid and m.catalog.quiet.message = m.words.error_unexpected,"behind a song it still says why "+page+" did not come")
    hideSong()
end sub

sub songListChecks()
    m.memory = {}
    m.info = {getRandomUUID:oneSession}
    m.top.removeChild = removeSound
    m.top.createChild = childNode
    openLibraryFixture("music")
    chooseSection(5)
    songs = songsFixture(50)
    songs.totalRecordCount = 120
    onReplyOf("library",songs)
    g = m.grid
    check(m.catalog.list <> invalid and m.catalog.count.text = m.words.song_count_other.replace("{count}","120") and m.catalog.buttons.count() = 4,"songs are a list with tools of its own")
    g.focus = "cards"
    pressAll("down down down")
    check(g.index = 3 and m.catalog.list.lit,"down goes through them")
    libraryKey("left")
    check(g.focus = "tools","left leads to the tools, as the top can be far away")
    libraryKey("down")
    libraryKey("OK")
    check(m.hold <> invalid,"a song waits for OK to be let go")
    letGo("OK")
    check(m.mix.index = 3 and m.mix.items.count() = 50 and m.mix.source.next = 50 and m.mix.source.total = 120,"it plays from there, and the rest comes later")
    m.menu = invalid
    libraryKey("options")
    check(m.menu.card.id = "s4","a song has its menu here too")
    for i = 0 to m.menu.choices.count()-1
        if m.menu.choices[i].act = "favorite" then m.menu.index = i
    end for
    libraryKey("OK")
    check(m.top.request.kind = "mark" and instr(1,asked(),"/UserFavoriteItems/s4") > 0,"its heart goes to the server")
    onReplyOf("mark",{})
    check(gridCard(g,3).userData.isFavorite and m.marking = invalid,"and shows")
    useKey("shuffle")
    check(m.top.request.kind = "gather" and instr(1,asked(),"includeItemTypes=Audio") > 0 and instr(1,asked(),"sortBy=Random") > 0,"Shuffle mixes all of them")
    chooseSection(6)
    onReplyOf("library",{items:[{id:"g",name:"Baroque",type:"MusicGenre"}],totalRecordCount:1})
    check(m.catalog.tools = invalid and m.catalog.tiles[0].spelled <> invalid,"genres have their name as a picture and no tools")
    g.focus = "tabs"
    pressAll("down OK")
    check(m.grid.heading = "Baroque" and m.grid.whole.id = "g" and instr(1,asked(),"genreIds=g") > 0,"a genre shows its albums")
    givePage("a",2,2,"MusicAlbum")
    useKey("mix")
    check(instr(1,asked(),"/Items/g/InstantMix") > 0,"and can begin a mix")
    libraryKey("back")
    chooseSection(0)
    onReplyOf("shelf",{items:[]},0)
    onReplyOf("shelf",songsFixture(2),1)
    for i = 2 to 5
        onReplyOf("shelf",{items:[]},i)
    end for
    g.focus = "cards"
    libraryKey("OK")
    check(m.top.request.kind = "gather" and instr(1,asked(),"/Items/s1/InstantMix") > 0,"a song on its own is where a mix starts")
    m.mix = invalid
    m.song = invalid
    m.grid = invalid
end sub

sub liveRowChecks()
    openLiveFixture(true)
    tv = m.tv
    tv.tab = "programmes"
    view = {root:anyNode(),y:100,tabs:[],tools:[],rows:[],changes:0}
    tv.list = view
    startShelves(view,149)
    check(view.remaining = 6 and m.top.request.kind = "onShelf","programmes come in six rows")
    first = view.serial
    late = tv.now+600
    liveReply({kind:"onShelf",index:first+2,data:cardsFixture(["film"],late)},true)
    check(view.rows.count() = 0,"a row waits for those above it, so nothing moves under the highlight")
    liveReply({kind:"onShelf",index:first,data:cardsFixture(["a","b","c"],late)},true)
    liveReply({kind:"onShelf",index:first+1,data:{items:[]}},true)
    check(view.rows.count() = 2 and view.rows[0].title = m.words.on_now and view.rows[1].title = m.words.films,"rows keep their order and empty ones stay away")
    liveReply({kind:"onShelf",index:first-10,data:cardsFixture(["old"],late)},true)
    check(view.rows[0].items[0].id = "a" and view.remaining = 3,"an answer for an earlier visit is left alone")
    for i = 3 to 5
        liveReply({kind:"onShelf",index:first+i,data:{items:[]}},true)
    end for
    view.rows[0].column = 1
    m.top.request = {}
    tv.watch.now = 120000
    renewShelves()
    check(m.top.request.kind = invalid,"nothing is asked while everything is still on")
    tv.now = late
    renewShelves()
    check(m.top.request.kind = "onShelf" and view.rows.count() = 2,"what is over is renewed while the rows stay")
    liveReply({kind:"onShelf",index:view.serial,data:cardsFixture(["z","a","b"],late+3600)},true)
    check(view.rows[0].items[0].id = "a","renewed rows change all at once")
    liveReply({kind:"onShelf",index:view.serial+2},false)
    for each i in [1,3,4,5]
        liveReply({kind:"onShelf",index:view.serial+i,data:{items:[]}},true)
    end for
    check(view.rows[0].items[0].id = "z" and view.rows[0].column = 2,"the highlight stays with its programme")
    check(view.rows.count() = 2 and view.rows[1].items[0].id = "film","a row that could not be renewed stays as it was")
    openLiveFixture(false)
    m.tv.list = {root:anyNode(),y:100,tabs:[1,2,3],tools:[],rows:[],message:{},changes:0}
    m.tv.tab = "channels"
    m.tv.channels = []
    liveReply({kind:"filled",index:2,data:{items:[{}]}},true)
    check(m.tv.list.tabs.count() = 4 and m.tv.list.tabs[3].key = "schedule","a place with something in it joins for whoever may not record")
    m.tv = invalid
end sub

function growingFixture(more = {} as object) as object
    item = {id:"run",name:"Boats",type:"Recording",status:"InProgress",timerId:"t",channelName:"Two",userData:{}}
    item.append(more)
    return item
end function

sub stationsCome(names as object)
    items = []
    for each name in names
        items.push({id:lcase(name),name:name,type:"TvChannel"})
    end for
    onReplyOf("stations",{items:items,totalRecordCount:items.count()})
end sub

' OK on a recording in the making plays it from the beginning, wherever its card is.
sub growingCardChecks()
    m.tuneNumber = 0
    freshPage()
    openLiveFixture(true)
    m.pageName = "live"
    m.current = {userId:"one",name:"One"}
    tv = m.tv
    liveNow(tv)
    tv.tab = "recordings"
    showListing()
    onReplyOf("running",{items:[growingFixture()]},m.finding.serial)
    onReplyOf("activeTimers",{items:[]},m.finding.serial)
    m.top.request = {}
    presses("OK")
    p = tv.player
    check(p <> invalid and m.top.request.kind = "liveOpen" and m.top.request.item = "run" and m.top.request.recording = "run","OK under Recording now plays it at once, whatever the server leaves out")
    check(p <> invalid and p.station.id = "two","with its channel by name")
    if p <> invalid then leaveWatch()
    playRecording(growingFixture({channelName:"Gone"}))
    check(tv.player.recording.id = "run","or any channel, when nobody knows which it is")
    m.tv = invalid

    ' From Home, a search and the page of a title.
    freshPage()
    oneOnHome("latest_in",growingFixture())
    presses("OK")
    check(m.pageName = "live" and m.top.request.kind <> "title","on Home it has no page either")
    stationsCome(["One","Two"])
    check(m.tv.player <> invalid and m.tv.player.recording.id = "run","it plays from there")
    onKeyEvent("back",true)
    check(m.tv = invalid and m.pageName = "home","and Back leads to Home")
    openTitle("x",false)
    onReplyOf("title",{id:"x",name:"X",type:"Movie",userData:{}})
    onReplyOf("similar",{items:[growingFixture()]})
    m.details.section = 1
    presses("OK")
    stationsCome(["One","Two"])
    check(m.tv <> invalid and m.tv.player.recording.id = "run","so it does from the page of a title")
    exitLive()
    check(m.pageName = "title" and m.item.id = "x","which is there again after it")

    ' The plugin says only that it is a film.
    openTitle("run",false)
    onReplyOf("title",growingFixture())
    check(m.pageName = "live","what turns out to be one plays as well")
    stationsCome(["One","Two"])
    check(m.tv <> invalid and m.tv.player.recording.id = "run","from the beginning")
    exitLive()
    check(m.pageName = "title" and m.item.id = "x","with the way back to where its card was")
    leaveTitle()
    openTitle("run",false)
    onReplyOf("title",growingFixture())
    exitLive()
    check(m.pageName = "home","also on Home")
    cards = recordedCards({items:[{id:"done",name:"Done",type:"Recording"},growingFixture()]},false)
    check(cards.count() = 1 and not isGrowing(cards[0]),"what the server lists as recorded is not in the making")

    ' It says nothing of timers either.
    for each answer in ["running","no timer","no answer"]
        freshPage()
        now = CreateObject("roDateTime").asSeconds()
        oneOnHome("on_now",{id:"p",type:"Program",name:"Boats",channelId:"two",brief:true,startDate:guideIso(now-60),endDate:guideIso(now+3600)})
        presses("OK")
        tv = m.tv
        check(m.top.request.kind = "programmeInfo" and tv.lookup = true,"what is on is looked up while the channels are on their way")
        data = showingFixture(now-60,{})
        if answer = "running" then data.timerId = "t"
        if answer = "no answer" then data = invalid
        if answer = "no timer"
            stationsCome(["One","Two"])
            check(tv.player = invalid,"nothing starts before it is known")
            onReplyOf("programmeInfo",data)
        else
            onReplyOf("programmeInfo",data)
            stationsCome(["One","Two"])
        end if
        if answer = "running"
            check(tv.player = invalid and m.menu <> invalid and m.menu.action = "watchRecording","what is being recorded asks how to watch it, as without the plugin")
        else
            check(tv.player <> invalid and tv.player.station.id = "two" and m.menu = invalid,"everything else starts: "+answer)
        end if
        m.tv = invalid
        m.menu = invalid
    end for
    blankSession()
end sub

' The cards of what is on TV have menus of their own, in live TV and elsewhere.
sub broadcastChecks()
    m.top = anyNode()
    openLiveFixture(true)
    m.pageName = "live"
    m.notice = invalid
    m.heldCard = invalid
    m.hold = invalid
    tv = m.tv
    on = programmeCell(showingFixture(tv.now-60,{id:"on",name:"News",channelId:"one"}))
    later = programmeCell(showingFixture(tv.now+3540,{id:"later",channelId:"one"}))
    tv.append({cursor:tv.now,start:tv.now,limit:tv.now+90000,lastTick:0})
    tv.blocks[scheduleKey(0,tv.now)] = {rows:{one:[on,later]},loaded:0}
    tv.list = {root:anyNode(),y:100,tabs:[],tools:[],rows:[],message:{},changes:0,stack:anyNode(),index:0,remaining:0}
    tv.tab = "channels"
    onKeyEvent("OK",true)
    check(m.hold <> invalid and tv.player = invalid,"OK on a channel waits for what comes")
    heldOK()
    onKeyEvent("OK",false)
    check(m.menu.title = "One" and menuNames() = "Watch, Add to favourites, What's coming up","held it opens what can be done with the channel")
    check(m.top.request.kind = "cardFacts" and instr(1,m.top.request.url,"/Items/one?userId=") > 0,"and looks how things are")
    check(not tv.list.rows[0].outer.visible,"behind the menu the row is not lit")
    onKeyEvent("back",true)
    check(m.menu = invalid and tv.list.rows[0].outer.visible,"Back leads to the same row")
    onKeyEvent("options",true)
    picks("Add to favourites")
    check(m.top.request.kind = "stationMark" and m.top.request.method = "POST" and tv.marking,"the star opens it too, and the server hears of a favourite")
    onReplyOf("stationMark",{},0)
    check(tv.all[0].favorite and m.menu = invalid,"which stays where it is")
    onKeyEvent("options",true)
    onReplyOf("cardFacts",{id:"one",name:"One",type:"TvChannel",userData:{isFavorite:false}},m.menu.serial)
    picks("Add to favourites")
    check(m.top.request.method = "POST","a heart that was taken back on another device is given again, as the menu says")
    onReplyOf("stationMark",{},0)
    check(tv.all[0].favorite,"and the list knows it too")
    onKeyEvent("options",true)
    picks("What's coming up")
    page = topPage()
    check(page.kind = "channel" and page.station.id = "one","the page of the channel opens")
    page.asked = 0
    comingReply(page,{data:{items:[showingFixture(tv.now-60,{id:"on",name:"News",channelId:"one"})]}},true)
    onKeyEvent("right",true)
    onKeyEvent("options",true)
    check(m.menu.title = "News" and menuNames() = "Watch, Record, Record the series, Details, More on this channel","what is in its list has a menu as well")
    check(m.top.request.kind = "cardFacts" and instr(1,m.top.request.url,"/LiveTv/Programs/on?userId=") > 0,"the plan is asked for where the server has it")
    m.menu.index = 3
    onReplyOf("cardFacts",showingFixture(tv.now-60,{id:"on",name:"News",channelId:"one",timerId:"t",isSeries:false}),m.menu.serial)
    check(menuNames() = "Live, From the start, Stop recording, Details, More on this channel" and m.menu.index = 3,"the highlight stays on what it is on")
    picks("Stop recording")
    check(m.menu.action = "endRecording" and m.menu.index = 0,"it asks before it stops one")
    onKeyEvent("right",true)
    onKeyEvent("OK",true)
    check(m.top.request.kind = "timerChange" and m.top.request.method = "DELETE" and instr(1,m.top.request.url,"/LiveTv/Timers/t") > 0 and m.menu = invalid,"and then does")
    onReplyOf("timerChange",{})
    check(m.planning = invalid and m.notice <> invalid,"it says so")
    closePages()

    tv.tab = "guide"
    tv.cursor = tv.now+3600
    check(liveCard().id = "later" and liveCard().type = "Program","in the guide it is about what the highlight is on")
    tv.cursor = tv.now+8000
    check(liveCard().id = "one" and liveCard().type = "TvChannel","or about the channel where nothing is known")
    tv.focus = "tools"
    check(liveCard() = invalid,"the tools above have none")
    tv.focus = "cells"
    tv.list.shelves = []
    tv.list.rows = [{title:"Films",shape:"wide",kind:"programmes",first:0,items:[{id:"film",type:"Program",name:"Film",channelId:"one",startDate:guideIso(tv.now+60),endDate:guideIso(tv.now+3600)}],column:0}]
    openCardMenu(liveCard())
    check(menuNames() = "Record, Details, More on this channel","the rows have it")
    m.menu = invalid
    tv.list.rows[0].items = [{id:"r",type:"Recording",name:"r1",growing:true,timerId:"t9"}]
    openCardMenu(liveCard())
    check(m.menu = invalid and instr(1,m.top.request.url,"/LiveTv/Timers/t9") > 0,"a recording in the making is asked for its programme")
    timer = planFixture("t9")
    timer.append({programId:"p",status:"InProgress",startDate:guideIso(tv.now-60),endDate:guideIso(tv.now+3600)})
    onReplyOf("timerState",timer,m.changeSerial)
    check(m.menu.title = "Boats" and m.menu.choices[1].key = "fromStart","and has its menu")
    m.menu = invalid
    openCardMenu(liveCard())
    list = tv.list
    tv.list = invalid
    tv.player = {station:tv.all[0]}
    onReplyOf("timerState",timer,m.changeSerial)
    check(m.menu = invalid,"but not over a channel that was chosen meanwhile")
    tv.player = invalid
    tv.list = list
    openCardMenu(liveCard())
    tv.tab = "schedule"
    onReplyOf("timerState",timer,m.changeSerial)
    check(m.menu = invalid,"nor over another tab")
    tv.tab = "recordings"
    m.menu = invalid
    tv.list.rows[0].items = [{id:"r",type:"Recording",name:"Done",userData:{}}]
    openCardMenu(liveCard())
    check(menuNames() = "Play, Details, Mark as watched, Add to favourites, Add to a playlist","what is finished has the menu of a film")
    picks("Mark as watched")
    hears("cardMark")
    check(tv.list.rows[0].items[0].userData.played = true,"and its card has the mark")
    openCardMenu(liveCard())
    picks("Play")
    check(m.tv = invalid and m.top.request.kind = "title" and m.autoPlay and m.trail.count() = 1,"it plays without live TV")
    onKeyEvent("back",true)
    check(m.tv <> invalid and m.tv.left.station = "one" and m.trail.count() = 0,"Back leads to where it was")
    m.tv.now = tv.now
    m.tv.all = tv.all
    m.tv.channels = tv.all
    m.tv.cursor = tv.now
    m.tv.start = tv.now
    m.tv.limit = tv.now+90000
    m.tv.canRecord = true
    tv = m.tv
    reopenLive(tv.left)
    check(tv.list <> invalid and tv.focus = "cells" and tv.left = invalid,"with the list there was")
    tv.list.remaining = 0
    tv.list.shelves = invalid
    tv.tab = "schedule"
    byHand = plannedCell({id:"t2",name:"By hand",channelId:"one",startDate:guideIso(tv.now+60),endDate:guideIso(tv.now+3600)})
    tv.list.agenda = newAgenda(tv.list.root,"scheduleList",100,0,[])
    fillAgenda(tv.list.agenda,[later,byHand])
    check(liveCard().id = "later","so does what is planned")
    tv.list.agenda.index = 1
    openCardMenu(liveCard())
    onReplyOf("timerState",planFixture("t2"),m.changeSerial)
    check(m.menu.action = "timerPanel","what was set by hand has nothing but options")
    m.menu = invalid
    tv.tab = "series"
    tv.list.agenda = newAgenda(tv.list.root,"seriesList",100,0,[])
    fillAgenda(tv.list.agenda,[{id:"r",name:"Boats"}])
    openCardMenu(liveCard())
    check(m.menu.title = "Boats" and menuNames() = "Series recording options, Don't record the series","a rule has its options and its end")
    m.menu = invalid
    tv.canRecord = false
    check(liveCard() = invalid,"only for whoever may record")
    tv.canRecord = true
    tv.list = invalid
    tv.side = {root:anyNode()}
    tv.player = {station:tv.all[0]}
    check(liveCard().id = "one","the channels beside the picture have a menu")
    m.top.request = {}
    check(not onKeyEvent("options",true) and m.menu = invalid,"but over a channel the star belongs to the Roku")
    m.tv = invalid

    blankSession()
    m.policy = {isAdministrator:true}
    m.changeSerial = 0
    now = CreateObject("roDateTime").asSeconds()
    card = {id:"p",type:"Program",name:"Boats",channelId:"two",brief:true,startDate:guideIso(now-60),endDate:guideIso(now+3600)}
    oneOnHome("on_now",card)
    holds()
    check(m.pageName = "home" and menuNames() = "Watch, Details, More on this channel","on Home the menu is there at once with what the card knows")
    onReplyOf("cardFacts",{id:"p",type:"Program",name:"Boats",channelId:"two",isSeries:true,startDate:card.startDate,endDate:card.endDate},m.menu.serial)
    check(menuNames() = "Watch, Record, Record the series, Details, More on this channel" and m.menu.index = 0,"and the rest comes in")
    picks("Record")
    check(m.top.request.kind = "timerDefaults" and m.pageName = "home" and m.menu = invalid,"it is recorded from there")
    m.top.request = {}
    useShowing("recordSeries",programmeCell(card))
    check(m.top.request.kind = invalid,"one thing at a time")
    m.turn++
    m.top.reply = {kind:"timerChange",turn:m.turn-1,status:204,index:0}
    onReply()
    check(m.planning = invalid and m.notice <> invalid and m.pageName = "home","and that is told, wherever somebody has gone meanwhile")
    endNotice()
    useShowing("options",{id:"p",timer:"t"})
    onReplyOf("timerState",planFixture("t"),m.changeSerial)
    check(m.menu.action = "timerPanel","its options open over Home")
    onKeyEvent("OK",true)
    onKeyEvent("down",true)
    onKeyEvent("OK",true)
    check(m.top.request.document = "plan" and m.menu.action = "timerPanel","a choice is saved, and leads back to them")
    m.top.reply = {kind:"plan",turn:m.turn,status:500,index:0}
    onReply()
    check(m.notice <> invalid and m.pageName = "home","what was not saved is told")
    onKeyEvent("back",true)
    check(m.menu = invalid and m.pageName = "home","Back closes them")
    askTimer("options",{timer:"t"})
    openMenu("Other",[])
    onReplyOf("timerState",planFixture("t"),m.changeSerial)
    check(m.menu.title = "Other","an answer that comes too late opens nothing over something else")
    m.menu = invalid
    oneOnHome("films",{id:"r",type:"Recording",name:"r1",status:"InProgress",timerId:"t9",userData:{}})
    holds()
    check(m.menu = invalid and instr(1,asked(),"/LiveTv/Timers/t9") > 0,"what is being recorded is known on every page")
    timer.append({startDate:guideIso(now-60),endDate:guideIso(now+3600)})
    onReplyOf("timerState",timer,m.changeSerial)
    check(m.menu.title = "Boats" and menuNames() = "Live, From the start, Stop recording, Details, More on this channel","with the menu it has in live TV")
    m.menu = invalid
    oneOnHome("films",{id:"r",type:"Recording",name:"r1",status:"Completed",timerId:"t9",userData:{}})
    holds()
    check(menuNames() = "Play, Details, Mark as watched, Add to favourites, Add to a playlist","once it is finished it is a film")
    m.menu = invalid
    oneOnHome("on_now",card)
    m.menu = invalid
    holds()
    picks("Details")
    check(m.pageName = "live" and m.tv.way = "details" and m.tv.origin = "home","its page is in live TV")
    m.tv.all = [{id:"two",name:"Two",number:"2",favorite:false,dial:"2"}]
    launchStation(card,false)
    check(topPage().kind = "programme" and topPage().cell.id = "p" and m.tv.way = invalid,"which opens once the channels are here")
    overKey("back")
    check(m.tv = invalid,"and Back leads to Home")

    blankSession()
    m.pageName = "search"
    channel = {id:"two",type:"TvChannel",name:"Two",userData:{}}
    m.find = {focus:"results",selected:0,term:"two",history:[],loaded:true,rows:[{kind:"channels",title:"Channels",shape:"wide",column:0,first:0,items:[channel]}]}
    m.keyboardView = {shelves:[],stack:anyNode(),note:{}}
    presses("options")
    check(menuNames() = "Watch, Add to favourites, What's coming up","in the search the star opens the menu of a channel")
    picks("Add to favourites")
    check(m.top.request.kind = "cardMark" and instr(1,m.top.request.url,"/UserFavoriteItems/two") > 0 and m.pageName = "search","a favourite needs no other page")
    m.find = invalid
    endNotice()
end sub

' What belongs to a programme stands below it, and leads out of live TV and back.
sub programmeRowChecks()
    m.top = anyNode()
    openLiveFixture(true)
    m.trail = []
    m.item = invalid
    m.details = invalid
    m.find = invalid
    m.grid = invalid
    m.changing = {}
    tv = m.tv
    tv.cursor = tv.now
    later = tv.now+7200
    programmePage(programmeCell(showingFixture(later,{})))
    page = topPage()
    overKey("up")
    check(page.section = 0 and m.corner.spot = "person","without a story the corner is above the buttons")
    goToCorner("")
    overKey("down")
    check(page.section = 0,"and nothing below them")
    data = showingFixture(later,{overview:"On the sea",genres:["Drama","Crime","More"],officialRating:"12",productionYear:2024,people:[{id:"a",name:"Ann",type:"Actor",role:"Skipper"}]})
    liveReply({kind:"showing",index:page.serial,data:data},true)
    check(m.top.request.kind = "similar" and instr(1,m.top.request.url,"/Items/p/Similar?") > 0,"what is like it is asked for")
    liveReply({kind:"similar",index:page.serial,data:{items:[{id:"p",name:"Boats",type:"Program"},{id:"f",name:"Film",type:"Movie",userData:{}},{id:"s",name:"Show",type:"Series"},showingFixture(later+60,{id:"p2"}),{id:"x",name:"Song",type:"Audio"}]}},true)
    check(page.rows.count() = 2 and page.rows[0].title = m.words.cast_and_crew and page.rows[1].title = m.words.more_like_this and page.rows[1].items.count() = 3,"cast and crew come first, then what is like it, without itself")
    overKey("up")
    check(page.section = -1 and page.mark.visible and not page.buttons[0].lit,"up leads to the story")
    overKey("OK")
    check(m.menu.title = "Boats" and m.menu.lines.join("|") = "On the sea|Genres|Drama, Crime, More|Age rating|12|Year|2024","which can be read with the facts")
    listingMenuKey("back")
    overKey("down")
    overKey("down")
    overKey("down")
    check(page.section = 2 and not page.buttons[0].lit and page.view.shelves[1].active and page.view.offset > 0,"down leads through the rows")
    overKey("down")
    check(page.section = 2,"to the last one")
    liveReply({kind:"showing",index:page.serial,data:data},true)
    check(page.rows.count() = 2 and page.section = 2,"looking again changes nothing below")
    check(liveCard().id = "f","a card there has its menu")
    m.top.request = {}
    overKey("OK")
    check(m.tv = invalid and m.top.request.kind = "title" and m.trail.count() = 1,"a film has a page outside live TV")
    syncCard({id:"f",name:"Film",type:"Movie",userData:{played:true}},false)
    onKeyEvent("back",true)
    check(m.tv <> invalid and m.tv.left.pages.count() = 1 and m.pageName = "live","Back leads to live TV")
    m.tv.now = tv.now
    m.tv.all = tv.all
    m.tv.channels = tv.all
    m.tv.cursor = tv.now
    m.tv.canRecord = true
    reopenLive(m.tv.left)
    page = topPage()
    check(page.section = 2 and page.rows[1].items[0].userData.played and m.top.request.kind = "showing","to the same card, with the mark it has now")
    check(page.story = "On the sea" and page.genres = "12   Drama, Crime" and page.about.count() = 7,"and with its story before there is an answer")
    for each status in [503,404]
        m.top.reply = {kind:"showing",turn:m.turn,status:status,index:page.serial}
        onReply()
        check(page.gone <> true and page.isAway <> true and page.buttons[0].key <> "again" and page.section = 2,"a page that was there stays as it is, whatever comes later: "+status.toStr())
    end for
    dropCards(rowsInLive()[0],"f")
    layoutLive()
    check(page.rows[1].items.count() = 2,"what is deleted goes from there")
    page.rows[1].column = 1
    overKey("OK")
    check(m.tv.pages.count() = 2 and topPage().cell.id = "p2","another showing opens over it")
    overKey("back")
    openCardMenu(page.rows[0].items[0])
    picks("Play")
    check(m.top.request.kind = "subject" and m.pageName = "loading","everything of somebody can be played from there")
    m.top.reply = {kind:"subject",turn:m.turn,status:503,index:0}
    onReply()
    check(m.pageName = "live" and m.tv.left <> invalid,"and when that is nothing, the page is there again")
    m.tv = invalid
    m.trail = []
    endNotice()
end sub

' Live TV opens again after a title: the time and the channels are there.
sub liveIsBack(before as object)
    onReplyOf("tvClock",{responseTransmissionTime:guideIso(before.now)})
    items = []
    for each station in before.all
        items.push({id:station.id,name:station.name,channelNumber:station.number,userData:{isFavorite:station.favorite}})
    end for
    onReplyOf("stations",{items:items,totalRecordCount:items.count()})
    m.tv.canRecord = true
end sub

' A page about something at that time, with the film [f] below it and the highlight there.
sub aboveFilm(first as integer)
    programmePage(programmeCell(showingFixture(first,{})))
    likeProgramme(topPage(),{items:[{id:"f",name:"Film",type:"Movie",userData:{}}]})
    overKey("down")
end sub

function filmsFixture(count as integer) as object
    films = []
    for i = 0 to count-1
        films.push({id:"r"+i.toStr(),type:"Movie",name:"R"+i.toStr(),userData:{}})
    end for
    return {items:films}
end function

' What was open in live TV is there again as it was, whatever led out of it.
sub wayBackChecks()
    blankSession()
    openLiveFixture(true)
    m.pageName = "live"
    tv = m.tv
    tv.limit = tv.now+90000
    tv.all[1].favorite = true
    liveNow(tv)
    showListing()
    tv.filter = true
    tv.channels = [tv.all[1]]
    tv.showLive = false
    tv.cursor = tv.now+86400
    tv.start = tv.cursor-tv.cursor mod 1800
    aboveFilm(tv.cursor)
    presses("OK")
    check(m.tv = invalid and m.top.request.kind = "title","a film takes the place of live TV")
    onKeyEvent("back",true)
    liveIsBack(tv)
    onKeyEvent("back",true)
    check(m.tv.pages.count() = 0 and m.tv.cursor = tv.cursor and m.tv.start = tv.start,"below its programme the guide is still at tomorrow")
    check(m.tv.filter and m.tv.channels.count() = 1 and m.tv.channels[0].id = "two" and m.tv.focus = "cells","with the favourite channels")
    check(not m.tv.showLive and m.tv.showNew,"and its settings")
    onReplyOf("tvClock",{responseTransmissionTime:guideIso(tv.now+5)})
    check(m.tv.cursor = tv.cursor,"also when the clock comes last")
    liveNow(m.tv)
    m.tv.moved = false
    aboveFilm(tv.now+7200)
    presses("OK")
    onKeyEvent("back",true)
    tv.now += 3600
    liveIsBack(tv)
    check(m.tv.cursor = tv.now,"what stood at now goes on with the time")

    tv = m.tv
    closePages()
    tv.tab = "recordings"
    showListing()
    view = tv.list
    m.finding = invalid
    finishLiveRow(view.serial,filmsFixture(1).items,false)
    onReplyOf("onShelf",filmsFixture(9),view.serial+1)
    onReplyOf("onShelf",{items:[]},view.serial+2)
    view.index = 1
    view.rows[1].column = 6
    openCardMenu(liveCard())
    picks("Play")
    onKeyEvent("back",true)
    liveIsBack(tv)
    check(liveCard().id = "r6" and m.tv.focus = "cells","a card far down in the rows is lit again at once")
    view = m.tv.list
    m.finding = invalid
    onReplyOf("onShelf",filmsFixture(8),view.serial+1)
    check(view.rows[1].items.count() = 9,"what comes in meanwhile")
    finishLiveRow(view.serial,filmsFixture(1).items,false)
    onReplyOf("onShelf",{items:[]},view.serial+2)
    check(view.rows[1].items.count() = 8 and liveCard().id = "r6","does not move the highlight")
    onKeyEvent("OK",true)
    onKeyEvent("OK",false)
    check(m.tv = invalid and m.top.request.kind = "title","OK opens it")
    onReplyOf("title",{id:"r6",name:"R6",type:"Movie",userData:{},canDelete:true})
    titleGone(m.item,"r6")
    liveIsBack(tv)
    check(m.pageName = "live" and m.tv.tab = "recordings" and liveCard().id = "r7","and once it is deleted, the next one is lit")

    view = m.tv.list
    m.finding = invalid
    view.rows = [view.rows[1]]
    view.rows[0].items = [{id:"last",type:"Movie",name:"Last",canDelete:true,userData:{}}]
    view.rows[0].column = 0
    view.index = 0
    view.remaining = 0
    drawListing()
    check(view.stack.visible,"the last recording of all")
    deletesHere(liveCard())
    check(view.quiet.message = m.words.recordings_empty and not view.stack.visible,"leaves nothing but the words that there are none")

    tv = m.tv
    tv.tab = "guide"
    showListing()
    aboveFilm(tv.now+7200)
    page = topPage()
    page.related = invalid
    page.rows = []
    page.section = 0
    data = showingFixture(tv.now+7200,{people:[{id:"a",name:"Ann",type:"Actor",role:"Skipper"}]})
    onReplyOf("showing",data,page.serial)
    check(m.top.request.kind = "similar" and page.rows.count() = 1,"the cast is there before what is like it")
    overKey("down")
    presses("OK")
    onKeyEvent("back",true)
    liveIsBack(tv)
    page = topPage()
    onReplyOf("showing",data,page.serial)
    check(page.rows.count() = 1 and page.section = 1 and m.top.request.kind = "similar","whoever went on before it came finds it asked for again")
    onReplyOf("similar",{items:[{id:"f",name:"Film",type:"Movie"},showingFixture(tv.now+9000,{id:"q",channelId:"hidden"}),showingFixture(tv.now-60,{id:"on",channelId:"hidden"})]},page.serial)
    m.top.request = {}
    onReplyOf("showing",data,page.serial)
    check(page.rows.count() = 2 and m.top.request.kind = invalid,"once")
    overKey("down")
    page.rows[1].column = 1
    presses("OK")
    check(topPage().cell.id = "q" and m.tv.error <> true,"what is on later on a channel that is not in the list has its page")
    onKeyEvent("back",true)
    page.rows[1].column = 2
    m.notice = invalid
    presses("OK")
    check(m.tv.error <> true and m.notice <> invalid and topPage().cell.id = "p","what is on there now is told to be gone")
    onKeyEvent("up",true)
    check(page.section = 1,"and the page goes on")

    openLiveFixture(true)
    m.pageName = "live"
    tv = m.tv
    tv.place = 0
    tv.limit = tv.now+90000
    liveNow(tv)
    showListing()
    aboveFilm(tv.now+7200)
    presses("OK")
    onKeyEvent("back",true)
    liveIsBack(tv)
    onKeyEvent("back",true)
    check(m.tv <> invalid and m.tv.list <> invalid and m.tv.pages.count() = 0,"the guide that lay over a channel from Home is there again too")
    m.tv.focus = "tabs"
    onKeyEvent("up",true)
    check(m.tv.focus = "tabs","without the bar, which it never had")
    onKeyEvent("back",true)
    check(m.tv = invalid and m.pageName = "home","and Back from it leads to Home")
    blankSession()
end sub

' From a film to the page that it was opened from, which has a place of its own, or a channel below it.
sub wayBackToPlaceChecks()
    blankSession()
    m.info = deviceFixture()
    m.here = {}
    m.current.name = "One"
    p = channelOn()
    p.previous = m.tv.all[1]
    tv = m.tv
    tv.canRecord = true
    channelPage(tv.all[1])
    items = []
    for i = 1 to 80
        items.push(showingFixture(tv.now+i*3600,{id:"c"+i.toStr()}))
    end for
    onReplyOf("coming",{items:items,totalRecordCount:90},topPage().serial)
    page = topPage()
    page.side = false
    page.list.index = 70
    presses("OK")
    check(topPage().kind = "programme" and topPage().cell.id = "c71","one of the things that are coming up has its page")
    likeProgramme(topPage(),{items:[{id:"f",name:"Film",type:"Movie",userData:{}}]})
    overKey("down")
    presses("OK")
    check(m.tv = invalid,"a film below it takes the place of all that")
    onKeyEvent("back",true)
    liveIsBack(tv)
    check(m.tv.player <> invalid and m.tv.player.station.id = "one" and m.tv.player.previous.id = "two","the channel that was on comes back below the page")
    check(m.tv.pages.count() = 2 and topPage().kind = "programme","which is the one that was open")
    onKeyEvent("back",true)
    page = topPage()
    check(page.kind = "channel" and not page.side and page.list.entries[page.list.index].id = "c71","and what is coming up stands where it did")
    renewPage(page)
    check(instr(1,asked(),"&limit=91") > 0,"as much of it is asked for")
    onReplyOf("coming",{items:items,totalRecordCount:90},page.serial)
    check(page.list.index = 70 and not page.side,"so that it stays there")
    onKeyEvent("back",true)
    check(m.tv <> invalid and stationAlone(),"behind it is the picture")

    recording = recordingItem({id:"run",name:"Boats",timerId:"t"})
    chooseStation(m.tv.all[1],false,false,recording)
    m.tv.player.append({played:true,position:300,edge:900})
    showAgain(leaveLive())
    liveIsBack(tv)
    check(m.tv.player.recording.id = "run" and m.tv.player.resumeAt = 300,"a running recording goes on from where it was")
    aboveFilm(m.tv.now+7200)
    behind = leaveLive()
    startQueue(musicCards(songsFixture(1),true),0,false)
    showAgain(behind)
    liveIsBack(tv)
    check(m.song <> invalid and m.tv.player = invalid and m.tv.pages.count() = 1,"music that was chosen since plays on")
    stopSong()
    m.tv.list = invalid
    chooseStation(m.tv.all[0],false)

    rulePage("r","Boats")
    page = topPage()
    onReplyOf("rule",{id:"r",name:"Boats",recordAnyTime:true,recordAnyChannel:false,recordNewOnly:false},page.serial)
    onReplyOf("rulePlans",{items:[timerFixture("t1",tv.now+7200),timerFixture("t2",tv.now+9000)]},page.serial)
    page.side = false
    page.list.index = 1
    behind = leaveLive()
    showAgain(behind)
    liveIsBack(tv)
    page = topPage()
    check(page.kind = "rule" and page.rule.id = "r" and page.rows.count() > 0 and not page.side and page.list.index = 1,"so does the page of a series that is recorded")

    ' Left again before the channels are there.
    openLiveFixture(true)
    m.pageName = "live"
    m.current.name = "One"
    tv = m.tv
    tv.limit = tv.now+90000
    tv.all[1].favorite = true
    liveNow(tv)
    tv.filter = true
    filterChannels()
    showListing()
    tv.cursor = tv.now+86400
    tv.start = tv.cursor-tv.cursor mod 1800
    aboveFilm(tv.cursor)
    showAgain(leaveLive())
    showAgain(leaveLive())
    liveIsBack(tv)
    check(topPage() <> invalid and m.tv.filter and m.tv.cursor = tv.cursor,"whoever leaves again before live TV is back finds it as it was all the same")
    blankSession()
end sub

function timerFixture(id as string, first as integer) as object
    return {id:id,name:"Boats",type:"Timer",programId:"p"+id,channelId:"two",status:"New",startDate:guideIso(first),endDate:guideIso(first+1800)}
end function

sub deletesHere(card as object)
    askToDelete(card)
    listingMenuKey("right")
    listingMenuKey("OK")
    hears("cardGone")
end sub

sub doorChecks()
    m.poll = {control:""}
    m.server = "http://nas:8096"
    m.serverId = "0123456789"
    m.serverName = "Home"
    m.token = ""
    m.paragraphs = invalid
    startDoor()
    onReplyOf("code",{code:"123450",secret:"s0"})
    check(m.paragraphs = invalid,"the page for signing in waits for the people of the server")
    onReplyOf("public",[{id:"a",name:"A"}])
    check(m.pageName = "code" and m.poll.control = "start" and m.paragraphs.count() = 3,"a phone can read the number")
    check(instr(1,m.paragraphs[1],"With Everyfin on your phone, choose “Sign in a TV”") = 1,"it says how several people come in at once")
    onReplyOf("code",invalid,3)
    for each i in [1,2,4]
        onReplyOf("code",{code:"12345" + i.toStr(),secret:"s" + i.toStr()},i)
    end for
    check(m.door.unsaid = 1,"the code for a phone waits for all numbers")
    onReplyOf("code",{code:"123455",secret:"s5"},5)
    check(m.door.unsaid = 0 and saidNumbers(m.door.numbers).join(" ") = "123450 123451 123452 123454 123455","all that the server gave are in it")
    m.paragraphs = invalid
    startDoor()
    onReplyOf("code",invalid)
    onReplyOf("public",[{id:"a",name:"A"}])
    check(m.pageName = "code" and m.paragraphs = invalid,"a server without Quick Connect still has its people")
    whole = drawNotice()
    onReplyOf("branding",{loginDisclaimer:"<p>Ask <b>Ann</b> for an account.</p>[Rules](https://example.org)"})
    check(m.door.notice = "Ask Ann for an account." + chr(10) + "Rules","the server has something to say")
    check(abs(whole - drawNotice() - m.s.doorNotice - 2 * m.t.small.fontSize * m.t.small.height) < .1 and m.written = "Rules","which stands below the rest, and that ends above it")
    m.turn++
    m.door.notice = invalid
    m.top.request = {}
    resumeDoor()
    check(m.top.request.kind = "branding" and m.top.request.url = "http://nas:8096/Branding/Configuration","it is asked for again when somebody was quicker")
    onReplyOf("branding",{})
    check(m.door.notice = "" and m.pageName = "code","most have nothing to say")
end sub

function debugAnswer(period as string,remaining as integer) as object
    return {features:{debug:{v:[1],on:true,period:period,remainingMs:remaining,until:"2026-01-02T00:00:00+00:00",server:"12.4.0"}}}
end function

sub debugReplied(status as integer,data = invalid as dynamic)
    m.top.reply = {kind:"debug",turn:0,status:status,index:m.sync.serial,data:data}
    onReply()
end sub

sub aboutReplied(data as dynamic,status = 200 as integer)
    m.top.reply = {kind:"about",turn:0,status:status,index:m.sync.serial,data:data}
    onReply()
end sub

sub debugChecks()
    m.info = deviceFixture()
    m.info.append({getOSVersion:softwareFixture,getModelDisplayName:nameFixture,getModel:nameFixture,getConnectionType:nameFixture})
    m.look = clientLook()
    m.notice = invalid
    m.boot = {device:"test",version:"1"}
    m.item = invalid
    m.tv = invalid
    m.video = invalid
    m.playItem = invalid
    m.plugin = invalid
    film = {id:"n",type:"Movie",name:"N"}
    signedIn({server:"http://nas.example.org:8096",userId:"two",token:"test",serverId:"s"})
    onReplyOf("home",{libraries:[],allLibraries:true,rows:[{kind:"next_up",items:[film]}]})
    check(m.top.request.kind = "about" and m.pageName = "home","a plugin is asked about debug information once Home is there")
    m.top.request = {}
    m.refresh = true
    refreshAfterStop()
    onReplyOf("home",{libraries:[],allLibraries:true,rows:[{kind:"next_up",items:[film]}]})
    check(m.top.request.kind = "home","and not each time Home is asked again")
    m.debug.watch = {now:1000,totalMilliseconds:keyTime}
    m.debug.askedAt = 1000
    aboutReplied({features:{}})
    check(sharing() = invalid and m.beat.control <> "start","without an administrator who wants it nothing is sent")
    jot("Page home")
    aboutReplied(debugAnswer("p",20000))
    body = m.top.request.body
    check(m.notice <> invalid and m.beat.control = "start","this device says that it shares")
    check(m.top.request.kind = "debug" and body.period = "p" and body.number = 1 and len(body.stream) = 36,"the first part goes at once")
    check(instr(1,body.text,"with Jellyfin 12.4.0") > 0 and instr(1,body.text," Page home") > 0,"it starts with the device and what happened since signing in")
    jot("Asked http://nas.example.org:8096/Items?api_key=x with Token=""y"" at nas.example.org")
    first = body.text
    debugBeat()
    debugBeat()
    debugBeat()
    check(m.top.request.body.text = first,"one part goes at a time")
    debugReplied(500)
    sendDebug()
    check(m.top.request.body.number = 1 and m.top.request.body.text = first,"what did not arrive goes again as it was")
    debugReplied(200,{state:"ok"})
    body = m.top.request.body
    check(body.number = 2 and instr(1,body.text,"nas.example.org") = 0 and instr(1,body.text,"api_key") = 0 and instr(1,body.text,"y""") = 0,"the next part has neither addresses nor keys")
    debugReplied(200,{state:"ok"})
    m.top.request = {}
    sendDebug()
    check(m.top.request.kind = invalid,"without anything new nothing goes")
    m.top.reply = {kind:"title",turn:m.turn,status:502,index:0}
    onReply()
    check(m.top.request.kind = "debug" and instr(1,m.top.request.body.text,"ERROR No answer to title: 502") > 0,"an error goes at once")
    debugReplied(200,{state:"ok"})
    m.playItem = film
    m.pageName = "loading"
    m.top.request = {}
    jotFault("late")
    check(m.top.request.kind = invalid,"nothing goes while a video opens")
    m.playItem = invalid
    m.pageName = "settings"
    m.unnoted = true
    jotFault("quiet")
    check(m.top.request.kind = invalid,"nothing goes while nothing is noted, for it would name what is on")
    m.unnoted = false
    debugBeat()
    debugBeat()
    debugBeat()
    check(m.top.request.kind = "debug" and instr(1,m.top.request.body.text,"late") > 0 and instr(1,m.top.request.body.text,"quiet") = 0,"later what was there before goes, and nothing of what happened meanwhile")
    debugReplied(200,{state:"ok"})
    m.options = {page:"about",name:"About",index:0,trail:[{}],busy:false,failed:false}
    aboutReplied(debugAnswer("p",90000))
    m.debug.watch.now = 20999
    check(sharing() <> invalid and instr(1,sharingWords(),"2 January 2026") > 0,"the page about the app says until when")
    m.debug.watch.now = 21000
    check(sharing() = invalid and sharingWords() = "" and m.beat.control = "stop","it ends by itself, and a later answer cannot make it longer")
    m.debug.askedAt = 21000
    aboutReplied(debugAnswer("p",20000))
    check(sharing() = invalid,"what is over does not start again")
    aboutReplied(debugAnswer("q",20000))
    stream = m.top.request.body.stream
    check(m.top.request.body.number = 1 and stream <> body.stream,"another collection counts from the start")
    declineDebug()
    check(sharingWords() = "" and m.top.request.kind = "declined" and m.top.request.declined.two = "q","turned off here, it stays off")
    jotFault("private")
    debugReplied(200,{state:"ok"})
    check(m.top.request.body.off = true and m.top.request.body.text = invalid,"the server hears that alone")
    debugReplied(200,{state:"ok"})
    check(sharing() = invalid and m.top.request.kind = "about","and is asked what holds now")
    m.debug.askedAt = -1
    m.top.request = {}
    signedIn({server:"http://nas.example.org:8096",userId:"two",token:"test",serverId:"s"})
    m.debug.askedAt = 0
    m.notice = invalid
    aboutReplied(debugAnswer("q",20000))
    check(m.notice = invalid and m.top.request.body.off = true,"after signing in again as well")
    debugReplied(404)
    check(sharing() = invalid and m.top.request.kind = "about","a collection that is gone is asked about once more")
    m.debug.share = invalid
    aboutReplied(debugAnswer("r",20000))
    check(sharing() <> invalid,"another one is a new question")
    old = m.top.request
    signedIn({server:"http://other:8096",userId:"three",token:"else",serverId:"o"})
    check(m.beat.control = "stop" and sharing() = invalid and m.journal.added < 2,"nothing of one person goes to the server of another")
    m.turn++
    m.top.reply = {kind:"debug",turn:0,status:200,index:-1,data:{state:"ok"}}
    onReply()
    check(sharing() = invalid,"a late answer changes nothing")
    m.debug.askedAt = 0
    aboutReplied(debugAnswer("s",20000))
    debugReplied(200,{state:"ok"})
    debugReplied(200,{state:"ok"})
    m.playing = true
    m.plan = {method:"DirectStream"}
    m.video = {state:"playing",position:30.5,hasField:noField,observeField:ignoreFields2}
    m.video.downloadedSegment = {segSize:1000000,segStart:36,segDuration:"6000"}
    countVideo(m.video)
    segmentCame({getData:segmentFixture})
    m.debug.watch = {now:100,totalMilliseconds:keyTime}
    debugBeat()
    debugBeat()
    check(m.journal.lines.peek().instr("Playback DirectStream at 30 s, buffer 11 s, incoming ? bit/s, dropped ?") > 0,"a video is looked at every ten seconds")
    segmentCame({getData:segmentFixture})
    m.video.decoderStats = {frameDropCount:4}
    m.debug.share.before.dropped = 1
    m.debug.watch.now = 2100
    lookAtVideo(m.debug.share)
    check(m.journal.lines.peek().instr("incoming 4000000 bit/s, dropped 3") > 0,"from then on it says what came in between")
    m.video = invalid
    m.pageName = "settings"
    sendReport("12.4.0")
    check(m.top.request.kind = "report" and instr(1,m.top.request.body,"Everyfin 1 on test (test), Roku OS 12.0.0") = 1,"a report by hand is plain text")
    onReplyOf("report",{fileName:"upload_1.log"})
    check(m.menu.title = m.words.report_sent and instr(1,m.menu.lines.join(" "),"upload_1.log") > 0,"it says where to find that")
    m.menu = invalid
    endJournal()
end sub

function segmentFixture() as object
    return {segSize:1000000}
end function

function noField(name as string) as boolean
    return false
end function

function softwareFixture() as object
    return {major:"12",minor:"0",revision:"0"}
end function

function nameFixture() as string
    return "test"
end function

sub neighbour(id as string,name as string)
    m.top.reply = {kind:"neighbour",turn:0,status:200,index:m.choose.serial,data:{id:id,name:name,address:"http://"+id+":8096"}}
    onReply()
end sub

function serverNames() as string
    names = []
    for each row in m.choose.rows
        names.push(row.name)
    end for
    return names.join(" ")
end function

sub approves(numbers as object, gone = [] as object)
    turn = m.turn
    for i = 0 to 5
        if m.door.asked = 0 then exit for
        if not m.door.numbers[i].open then continue for
        status = 200
        if i < gone.count() and gone[i] then status = 404
        data = {authenticated:i < numbers.count() and numbers[i]}
        if status = 404 then data = invalid
        m.top.reply = {kind:"poll",turn:turn,status:status,index:i,data:data}
        onReply()
    end for
end sub

sub enters(index as integer, id as string)
    m.top.reply = {kind:"guest",turn:m.turn,status:200,index:index,data:{accessToken:"t" + index.toStr(),user:{id:id,name:"Person " + id}}}
    onReply()
end sub

sub openGuests()
    m.pageName = ""
    m.people = []
    startDoor()
    for i = 0 to 5
        onReplyOf("code",{code:"12345" + i.toStr(),secret:"s" + i.toStr()},i)
    end for
    onReplyOf("public",[])
end sub

function namesOf(people as object) as string
    names = []
    for each person in people
        names.push(person.userId + ":" + person.token)
    end for
    return names.join(" ")
end function

sub saves()
    while m.change <> invalid
        m.top.reply = {kind:"remember",turn:m.turn,status:204}
        onReply()
    end while
end sub

sub guestChecks()
    people = m.people
    persist = m.persist
    m.persist = true
    m.launched = true
    m.dialogOpen = false
    m.notice = invalid
    m.server = "http://nas:8096"
    m.serverId = "k"
    m.serverName = "Home"
    openGuests()
    pollCode()
    check(m.door.asked = 2 and m.top.request.kind = invalid,"two numbers are enough while nobody comes, and no secret stays behind")
    pollCode()
    check(m.door.asked = 2,"nobody is asked twice at the same time")
    approves([false,true])
    check(m.door.busy,"whoever is approved is let in")
    m.poll.control = ""
    enters(1,"b")
    check(m.door.goOn <> invalid and m.door.asked = 5 and m.poll.control = "","once somebody comes all others are asked")
    approves([false,false,true])
    enters(2,"c")
    approves([])
    check(m.poll.control = "start" and m.door.leaving <> true,"without the first one others may still come")
    pollCode()
    approves([true])
    enters(0,"a")
    approves([])
    check(m.door.leaving and m.pageName = "code","the first number ends it, with time to see who is there")
    pollCode()
    saves()
    check(namesOf(m.people) = "a:t0 b:t1 c:t2" and m.current.userId = "a" and m.token = "t0","everybody is in, and the first one watches")

    check(m.late.numbers.count() = 3,"the other numbers are still good")
    askForLate()
    m.top.reply = {kind:"latePoll",turn:m.late.serial,status:200,index:0,data:{authenticated:true}}
    onReply()
    m.top.reply = {kind:"latePoll",turn:m.late.serial,status:404,index:1}
    onReply()
    m.change = {}
    m.top.reply = {kind:"lateIn",turn:m.late.serial,status:200,index:0,data:{accessToken:"late",user:{id:"d",name:"D"}}}
    onReply()
    check(m.people.count() = 3,"somebody who comes late waits while people are being saved")
    m.change = invalid
    askForLate()
    check(namesOf(m.people) = "a:t0 b:t1 c:t2 d:late" and m.top.request.kind = invalid and m.notice <> invalid and m.current.userId = "a","then they join, and it says so")
    endNotice()
    m.late.unsaid = 0
    m.late.arrived.push({userId:"a",name:"A",token:"again",server:"http://nas:8096",serverId:"k"})
    addLate()
    check(m.token = "again" and m.current.token = "again" and m.people.count() = 4,"whoever watches goes on with their newest sign-in")
    for each number in m.late.numbers
        number.open = false
    end for
    askForLate()
    check(m.late = invalid,"it ends with the numbers")

    openGuests()
    pollCode()
    approves([true])
    enters(0,"a")
    approves([])
    check(m.change <> invalid,"one person alone goes in at once")
    saves()
    endLate()
    openGuests()
    pollCode()
    approves([false,true])
    enters(1,"b")
    approves([])
    signInKey("OK")
    check(m.change <> invalid,"nobody has to wait for others")
    saves()
    endLate()
    openGuests()
    pollCode()
    approves([true,true])
    enters(0,"a")
    enters(1,"a")
    approves([])
    saves()
    check(namesOf(m.people) = "a:t1","whoever is let in twice is there once, with the last sign-in")
    endLate()
    openGuests()
    pollCode()
    approves([],[true])
    check(m.door.unsaid = 6 and m.pageName = "code","numbers that are too old make way for new ones")
    openGuests()
    pollCode()
    approves([true])
    m.top.reply = {kind:"guest",turn:m.turn,status:403,index:0}
    onReply()
    check(m.pageName = "code" and m.door.code = "" and m.door.message = m.words.sign_in_error_refused,"a server that refuses them says so")
    m.people = people
    m.persist = persist
end sub

sub typeKeys(keys as object)
    for each key in keys
        onKeyEvent(key,true)
    end for
end sub

sub typingChecks()
    m.door = {numbers:[],unsaid:0,index:0,code:"",message:"",people:[{name:m.words.another_person,icon:"add"}]}
    m.pageName = "code"
    signInKey("OK")
    check(m.pageName = "typing" and m.typing.key = "username" and m.typing.rows.count() = 5 and m.typing.line.text = "","somebody else types their name first")
    typeKeys(["OK","right","OK","down","OK"])
    check(m.typing.text = "qws" and m.typing.line.text = "qws","the keys type what is on them")
    typeKeys(["down","down"])
    check(m.typing.rows[4][m.typing.column].key = "shift","below them is the wide key that is nearest")
    typeKeys(["OK"])
    check(m.typing.shifted and m.typing.rows[1][0].text = "Q","one key makes them capitals")
    typeKeys(["up","OK"])
    check(m.typing.text = "qwsZ" and not m.typing.shifted,"for one letter")
    typeKeys(["down","right","OK"])
    check(m.typing.rows[1][0].text = "!" and m.typing.rows[4][1].text = "abc","another one has the signs")
    typeKeys(["right","OK","right","OK","backspace"])
    check(m.typing.text = "qws","a space, and what takes away")
    typeKeys(["Lit_é","Lit_ ","right","OK"])
    check(m.pageName = "typing" and m.typing.key = "password" and m.door.username = "qwsé" and m.typing.text = "","Done leads to the password, without the space that a phone adds")
    typeKeys(["Lit_a","Lit_b"])
    check(m.typing.line.text = "••","a password is not to be read")
    m.top.request = {}
    typeKeys(["play"])
    check(m.typing = invalid and m.top.request.kind = invalid and m.pageName = "code","it goes to the server and stays nowhere")
    check(m.door.signing and m.fins <> invalid,"the fins say that it is on its way, on the page where it was chosen")
    before = m.door.index
    signInKey("down")
    signInKey("OK")
    check(m.pageName = "code" and m.door.index = before,"until then nothing else can be chosen")
    signInFailed(401)
    check(not m.door.signing,"then somebody can choose again")
    check(m.pageName = "code" and m.door.message = m.words.sign_in_error_password,"a wrong one says so")
    signInKey("OK")
    typeKeys(["play"])
    check(m.pageName = "code","without a name nothing happens")
    signInKey("OK")
    typeKeys(["back"])
    check(m.pageName = "code" and m.typing = invalid,"Back leads to the page for signing in")
    submitLogin("ab")
    signInFailed(403)
    check(m.door.message = m.words.sign_in_error_refused,"somebody who may not come in now hears that")
    submitLogin("ab")
    check(m.door.message = "","another try begins without it")
    signInFailed(503)
    check(m.door.message = m.words.error_server_unreachable,"a server that is away is no wrong password")
    submitLogin("ab")
    signInKey("back")
    check(m.pageName = "servers" and m.leaving <> invalid,"Back does not wait, and whoever comes in after all is signed out")
    m.leaving = invalid
    m.door = invalid
end sub

sub forgets(name as string)
    m.pageName = ""
    startDoor()
    for i = 0 to 5
        onReplyOf("code",{code:"12345" + i.toStr(),secret:"s"},i)
    end for
    onReplyOf("public",[])
    typeKeys(["down","OK"])
    m.typing.text = name
    typeKeys(["play"])
end sub

sub resetChecks()
    forgets("Zoë ")
    check(m.pageName = "loading" and m.top.request.kind = "forgot" and m.top.request.body.enteredUsername = "Zoë","somebody without their password says who they are")
    onReplyOf("forgot",{action:"PinCode",pinFile:"/config/reset.json"})
    check(m.pageName = "typing" and m.typing.key = "pin","they type the PIN that the server has written down")
    m.typing.text = "a1-b2 c3"
    typeKeys(["play"])
    check(m.door.pin = "A1B2C3" and m.top.request.kind = invalid,"as the server has written it, and it does not stay behind")
    m.top.reply = {kind:"redeem",turn:m.turn,status:404,index:0}
    onReply()
    check(m.pageName = "typing" and m.typing.key = "pin","a wrong one can be typed again")
    m.typing.text = "A1B2C3"
    typeKeys(["play"])
    onReplyOf("redeem",{success:true})
    check(m.pageName = "code" and m.menu.answers.count() = 1 and m.menu.action = "reset","it says that this is the password now")
    pollCode()
    check(m.door.busy <> true and m.poll.control = "start","nobody comes in the way while that is read")
    typeKeys(["OK"])
    check(m.menu = invalid and m.door.signing and m.door.proof and m.door.pin = invalid,"and signs them in with it")
    forgets("Zoë")
    onReplyOf("forgot",{action:"ContactAdmin"})
    check(m.pageName = "code" and m.menu.action = "","or whom to ask")
    typeKeys(["back"])
    check(m.menu = invalid and m.pageName = "code","after which the page is there again")
    forgets("Zoë")
    m.top.reply = {kind:"forgot",turn:m.turn,status:403,index:0}
    onReply()
    check(m.menu <> invalid,"a server may not allow it")
    typeKeys(["OK"])
    forgets("Zoë")
    onReplyOf("forgot",invalid)
    check(m.pageName = "code" and m.menu = invalid and m.door.message = m.words.error_unexpected,"anything else is a failure")
    m.door = invalid

    askQuestion("Title","",["No","Yes"],"test")
    check(m.menu.answers[0].caption.color = m.c.onFocus and m.menu.answers[1].caption.color = m.c.text,"the first answer is lit")
    check(questionKey("right") and m.menu.index = 1 and m.menu.answers[1].caption.color = m.c.onFocus and m.menu.answers[0].caption.color = m.c.text,"then the one beside it")
    check(questionKey("right") and m.menu.index = 1 and not questionKey("OK") and questionKey("back") and m.menu = invalid,"OK is for whoever has asked")
end sub

function dubbed(id as string, seriesId as dynamic, first as integer) as object
    streams = [
        {type:"Video",index:0}
        {type:"Audio",index:first,language:"eng",displayTitle:"English",codec:"aac"}
        {type:"Audio",index:first+1,language:"jpn",displayTitle:"Japanese",codec:"aac"}
        {type:"Subtitle",index:first+2,language:"eng",displayTitle:"English",codec:"subrip",isTextSubtitleStream:true}
        {type:"Subtitle",index:first+3,language:"ger",displayTitle:"German",codec:"subrip",isTextSubtitleStream:true}
    ]
    item = {id:id,name:id,type:"Episode",mediaSources:[{id:id,mediaStreams:streams}],userData:{}}
    if seriesId = invalid then item.type = "Movie" else item.seriesId = seriesId
    return item
end function

' A page of its own for each part, with nothing left of the one before.
sub blankSession()
    m.top = anyNode()
    m.libraries = []
    m.shelves = []
    m.menu = invalid
    m.notice = invalid
    m.changing = {}
    m.tv = invalid
    m.song = invalid
    m.nowPlaying = invalid
    m.trail = []
    m.item = invalid
    m.details = invalid
    m.grid = invalid
    m.find = invalid
    m.features = {}
    m.policy = invalid
    m.unnoted = false
    m.signs = []
    m.rows = []
    m.row = 0
    m.bar = -1
    m.current = {userId:"one",name:"One"}
    m.sync = invalid
    m.user = "one"
    m.server = "http://nas:8096"
    m.opened = invalid
    m.keyboardView = invalid
    m.avatarEdge = {}
    m.lastStop = invalid
    m.nav = {places:[],search:actionButton(anyNode(),{key:"search",icon:"search",label:""},0,0,true),strip:anyNode(),width:0,offset:0}
end sub

sub oneOnHome(kind as string, card as object)
    m.pageName = "home"
    m.headings = {latest_in:"New",films:"Films",continue_watching:"C",next_up:"N",episodes:"E",on_now:"O"}
    m.rows = [{kind:kind,title:"New",shape:"wide",column:0,first:0,items:[card]}]
end sub

sub presses(key as string)
    m.opened = invalid
    onKeyEvent(key,true)
    onKeyEvent(key,false)
end sub

sub deletes(card as object)
    askToDelete(card)
    menuKey("right")
    menuKey("OK")
    hears("cardGone")
end sub

sub afterDeletionChecks()
    blankSession()
    m.find = {library:{id:"l",name:"L",collection:"movies"},scope:invalid,scopeIndex:0,focus:"results",pad:false,row:0,col:0,selected:0,history:[],recent:0,term:"film",mask:"llll",reading:"film",choices:[],choice:0,loaded:true,hints:false,
        rows:[titleRow("best","Best","poster",[{id:"f1",type:"Movie",name:"Film"}])]}
    showSearch()
    presses("OK")
    onReplyOf("title",{id:"f1",type:"Movie",name:"Film",canDelete:true,userData:{}})
    deletes(m.item)
    check(m.pageName = "search" and m.find.focus = "keys" and m.find.rows.count() = 0,"the search is without what was deleted on its page")
    presses("down")

    blankSession()
    openTitle("p",false)
    onReplyOf("title",{id:"p",type:"Person",name:"Ann",userData:{}})
    givesWork(0,[{id:"f1",type:"Movie",name:"F1"}],1)
    givesWork(1,[{id:"s1",type:"Series",name:"S1"}])
    for i = 2 to 5
        givesWork(i,[])
    end for
    m.details.section = 2
    openTitle("s1",false)
    m.item = {id:"s1",type:"Series",name:"S1",canDelete:true,userData:{}}
    m.details = {section:0,action:0,rows:[],complete:true}
    showTitle()
    deletes(m.item)
    check(m.item.id = "p" and m.details.section <= m.details.rows.count(),"a person whose last row is gone has the remote on one that is there")
    presses("OK")

    blankSession()
    openTitle("show",false)
    onReplyOf("title",{id:"show",type:"Series",name:"Show",userData:{}})
    onReplyOf("nextEpisode",{items:[{id:"e2",type:"Episode",name:"E2",seriesId:"show",seasonId:"b"}]})
    onReplyOf("seasons",{items:[{id:"a",type:"Season",name:"One"},{id:"b",type:"Season",name:"Two"}]})
    onReplyOf("seasonEpisodes",{items:[{id:"e2",type:"Episode",name:"E2",seriesId:"show",seasonId:"b"}]},m.details.loading)
    openTitle("b",false)
    onReplyOf("title",{id:"b",type:"Season",name:"Two",seriesId:"show",canDelete:true,overview:"What happens.",userData:{}})
    onReplyOf("seasonEpisodes",{items:[{id:"e2",type:"Episode",name:"E2",seriesId:"show",seasonId:"b",overview:"More."}]},0)
    check(buttonKeys() = "play shuffle watched about more","a season has a button for what it is about")
    m.paragraphs = invalid
    runAction("about")
    check(m.menu <> invalid and m.menu.title = m.words.about_title,"which can be read there")
    closeMenu()
    runAction("more")
    check(menuNames().instr("favourites") > 0 or menuNames().instr("Favourite") >= 0,"its heart is in the menu")
    closeMenu()
    deletes(m.item)
    check(m.pageName = "loading" and asked().instr("/Items/show?") > 0,"a series is asked for again without its season")

    blankSession()
    openTitle("box",false)
    onReplyOf("title",{id:"box",type:"BoxSet",name:"Box",userData:{}})
    onReplyOf("contents",{items:[{id:"a",type:"Movie",name:"A"},{id:"b",type:"Movie",name:"B"}],totalRecordCount:2},-1)
    openTitle("a",false)
    m.item = {id:"a",type:"Movie",name:"A",canDelete:true,userData:{}}
    m.details = {section:0,action:0,rows:[],complete:true}
    showTitle()
    deletes(m.item)
    check(m.item.id = "box" and m.top.request.kind = "contents","a collection is asked for what it has now")
end sub

sub cardMendChecks()
    check(sendingMethod({kind:"x"}) = "GET" and sendingMethod({kind:"x",body:{}}) = "POST" and sendingMethod({kind:"x",method:"POST"}) = "POST" and sendingMethod({kind:"x",method:"PUT",body:{}}) = "PUT","a change is sent as one, also without a body")
    check(waitingForChanges({a:{kind:"cardMark"}}) and waitingForChanges({a:{kind:"cardJoin"}}) and not waitingForChanges({a:{kind:"cardFacts"}}),"the app stays until the server has what was changed on a card")

    blankSession()
    oneOnHome("latest_in",{id:"x",type:"Movie",name:"X"})
    lists = []
    for i = 0 to 24
        lists.push({id:"l"+i.toStr(),name:"L"+i.toStr()})
    end for
    offerLists({id:"f",type:"Movie",name:"F"},"Playlist")
    serial = m.menu.serial
    onReplyOf("joinLists",{items:lists},serial)
    turn = m.turn
    presses("back")
    forgetAccount()
    m.top.reply = {kind:"joinRight",turn:turn,status:200,index:serial*1000,data:{canEdit:true}}
    onReply()
    check(m.joining = invalid,"nothing more is asked for somebody who has left")

    blankSession()
    openTitle("p",false)
    onReplyOf("title",{id:"p",type:"Person",name:"Ann",userData:{}})
    givesWork(0,[{id:"f1",type:"Movie",name:"F1"}],30)
    for i = 1 to 5
        givesWork(i,[])
    end for
    m.details.section = 1
    m.details.rows[0].column = 1
    presses("OK")
    check(m.pageName = "library" and m.grid.heading.startsWith("Ann"),"Show all opens the list")

    blankSession()
    m.features = invalid
    m.item = {id:"film",type:"Movie",name:"Film",runTimeTicks:72000000000#,userData:{playbackPositionTicks:6000000000#}}
    m.details = {section:0,action:0,rows:[],complete:true}
    showTitle()
    openCardMenu(m.item,m.item.id)
    picks("Remove from Continue watching")
    hears("cardForget")
    check(resumeAt(m.item) = 0 and buttonKeys().startsWith("play watched"),"its own page has nothing to resume any more")

    blankSession()
    m.features = {watching:{v:[1]}}
    oneOnHome("continue_watching",{id:"x",type:"Movie",name:"X",runTimeTicks:72000000000#,userData:{playbackPositionTicks:6000000000#}})
    openCardMenu(m.rows[0].items[0])
    picks("Remove from Continue watching")
    onReplyOf("cardDrop",{state:"removed"},m.changeSerial)
    check(m.rows.count() = 0 and m.pageName = "loading" and m.top.request.kind = "home","without its only card Home is asked for again")

    blankSession()
    oneOnHome("latest_in",{id:"x",type:"Movie",name:"X"})
    m.refresh = true
    refreshAfterStop()
    offerLists(m.rows[0].items[0],"Playlist")
    picks("New playlist")
    m.typing.text = "Rainy d"
    m.plugin = true
    onReplyOf("home",{rows:[{kind:"latest_in",library:"Films",items:[{id:"y",type:"Movie",name:"Y"}]}]})
    check(m.pageName = "typing" and m.typing.text = "Rainy d" and m.rows[0].items[0].id = "y","late rows for Home wait behind the keyboard")
    listNamed("")
    check(m.pageName = "home" and m.naming = invalid,"and are there afterwards")

    blankSession()
    m.collects = true
    oneOnHome("latest_in",{id:"x",type:"Movie",name:"X"})
    openCardMenu(m.rows[0].items[0])
    for i = 0 to m.menu.choices.count()-1
        if m.menu.choices[i].name = "Add to a playlist" then m.menu.index = i
    end for
    onReplyOf("cardFacts",{id:"x",type:"Movie",name:"X",userData:{}},m.menu.serial)
    check(m.menu.choices[m.menu.index].name = "Add to a playlist","the highlight stays where it is when more is known")
    closeMenu()
    m.collects = false
    check(libraryCard({id:"p",type:"Person",name:"Ann"}) and libraryCard({id:"v",type:"MusicVideo",name:"V"}),"people and music videos can be opened from a list")
end sub
' An episode of 45 minutes that plays, after what the server has to say about it.
sub playsEpisode(id as string, after as object)
    m.info = deviceFixture()
    m.item = {id:"page",type:"Movie",name:"Page",userData:{}}
    m.details = invalid
    m.menu = invalid
    m.queue = invalid
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    startFilm(true,{id:id,name:id,type:"Episode",seriesId:"s",runTimeTicks:27000000000&})
    streamsNow(id)
    onReplyOf("segments",{items:[{type:"Intro",startTicks:300000000,endTicks:600000000},{type:"Outro",startTicks:25800000000&,endTicks:27000000000&}]})
    items = [{id:id,name:id,type:"Episode",seriesId:"s"}]
    for each entry in after
        items.push({id:entry,name:entry,type:"Episode",seriesId:"s",runTimeTicks:27000000000&})
    end for
    onReplyOf("following",{items:items})
end sub

sub streamsNow(id as string)
    source = {id:id,container:"mp4",supportsDirectPlay:true,mediaStreams:[]}
    if m.opening <> invalid then onReplyOf("intros",{items:[]})
    onReplyOf("stream",{playSessionId:"one",mediaSources:[source]})
    m.video.duration = 2700
    m.video.state = "playing"
    m.playing = true
end sub

sub reaches(seconds as integer)
    m.video.position = seconds
    m.controls.root.visible = false
    onPosition()
end sub

function offerNames() as string
    names = []
    if offerShown()
        for each b in m.controls.card.buttons
            names.push(b.label)
        end for
    end if
    return names.join(" ")
end function

sub playKeys(keys as string)
    for each key in keys.split(" ")
        onKeyEvent(key,true)
        if m.pageName = "video" then onKeyEvent(key,false)
    end for
end sub

function announcedWords() as string
    return m.announced.line.text+": "+m.announced.buttons[0].label+" "+m.announced.buttons[1].label
end function

sub plays(item as object, fromStart = true as boolean)
    m.info = deviceFixture()
    m.item = item
    m.details = invalid
    m.queue = invalid
    m.menu = invalid
    m.earlier = []
    m.earliest = invalid
    m.stepping = false
    m.film = invalid
    startFilm(fromStart)
end sub

' What is on the screen. Taking it away draws nothing.
function captionText() as string
    if m.captions.key = "" then return ""
    return m.drawn.main
end function

sub refusalChecks()
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.refused = invalid
    film = {id:"film",name:"Film",type:"Movie",userData:{},runTimeTicks:72000000000&}
    picture = {type:"Video",codec:"hevc",bitRate:9000000,width:1920,height:1080,bitDepth:8,videoRangeType:"SDR"}
    source = {id:"file",container:"mkv",supportsDirectPlay:true,mediaStreams:[picture,{type:"Audio",index:1,codec:"dts",channels:6}],transcodingUrl:"/Videos/film/master.m3u8?VideoBitrate=9500000"}
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("one",source)
    check(m.plan.method = "DirectPlay" and m.top.request.kind <> "stream","the file first")
    m.video.state = "error"
    onVideoState()
    check(m.pageName = "loading" and m.top.request.kind = "stream" and not m.top.request.body.enableDirectPlay and m.top.request.body.allowVideoStreamCopy,"one that the player refuses comes in other packaging")
    check(m.notice <> invalid,"and says that the server is at work")
    source.supportsDirectPlay = false
    streams("two",source)
    check(m.pageName = "video" and m.plan.kept,"with the same picture")
    m.video.state = "playing"
    onVideoState()
    m.video.position = 5
    onPosition()
    m.video.state = "error"
    onVideoState()
    check(m.top.request.kind = "stream" and not m.top.request.body.allowVideoStreamCopy and m.top.request.body.startTimeTicks = 50000000,"refused as well, it is converted from the same place on")
    streams("three",source)
    check(m.pageName = "video" and not m.plan.kept,"without another question")
    m.video.state = "playing"
    onVideoState()
    m.controls.watch = {totalMilliseconds:tenThousand}
    m.controls.began = -20000
    m.top.request = {}
    m.video.state = "error"
    onVideoState()
    check(m.top.request.kind = "stream" and m.delivery = "converted","what had played for a while gets another try as it was")
    streams("four",source)
    m.video.state = "error"
    onVideoState()
    check(m.pageName = "error" and troubleNames() = "again way report","then there is nothing left to try by itself")
    check(m.playItem.id = "film","it stays what plays")
    onKeyEvent("OK",true)
    check(m.pageName = "loading" and m.top.request.kind = "stream" and m.top.request.body.startTimeTicks = 50000000 and m.top.request.body.enableDirectPlay,"Try again goes on from there, and may have what comes first")
    check(m.refused.count() = 0,"because nothing of it is remembered before something works")
    streams("five",source)
    m.video.state = "error"
    onVideoState()
    streams("five again",source)
    m.video.state = "error"
    onVideoState()
    onKeyEvent("right",true)
    onKeyEvent("OK",true)
    check(m.menu.title = m.words.how_played and m.menu.choices.count() = 4,"there is another way to choose")
    takes("The original file")
    check(m.way = "original" and m.top.request.body.enableDirectPlay and m.top.request.body.startTimeTicks = 50000000,"which is what comes")
    streams("six",source)
    check(m.plan.method = "DirectPlay","whatever the server thinks of it")
    m.video.state = "error"
    onVideoState()
    streams("seven",source)
    streams("seven",source)
    m.video.state = "error"
    onVideoState()
    onVideoState()
    onKeyEvent("back",true)
    check(m.pageName = "title" and m.playItem = invalid,"Back leads to the title")
    plays(film)
    onReplyOf("intros",{items:[]})
    onReplyOf("stream",{errorCode:"NotAllowed",mediaSources:[]})
    check(troubleNames() = "again" and m.trouble.message = m.words.player_error_not_allowed,"what the account may not play is no matter for a report")
    m.item = film
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("eight",source)
    m.video.state = "error"
    onVideoState()
    streams("nine",source)
    playsForLong()
    check(m.refused.file = "converted","what plays for a while is remembered")
    stopFilm(false)
    plays(film)
    onReplyOf("intros",{items:[]})
    film.mediaSources = [source]
    askStream()
    check(not m.top.request.body.allowVideoStreamCopy,"the next time it begins the way that worked")
    streams("ten",source)
    playWay("original")
    streams("eleven",source)
    playsForLong()
    check(m.plan.method = "DirectPlay" and m.refused.count() = 0,"until the file plays after all for somebody who insists on it")
    stopFilm(false)
    film.delete("mediaSources")
    ' A picture that has to be made anew is asked for once more, in what every Roku plays.
    picture.codec = "vp9"
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("five",source)
    check(m.pageName = "loading" and m.made and m.top.request.body.deviceProfile.transcodingProfiles[0].container = "ts","a new picture comes in what every Roku plays")
    streams("six",source)
    check(m.pageName = "video" and not m.plan.kept,"after one more question")
    endVideo()
    m.turn++
end sub

sub playsForLong()
    m.video.state = "playing"
    onVideoState()
    m.controls.watch = {totalMilliseconds:tenThousand}
    m.controls.began = -20000
    m.video.position = 5
    onPosition()
end sub

sub streams(session as string, source as object)
    onReplyOf("stream",{playSessionId:session,mediaSources:[source]})
    if m.video <> invalid then m.video.duration = 7200
end sub

' Whether the words at the top right end like this. They can take more than one line.
function tells(text as string) as boolean
    return m.notice <> invalid and text.endsWith(m.written)
end function

function filmWithFiles(files as object) as object
    streams = []
    names = {fre:"French",swe:"Swedish"}
    for i = 0 to files.count() - 1
        streams.push({type:"Subtitle",index:i,codec:"subrip",isTextSubtitleStream:true,isExternal:true,language:files[i],displayTitle:names[files[i]],path:"/films/one." + files[i] + ".srt"})
    end for
    count = files.count()
    streams.push({type:"Video",index:count,codec:"h264"})
    streams.push({type:"Audio",index:count + 1,codec:"aac",language:"eng"})
    streams.push({type:"Audio",index:count + 2,codec:"aac",language:"dan"})
    streams.push({type:"Subtitle",index:count + 3,codec:"subrip",isTextSubtitleStream:true,language:"ger",displayTitle:"German"})
    return {id:"film",name:"Film",type:"Movie",userData:{},runTimeTicks:72000000000&,mediaSources:[{id:"file",container:"mp4",supportsDirectPlay:true,mediaStreams:streams}]}
end function

sub looksForFiles()
    m.top.request = {}
    lookForFiles()
end sub

sub subtitleFileChecks()
    blankSession()
    m.sync = {serial:7}
    m.languages = invalid
    m.searched = invalid
    m.awaited = []
    m.arrivals = invalid
    m.changeSerial = 0
    m.locale = "en"
    m.administers = true
    m.subtitles = true
    m.profile = {subtitleLanguagePreference:"dan"}
    m.user = "one"
    m.server = "http://nas:8096"
    m.item = filmWithFiles(["fre"])
    m.item.picked = {audio:2,subtitle:4}
    m.details = {section:0,action:0,rows:[]}
    m.pageName = "title"
    m.detailsView = invalid

    ' From the menu of a title.
    openCardMenu(m.item,"film")
    check(instr(1,menuNames(),"About the file, Search for subtitles, Delete subtitles, Refresh information") > 0,"both stand with what else there is for the file")
    picks("Search for subtitles")
    check(m.menu.title = m.words.search_subtitles and m.top.request.kind = "cultures" and m.menu.fins <> invalid,"the server knows the languages")
    languages = [{threeLetterISOLanguageName:"aar",displayName:"Afar"},{threeLetterISOLanguageName:"dan",displayName:"Danish"},{threeLetterISOLanguageName:"eng",displayName:"English"},{threeLetterISOLanguageName:"swe",displayName:"Swedish"}]
    onReplyOf("cultures",languages,7)
    check(menuNames() = "Danish, English, Afar, Swedish" and m.menu.index = 0 and m.menu.selected = 0,"it starts at the language somebody has subtitles in")
    picks("Swedish")
    check(m.top.request.kind = "found" and asked().endsWith("/Items/file/RemoteSearch/Subtitles/swe") and m.menu.fins <> invalid,"the search takes a while")
    answer("found",500,invalid,m.menu.serial)
    check(buttonsSaid() = "again report","and can fail")
    menuKey("OK")
    onReplyOf("found",[],m.menu.serial)
    check(m.menu.title = m.words.search_subtitles and m.menu.lines[0] = m.words.nothing_found,"or find nothing")
    menuKey("back")
    findSubtitles(m.item,fileOf(m.item))
    check(m.menu.choices[m.menu.index].name = "Swedish" and m.menu.fins = invalid,"the next search starts where the last one was")
    menuKey("OK")
    onReplyOf("found",[{id:"r1",name:"One"},{id:"a b",name:"Two",isHashMatch:true}],m.menu.serial)
    check(menuNames() = "Two, One","the exact ones come first")
    menuKey("OK")
    check(m.menu = invalid and m.top.request.kind = "cardFile" and m.top.request.method = "POST" and asked().endsWith("/Subtitles/a%20b"),"the server is to keep the one that was chosen")
    check(tells(m.words.subtitles_fetching),"which it does by itself")
    hears("cardFile",500)
    check(tells(m.words.subtitles_refused) and m.awaited.count() = 0,"when it cannot, it says so")

    ' It takes the server a moment to see the new file.
    useFinding({item:m.item,file:fileOf(m.item),language:"swe"},{value:"r1"})
    hears("cardFile")
    check(m.awaited.count() = 1 and m.arrivals.control = "start","then it is looked for")
    looksForFiles()
    serial = m.top.request.index
    check(m.top.request.kind = "arrived" and asked().endsWith("/Items/film?userId=one"),"in the title itself")
    looksForFiles()
    check(m.top.request.kind = invalid,"one question at a time")
    onReplyOf("arrived",filmWithFiles(["fre"]),serial)
    check(m.awaited.count() = 1,"until it is there")
    looksForFiles()
    onReplyOf("arrived",filmWithFiles(["fre","swe"]),serial)
    check(m.awaited.count() = 0 and tells(m.words.subtitles_added),"which is said")
    check(fileOf(m.item).mediaStreams.count() = 6 and m.item.picked.audio = 3 and m.item.picked.subtitle = 5,"what was chosen on the page stays so under its new number")
    looksForFiles()
    check(m.arrivals.control = "stop" and m.top.request.kind = invalid,"then nothing is looked for")
    useFinding({item:m.item,file:fileOf(m.item),language:"swe"},{value:"r1"})
    hears("cardFile")
    for i = 1 to m.look.limits.subtitleTries
        check(m.awaited.count() = 1,"it is given time")
        looksForFiles()
        onReplyOf("arrived",m.item,m.top.request.index)
    end for
    check(m.awaited.count() = 0 and tells(m.words.subtitles_late),"but not for ever")

    ' One that somebody deletes.
    openCardMenu(m.item,"film")
    picks("Delete subtitles")
    check(menuNames() = "French, Swedish" and m.menu.choices[1].detail = "one.swe.srt","only what lies beside the video can go")
    picks("Swedish")
    check(m.menu.answers.count() = 2 and m.menu.index = 0,"it is asked first, and starts on keeping it")
    menuKey("OK")
    check(m.menu = invalid and m.top.request.kind <> "cardFileGone","keeping it changes nothing")
    offerFiles(m.item,fileOf(m.item))
    picks("Swedish")
    menuKey("right")
    menuKey("OK")
    check(m.top.request.kind = "cardFileGone" and m.top.request.method = "DELETE" and asked().endsWith("/Videos/file/Subtitles/1"),"the server deletes it")
    hears("cardFileGone",403)
    check(tells(m.words.error_not_allowed),"unless it may not")
    offerFiles(m.item,fileOf(m.item))
    picks("Swedish")
    menuKey("right")
    menuKey("OK")
    hears("cardFileGone")
    check(m.top.request.kind = "arrived","the title is read anew at once")
    onReplyOf("arrived",filmWithFiles(["fre"]),m.top.request.index)
    check(m.awaited.count() = 0 and fileOf(m.item).mediaStreams.count() = 5 and m.item.picked.audio = 2 and m.item.picked.subtitle = 4,"and its numbers are as before")

    ' In the player, where they come on by themselves.
    m.here = {}
    film = filmWithFiles([])
    film.picked = {audio:2}
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("one",film.mediaSources[0])
    m.playing = true
    m.video.state = "playing"
    playerAction("subtitles")
    check(m.menu.choices.peek().name = "Search for subtitles" and m.menu.choices.peek().icon = "search","the search stands below the subtitles")
    takes("Search for subtitles")
    takes("Swedish")
    onReplyOf("found",[{id:"r1",name:"One"}],m.menu.serial)
    takes("One")
    hears("cardFile")
    looksForFiles()
    heard = m.plan.heard
    onReplyOf("arrived",filmWithFiles(["swe"]),m.top.request.index)
    check(m.plan.shown = 0 and m.plan.heard = heard + 1 and m.captions.wanted = 0,"the new ones are on, and the sound is the same as before")
    check(tells(m.words.subtitles_added) and m.controls.subs.count() = 3,"they stand in the menu from now on")
    m.awaited = [{item:film,file:film.mediaSources[0],serial:99,tries:1}]
    reopenVideo()
    onReplyOf("arrived",filmWithFiles(["fre","swe"]),99)
    check(m.pageName = "loading" and m.playItem.picked.subtitle = 1 and m.playItem.picked.audio = 4,"a video that is opened again meanwhile keeps its tracks as well")
    streams("one",m.playItem.mediaSources[0])
    m.playing = true
    m.video.state = "playing"
    m.subtitles = false
    refreshTracks()
    playerAction("subtitles")
    check(instr(1,menuNames(),"Search") = 0,"whoever may not add any is not offered it")
    menuKey("back")
    m.administers = false
    check(instr(1,choiceNames(cardChoices(film,menuFacts(film,"",invalid),m.words)),"subtitles") = 0,"nor on the page")
end sub

' On the page of a film, or while it plays, with a file that is waited for.
sub waitsForFile(files as object, isOn = true as boolean, picked = invalid as dynamic)
    blankSession()
    m.locale = "en"
    m.here = {}
    m.playItem = invalid
    m.video = invalid
    m.captions = invalid
    m.timing = invalid
    m.controls = invalid
    m.chosen = invalid
    m.wishes = trackWishes()
    m.administers = true
    m.subtitles = true
    m.details = {section:0,action:0,rows:[]}
    m.pageName = "title"
    m.detailsView = invalid
    m.item = filmWithFiles(files)
    if picked <> invalid then m.item.picked = picked
    if isOn
        plays(m.item)
        onReplyOf("intros",{items:[]})
        streams("one",filmWithFiles(files).mediaSources[0])
        m.playing = true
        m.video.state = "playing"
    end if
    m.awaited = [{item:m.item,file:filmWithFiles(files).mediaSources[0],serial:99,tries:1}]
end sub

sub comes(files as object)
    onReplyOf("arrived",filmWithFiles(files),99)
end sub

sub subtitleNumberChecks()
    ' What nobody chose is found anew.
    waitsForFile([],false)
    m.wishes.subtitles.languages = ["sv","fr"]
    m.wishes.subtitles.mode = "Always"
    recallTracks(m.item)
    check(m.item.picked.subtitle = -1,"there are none in a language of theirs")
    comes(["swe"])
    check(m.item.picked.subtitle = 0,"new ones in their language are on as if the page was opened anew")
    m.awaited = [{item:m.item,file:fileOf(m.item),serial:99,tries:1}]
    pickOption(m.item,{pick:"subtitles",value:-1})
    comes(["fre","swe"])
    check(m.item.picked.subtitle = -1,"whoever turned them off has none")
    pickOption(m.item,{pick:"subtitles",value:0})
    m.awaited = [{item:m.item,file:fileOf(m.item),serial:99,tries:1,deleted:true}]
    comes(["swe"])
    check(m.item.picked.subtitle = 0,"and what was chosen and is gone makes way for the next language")

    ' An open list of files.
    waitsForFile(["swe"],false)
    openCardMenu(m.item,"film")
    picks("Delete subtitles")
    comes(["fre","swe"])
    picks("Swedish")
    menuKey("right")
    menuKey("OK")
    check(asked().endsWith("/Videos/file/Subtitles/1"),"the file that was meant is deleted, whatever its number is by then")
    waitsForFile(["swe"],false)
    offerFiles(m.item,fileOf(m.item))
    picks("Swedish")
    comes(["fre","swe"])
    menuKey("right")
    menuKey("OK")
    check(asked().endsWith("/Videos/file/Subtitles/1"),"also while it is asked")
    waitsForFile(["fre","swe"],false)
    m.awaited[0].deleted = true
    offerFiles(m.item,fileOf(m.item))
    picks("French")
    comes(["swe"])
    m.top.request = {}
    menuKey("right")
    menuKey("OK")
    check(m.menu = invalid and m.top.request.kind = invalid,"what is gone already is not deleted again")
    waitsForFile(["swe"],false)
    card = m.item
    m.item = invalid
    m.details = invalid
    oneOnHome("films",{id:"film",type:"Movie",name:"Film"})
    openCardMenu(m.rows[0].items[0])
    onReplyOf("cardFacts",card,m.menu.serial)
    comes(["fre","swe"])
    picks("Delete subtitles")
    check(menuNames() = "French, Swedish" and m.menu.choices[1].index = 1,"the menu of a card knows of it too")
    m.awaited = [{item:card,file:fileOf(m.menu.card),serial:99,tries:1,deleted:true}]
    comes(["swe"])
    picks("Swedish")
    menuKey("right")
    menuKey("OK")
    check(asked().endsWith("/Videos/file/Subtitles/0"),"and its list")

    ' Several versions, from a card.
    waitsForFile([],false)
    m.item = invalid
    m.details = invalid
    oneOnHome("films",{id:"own",type:"Movie",name:"Film"})
    openCardMenu(m.rows[0].items[0])
    onReplyOf("cardFacts",{id:"own",type:"Movie",name:"Film",userData:{},mediaSources:[{id:"other",mediaStreams:[]},{id:"own",mediaStreams:[]}]},m.menu.serial)
    m.languages = [{name:"Danish",value:"dan"}]
    picks("Search for subtitles")
    picks("Danish")
    check(asked().endsWith("/Items/own/RemoteSearch/Subtitles/dan"),"the search is for the version that the card is about")

    ' An open list of tracks.
    waitsForFile(["swe"],true,{audio:2})
    m.video.availableAudioTracks = [{track:"a1"},{track:"a2"}]
    m.plan.file.mediaStreams[3].codec = "dts"
    playerAction("audio")
    lit = m.menu.choices[1].name
    check(m.menu.choices[0].detail = invalid and m.menu.choices[1].detail = m.words.music_converted,"the list says what the server converts")
    comes(["fre","swe"])
    takes(lit)
    check(m.plan.heard = 4 and m.video.audioTrack = "a2","a menu that was open meanwhile turns on what it says")

    ' Moved in time.
    waitsForFile(["swe"],true,{subtitle:0})
    openTiming()
    moveWords(1500)
    comes(["fre","swe"])
    check(m.plan.shown = 0 and m.captions.moved = 0 and m.timing.text.text = "As in the file","new ones come as they are written, which the panel says")
    onKeyEvent("OK",true)
    onKeyEvent("OK",false)
    check(m.timing = invalid and wordsMoved() = 0,"and stay so")
    switchTrack({pick:"subtitles",value:1})
    check(m.captions.moved = 1.5,"the others are where somebody moved them")

    ' While the video is opened again.
    waitsForFile([])
    reopenVideo()
    m.notice = invalid
    comes(["swe"])
    check(m.awaited.count() = 1 and m.notice = invalid,"without a video they cannot be on yet")
    streams("one",filmWithFiles(["swe"]).mediaSources[0])
    m.playing = true
    m.video.state = "playing"
    comes(["swe"])
    check(m.awaited.count() = 0 and m.plan.shown = 0 and tells(m.words.subtitles_added),"so they are turned on once it is there")
end sub

sub captionChecks()
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.here = {}
    film = {id:"film",name:"Film",type:"Movie",userData:{},runTimeTicks:72000000000&}
    source = {id:"file",container:"mkv",supportsDirectPlay:true,defaultSubtitleStreamIndex:2,mediaStreams:[
        {type:"Subtitle",index:2,codec:"subrip",isTextSubtitleStream:true,displayTitle:"English"}
        {type:"Subtitle",index:3,codec:"ass",isTextSubtitleStream:true,displayTitle:"Signs"}
    ]}
    plays(film)
    onReplyOf("intros",{items:[]})
    onReplyOf("stream",{playSessionId:"one",mediaSources:[source]})
    m.video.duration = 7200
    m.video.state = "playing"
    m.playing = true
    check(m.captions.wanted = 2 and m.top.request.kind <> "error","what the server puts on is asked for")
    loadCaptions()
    check(m.top.request.kind = "captions" and m.top.request.url.endsWith("/Videos/film/file/Subtitles/2/0/Stream.js"),"as lines with their times")
    onReplyOf("captions",timedTexts({TrackEvents:[{Text:"One",StartPositionTicks:100000000,EndPositionTicks:120000000},{Text:"Two",StartPositionTicks:125000000,EndPositionTicks:140000000}]}),3)
    check(m.captions.cues = invalid,"those of another track are not taken")
    onReplyOf("captions",timedTexts({TrackEvents:[{Text:"One",StartPositionTicks:100000000,EndPositionTicks:120000000},{Text:"Two",StartPositionTicks:125000000,EndPositionTicks:140000000}]}),2)
    reaches(8)
    check(captionText() = "" and m.captions.timer.control = "stop","long before a line nothing is planned")
    m.video.position = 9.5
    onPosition()
    check(captionText() = "" and m.captions.timer.control = "start" and abs(m.captions.timer.duration-.5) < .001,"shortly before it is")
    turnCaption()
    check(captionText() = "One" and m.captions.at = 10,"so it comes in time")
    m.video.position = 9.75
    onPosition()
    check(captionText() = "One","and stays while the clock of the player is behind")
    m.video.position = 11
    onPosition()
    check(m.drawn.room.bottom = 0 and not m.drawn.room.beside,"over the picture alone it is at the bottom")
    showBar()
    check(captionText() = "One" and m.drawn.room.bottom = m.s.controlsHeight,"above the controls when they are there")
    playKeys("down OK")
    check(m.menu <> invalid and m.drawn.room.beside,"and beside a menu")
    playKeys("back")
    check(not m.drawn.room.beside,"until that is gone")
    stateChanged("paused")
    m.video.state = "paused"
    moveCaptions()
    check(m.captions.timer.control = "stop" and captionText() = "One","a pause keeps the line and plans nothing")
    m.video.state = "playing"
    seekVideo(13)
    check(captionText() = "Two","a jump shows at once what is said there")
    m.video.position = 10.5
    onPosition()
    check(captionText() = "Two","also while the player is still at the old place")
    m.video.position = 13.1
    onPosition()
    m.controls.line.place = 40
    moveCaptions()
    check(captionText() = "","nothing is in the way of the pictures of a search")
    m.controls.line.place = invalid
    moveCaptions()
    check(captionText() = "Two","afterwards it is back")
    useChoice({pick:"subtitles",value:-1,name:"Off"})
    check(captionText() = "" and m.captions.wanted = invalid,"Off takes them away")
    useChoice({pick:"subtitles",value:3,name:"Signs"})
    check(m.pageName = "video" and m.captions.wanted = 3 and m.top.request.url.endsWith("/3/0/Stream.js"),"others come without a new stream")
    m.captions.asked = {totalSeconds:tenSeconds}
    m.captions.since = {totalSeconds:tenSeconds,totalMilliseconds:tenThousand}
    m.video.position = 14
    onPosition()
    check(m.captions.long and m.captions.note.visible,"who waits long hears that they are on their way")
    m.captions.asked = {totalSeconds:thirtySeconds}
    m.top.request = {}
    onReplyOf("captions",invalid,3)
    check(m.captions.wanted = 3 and m.top.request.kind = "captions","a server that was busy for so long is asked again")
    m.captions.asked = {totalSeconds:tenSeconds}
    m.top.request = {}
    onReplyOf("captions",invalid,3)
    check(m.captions.wanted = invalid and not m.captions.note.visible and m.top.request.kind = invalid,"one that says no is not")
    m.here = {drawn_in_subtitles:"styled"}
    m.decoders.drawn = "styled"
    m.plan.shown = -1
    useChoice({pick:"subtitles",value:2,name:"English"})
    check(m.pageName = "video","plain ones are still drawn here")
    useChoice({pick:"subtitles",value:3,name:"Signs"})
    check(m.pageName = "loading" and m.top.request.body.subtitleStreamIndex = 3 and m.top.request.body.deviceProfile.subtitleProfiles[1].method = "Encode","those with a look of their own come in the picture where somebody wants that")
    onReplyOf("stream",{playSessionId:"two",mediaSources:[source]})
    check(m.captions.wanted = invalid,"and are not asked for as well")
    endVideo()
    check(m.captions = invalid,"nothing goes on after the video")
    m.here = {}
end sub

function tenSeconds() as integer
    return 10
end function

function tenThousand() as integer
    return 10000
end function

function thirtySeconds() as integer
    return 30
end function

sub introChecks()
    m.current = {userId:"one",name:"One",serverId:"s"}
    film = {id:"film",name:"Film",type:"Movie",userData:{},runTimeTicks:72000000000&}
    plays(film)
    check(m.opening <> invalid and m.top.request.kind = "stream","a film from its beginning may have trailers, asked for at the same time")
    source = {id:"film",container:"mp4",supportsDirectPlay:true,mediaStreams:[]}
    onReplyOf("stream",{playSessionId:"one",mediaSources:[source]})
    check(m.pageName = "loading","it waits for what the server has")
    onReplyOf("intros",{items:[]})
    check(m.pageName = "video" and m.playItem.id = "film","and starts without a second question when there is nothing")
    endVideo()
    plays(film)
    onReplyOf("intros",{items:[{id:"t1",name:"T1",type:"Video"},{id:"t2",name:"T2",type:"Video"}]})
    check(m.playItem.id = "t1" and m.top.request.kind = "stream","a trailer comes first")
    streamsNow("t1")
    check(playerKeys() = "next favorite" and m.controls.following.id = "t2","with a way past it")
    playerAction("next")
    check(m.playItem.id = "t2","to the second one")
    onReplyOf("stream",invalid)
    check(m.playItem.id = "film" and m.film = invalid and m.top.request.kind = "stream","one that cannot be played is passed over")
    streamsNow("film")
    check(m.pageName = "video" and m.earlier.count() = 0,"and then the film")
    stopFilm(false)
    plays(film)
    onReplyOf("intros",{items:[{id:"t1",name:"T1",type:"Video"}]})
    streamsNow("t1")
    m.video.state = "finished"
    onVideoState()
    check(m.playItem.id = "film" and m.pageName = "loading","it goes on without announcing the film")
    m.film = {item:film}
    returnToTitle()
    check(m.film = invalid,"Back ends all of it")
    film.userData.playbackPositionTicks = 6000000000&
    plays(film,false)
    check(m.opening = invalid,"nobody sees trailers again in the middle of a film")
    m.current.settings = {cinema_mode:["off",1&]}
    plays(film)
    check(m.opening = invalid,"or who does not want any")
    m.current.settings = invalid

    m.memory = {kept:{skipBackLength:"5000",skipForwardLength:"15000"}}
    streamsNow("film")
    m.controls.line.length = 7200
    m.position = 100
    playKeys("right")
    check(m.controls.line.place = 115,"a press goes as far as they want")
    playKeys("back left")
    check(m.controls.line.place = 95,"and back")
    playKeys("back")
    m.memory = {}

    showBar()
    m.controls.watchedFrom = 0
    reaches(600)
    m.video.state = "paused"
    onVideoState()
    m.controls.rest = {totalSeconds:sixMinutes}
    m.video.seek = invalid
    togglePause()
    check(m.video.seek = 594 and m.video.control = "resume","after a long pause it goes back a little")
    m.video.state = "playing"
    onVideoState()
    check(m.controls.rest = invalid,"once")
    check(placeAfterPause(59,600,0) = 600 and placeAfterPause(60,600,0) = 597 and placeAfterPause(1200,600,0) = 590,"the longer the pause, the further")
    check(placeAfterPause(1200,600,595) = 595 and placeAfterPause(1200,600,599) = 600,"never to what was not just seen")
    endVideo()
    m.pageName = "home"
    m.item = invalid
    m.playItem = invalid
end sub

function settingNamed(name as string) as object
    for each row in m.options.rows
        if row.name = name then return row
    end for
    return {}
end function

function settingKeys() as string
    keys = []
    for each row in m.options.rows
        keys.push(row.key)
    end for
    return keys.join(" ")
end function

' OK on a row of the settings, and on a choice in the menu that opens.
sub sets(name as string, choice = "" as string)
    for i = 0 to m.options.rows.count()-1
        if m.options.rows[i].name = name then m.options.index = i
    end for
    settingsKey("OK")
    if choice = "" then return
    for i = 0 to m.menu.choices.count()-1
        if m.menu.choices[i].name = choice then m.menu.index = i
    end for
    settingsKey("OK")
end sub

' Goes down the names to one of the pages, and over to it.
sub visits(page as string)
    m.plugin = m.plugin = true
    enterSettings()
    settingsKey("down")
    while m.options.subjects[m.options.place].key <> page
        settingsKey("down")
    end while
    settingsKey("right")
end sub

sub displayPageChecks()
    blankSession()
    m.sync = {serial:7}
    m.boot = {device:"test",version:"1"}
    m.memory = {kept:{},keptId:"u"}
    m.current = {userId:"a",name:"One",serverId:"s"}
    m.user = "a"
    data = configurationFixture()
    data.policy = {enableUserPreferenceAccess:true}
    data.configuration.displayMissingEpisodes = false
    knowPerson(data)
    m.refresh = false
    visits("display")
    check(m.top.request.document = "configuration","the page asks whether missing episodes are wanted")
    m.options.busy = false
    sets("Show episodes you don't have")
    check(m.menu = invalid and m.top.request.edit.name = "DisplayMissingEpisodes" and m.top.request.edit.value = true,"which is for all apps")
    m.options.busy = false
    sets("Pictures of episodes on the home screen")
    check(m.memory.kept.useEpisodeImagesInNextUpAndResume = "true" and m.top.request.edit.name = "useEpisodeImagesInNextUpAndResume" and m.refresh,"so are the pictures of episodes, and Home is made anew")
    m.region = "en_GB"
    readAs()
    check(m.words["dateOrder"] = "dayFirst","dates are as the TV has them")
    m.options.busy = false
    m.options.index = 3
    settingsKey("OK")
    m.menu.index = 2
    settingsKey("OK")
    check(setting(m.current,"dates") = "monthFirst" and m.words["dateOrder"] = "monthFirst","until somebody chooses")
    m.fonts = {old:true}
    sets("Typeface","Easier to read")
    check(m.readable and m.fonts.count() = 0,"another typeface makes all letters anew")
    fitSize()
    m.fonts = {old:true}
    fitSize()
    m.tv = {tab:"guide",list:{y:297}}
    check(listingRows() = 7,"seven rows of the guide fit")
    m.tv = {tab:"channels",list:{y:192}}
    check(listingRows() = 6,"and six channels")
    m.tv = {tab:"channels",list:{y:192},side:{y:102}}
    check(listingRows() = 7,"or seven beside the picture")
    m.tv = invalid
    check(m.scale = 1 and m.s.canvas.h = 720 and m.fonts.count() = 1,"everything has its usual size")
    sets("Text and picture size","125%")
    check(setting(m.current,"display_size") = "largest" and m.s.canvas.h = 720,"another size has the name that older apps know, and the page keeps its own")
    fitSize()
    m.tv = {tab:"guide",list:{y:297}}
    check(listingRows() = 5,"the guide goes on before a row is below the edge")
    m.tv = {tab:"channels",list:{y:192}}
    check(listingRows() = 4,"so do the channels")
    m.tv = invalid
    row = {translation:[0,30]}
    bringAlong(row,{x:900,width:140})
    check(row.translation[0] = -90 and row.translation[1] = 30,"buttons that have no room come along with the remote")
    bringAlong(row,{x:56,width:140})
    check(row.translation[0] = 0,"and go back with it")
    check(m.scale = 1.25 and m.s.canvas.w = 1024 and m.density = "fhd" and m.fonts.count() = 0,"the next page is drawn anew, in letters of its size")
    m.top.currentDesignResolution = {width:1920,height:1080}
    sets("Text and picture size","80%")
    fitSize()
    m.tv = {tab:"guide",list:{y:297}}
    check(listingRows() = 10,"where there is more room, more rows are there")
    m.tv = invalid
    check(m.scale = 1.2 and m.s.canvas.w = 1600 and m.s.backdrop.w = 1200,"smaller, there is more room and a larger picture behind it")
    m.current = {userId:"b",name:"Two",serverId:"s"}
    fitSize()
    check(m.scale = 1.5 and m.s.canvas.w = 1280 and m.look.sizes.backdrop.w = 960,"and somebody else has their own size")
    m.top.delete("currentDesignResolution")
    m.percent = invalid
    fitSize()
    m.fonts = {old:true}
    readAs()
    check(not m.readable and m.fonts.count() = 0 and m.words["dateOrder"] = "dayFirst","and somebody else has their own")
    m.fonts = {old:true}
    readAs()
    check(m.fonts.count() = 1,"what is right already stays")
    m.words["dateOrder"] = invalid
end sub

sub playbackPageChecks()
    blankSession()
    m.sync = {serial:7}
    m.boot = {device:"test",version:"1"}
    m.memory = {kept:{},keptId:"u"}
    m.current = {userId:"a",name:"One",serverId:"s"}
    m.user = "a"
    m.languages = invalid
    data = configurationFixture()
    data.policy = {enableUserPreferenceAccess:true}
    data.configuration.audioLanguagePreference = "ger"
    knowPerson(data)
    visits("playback")
    check(m.top.request.document = "configuration" and m.options.busy = false,"what is known already can be changed at once")
    check(settingNamed("Preferred audio language").chosen = "ger","a language has its code")
    sets("Preferred audio language")
    check(m.menu.fins <> invalid and m.top.request.kind = "cultures" and m.top.request.index = 7,"the languages to choose from come from the server")
    m.top.reply = {kind:"cultures",turn:m.turn,index:7,status:500}
    onReply()
    settingsKey("right")
    settingsKey("OK")
    check(m.menu.said.index = 1 and m.top.request.kind = "software","when they do not come, a report can go from there")
    settingsKey("left")
    settingsKey("OK")
    check(m.top.request.kind = "cultures" and m.menu.fins <> invalid,"or they are asked for again")
    languages = [{threeLetterISOLanguageName:"ger",displayName:"German"},{threeLetterISOLanguageName:"eng",displayName:"English"}]
    onReplyOf("cultures",languages,7)
    check(m.menu.choices[m.menu.index].name = "German" and m.menu.selected = m.menu.index and m.menu.fins = invalid,"the remote starts on the one in force")
    settingsKey("up")
    lit = m.menu.index
    onReplyOf("cultures",languages,7)
    check(m.menu.index = lit,"and stays where it is when they come twice")
    settingsKey("back")
    check(m.menu = invalid and settingNamed("Preferred audio language").chosen = "German","the page has their names as well by then")
    sets("Play the next episode by itself")
    check(m.menu = invalid and m.top.request.edit.name = "EnableNextEpisodeAutoPlay" and m.top.request.edit.value = false,"yes and no change without a menu")
    m.options.busy = false
    sets("Offer the next episode before the end")
    check(setting(m.current,"offer_next") = "off" and not settingNamed("Offer the next episode before the end").isOn,"those of our own at once")
    sets("Ask whether I'm still watching","After 60 minutes")
    check(setting(m.current,"still_watching") = "short","a time can be chosen")
    sets("Skip back","5 seconds")
    check(m.memory.kept.skipBackLength = "5000" and m.top.request.document = "sections" and m.top.request.edit.name = "skipBackLength","how far a press goes is for all apps")
    edit = m.top.request.edit
    m.top.reply = {kind:"sections",turn:0,status:502,index:7,edited:true,quiet:true,edit:edit}
    onReply()
    check(m.memory.kept.skipBackLength = invalid and settingNamed("Skip back").chosen = "10 seconds" and m.menu = invalid and tells(m.words.error_unexpected),"what the server has not taken goes back, and the page says so")
    sets("Skip back","5 seconds")
    sets("Skip back","15 seconds")
    m.top.reply = {kind:"sections",turn:0,status:200,index:7,edited:true,quiet:true,refused:true,edit:edit}
    onReply()
    check(m.memory.kept.skipBackLength = "15000" and m.menu = invalid,"an earlier one changes nothing any more")
    sets("Preferred audio language","Original language")
    check(m.top.request.edit.name = "AudioLanguagePreference" and m.top.request.edit.value = "OriginalLanguage","so is the language")
    settingNamed("Preferred audio language")
    m.top.reply = {kind:"configuration",turn:m.turn,status:502,index:7,edited:true}
    onReply()
    check(m.options.rows[m.options.index].key = "retry","after a change that failed the remote is on Try again")
    m.top.reply = {kind:"configuration",turn:m.turn,status:200,index:7,data:data}
    onReply()
    m.options.busy = false
    sets("Other audio languages")
    check(m.options.page = "audio_languages" and m.options.text.instr("German") > 0 and m.options.rows.count() = 3,"the others have a page")
    sets("Second language","English")
    check(setting(m.current,"audio_language_2") = "eng" and m.wishes.audio.languages.join(" ") = "de en","which counts for the next video")
    settingsKey("back")
    check(m.options.page = "playback" and m.options.text = invalid and settingNamed("Other audio languages").chosen = "English","and says so on the page before")
    sets("Intros, credits and adverts")
    sets("Credits","Skip")
    check(setting(m.current,"segment_outro") = "skip","every part has its own choice")
    settingsKey("back")
    m.mayChange = false
    drawSettings()
    check(settingNamed("Play the next episode by itself").count() = 0 and settingNamed("Offer the next episode before the end").count() > 0,"who may not change their profile keeps the rest")
    m.pageName = "home"
end sub

function sixMinutes() as integer
    return 360
end function

sub playingChecks()
    m.earlier = []
    m.earliest = invalid
    m.wishes = trackWishes()
    playsEpisode("e1",["e2","e3"])
    check(m.pageName = "video" and m.queue.count() = 2 and m.controls.following.id = "e2","an episode goes on with those after it")
    check(playerKeys() = "next favorite","so there is a button for the next one")

    reaches(31)
    check(offerNames() = "Skip intro","the intro can be skipped")
    playKeys("back")
    check(offerNames() = "" and m.pageName = "video","Back puts the offer away and the video goes on")
    reaches(2)
    reaches(31)
    playKeys("OK")
    check(m.video.seek = 60,"OK leads to the end of the intro")
    reaches(61)
    check(offerNames() = "","after it there is nothing to skip")
    reaches(2)
    reaches(31)
    playKeys("right")
    check(m.controls.line.place <> invalid,"left and right are still for the line")
    playKeys("back")
    hideBar()
    playKeys("up")
    check(m.controls.root.visible and m.controls.onOffer = false,"the first press only brings the controls")
    playKeys("up")
    check(m.controls.onOffer = true and m.controls.index = -1,"above the line is what is offered")
    playKeys("down")
    check(m.controls.onOffer = false,"and below it the line again")
    playKeys("up OK")
    check(m.video.seek = 60,"it works from there as well")
    reaches(2)
    reaches(31)
    m.controls.offeredAt -= m.look.durations.offerTimeout
    check(offerNames() = "","after a while it only shows with the controls")
    showBar()
    check(offerNames() = "Skip intro","where it still is")

    reaches(2580)
    check(offerNames() = "Play now Hide" and m.controls.card.line.text = "Up next in 2:00","the next episode is offered when the credits begin")
    playKeys("right OK")
    reaches(2600)
    check(offerNames() = "" and m.pageName = "video","once hidden it stays away")
    m.top.request = {}
    m.video.state = "finished"
    onVideoState()
    check(m.pageName = "next" and announcedWords() = "Up next in 0:08: Play Back","then it is announced at the end")
    check(m.top.request.path = "/Stopped" and m.top.request.body.positionTicks = positionTicks(2700),"what ended counts as seen")
    playKeys("left right OK")
    check(m.pageName = "title" and m.queue = invalid,"Back leads to the page")

    playsEpisode("e1",["e2","e3"])
    m.video.state = "finished"
    onVideoState()
    m.announced.watch = {now:1,totalMilliseconds:keyTime}
    was = m.now
    m.announced.watch.now = 8000
    countDown()
    m.now = was
    check(m.pageName = "loading" and m.playItem.id = "e2" and m.queue.count() = 1,"it starts by itself after the countdown")
    streamsNow("e2")
    onReplyOf("segments",invalid)
    check(m.controls.following.id = "e3" and m.queue.count() = 1,"and the queue goes on")
    reaches(2666)
    check(offerNames() = "Play now Hide","without known credits it is offered shortly before the end")
    m.video.state = "finished"
    onVideoState()
    check(m.pageName = "loading" and m.playItem.id = "e3","what was offered follows without a pause")
    streamsNow("e3")
    reaches(2699)
    check(offerNames() = "","nothing comes after the last one")
    m.video.state = "finished"
    onVideoState()
    check(m.pageName = "title","so the page is there again")

    playsEpisode("e1",["e2"])
    reaches(2581)
    playKeys("OK")
    check(m.pageName = "loading" and m.playItem.id = "e2","Play now goes on at once")
    streamsNow("e2")
    check(playerKeys() = "previous favorite","the last one leads back")
    reaches(100)
    playerAction("previous")
    check(m.video.seek = 0 and m.playItem.id = "e2","first to its own beginning")
    reaches(3)
    playerAction("previous")
    check(m.playItem.id = "e1" and m.queue.count() = 1 and m.queue[0].id = "e2" and m.earlier.count() = 0,"and then to the one before")
    streamsNow("e1")
    check(m.top.request.kind = "earlier","which asks for what is before that")
    onReplyOf("earlier",{items:[{id:"e0",name:"e0",type:"Episode"},{id:"e1",name:"e1",type:"Episode"}]})
    onReplyOf("timeline",{id:"e1",chapters:[{name:"Opening",startPositionTicks:0},{name:"The harbour",startPositionTicks:6000000000&}]})
    check(playerKeys() = "chapters previous next favorite","so it goes back further than where somebody started")
    playerAction("chapters")
    check(m.menu.choices.count() = 2 and m.menu.selected = 0,"its chapters can be chosen")
    menuKey("down")
    menuKey("OK")
    check(m.video.seek = 600,"and lead there")
    playerAction("next")
    check(m.playItem.id = "e2" and m.earlier.count() = 2,"the way back grows on the way on")
    streamsNow("e2")
    stopFilm(false)
    check(m.earlier.count() = 0,"and ends on the page")
    playsEpisode("e1",[])
    reaches(2581)
    check(offerNames() = "Skip credits","without a next one the credits can be skipped")
    playKeys("OK")
    check(m.pageName = "title" and m.position = 2700,"and that is the end, which counts as seen")

    m.wishes = trackWishes({enableNextEpisodeAutoPlay:false})
    playsEpisode("e1",["e2"])
    reaches(2581)
    check(m.controls.card.line.text = "Next episode","nothing starts by itself for whoever does not want that")
    m.video.state = "finished"
    onVideoState()
    check(m.announced.watch = invalid and announcedWords() = "Next episode: Play Back","the next one waits")
    playKeys("play")
    check(m.playItem.id = "e2","until it is asked for")
    m.wishes = trackWishes()

    playsEpisode("e1",["e2"])
    m.touched = {totalSeconds:hoursLater}
    reaches(2581)
    check(m.controls.card.line.text = "Next episode","nobody seems to be there")
    m.video.state = "finished"
    onVideoState()
    check(announcedWords() = "Are you still watching?: Keep watching Back","so somebody is asked")
    playKeys("OK")
    check(m.playItem.id = "e2" and m.touched.totalSeconds() < 5,"and going on shows that they are")
    m.current.settings = {still_watching:["never",1&],offer_next:["off",1&]}
    m.touched = {totalSeconds:hoursLater}
    check(not isSilentFor(),"unless they never want to be asked")
    streamsNow("e2")
    m.controls.following = {id:"x",name:"x",type:"Episode"}
    reaches(2690)
    check(offerNames() = "","nor offered anything before the end")
    endVideo()
    m.pageName = "home"

    keepSeriesTracks(m.current,"s",{subtitle:false})
    m.current.settings.cinema_mode = ["off",1&]
    startFilm(true,{id:"e5",name:"e5",type:"Episode",seriesId:"s",runTimeTicks:27000000000&})
    answer = {playSessionId:"one",mediaSources:[{id:"e5",container:"mp4",supportsDirectPlay:true,defaultSubtitleStreamIndex:3,mediaStreams:[{type:"Subtitle",index:3,language:"eng"}]}]}
    m.top.request = {}
    onReplyOf("stream",answer)
    check(m.pageName = "loading" and m.top.request.kind = "stream" and m.top.request.body.subtitleStreamIndex = -1,"an episode from a list is asked for again without subtitles, as chosen for its series")
    onReplyOf("stream",answer)
    check(m.pageName = "video" and m.plan.shown = -1,"and then plays")
    m.chosen = invalid
    endVideo()
    m.pageName = "home"
    m.item = invalid
    m.playItem = invalid
    m.queue = invalid
end sub

function playerKeys() as string
    keys = []
    for each b in m.controls.buttons
        if b.key <> "more" then keys.push(b.key)
    end for
    return keys.join(" ")
end function

function hoursLater() as integer
    return 9000
end function

sub chooses(item as object, kind as string, value as integer)
    option = {pick:kind,value:value}
    pickOption(item,option)
    rememberTrack(item,option)
end sub

sub memoryChecks()
    current = m.current
    m.current = {userId:"one",name:"One"}
    m.chosen = invalid
    m.wishes = trackWishes()
    first = dubbed("e1","s",1)
    recallTracks(first)
    check(first.picked = invalid,"without a choice the server decides")
    chooses(first,"audio",2)
    chooses(first,"subtitles",4)
    following = dubbed("e2","s",5)
    recallTracks(following)
    check(following.picked.audio = 6 and following.picked.subtitle = 8,"the next episode has the same sound and subtitles, whatever their numbers")
    film = dubbed("f",invalid,1)
    recallTracks(film,{},chosenFor(film))
    check(film.picked.audio = 2,"so does what is watched after that")
    film = dubbed("f",invalid,1)
    recallTracks(film)
    check(film.picked = invalid,"and not something else that somebody asks for")
    chooses(dubbed("e1","other",1),"subtitles",-1)
    again = dubbed("e3","s",1)
    recallTracks(again)
    check(again.picked.subtitle = 4,"what was chosen for its series counts more")
    m.chosen = invalid
    later = dubbed("e3","other",1)
    recallTracks(later)
    check(later.picked.subtitle = -1 and later.picked.audio = invalid,"no subtitles is a choice too, and it is there the next time")
    film = dubbed("f",invalid,1)
    recallTracks(film)
    check(film.picked = invalid,"but not for other titles")
    pickOption(film,{pick:"audio",value:2})
    pickOption(film,{pick:"subtitles",value:-1})
    m.chosen = {seriesId:"other",tracks:{subtitle:{}}}
    rememberPicks(film)
    check(m.chosen.seriesId = invalid and m.chosen.tracks.audio.l = "jpn" and m.chosen.tracks.subtitle = false,"what was picked on the page of one counts from when it plays")
    rememberPicks(again)
    check(m.chosen = invalid,"what came from the series is nobody's new wish")
    m.sync = {serial:7}
    m.top.reply = {kind:"wishes",turn:0,status:200,index:7,data:{configuration:{rememberAudioSelections:false,audioLanguagePreference:"jpn"}}}
    onReply()
    again = dubbed("e3","s",1)
    recallTracks(again)
    check(again.picked.audio = invalid and again.picked.subtitle = 4,"who wants none of it kept has the server decide")
    again.mediaSources[0].mediaStreams[1].language = "dan"
    again.mediaSources[0].mediaStreams[1].displayTitle = "Danish"
    check(titleChoices(again,m.words,m.wishes)[0].options[0].name = "Japanese","their own language comes first in the lists")
    m.top.reply = {kind:"wishes",turn:0,status:200,index:6,data:{configuration:{}}}
    onReply()
    check(not m.wishes.audio.isKept,"an answer for somebody else is none")
    m.wishes = trackWishes()
    m.chosen = invalid
    m.current = current
end sub

' The next episode comes in the version of the one before: _carryTracks in queue_player.dart.
sub sameVersionChecks()
    freshPage()
    m.away = false
    m.converts = true
    m.chosen = invalid
    m.wishes = trackWishes()
    m.item = {id:"e1",type:"Episode",name:"E1",seriesId:"s",userData:{},mediaSources:twoVersions("e1"),sourceId:"e1-4k"}
    startFilm(true)
    if m.opening <> invalid then onReplyOf("intros",{items:[]})
    onReplyOf("stream",{playSessionId:"one",mediaSources:twoVersions("e1")})
    m.playing = true
    onReplyOf("following",{items:[{id:"e1",name:"E1",type:"Episode",seriesId:"s"},{id:"e2",name:"E2",type:"Episode",seriesId:"s"},{id:"e3",name:"E3",type:"Episode",seriesId:"s"}]})
    playVersion("e1-hd")
    onReplyOf("stream",{playSessionId:"one",mediaSources:twoVersions("e1")})
    m.playing = true
    playerAction("next")
    onReplyOf("stream",{playSessionId:"two",mediaSources:twoVersions("e2")})
    check(m.pageName = "video" and m.playItem.id = "e2" and m.plan.source = "e2-hd","the next episode has the version that was chosen for this one")
    m.playing = true
    playVersion("e2-4k")
    onReplyOf("stream",{playSessionId:"two",mediaSources:twoVersions("e2")})
    m.playing = true
    m.position = 0
    playerAction("previous")
    check(m.playItem.id = "e1" and m.top.request.body.mediaSourceId = "e1-4k","so has the one before it, whatever it had until then")
    onReplyOf("stream",{playSessionId:"one",mediaSources:twoVersions("e1")})
    m.playing = true
    playerAction("next")
    onReplyOf("stream",{playSessionId:"two",mediaSources:twoVersions("e2")})
    m.playing = true
    playerAction("next")
    onReplyOf("stream",{playSessionId:"three",mediaSources:[sourceFixture("e3")]})
    check(m.playItem.id = "e3" and m.plan.source = "e3","one without a choice plays what there is")
    putVideoAway()
    m.item = {id:"f",type:"Movie",name:"F",userData:{},mediaSources:twoVersions("f")}
    startFilm(true)
    if m.opening <> invalid then onReplyOf("intros",{items:[]})
    onReplyOf("stream",{playSessionId:"f",mediaSources:twoVersions("f")})
    check(m.plan.source = "f-4k","and what somebody starts by themselves has nothing of it")
    putVideoAway()
    blankSession()
end sub

function twoVersions(id as string) as object
    sources = []
    for each version in [["4k","4K"],["hd","1080p"]]
        source = sourceFixture(id+"-"+version[0])
        source.append({name:version[1],container:"mp4",supportsDirectPlay:true,mediaStreams:[{type:"Video",index:0,codec:"h264",width:1920,height:1080}]})
        sources.push(source)
    end for
    return sources
end function

function menuNames() as string
    if m.menu = invalid then return ""
    return choiceNames(m.menu.choices)
end function

function choiceNames(choices as object) as string
    names = []
    for each choice in choices
        names.push(choice.name)
    end for
    return names.join(", ")
end function

sub holds()
    onKeyEvent("OK",true)
    heldOK()
    onKeyEvent("OK",false)
end sub

' OK on an entry of the menu there is.
sub picks(name as string)
    for i = 0 to m.menu.choices.count() - 1
        if m.menu.choices[i].name = name then m.menu.index = i
    end for
    menuKey("OK")
end sub

sub hears(kind as string, status = 204 as integer)
    m.top.reply = {kind:kind,turn:m.turn,status:status,index:m.changeSerial}
    onReply()
end sub

sub cardMenuChecks()
    m.libraries = []
    m.shelves = []
    m.menu = invalid
    m.changing = {}
    m.changeSerial = 0
    m.tv = invalid
    m.song = invalid
    m.trail = []
    m.item = invalid
    m.details = invalid
    m.grid = invalid
    m.find = invalid
    m.features = {watching:{v:[1]}}
    m.current = {userId:"one",name:"One"}
    m.sync = invalid
    m.user = "one"
    m.server = "http://nas:8096"
    film = {id:"film",type:"Movie",name:"Film",runTimeTicks:72000000000#,userData:{playbackPositionTicks:6000000000#}}
    episode = {id:"e2",type:"Episode",name:"Second",seriesId:"show",seriesName:"Show",seasonId:"s1",userData:{}}
    several = {id:"e9",type:"Episode",name:"Ninth",seriesId:"other",seriesName:"Other",count:3}
    m.rows = [
        {kind:"continue_watching",title:"Continue",shape:"wide",column:0,first:0,items:[film]}
        {kind:"next_up",title:"Next up",shape:"wide",column:0,first:0,items:[episode]}
        {kind:"latest_in",title:"New",shape:"poster",column:0,first:0,items:[several]}
    ]
    m.row = 0
    m.bar = -1
    drawHome()
    onKeyEvent("OK",true)
    check(m.pageName = "home" and m.menu = invalid and m.hold <> invalid,"OK on a card waits for what comes")
    onKeyEvent("OK",false)
    check(m.top.request.kind = "title" and m.menu = invalid,"let go at once it opens the title")
    drawHome()
    holds()
    check(menuNames() = "Resume, Play from the start, Details, Mark as watched, Add to favourites, Remove from Continue watching, Add to a playlist","held it opens what can be done with it")
    check(m.top.request.kind = "cardFacts" and asked() = "http://nas:8096/Items/film?userId=one","and asks for the rest")
    m.menu.index = 3
    full = {id:"film",type:"Movie",name:"Film",runTimeTicks:72000000000#,userData:{},mediaSources:[{id:"film",mediaStreams:[{type:"Video",displayTitle:"4K HEVC"}]}]}
    m.top.reply = {kind:"cardFacts",turn:m.turn,status:200,index:m.menu.serial,data:full}
    onReply()
    check(menuNames() = "Play, Details, Mark as watched, Add to favourites, Remove from Continue watching, Add to a playlist, About the file" and m.menu.index = 2,"the highlight stays on what it is on")
    picks("About the file")
    check(m.menu.lines.count() > 0 and m.menu.card = invalid,"it says what is in the file")
    onKeyEvent("back",true)
    check(m.menu = invalid and m.pageName = "home","Back leads to the same card")
    holds()
    onKeyEvent("back",true)
    check(m.menu = invalid and m.pageName = "home" and m.row = 0,"so it does out of the menu")

    holds()
    picks("Mark as watched")
    check(m.top.request.kind = "cardMark" and m.top.request.method = "POST" and asked() = "http://nas:8096/UserPlayedItems/film?userId=one","the server hears of a mark")
    hears("cardMark",503)
    check(m.rows[0].items[0].id = "film" and m.notice <> invalid,"nothing changes when it did not")
    holds()
    picks("Mark as watched")
    hears("cardMark")
    check(m.rows[0].kind = "next_up" and m.top.request.kind = "home","what was watched goes, and the server says what comes next")

    holds()
    check(menuNames() = "Play, Details, Mark as watched, Add to favourites, Remove from Continue watching, Remove the whole series, Add to a playlist, Go to the series, Go to the season","an episode leads to what it is part of")
    picks("Add to favourites")
    hears("cardMark")
    check(m.rows[0].items[0].userData.isFavorite = true,"a favourite stays where it is")
    holds()
    picks("Remove the whole series")
    check(m.top.request.method = "PUT" and asked() = "http://nas:8096/everyfin/api/watching/1/removed/show","the plugin keeps the place")
    m.top.reply = {kind:"cardDrop",turn:m.turn,status:200,index:m.changeSerial,data:{state:"removed"}}
    onReply()
    check(m.rows.count() = 1 and m.rows[0].kind = "latest_in" and m.notice <> invalid,"then it is gone from the rows")

    holds()
    check(m.menu.title = "Other" and m.menu.card.id = "other" and menuNames() = "Play, Shuffle, Details, Mark as watched, Add to favourites, Add to a playlist","one card for several episodes is about their series")
    picks("Shuffle")
    check(asked() = "http://nas:8096/Items/other?userId=one" and m.autoPlay and m.playWay = "shuffle","it plays them mixed")

    drawHome()
    m.user = "one"
    m.item = invalid
    holds()
    picks("Add to a playlist")
    check(m.menu.title = m.words.add_to_playlist and menuNames() = "New playlist","a new list can be had at once")
    m.top.reply = {kind:"joinLists",turn:m.turn,status:200,index:m.menu.serial,data:{items:[{id:"p0",name:"Mine"},{id:"p1",name:"Theirs"},{id:"p2",name:"Ours"}]}}
    onReply()
    check(m.top.request.kind = "joinRight" and menuNames() = "New playlist","the server is asked about each of the others")
    for each answer in [[2,200,{canEdit:true}],[1,403,invalid],[0,200,{canEdit:true}]]
        m.top.reply = {kind:"joinRight",turn:m.turn,status:answer[1],index:m.menu.serial * 1000 + answer[0],data:answer[2]}
        onReply()
    end for
    check(menuNames() = "New playlist, Mine, Ours","those that somebody may change are there")
    picks("Ours")
    check(m.top.request.method = "POST" and asked() = "http://nas:8096/Playlists/p2/Items?userId=one&ids=other","it goes into the one that was chosen")
    endNotice()
    hears("cardJoin")
    check(m.notice <> invalid and m.menu = invalid,"and it says so")
    holds()
    picks("Add to a playlist")
    picks("New playlist")
    check(m.pageName = "typing" and m.typing.key = "list","a new one needs a name")
    m.typing.text = " Rainy days "
    onKeyEvent("play",true)
    check(m.pageName = "home" and asked() = "http://nas:8096/Playlists" and m.top.request.body.name = "Rainy days" and m.top.request.body.ids[0] = "other" and m.top.request.body.isPublic = false,"it is made with the title in it, and only for this person")
    holds()
    picks("Add to a playlist")
    picks("New playlist")
    m.top.request = {}
    onKeyEvent("back",true)
    check(m.pageName = "home" and m.top.request.kind = invalid,"without a name nothing is made")
    m.collects = true
    holds()
    picks("Add to a collection")
    m.top.reply = {kind:"joinLists",turn:m.turn,status:200,index:m.menu.serial,data:{items:[{id:"c0",name:"Best"}]}}
    onReply()
    check(menuNames() = "New collection, Best","collections need no more questions")
    picks("Best")
    check(asked() = "http://nas:8096/Collections/c0/Items?ids=other","the same goes for them")
    m.collects = false

    drawHome()
    m.people = [m.current]
    onKeyEvent("options",true)
    check(m.pageName = "home" and m.menu.isPerson and m.menu.title = m.current.name,"the star on Home is about whoever is watching")
    onKeyEvent("back",true)
    check(m.menu = invalid and m.pageName = "home","and Back closes that")
    m.people = []
    newPage("home")
    m.shelves = []
    check(m.hold = invalid,"another page forgets what was held")

    m.rows = [{kind:"latest_in",title:"New",shape:"poster",column:1,first:0,items:[{id:"x",type:"Movie",name:"X"},{id:"y",type:"Movie",name:"Y"}]}]
    m.user = "one"
    m.item = invalid
    m.administers = true
    drawHome()
    holds()
    full = {id:"y",type:"Movie",name:"Y",canDelete:true,userData:{},mediaSources:[{id:"y"},{id:"z"}]}
    m.top.reply = {kind:"cardFacts",turn:m.turn,status:200,index:m.menu.serial,data:full}
    onReply()
    check(m.menu.choices.peek().name = "Delete" and m.menu.choices[m.menu.choices.count() - 2].name = "Refresh information","what changes the server comes last")
    picks("Refresh information")
    check(m.menu.choices.count() = 4,"it asks how thoroughly the server is to look")
    picks("Find what is missing")
    check(m.top.request.method = "POST" and asked().instr("/Items/y/Refresh?metadataRefreshMode=FullRefresh") > 0 and asked().instr("replaceAllMetadata=false") > 0,"the server looks")
    hears("cardRefresh")
    holds()
    m.top.reply = {kind:"cardFacts",turn:m.turn,status:200,index:m.menu.serial,data:full}
    onReply()
    picks("Delete")
    m.top.request = {}
    check(m.menu.index = 0 and m.menu.answers.count() = 2,"it asks first, with the light on Keep")
    menuKey("OK")
    check(m.menu = invalid and m.top.request.kind = invalid,"Keep keeps it")
    askToDelete(full)
    menuKey("right")
    menuKey("OK")
    check(m.top.request.method = "DELETE" and asked() = "http://nas:8096/Items/y","the other one deletes it")
    hears("cardGone",403)
    check(m.rows[0].items.count() = 2,"it stays when the server refuses")
    askToDelete(full)
    menuKey("right")
    menuKey("OK")
    hears("cardGone")
    check(m.rows[0].items.count() = 1 and m.rows[0].column = 0,"it goes from every row")
    m.administers = false
    check(lossWords(full,m.words).instr("2 versions") > 0 and lossWords({id:"s",type:"Season",name:"One",childCount:1},m.words) = m.words.delete_detail_episodes_one and lossWords({id:"p",type:"Playlist",name:"P"},m.words) = m.words.delete_detail_list,"it says what is lost")

    m.features = invalid
    choices = cardChoices(film,{page:"",playing:false,pinned:false,keepsPlaces:false,isWatching:true,collects:true,administers:false},m.words)
    check(choices[5].act = "forget","without the plugin only the place can be forgotten")
    check(choiceNames(cardChoices(film,{page:"film",playing:false,pinned:false,keepsPlaces:true,isWatching:true,collects:true,administers:false},m.words)) = "Remove from Continue watching, Add to a playlist, Add to a collection","its own page has buttons for the rest")
    check(choiceNames(cardChoices({id:"r",type:"MusicAlbum",name:"Record",albumArtists:[{id:"a",name:"Artist"}]},{page:"",playing:true,pinned:false,keepsPlaces:true,isWatching:false,collects:true,administers:false},m.words)) = "Play, Shuffle, Play next, Add to the queue, Instant mix, Details, Add to favourites, Add to a playlist, Add to a collection, Go to Artist","an album joins what plays")
    check(choiceNames(cardChoices({id:"b",type:"BoxSet",name:"Set"},{page:"",playing:false,pinned:true,keepsPlaces:true,isWatching:false,collects:true,administers:false},m.words)) = "Play, Shuffle, Details, Mark as watched, Add to favourites, Remove from the home screen, Add to a playlist, Add to a collection","a collection can be on Home")
    check(not hasCardMenu({id:"p",type:"Program",name:"News"}) and not hasCardMenu({id:"f",type:"Folder",name:"F",folder:true}) and not hasCardMenu(invalid),"others have none")
    m.user = "one"
    m.item = {id:"film",type:"Movie",name:"Film"}
    playCard(film,"restart")
    check(m.autoPlay and m.playWay = "restart","from the start")
    m.item = invalid
    m.rows = []
    m.trail = []
    endNotice()
end sub

sub givesWork(index as integer, items as object, total = 0 as integer)
    m.top.reply = {kind:"work",turn:m.turn,status:200,index:index,data:{items:items,totalRecordCount:total}}
    onReply()
end sub

sub personChecks()
    m.user = "one"
    m.server = "http://nas:8096"
    m.current = {userId:"one",name:"One"}
    m.trail = []
    m.grid = invalid
    m.find = invalid
    m.song = invalid
    m.opened = invalid
    m.item = {id:"film",type:"Movie",name:"Film",userData:{},people:[],genres:[]}
    m.details = invalid
    showTitle()
    openRelated({id:"p",name:"Ann",type:"Person"},false)
    check(m.top.request.kind = "title" and asked() = "http://nas:8096/Items/p?userId=one","a person has a page")
    onReplyOf("title",{id:"p",type:"Person",name:"Ann",overview:"She plays.",premiereDate:"1971-03-05T00:00:00Z",userData:{}})
    check(m.pageName = "title" and m.detailsView.buttons.count() = 2 and m.detailsView.hasStory and m.detailsView.life.count() = 1,"who they are is there before what they are in")
    presses("OK")
    check(m.top.request.kind = "mark","the heart is lit from the start")
    givesWork(1,[])
    givesWork(0,[{id:"new",type:"Movie",name:"New",backdropImageTags:["b"]},{id:"old",type:"Movie",name:"Old"}],30)
    check(m.details.rows.count() = 0,"the rows wait for each other")
    givesWork(2,[{id:"e",type:"Episode",name:"Part"}],1)
    givesWork(3,[])
    givesWork(4,[])
    givesWork(5,[])
    rows = m.details.rows
    check(rows.count() = 2 and rows[0].title = m.words.films and rows[0].items.count() = 3 and rows[1].items.count() = 1,"each kind has a row, and a long one ends with the way to all of it")
    check(m.details.wall.id = "new" and m.detailsView.buttons.count() = 3,"the first picture there is stands behind them")
    m.top.request = {}
    presses("OK")
    check(m.top.request.kind = invalid,"the heart waits for its answer, also once the rows are there")
    onReplyOf("mark",{})
    check(m.item.userData.isFavorite and personActions()[0].icon = "favorite","which counts, though the page was drawn again")
    m.opened = invalid
    titleKey("up")
    check(m.details.section = -1 and m.detailsView.highlight.visible,"up leads to their story")
    titleKey("OK")
    check(m.menu.title = "Ann" and m.menu.lines.count() > 0,"it can be read")
    titleKey("back")
    titleKey("down")
    m.details.action = 1
    titleKey("OK")
    check(m.top.request.kind = "subject" and instr(1,asked(),"personIds=p") > 0 and instr(1,asked(),"sortBy=Random") > 0,"Shuffle plays everything of theirs")
    onReplyOf("subject",{items:[]})
    check(instr(1,asked(),"mediaTypes=Audio") > 0,"or their songs")
    onReplyOf("subject",{items:[]})
    check(m.notice <> invalid,"or says that there is nothing")
    endNotice()
    playSubject(m.item,false)
    onReplyOf("subject",{items:[{id:"a",type:"Movie",name:"A"},{id:"b",type:"Movie",name:"B"}]})
    check(m.top.request.kind = "stream" and m.playItem.id = "a" and m.queue.count() = 1,"one after the other")
    returnToTitle()
    check(m.pageName = "title" and m.item.id = "p","after which their page is there")
    openLibraryCard(rows[0].items[2],false)
    check(m.grid.heading = "Ann · "+m.words.films and instr(1,asked(),"includeItemTypes=Movie") > 0 and instr(1,asked(),"personIds=p") > 0 and instr(1,asked(),"PremiereDate") > 0,"all of them, the newest first")
    libraryKey("back")
    check(m.pageName = "title" and m.item.id = "p","and back")
    leaveTitle()
    openTitle("p",false)
    onReplyOf("title",{id:"p",type:"Person",name:"Ann",userData:{}})
    for i = 0 to 5
        givesWork(i,[])
    end for
    check(m.details.rows.count() = 0 and m.detailsView.buttons.count() = 2,"somebody can be in nothing")
    titleKey("down")
    check(m.details.section = 0 and m.details.said = invalid,"then nothing is below their buttons")
    preparePerson()
    for i = 0 to 5
        onReplyOf("work",invalid,i)
    end for
    m.opened = invalid
    check(buttonsBelow(m.details) = "again report" and m.details.said.buttons[0].caption.color = m.c.text,"what did not come is something else than nothing")
    presses("down")
    check(m.details.section = 1 and m.details.said.buttons[0].caption.color = m.c.onFocus and m.detailsView.buttons[0].caption.color = m.c.text,"down leads to what can be done about it")
    presses("options")
    check(m.menu = invalid,"there is no card for a menu")
    presses("right")
    presses("OK")
    check(m.top.request.kind = "software","a report can be sent")
    onReplyOf("report",{fileName:"upload_1.log"})
    check(m.menu.title = m.words.report_sent,"it says where that is")
    presses("OK")
    check(m.menu = invalid and m.details.section = 1,"and goes with OK")
    presses("up")
    check(m.details.section = 0 and m.details.said.buttons[1].caption.color = m.c.text,"up leads back to the buttons above")
    presses("OK")
    check(m.top.request.kind = "mark","there is the heart")
    presses("down")
    presses("left")
    presses("OK")
    check(m.top.request.kind = "work" and m.details.said = invalid and m.details.parts <> invalid,"and it can be asked for again")
    onReplyOf("mark",{})
    check(m.item.userData.isFavorite,"and the heart has its answer on the page that is loading")
    onReplyOf("work",invalid,0)
    for i = 1 to 5
        givesWork(i,[{id:"w"+i.toStr(),type:"Episode",name:"W"}],1)
    end for
    check(m.details.said = invalid and m.details.rows.count() > 0,"what did come is shown")
    check(choiceNames(cardChoices({id:"p",type:"Person",name:"Ann"},{page:"",playing:false,pinned:false,keepsPlaces:true,isWatching:false,collects:true,administers:false},m.words)) = "Play, Shuffle, Details, Add to favourites","a card of theirs has a menu too")
    m.item = invalid
    m.details = invalid
    m.trail = []
end sub

sub keptListChecks()
    m.memory = {}
    m.info = deviceFixture()
    m.sync = {serial:5}
    m.current = {userId:"one",name:"One",serverId:"k"}
    q = chr(34)
    prefs = {id:"usersettings",client:"emby",sortBy:"SortName",sortOrder:"Ascending",scrollDirection:"Horizontal",primaryImageWidth:250,primaryImageHeight:250,rememberIndexing:false,rememberSorting:false,showBackdrop:true,showSidebar:false,customPrefs:{}}
    prefs.customPrefs["landing-l"] = "favorites"
    prefs.customPrefs["l-movies"] = "{" + q + "SortBy" + q + ":" + q + "ProductionYear,PremiereDate,SortName" + q + "," + q + "SortOrder" + q + ":" + q + "Ascending" + q + "}"
    prefs.customPrefs["l-movies-_view"] = "ThumbCard"
    m.top.reply = {kind:"kept",turn:0,status:200,index:4,data:prefs}
    onReply()
    check(m.memory.kept = invalid,"an answer for somebody else says nothing")
    m.top.reply = {kind:"kept",turn:0,status:200,index:5,data:prefs}
    onReply()
    openLibraryFixture("movies")
    g = m.grid
    check(g.sections[g.section].key = "favorites","a library opens with the tab that was chosen for it")
    chooseSection(0)
    check(g.left.order = "released" and g.left.descending = false and listShape(g) = "wide","its list is as somebody left it, also in another app")
    givePage("f",14,60)
    useKey("order")
    m.menu.index = 0
    m.top.request = {}
    libraryKey("OK")
    check(m.memory.kept["l-movies"].instr("SortName") > 0,"another order is kept")
    openLook(0)
    m.top.request = {}
    libraryKey("OK")
    check(m.memory.kept["l-movies-_view"] = "Poster" and listShape(g) = "poster","so are the pictures")
    keepList("-_view","Thumb")
    check(m.top.request.document = "sections" and m.top.request.edit.name = "l-movies-_view" and m.top.request.edit.value = "Thumb" and m.top.request.edit.id = "usersettings","the server hears of it")
    m.top.request = {}
    m.top.reply = {kind:"sections",turn:m.turn,status:200,index:5,data:prefs,edited:true,quiet:true,edit:{key:"custom",name:"l-movies-_view",value:"Thumb"}}
    onReply()
    check(m.top.request.kind = invalid,"and nothing else happens")
    m.memory = {}
    openLibraryFixture("movies")
    m.top.request = {}
    keepList("","x")
    check(m.top.request.kind = invalid and m.grid.section = 0,"without knowing what is there nothing is written")
    listsHereChecks()
    m.grid = invalid
    m.memory = {}
end sub

' As after the end of the app: only what was written is left.
sub comesBack(collection as string)
    m.current = parseJson(formatJson(m.people))[0]
    m.memory = {lists:m.current.lists}
    m.top.request = {}
    openLibraryFixture(collection)
end sub

sub listsHereChecks()
    people = m.people
    current = m.current
    persist = m.persist
    m.persist = true
    m.current = {userId:"a",name:"A",server:"http://nas:8096",serverId:"k",token:"one"}
    m.people = [m.current]
    m.memory = {}
    openLibraryFixture("movies")
    givePage("f",14,60)
    openGroup("status",0)
    libraryKey("OK")
    m.top.request = {}
    libraryKey("back")
    check(m.top.request.kind = "library" and m.current.lists.count() = 1,"leaving the choices of a filter keeps them")
    closeMenu()
    comesBack("movies")
    check(m.grid.left.choices.status.count() = 1 and instr(1,asked(),"filters=") > 0,"the list is narrowed down as before when the app comes back")
    givePage("f",0,0)
    libraryKey("down")
    m.grid.focus = "cards"
    libraryKey("OK")
    check(m.grid.left.choices.count() = 0 and m.current.lists.count() = 0,"showing everything again is kept too")
    givePage("f",14,60)
    openLook(1)
    libraryKey("OK")
    closeMenu()
    check(m.top.request.kind = "preferences","so are the names below the pictures")
    comesBack("movies")
    check(m.grid.left.names = false,"which stay away")

    m.current.lists = []
    m.people = [m.current]
    openLibraryFixture("music")
    chooseSection(1)
    openOrders()
    m.menu.index = 3
    libraryKey("OK")
    comesBack("music")
    chooseSection(1)
    check(m.grid.left.order = "added","the order of a music library as well")
    openLibraryCard({type:"MusicGenre",id:"g",name:"Rock"},false)
    check(m.grid.left.order = "name","another list has its own")
    openOrders()
    m.menu.index = 1
    libraryKey("OK")
    leaveList()
    openLibraryCard({type:"MusicGenre",id:"h",name:"Jazz"},false)
    check(m.grid.left.order = "album_artist","albums of a genre come as those of the last one")
    leaveList()
    account = identityFor([m.current],{userId:"a",server:"http://nas:8096",serverId:"k",token:"new"})
    check(account.lists.count() = 2,"signing in again loses none of it")
    m.people = people
    m.current = current
    m.persist = persist
end sub

sub leavingChecks()
    people = m.people
    m.people = [{userId:"a",name:"A",server:"http://nas:8096",serverId:"k",token:"one"},{userId:"b",name:"B",server:"http://nas:8096",serverId:"k",token:"two"}]
    m.current = invalid
    persist = m.persist
    m.persist = true
    savePeople({remove:0})
    check(m.change.leaving.token = "one" and namesOf(m.change.people) = "b:two","the server hears of somebody who is removed")
    saves()
    check(namesOf(m.people) = "b:two" and m.top.request.kind = invalid,"once that is saved, and nothing of their sign-in stays behind")
    savePeople({remove:0,expired:true})
    check(m.change.leaving = invalid,"there is no need when the server has ended it")
    m.change = invalid
    m.server = "http://nas:8096"
    m.serverId = "k"
    m.serverName = "Home"
    m.door = {numbers:[{account:{userId:"b",serverId:"k",server:"http://nas:8096",token:"new"}},{account:{userId:"c",serverId:"k",server:"http://nas:8096",token:"three"}}],goOn:{}}
    m.pageName = "code"
    leaveGuests(guestsIn(m.door),false)
    check(namesOf(m.people) = "b:new" and m.top.request.kind = "preferences","whoever was let in and is here already stays signed in when somebody goes back")

    openGuests()
    pollCode()
    signInKey("up")
    m.turn++
    resumeDoor()
    pollCode()
    check(m.door.asked = 2 and m.door.busy,"numbers are asked again after something else, even if an answer was on its way")
    approves([false,true])
    check(m.door.entering,"while somebody is let in")
    turn = m.turn
    signInKey("OK")
    check(m.turn = turn and m.pageName = "code","OK waits")
    m.people = [{userId:"b",name:"B",server:"http://nas:8096",serverId:"k",token:"two"}]
    signInKey("back")
    m.top.reply = {kind:"guest",turn:turn,status:200,index:1,data:{accessToken:"later",user:{id:"b",name:"B"}}}
    onReply()
    check(m.pageName = "servers" and namesOf(m.people) = "b:later" and m.leaving = invalid,"whoever goes back then keeps the sign-in that comes after that")

    openGuests()
    pollCode()
    approves([],[true])
    m.top.reply = {kind:"guest",turn:m.turn,status:403,index:0}
    before = m.door.unsaid
    m.door.approved = []
    m.poll.control = ""
    letGuestIn()
    check(before = 6 and m.door.unsaid = 6 and m.poll.control = "start","new numbers are asked for once")

    m.people = [{userId:"u0",name:"Before",server:"http://nas:8096",serverId:"k",token:"old"}]
    openEntry(["a","b"])
    findsServer()
    turn = m.turn
    for i = 0 to 1
        m.top.reply = {kind:"entryState",turn:turn,status:200,index:i,data:{authenticated:true}}
        onReply()
    end for
    m.top.reply = {kind:"entryIn",turn:turn,status:200,index:0,data:{accessToken:"new",user:{id:"u0",name:"Before"}}}
    onReply()
    serversKey("OK")
    check(m.entry <> invalid and m.turn = turn,"nothing else begins while a phone brings people")
    serversKey("back")
    check(m.pageName = "people" and namesOf(m.people) = "u0:new" and m.entry = invalid,"Back keeps who was here already")
    m.top.reply = {kind:"entryIn",turn:turn,status:200,index:1,data:{accessToken:"away",user:{id:"u1",name:"Other"}}}
    onReply()
    check(namesOf(m.people) = "u0:new" and m.pageName = "people","and nobody comes in after that")
    m.door = invalid
    m.people = people
    m.persist = persist
end sub

sub finsChecks()
    waiting()
    check(m.fins <> invalid and not m.fins.root.visible,"the fins come only after a moment")
    lightFins()
    check(m.fins.root.visible and m.fins.animation.control = "start","then the light goes round")
    m.pageName = ""
    signIn()
    check(m.fins <> invalid,"they stand beside a search for servers")
    neighbour("n","New")
    check(m.fins <> invalid,"which goes on for others")
    m.top.reply = {kind:"looked",turn:0,status:200,index:m.choose.serial}
    onReply()
    check(m.fins = invalid,"and go with it")
    lightFins()
    view = {root:anyNode(),y:0}
    quietMessage(view,m.words.connecting,"")
    check(m.fins <> invalid and view.quiet.lines.count() = 0,"a list that loads has them instead of words")
    quietMessage(view,"Nothing","")
    check(m.fins = invalid and view.quiet.lines.count() = 1,"until it knows what there is")
end sub

sub givesCode(address as string, canMeet = true as boolean, number = "" as string, isSure = false as boolean)
    m.top.reply = {kind:"entryCode",turn:0,status:200,index:m.choose.letters,data:{address:address,canMeet:canMeet,number:number,isSure:isSure}}
    onReply()
end sub

sub brings(word as object)
    m.top.reply = {kind:"entry",turn:0,status:200,index:m.choose.letters,data:word}
    onReply()
end sub

' Everybody whose number was approved, then what became of each.
sub letsIn(approved as object, refused = [] as object)
    turn = m.turn
    for i = 0 to approved.count() - 1
        m.top.reply = {kind:"entryState",turn:turn,status:200,index:i,data:{authenticated:approved[i]}}
        onReply()
    end for
    while m.entry <> invalid
        index = m.entry.approved[m.entry.asked - 1]
        status = 200
        data = {accessToken:"t" + index.toStr(),user:{id:"u" + index.toStr(),name:"Person " + index.toStr()}}
        if index < refused.count() and refused[index]
            status = 401
            data = invalid
        end if
        m.top.reply = {kind:"entryIn",turn:m.turn,status:status,index:index,data:data}
        onReply()
    end while
    while m.change <> invalid
        m.top.reply = {kind:"remember",turn:m.turn,status:204}
        onReply()
    end while
end sub

sub openEntry(secrets as object)
    signIn()
    givesCode("https://everyfin.org/in#new")
    brings({serverId:"k",addresses:["http://away:8096","http://home:8096"],secrets:secrets})
end sub

sub findsServer()
    m.top.reply = {kind:"entryServer",turn:m.turn,status:200,index:1,data:{id:"k",version:"12.4.0",serverName:"Home",startupWizardCompleted:true}}
    onReply()
end sub

sub entryChecks()
    people = m.people
    persist = m.persist
    m.persist = true
    m.launched = true
    m.dialogOpen = false
    m.notice = invalid
    m.people = []
    signIn()
    check(m.choose.code = invalid and m.choose.list.width = m.s.serverSide,"there is room for the code from the beginning")
    givesCode("")
    check(m.choose.list.width = m.s.serverRow,"without a way for a phone the servers have the page")
    givesCode("https://everyfin.org/in#new")
    check(m.choose.list.width = m.s.serverSide and instr(1,m.paragraphs[0],"type the address") > 0,"the code comes when there is one")
    givesCode("https://everyfin.org/in#new",false)
    check(m.pageName = "servers" and instr(1,m.paragraphs[0],"type the address") = 0,"a Roku that a phone without the app cannot reach does not promise it")
    m.written = ""
    m.seen = {ms:590000,totalMilliseconds:sinceMark,mark:seenNow}
    givesCode("https://everyfin.org/in#new")
    check(m.seen.ms = 590000,"a code alone keeps no screensaver away")
    givesCode("https://everyfin.org/in#new",true,"0173")
    check(m.seen.ms = 0,"but whoever comes with a phone can read the number")
    m.seen = CreateObject("roTimespan")
    check(m.paragraphs[0] = m.words.entry_compare and m.choose.code <> "","a phone that has read it shows the same number")
    givesCode("https://everyfin.org/in#new",true,"0173",true)
    check(m.paragraphs[0] = m.words.entry_go_on,"and once somebody has said so it goes on there")
    givesCode("https://everyfin.org/in#new")
    check(instr(1,m.paragraphs[0],"type the address") > 0,"without a phone it says what to do")
    m.top.reply = {kind:"entryOutdated",turn:0,status:200,index:m.choose.letters}
    onReply()
    check(m.notice <> invalid and m.choose.code <> "","an older phone has to be updated")
    endNotice()
    givesCode("https://everyfin.org/in#new",true,"0173",true)
    letters = m.choose.letters
    brings({address:"typed.example"})
    check(m.choose.number = "","the number goes with the code")
    check(m.top.request.kind = "probe" and m.address = "typed.example" and m.choose.status.text = "Connecting…","an address from a phone is as if typed here")
    m.top.request = {}
    brings({address:"twice.example"})
    check(m.choose.code = invalid and m.choose.typed = "twice.example","a code is good for one letter, and what was typed there stays")
    connectFailed("no")
    check(m.top.request.kind = "letters" and m.choose.letters = letters + 1,"when that does not work there is another code")
    check(m.top.request.again,"which the page on the phone hears of")
    connectFailed("no")
    check(m.top.request.kind = "letters" and not m.top.request.again,"but not of one after an address that was typed here")

    openEntry(["a","b","c"])
    check(asked() = "http://home:8096/System/Info/Public" and m.top.request.kind = "entryServer","every address is asked")
    m.top.reply = {kind:"entryServer",turn:m.turn,status:200,index:0,data:{id:"other",version:"12.4.0",serverName:"Other",startupWizardCompleted:true}}
    onReply()
    check(m.choose.status.text = "Connecting…" and m.entry.left = 1,"another server at one of them is none")
    findsServer()
    check(m.server = "http://home:8096" and m.serverName = "Home" and m.entry.left = 3 and m.top.request.kind = invalid,"the right one is asked who may be in, and no secret stays behind")
    letsIn([true,false,true])
    check(m.people.count() = 2 and m.people[0].userId = "u0" and m.people[1].userId = "u2" and m.current.userId = "u0" and m.token = "t0","all who were chosen are in, and the first one watches")
    check(m.notice = invalid and m.people[1].token = "t2" and m.people[0].serverId = "k","nobody is missing")

    m.people = []
    openEntry(["a","b"])
    findsServer()
    letsIn([true,true],[false,true])
    check(m.people.count() = 1 and m.current.userId = "u0" and m.notice <> invalid,"it says when somebody is missing")
    endNotice()
    m.people = [{userId:"u1",name:"Before",server:"http://old:8096",serverId:"k",pin:"p",salt:"s"}]
    openEntry(["a","b"])
    findsServer()
    letsIn([true,true],[true,false])
    check(m.pageName = "people" and m.people.count() = 1 and m.people[0].pin = "p" and m.people[0].token = "t1" and m.notice <> invalid,"without the first one somebody is chosen, and a PIN stays")
    endNotice()

    m.people = []
    openEntry(["a"])
    findsServer()
    letsIn([false])
    check(m.pageName = "servers" and m.choose.status.text = m.words.guests_none_in and m.top.request.kind = "letters","nobody at all is another try")
    openEntry([])
    findsServer()
    check(m.top.request.kind = "code" and m.server = "http://home:8096","without a number somebody signs in here")
    openEntry(["a"])
    for i = 0 to 1
        m.top.reply = {kind:"entryServer",turn:m.turn,status:0,index:i}
        onReply()
    end for
    check(m.choose.status.text = m.words.error_server_unreachable,"a server that is away says so")
    m.top.request = {}
    serversKey("OK")
    check(m.pageName = "typing","and another one can be typed")
    typeKeys(["back"])
    signIn()
    brings({serverId:"k",addresses:["http://home:8096"],secrets:[]})
    serversKey("back")
    check(m.top.request.kind = "exit","Back leaves")
    m.people = people
    m.persist = persist
end sub

sub connectChecks()
    m.look = clientLook()
    m.people = [{userId:"a",name:"A",server:"http://known:8096",serverId:"k",serverName:"Known"},{userId:"b",name:"B",server:"http://known:8096",serverId:"k",serverName:"Known"}]
    m.choose = invalid
    m.dialogOpen = true
    signIn()
    check(m.pageName = "servers" and m.top.request.kind = "letters" and serverNames() = "Known Enter an address","the first page has the servers somebody is on, and looks for others")
    check(instr(1,m.choose.status.text,"Looking for servers") = 1,"it says that it looks")
    neighbour("k","Known")
    neighbour("n","New")
    neighbour("n","New")
    check(serverNames() = "Known New Enter an address" and m.choose.index = 0 and m.choose.status.text = "","each server is there once")
    serversKey("down")
    serversKey("down")
    neighbour("o","Other")
    check(m.choose.index = 3 and serverNames() = "Known New Other Enter an address","one that comes in leaves the highlight where it is")
    serversKey("up")
    serversKey("OK")
    check(m.top.request.kind = "probe" and asked() = "http://o:8096/System/Info/Public" and m.pageName = "servers" and m.choose.status.text = "Connecting…","the page stays while a server is asked")
    onReplyOf("probe",invalid)
    check(m.pageName = "servers" and m.choose.status.text = m.words.connect_error_not_jellyfin,"and says why that did not work")
    serversKey("OK")
    m.top.reply = {kind:"probe",turn:m.turn,status:0,index:0}
    onReply()
    check(m.choose.status.text = m.words.connect_error_unreachable,"nobody there is another thing")
    serversKey("OK")
    onReplyOf("probe",{id:"o",version:"12.4.0",serverName:"Other",startupWizardCompleted:true})
    check(m.server = "http://o:8096" and m.serverName = "Other" and m.top.request.kind = "code","with an answer it goes on to signing in")
    signIn()
    serversKey("down")
    serversKey("down")
    serversKey("down")
    serversKey("OK")
    check(m.pageName = "typing" and m.typing.key = "address" and m.typing.rows.count() = 6,"an address can be typed")
    m.typing.text = "not an address"
    onKeyEvent("play",true)
    check(m.pageName = "servers" and m.choose.status.text = m.words.connect_error_invalid_address,"one that is none says so beside the servers")
    m.choose.index = m.choose.rows.count() - 1
    serversKey("OK")
    check(m.typing.text = "not an address","what was typed is still there")
    onKeyEvent("back",true)
    check(m.pageName = "servers" and m.typing = invalid,"Back leads to the servers")
    m.choose.index = 0
    serversKey("OK")
    turn = m.turn
    m.choose.index = m.choose.rows.count() - 1
    serversKey("OK")
    m.top.reply = {kind:"probe",turn:turn,status:200,index:0,data:{id:"k",version:"12.4.0",serverName:"Known",startupWizardCompleted:true}}
    onReply()
    check(m.pageName = "typing","no earlier answer takes the keyboard away")
    onKeyEvent("back",true)
    silent = {kind:"probe",status:0,index:0}
    m.choose.index = 0
    serversKey("OK")
    silent.turn = m.turn
    m.top.reply = silent
    onReply()
    check(m.menu.title = invalid and m.menu.action = "moved" and m.menu.answers.count() = 2,"a server that was heard at another address is offered there")
    serversKey("back")
    check(m.menu = invalid and m.pageName = "servers" and m.people[0].server = "http://known:8096","nobody has to")
    m.choose.index = 0
    serversKey("OK")
    silent.turn = m.turn
    m.top.reply = silent
    onReply()
    serversKey("OK")
    check(asked() = "http://k:8096/System/Info/Public","it is asked there")
    onReplyOf("probe",{id:"other",version:"12.4.0",serverName:"Other",startupWizardCompleted:true})
    check(m.people[0].server = "http://known:8096","another server at that address changes nothing")
    signIn()
    m.choose.index = 0
    serversKey("OK")
    silent.turn = m.turn
    m.top.reply = silent
    onReply()
    serversKey("OK")
    onReplyOf("probe",{id:"k",version:"12.4.0",serverName:"Known",startupWizardCompleted:true})
    check(m.server = "http://k:8096" and m.people[0].server = "http://k:8096" and m.people[1].server = "http://k:8096","with an answer everybody on it moves along")
    signIn()
    check(m.choose.rows[0].moved = invalid,"then it is where it was heard")
    m.choose.found = []
    m.top.request = {}
    m.top.reply = {kind:"looked",turn:0,status:200,index:m.choose.serial}
    onReply()
    check(m.top.request.kind = "look" and m.choose.status.text = m.words.connect_none_found,"without one it goes on looking")
    m.top.reply = {kind:"looked",turn:0,status:200,index:m.choose.serial-1}
    m.top.request = {}
    onReply()
    check(m.top.request.kind = invalid,"an earlier search says nothing any more")
    serversKey("back")
    check(m.pageName = "people","Back again leads to the people")
    m.people = []
    showServers()
    serversKey("back")
    check(m.top.request.kind = "exit","and out of the app where there are none")
end sub

' A page on a phone knows the server whose address was typed there, and hears of no other.
sub leadChecks()
    m.look = clientLook()
    m.people = []
    m.choose = invalid
    signIn()
    brings({address:"http://typed:8096"})
    onReplyOf("probe",{id:"t",version:"12.4.0",serverName:"Typed",startupWizardCompleted:true})
    onReplyOf("code",{code:"123450",secret:"s0"})
    check(m.top.request.kind = "lead" and instr(1,m.top.request.link,"http://typed:8096?code=123450&") > 0,"a page where the address was typed goes on to the server")
    for each address in ["not an address","http://slow:8096"]
        signIn()
        neighbour("o","Other")
        brings({address:address})
        serversKey("OK")
        check(asked() = "http://o:8096/System/Info/Public","somebody chooses a server at the TV instead")
        onReplyOf("probe",{id:"o",version:"12.4.0",serverName:"Other",startupWizardCompleted:true})
        m.top.request = {}
        onReplyOf("code",{code:"123450",secret:"s0"})
        check(m.door.code = "123450" and m.top.request.kind = invalid,"of which the page hears nothing after " + address)
    end for
    m.choose = invalid
end sub

sub qualityLineChecks()
    m.away = invalid
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.look = clientLook()
    m.here = {}
    m.refused = {}
    m.droughts = []
    m.line = invalid
    m.testing = invalid
    m.sync = {serial:4}
    onReplyOf("place",{isInNetwork:false},3)
    check(m.away = invalid,"an answer for somebody else says nothing")
    onReplyOf("place",{isInNetwork:true},4)
    check(m.away = false,"the server says that this TV is at home")
    film = {id:"film",name:"Film",type:"Movie",userData:{playbackPositionTicks:600000000&},runTimeTicks:72000000000&}
    source = {id:"file",container:"mkv",bitrate:9000000,supportsDirectPlay:true,mediaStreams:[{type:"Video",codec:"h264",bitRate:8000000,width:1920,height:1080}]}
    plays(film,false)
    check(m.top.request.kind = "stream" and m.top.request.body.maxStreamingBitrate > 9000000,"where nothing is measured")
    onReplyOf("place",invalid,4)
    check(m.away = false,"a server that does not say where the TV is has it at home")
    onReplyOf("place",{isInNetwork:false},4)

    plays(film,false)
    check(m.top.request.kind = "speed" and m.top.request.url = "http://nas:8096/Playback/BitrateTest?size=","away from home the line is measured first")
    asked = m.top.request.index
    onReplyOf("speed",{bits:1000000},asked - 1)
    check(m.line = invalid and m.top.request.kind = "speed","an answer to an earlier question is none")
    onReplyOf("speed",{bits:10000000},asked)
    check(m.top.request.kind = "stream" and m.top.request.body.maxStreamingBitrate = 7000000 and m.top.request.body.startTimeTicks = 600000000,"and the video leaves some of it free")
    m.top.request = {}
    plays(film,false)
    check(m.top.request.kind = "stream","the next one knows the line")
    m.here = {max_bitrate_away:"3000000"}
    plays(film,false)
    check(m.top.request.body.maxStreamingBitrate = 3000000,"a choice of somebody needs no measuring")
    m.here = {}
    m.line = invalid
    plays(film,false)
    m.turn++
    m.top.request = {}
    m.top.reply = {kind:"speed",turn:m.turn-1,status:200,index:m.testing,data:{bits:8000000}}
    onReply()
    check(m.top.request.kind = invalid and m.line.bits = 5600000,"whoever has left gets no video, but the line is known")
    m.line = invalid
    plays(film,false)
    onReplyOf("speed",invalid,m.testing)
    check(m.top.request.kind = "stream" and m.top.request.body.maxStreamingBitrate > 9000000 and lineKnown(m.line,m.look.durations),"without an answer the film comes as it is")

    ' A line that turns out to be too slow.
    streams("one",source)
    m.video.position = 100
    m.video.state = "buffering"
    onVideoState()
    check(m.controls.dry = invalid,"the beginning takes as long as it takes")
    m.video.state = "playing"
    onVideoState()
    m.video.state = "buffering"
    onVideoState()
    check(m.drought.duration = 15 and m.drought.control = "start","a picture that stands still is watched")
    m.video.state = "playing"
    onVideoState()
    check(m.drought.control = "stop" and m.droughts.count() = 0,"a moment is nothing")
    m.controls.watch = {totalMilliseconds:tenThousand}
    m.video.state = "buffering"
    onVideoState()
    m.controls.dry.at = 0
    m.video.state = "playing"
    onVideoState()
    check(m.droughts.count() = 1,"some seconds are remembered")
    m.controls.jump = 90
    m.controls.seekTime = 9000
    m.video.state = "buffering"
    onVideoState()
    m.controls.dry.at = 0
    m.video.state = "playing"
    onVideoState()
    check(m.droughts.count() = 1,"not those after a jump")
    m.controls.jump = invalid
    m.droughts.push(CreateObject("roTimespan"))
    m.video.state = "buffering"
    onVideoState()
    check(m.drought.duration = 3,"the third time comes sooner")
    m.notice = invalid
    lineTooSlow()
    check(m.pageName = "loading" and m.top.request.body.maxStreamingBitrate = 6000000 and m.top.request.body.startTimeTicks = 1000000000 and m.droughts.count() = 0,"then less of it comes, from the same place on")
    check(m.line.bits = 6000000 and m.line.tooMuch and m.notice = invalid,"which is what this quality is for")

    m.here = {max_bitrate_away:"none"}
    plays(film,false)
    streams("two",source)
    m.video.state = "playing"
    onVideoState()
    m.video.state = "buffering"
    onVideoState()
    lineTooSlow()
    check(m.top.request.body.maxStreamingBitrate = 6000000 and m.notice <> invalid,"whoever wanted the best is told")
    endNotice()
    plays(film,false)
    check(m.top.request.body.maxStreamingBitrate > 9000000,"the next film is not to blame")
    streams("three",source)
    m.video.state = "playing"
    onVideoState()
    m.video.state = "buffering"
    onVideoState()
    m.converts = false
    m.video.state = "playing"
    onVideoState()
    m.video.state = "buffering"
    onVideoState()
    check(m.drought.duration = 30,"there is more patience with what cannot get any less")
    m.top.request = {}
    lineTooSlow()
    check(m.top.request.kind = "stream" and m.top.request.body.maxStreamingBitrate > 9000000,"a server that converts nothing has nothing less, so it is opened again as it is")
    m.converts = true
    streams("four",source)
    m.video.state = "playing"
    onVideoState()
    lineTooSlow()
    check(m.pageName = "video","what goes on is left alone")
    stopFilm(false)

    ' Channels wait for the line as well.
    m.here = {}
    m.line = invalid
    p = {station:{id:"bbc"},pending:false,retry:5,attempt:0,played:false}
    m.tv = {player:p}
    m.top.request = {}
    tuneStation()
    check(p.pending and m.top.request.kind = "speed","a channel asks for the line first")
    m.top.request = {}
    tuneStation()
    check(p.pending and m.top.request.kind = invalid,"once")
    m.tv = invalid
    forgetAccount()
    check(m.away = invalid and m.testing = invalid,"another server is somewhere else")
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.user = "one"
end sub

' What a second look at the player found.
sub playerMendChecks()
    m.earlier = []
    m.earliest = invalid
    m.memory = {kept:{}}
    m.here = {}
    playsEpisode("e1",["e2"])
    m.current.settings = {segment_outro:["skip",1&]}
    reaches(2581)
    check(m.pageName = "next" and m.announced.item.id = "e2","credits that are passed over lead to the next episode")
    playsEpisode("e1",[])
    m.current.settings = {segment_outro:["skip",1&]}
    reaches(2581)
    check(m.video = invalid and m.playItem = invalid,"or out of the last one")

    source = {id:"film",container:"mkv",supportsDirectPlay:true,mediaStreams:[
        {type:"Audio",index:1,codec:"aac",displayTitle:"English"}
        {type:"Subtitle",index:2,codec:"pgssub",isTextSubtitleStream:false,displayTitle:"Pictures"}
    ]}
    film = {id:"film",name:"Film",type:"Movie",userData:{},runTimeTicks:72000000000&}
    m.current.settings = invalid
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("one",source)
    m.playing = true
    m.controls.root.visible = true
    playerAction("subtitles")
    playKeys("down OK")
    check(m.pageName = "loading" and m.top.request.kind = "stream","subtitles that the server draws can be chosen with the remote")

    ' Back while the first of a list loads.
    m.item = invalid
    m.trail = []
    m.grid = invalid
    m.film = {item:film}
    m.earlier = [film]
    m.earliest = "x"
    m.opening = {}
    m.pageName = "loading"
    m.rows = []
    m.token = ""
    onKeyEvent("back",true)
    check(m.film = invalid and m.earlier.count() = 0 and m.earliest = invalid and m.opening = invalid,"Back while something loads leaves nothing for the next film")

    ' The title page after a film with a trailer.
    film.userData = {}
    plays(film)
    onReplyOf("intros",{items:[{id:"t1",name:"T1",type:"Video"}]})
    streamsNow("t1")
    m.video.state = "finished"
    onVideoState()
    streamsNow("film")
    m.video.position = 3000
    m.position = 3000
    stopFilm(false)
    check(m.item.userData.playbackPositionTicks = 30000000000&,"the page of a film knows where it was left after a trailer as well")

    ' A picture that begins a while before the place somebody went to.
    playsEpisode("e1",["e2"])
    m.captions.cues = timedTexts({TrackEvents:[{Text:"Fifty",StartPositionTicks:500000000,EndPositionTicks:540000000},{Text:"Sixty",StartPositionTicks:600000000,EndPositionTicks:640000000}]})
    m.current.settings = {segment_intro:["none",1&]}
    reaches(10)
    seekVideo(60)
    check(captionText() = "Sixty","a jump shows what is said where it goes")
    m.video.position = 10.25
    onPosition()
    check(captionText() = "Sixty","while the picture is still at the old place")
    m.video.position = 51
    onPosition()
    check(captionText() = "Fifty" and m.controls.jump = invalid,"and then what is said where the picture is")

    playsEpisode("e1",["e2"])
    reaches(35)
    check(offerNames() = "Skip intro","an intro can be passed over")
    playKeys("OK")
    m.video.position = 52
    onPosition()
    check(offerNames() = "" and placeNow() = 60,"and is not offered again when the picture begins before its end")
    m.video.position = 61
    onPosition()
    check(placeNow() = 61,"until it is past that")
    seekVideo(30)
    m.video.position = 28
    onPosition()
    check(offerNames() = "Skip intro","whoever goes back to an intro may change their mind")

    ' A pause is no time that passes.
    playsEpisode("e1",["e2"])
    m.captions.cues = timedTexts({TrackEvents:[{Text:"Twelve",StartPositionTicks:120000000,EndPositionTicks:130000000},{Text:"Fifty",StartPositionTicks:500000000,EndPositionTicks:540000000}]})
    reaches(12)
    m.video.state = "paused"
    onVideoState()
    m.captions.clock = {ms:40000,totalMilliseconds:sinceMark,mark:startAnew}
    m.video.state = "playing"
    onVideoState()
    check(captionText() = "Twelve","after a pause the line is the same")

    ' What somebody changed just before Back.
    m.sync = {serial:7}
    m.wishes.goesOn = true
    data = configurationFixture()
    data.policy = {enableUserPreferenceAccess:true}
    replaceField(data.configuration,"EnableNextEpisodeAutoPlay",false)
    m.top.reply = {kind:"configuration",turn:m.turn-1,status:200,index:7,edited:true,data:data}
    onReply()
    check(not m.wishes.goesOn,"a setting counts even if its page is gone before the server has answered")
    m.sync = invalid

    ' Trying again while the question about trailers is still open.
    film.userData = {}
    plays(film)
    onReplyOf("stream",invalid)
    m.token = "t"
    m.top.request = {}
    onKeyEvent("OK",true)
    onReplyOf("intros",{items:[]})
    streams("one",source)
    check(m.pageName = "video","trying again leads to the film")

    ' Another sound starts the stream again, but not the video.
    playsEpisode("e1",["e2"])
    reaches(35)
    playKeys("back")
    m.current.settings = {segment_intro:["skip",1&]}
    m.controls.offers.nextHidden = true
    reopenVideo()
    streamsNow("e1")
    check(m.controls.offers.nextHidden and m.controls.offers.parts.count() = 2,"a new stream of the same video remembers what was put away")
    startFilm(true,m.queue[0],[])
    streamsNow("e2")
    check(not m.controls.offers.nextHidden and m.controls.offers.parts.count() = 0,"another video does not")

    m.decoders = {drawn:"pictures"}
    m.plan.file = source
    m.captions.long = true
    paintWait()
    m.plan.shown = -1
    loadCaptions()
    check(not m.captions.note.visible,"Off takes the note away as well")
    stopFilm(false)
end sub

function sinceMark() as integer
    return m.ms
end function

sub startAnew()
    m.ms = 0
end sub

' OK on an entry of the menu that is open.
sub takes(name as string)
    for i = 0 to m.menu.choices.count()-1
        if m.menu.choices[i].name = name then m.menu.index = i
    end for
    onKeyEvent("OK",true)
    if m.pageName = "video" then onKeyEvent("OK",false)
end sub

function detailOf(name as string) as dynamic
    playerAction("more")
    for each row in m.menu.choices
        if row.name = name
            closeMenu()
            return row.detail
        end if
    end for
    closeMenu()
    return "missing"
end function

sub moreMenuChecks()
    m.sync = {serial:7}
    m.memory = {kept:{}}
    m.here = {}
    m.away = false
    m.converts = true
    m.sleep = invalid
    m.earlier = []
    m.earliest = invalid
    playsEpisode("e1",["e2","e3"])
    playerAction("more")
    check(m.menu.title = "More" and detailOf("Queue") = "1 of 3" and detailOf("Repeat") = "Off" and detailOf("Quality") = "Best for this TV" and detailOf("How it is played") = "Automatic" and detailOf("Switch person") = "One","More says what is on")
    playerAction("more")
    takes("Queue")
    check(m.menu.choices.count() = 3 and m.menu.choices[0].playing = true and m.menu.index = 0,"the queue has a sign beside what plays")
    takes("e3")
    check(m.playItem.id = "e3" and m.earlier.count() = 2 and m.queue.count() = 0 and m.pageName = "loading","any of it can be played")
    streamsNow("e3")
    playerAction("more")
    takes("Queue")
    check(m.menu.index = 2,"and opens where it is")
    takes("e1")
    check(m.playItem.id = "e1" and m.earlier.count() = 0 and m.queue.count() = 2,"also one from before")
    streamsNow("e1")
    playerAction("more")
    takes("Queue")
    takes("e1")
    check(m.pageName = "video" and m.playItem.id = "e1","what plays already goes on")

    ' Repeat.
    playerAction("more")
    takes("Repeat")
    takes("This one")
    check(m.loop = "one" and detailOf("Repeat") = "This one" and m.top.request.body.repeatMode = "RepeatOne","one can repeat, and the server knows")
    m.controls.line.length = 2700
    reaches(2690)
    check(offerNames() = "","then the next one is not offered")
    m.video.state = "finished"
    onVideoState()
    check(m.playItem.id = "e1" and m.pageName = "loading" and m.earlier.count() = 0,"it starts again")
    streamsNow("e1")
    m.loop = "all"
    m.queue = []
    m.earlier = [{id:"e0",name:"e0",type:"Movie"}]
    m.controls.following = comingAfter(m.queue,m.earlier,m.playItem,m.loop)
    playerAction("next")
    check(m.playItem.id = "e0" and m.queue.count() = 1 and m.queue[0].id = "e1","the queue goes round")
    playsEpisode("e1",["e2"])
    check(m.loop = "off","something else starts without it")

    ' The version.
    source = {id:"big",name:"Large",container:"mp4",supportsDirectPlay:true,mediaStreams:dubbed("big","s",5).mediaSources[0].mediaStreams}
    m.playItem.mediaSources = [{id:"e1",name:"Small",mediaStreams:dubbed("e1","s",1).mediaSources[0].mediaStreams},source]
    m.plan.file = m.playItem.mediaSources[0]
    m.plan.append({heard:2,shown:3,second:4})
    m.chosen = invalid
    check(detailOf("Version") = "Small","the version has its name")
    m.position = 100
    m.video.position = 100
    playerAction("more")
    takes("Version")
    check(m.menu.selected = 0,"with a tick in the list")
    takes("Large")
    check(m.pageName = "loading" and m.top.request.body.mediaSourceId = "big" and m.top.request.body.startTimeTicks = 1000000000 and m.offers = invalid,"another one goes on at the same place, with an intro of its own")
    check(m.top.request.body.audioStreamIndex = 6 and m.top.request.body.subtitleStreamIndex = 7 and m.playItem.picked.second = 8 and m.chosen = invalid,"and with the sound and the subtitles that were on, though nobody chose them")
    rememberPicks(m.playItem)
    check(m.chosen = invalid and seriesTracks(m.current,"s").count() = 0,"which is no wish either when it plays once more from its page")
    streams("one more",source)
    pickOption(m.playItem,{pick:"audio",value:6})
    playVersion("e1")
    rememberPicks(m.playItem)
    check(m.playItem.picked.audio = 2 and m.playItem.picked.subtitle = 3 and m.chosen.tracks.audio.l = "jpn" and m.chosen.tracks.subtitle = invalid,"while what somebody did choose still is one")
    m.current.tracks = invalid
    m.chosen = invalid
    m.playItem.sourceId = "big"
    source.mediaStreams = []
    m.playItem.picked = invalid
    streams("two",source)
    check(m.plan.source = "big","and plays")

    ' The quality.
    m.plan.file.bitrate = 9000000
    playerAction("more")
    takes("Quality")
    check(m.menu.choices[2].name = "Up to 8 Mbps" and m.menu.selected = 0,"only less than the file has is offered")
    takes("Up to 3 Mbps")
    check(m.here.max_bitrate = "3000000" and m.top.request.body.maxStreamingBitrate = 3000000,"a quality counts at once and stays for this place")
    m.here = {}
    streams("three",source)

    ' How it is played.
    playerAction("more")
    takes("How it is played")
    takes("Converted by your server")
    check(m.top.request.body.allowVideoStreamCopy = false and m.way = "converted","somebody can have it converted")
    source.supportsDirectPlay = false
    source.transcodingUrl = "/Videos/e1/master.m3u8"
    streams("four",source)
    check(detailOf("How it is played") = "Converted by your server","and sees that")
    playerAction("more")
    takes("How it is played")
    takes("Automatic")
    check(m.way = invalid and m.top.request.body.enableDirectPlay,"or leave it to the app")
    source.supportsDirectPlay = true
    streams("five",source)

    ' How the words look.
    playerAction("more")
    takes("Subtitle timing and style")
    takes("Size")
    takes("140 %")
    check(setting(m.current,"subtitle_size") = "140" and m.menu.title = "Subtitle timing and style" and m.menu.index = 0 and m.menu.choices[0].chosen = "140 %","the look changes under the open list")
    takes("Bold")
    check(setting(m.current,"subtitle_bold") = "off" and m.menu.index = 4,"yes and no need no list")
    closeMenu()

    ' The sleep timer.
    playerAction("more")
    takes("Sleep timer")
    check(m.menu.selected = 0,"no sleep at first")
    takes("30 minutes")
    check(detailOf("Sleep timer") = "Stops in 30m","the time that is left stands there")
    m.sleep.watch = {ms:1770000,totalMilliseconds:sinceMark}
    m.video.state = "playing"
    m.playing = true
    m.controls.root.visible = false
    sleepTick()
    check(offerNames() = "10 more minutes Hide" and m.controls.card.time.text = "Stops in 0:30","the last minute has a card")
    playKeys("OK")
    check(offerNames() = "" and sleepLeft() > 600000,"which gives more time")
    m.sleep.watch = {ms:m.sleep.length-20000,totalMilliseconds:sinceMark}
    sleepTick()
    playKeys("right OK")
    check(offerNames() = "" and m.sleep.hidden,"or goes away")
    m.sleep.watch.ms = m.sleep.length
    m.refresh = false
    sleepTick()
    check(m.video = invalid and m.sleep = invalid,"then the video stops")
    playsEpisode("e1",["e2"])
    planSleep("30")
    m.sleep.watch = {ms:m.sleep.length+90000,totalMilliseconds:sinceMark}
    sleepTick()
    check(m.pageName = "video" and m.sleep = invalid,"not when the TV was off at that time and somebody is there now")
    planSleep("after")
    check(detailOf("Sleep timer") = "At the end of this episode" and not goesOnAlone(),"it can be the end of this one")
    m.video.state = "finished"
    onVideoState()
    check(m.video = invalid and m.pageName <> "next" and m.sleep = invalid,"after which nothing comes")
    playsEpisode("e1",["e2"])
    planSleep("after")
    endReached(true)
    check(m.playItem.id = "e2","unless somebody wants the next one")
    planSleep("60")
    playsEpisode("e1",[])
    check(m.sleep <> invalid and m.sleep.length = 3600000,"a time goes on over what somebody starts")
    planSleep("off")
    check(m.sleep = invalid,"and can be switched off")
    playerAction("more")
    takes("Switch person")
    check(m.video <> invalid and menuNames() = "Add someone, Manage people","the video goes on while somebody looks who is there")
    playKeys("back")
    check(m.menu = invalid and m.pageName = "video","and when nobody else wants it")
    playerAction("more")
    takes("Switch person")
    takes("Manage people")
    check(m.pageName = "people" and m.video = invalid,"somebody else can take over")
end sub

' About what plays, and the page of somebody in it.
sub storyPanelChecks()
    blankSession()
    m.people = []
    m.memory = {kept:{}}
    m.here = {}
    m.away = false
    m.converts = true
    m.sleep = invalid
    m.loop = "off"
    m.earlier = []
    m.earliest = invalid
    playsEpisode("e1",["e2"])
    check(detailOf(m.words.about_title) = "missing","nothing is told where there is nothing")
    people = [{id:"p1",name:"Ann",type:"Actor",role:"Bear"},{id:"p2",name:"Bo",type:"GuestStar"}]
    onReplyOf("timeline",{id:"e1",overview:"A bear goes out."+chr(10)+"And comes back.",people:people,mediaSources:[{id:"e1"}]})
    m.playItem.seriesName = "The Bears"
    playerAction("more")
    takes(m.words.about_title)
    view = m.menu.about
    check(m.menu.title = "e1" and view.rows.count() = 2 and view.index = -1 and m.pageName = "video","an episode from a list learns what it is about, and tells it under its name")
    check(view.list.slots[0].name.text = "Ann" and view.list.slots[0].detail.text = "Bear" and view.list.slots[0].picture <> invalid,"with everybody in it")
    playKeys("OK")
    check(m.menu <> invalid and m.pageName = "video","OK has nothing to open in the text")
    playKeys("down down")
    check(view.index = 1 and view.list.edges.visible and m.controls.root.visible,"the keys go on to the people")

    ' The video waits for whoever looks at somebody.
    m.position = 100
    m.video.position = 100
    m.controls.paused = false
    planSleep("after")
    playKeys("OK")
    check(m.video = invalid and m.pageName = "loading" and instr(1,asked(),"/Items/p2?") > 0,"OK opens the page of one")
    onReplyOf("title",{id:"p2",type:"Person",name:"Bo",userData:{}})
    check(m.pageName = "title" and m.item.id = "p2" and m.trail.count() = 1,"which takes the place of the video")
    presses("back")
    check(m.pageName = "loading" and m.playItem.id = "e1" and m.top.request.kind = "stream" and m.top.request.body.startTimeTicks = 1000000000 and m.trail.count() = 0,"Back leads to the video, where it was")
    streamsNow("e1")
    check(m.menu <> invalid and m.menu.about.index = 1 and m.item.id = "page" and not m.resumePaused and m.queue[0].id = "e2" and sleepsAfterThis(),"with the panel as it was, and what comes after it")
    planSleep("off")
    playKeys("back")
    check(m.menu = invalid and m.pageName = "video" and m.controls.buttons[m.controls.index].key = "more","and Back leads to the video, with the remote where it was")

    ' Paused, it stays so. Before the page is there Back leads to the video as well.
    m.controls.paused = true
    playerAction("more")
    takes(m.words.about_title)
    playKeys("down OK back")
    check(m.pageName = "loading" and m.playItem.id = "e1" and m.resumePaused,"a video that was paused stays so")
    streamsNow("e1")
    closeMenu()

    ' Something else that plays takes its place.
    playerAction("more")
    takes(m.words.about_title)
    playKeys("down OK")
    onReplyOf("title",{id:"p1",type:"Person",name:"Ann",userData:{}})
    startFilm(true,{id:"other",name:"Other",type:"Movie",runTimeTicks:27000000000&})
    streamsNow("other")
    stopFilm(false)
    check(m.pageName = "title" and m.item.id = "p1","from there another one can be played")
    m.top.request = {}
    presses("back")
    check(m.pageName = "title" and m.item.id = "page" and m.video = invalid and m.playItem = invalid,"and then nothing waits any more")
    startFilm(true,{id:"next",name:"Next",type:"Movie",runTimeTicks:27000000000&})
    streamsNow("next")
    check(m.menu = invalid,"the panel does not come back over something else")
    stopFilm(false)

    ' What played before has nothing to do with what begins there.
    playsEpisode("e2",["e3"])
    onReplyOf("earlier",{items:[{id:"e1",name:"e1",type:"Episode",seriesId:"s"},{id:"e2",name:"e2",type:"Episode",seriesId:"s"}]})
    leavesForAnn("e2",people)
    startFilm(true,{id:"other",name:"Other",type:"Movie",runTimeTicks:27000000000&})
    streamsNow("other")
    check(m.earlier.count() = 0 and m.earliest = "other" and moreWays().count = 1,"a film from there has a queue of its own")
    stopFilm(false)

    ' The same during what comes before a film.
    playsEpisode("trailer",[])
    m.film = {item:{id:"big",name:"Big",type:"Movie",userData:{}},ofPage:false}
    leavesForAnn("trailer",people)
    startFilm(true,{id:"other",name:"Other",type:"Movie",runTimeTicks:27000000000&})
    streamsNow("other")
    check(m.film = invalid,"nor is it one before the film from then")
    endReached()
    check(m.pageName = "title" and m.item.id = "p1","so that its end leads to the page it was opened from")
    playsEpisode("trailer",[])
    m.film = {item:{id:"big",name:"Big",type:"Movie",userData:{}},ofPage:false}
    leavesForAnn("trailer",people)
    presses("back")
    check(m.playItem.id = "trailer" and m.film <> invalid and m.film.item.id = "big","Back leads to the one before the film")
    streamsNow("trailer")
    m.film = invalid
    stopFilm(false)
end sub

' From what plays to the page of the first of its people.
sub leavesForAnn(id as string, people as object)
    onReplyOf("timeline",{id:id,overview:"A bear goes out.",people:people,mediaSources:[{id:id}]})
    playerAction("more")
    takes(m.words.about_title)
    playKeys("down OK")
    onReplyOf("title",{id:"p1",type:"Person",name:"Ann",userData:{}})
end sub

sub wordTimeChecks()
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.sync = {serial:7}
    m.here = {}
    source = {id:"file",container:"mkv",supportsDirectPlay:true,defaultSubtitleStreamIndex:2,mediaStreams:[
        {type:"Subtitle",index:2,codec:"subrip",isTextSubtitleStream:true,displayTitle:"Danish",language:"dan"}
        {type:"Subtitle",index:3,codec:"subrip",isTextSubtitleStream:true,displayTitle:"German",language:"ger"}
        {type:"Subtitle",index:4,codec:"pgssub",isTextSubtitleStream:false,displayTitle:"Pictures",language:"eng"}
    ]}
    film = {id:"film",name:"Film",type:"Movie",userData:{},runTimeTicks:72000000000&}
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("one",source)
    m.playing = true
    m.video.state = "playing"
    first = timedTexts({TrackEvents:[{Text:"Goddag",StartPositionTicks:100000000,EndPositionTicks:120000000}]})
    second = timedTexts({TrackEvents:[{Text:"Guten Tag",StartPositionTicks:110000000,EndPositionTicks:130000000}]})
    onReplyOf("captions",first,2)
    playerAction("subtitles")
    check(m.menu.choices.count() = 5 and m.menu.choices[4].name = "Second subtitles" and m.menu.choices[4].detail = "Off","below the subtitles is a way to a second one")
    takes("Second subtitles")
    check(menuNames() = "Off, German","those that are on already or that the server draws are left out")
    takes("German")
    check(m.top.request.kind = "captions" and m.top.request.index = 3 and m.captions.cues <> invalid,"the second ones come without a new stream")
    onReplyOf("captions",second,3)
    reaches(11)
    check(captionText() = "Goddag" and m.drawn.said.second[0].text = "Guten Tag","both are there")
    m.video.position = 11.5
    onPosition()
    check(abs(m.captions.timer.duration - .5) < .001,"until the first of them changes")
    reaches(12)
    check(m.drawn.said.main.count() = 0 and m.drawn.said.second[0].text = "Guten Tag","each comes and goes by itself")
    playerAction("subtitles")
    check(m.menu.choices[4].detail = "German","and has its name in the menu")
    takes("German")
    check(m.plan.shown = 3 and m.plan.second = -1 and pickedOf(m.playItem).second = -1,"what was second and is first now is not there twice")
    onReplyOf("captions",second,3)

    ' In time.
    reaches(10)
    playerAction("more")
    takes("Subtitle timing and style")
    check(m.menu.choices[0].name = "Subtitle timing" and m.menu.choices[0].chosen = "As in the file","the timing comes first")
    takes("Subtitle timing")
    check(m.menu = invalid and m.timing <> invalid and captionText() = "","a box over the video")
    for i = 1 to 10
        onKeyEvent("left",true)
        onKeyEvent("left",false)
    end for
    check(m.timing.text.text = "1.0 s earlier" and captionText() = "Guten Tag","the words come earlier while it plays")
    onKeyEvent("right",true)
    check(m.timing.hold.control = "start","a held key goes on")
    holdTiming()
    onKeyEvent("right",false)
    check(m.timing.moved = 400 and m.timing.hold.control = "stop","in larger steps")
    onKeyEvent("OK",true)
    check(m.timing = invalid and m.pageName = "video" and shiftOf(m.here,shiftKey(m.plan.file,3)) = 400 and m.top.request.kind = "here","OK keeps it for this file")
    onKeyEvent("OK",false)
    check(detailOf("Subtitle timing and style") = "0.4 s earlier","and it stands in the menu")
    reopenVideo()
    streams("two",source)
    check(m.captions.moved = .4,"it is still there the next time")
    switchTrack({pick:"subtitles",value:2,name:"Danish"})
    check(m.captions.moved = 0,"but not for other subtitles")
    openTiming()
    onKeyEvent("back",true)
    check(m.timing = invalid and m.pageName = "video","Back closes the box alone")
    onKeyEvent("back",false)
    switchTrack({pick:"subtitles",value:-1,name:"Off"})
    check(detailOf("Subtitle timing and style") = invalid and not canMoveWords(),"without subtitles there is nothing to move")
    openTiming()
    stopFilm(false)
    check(m.timing = invalid,"the box goes with the video")
end sub

' The channel that is asked for does not come, however often. Without a list the server has opened it.
sub failsToCome(status as integer, kind = "liveOpen" as string, codec = "h264" as string)
    p = m.tv.player
    for i = 0 to 3
        if p.failure <> invalid then return
        if kind = "liveList" then channelOpens("empty",codec)
        m.top.reply = {kind:kind,turn:m.turn,status:status,index:p.ticket,data:invalid}
        onReply()
        if p.retry <> invalid
            m.tv.watch.now = p.retry
            watchTick(p.retry)
        end if
    end for
end sub

function failureNames() as string
    return keysOf(m.tv.player.failure.buttons)
end function

sub unopenedChecks()
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.here = {}
    m.away = false
    m.converts = true
    m.sleep = invalid
    m.menu = invalid
    m.policy = {}
    p = channelOn()
    m.tv.channels.push({number:"3",id:"three",name:"Three",favorite:false})
    watchKey("down")
    watchTick(m.tv.watch.now+1000)
    check(p.failure = invalid and p.station.id = "two","another channel is on its way")
    stationAction("list")
    liveKey("down")
    failsToCome(500)
    check(p.failure.message = m.words.player_error_channel and failureNames() = "again way report","a channel that does not come says so in the middle, with what can be done about it")
    check(p.bar.root.visible and p.bar.body.visible and p.bar.station.text = "2   Two" and p.bar.next.text <> m.words.player_error_channel,"and the strip still says which one it is")
    check(not p.bar.row.visible and not p.bar.sign.visible and p.bar.clock.text = "","but has nothing to press")
    check(m.tv.side = invalid and p.failure.index = 0,"what lay over it goes, so that it can be answered")
    check(m.tv.channels[m.tv.row].id = "two","and what was lit there with it")
    was = m.tuneNumber
    liveKey("right")
    check(p.failure.index = 1 and m.tuneNumber = was,"Right goes among its buttons")
    liveKey("OK")
    check(menuNames() = m.words.automatic+", "+m.words.music_converted,"another way is one that the server makes")
    check(p.failure.buttons[1].caption.color = m.c.text,"while nothing behind the panel is lit")
    liveKey("back")
    check(m.menu = invalid and p.failure <> invalid and p.failure.index = 1,"Back leads from there to the message")
    check(p.failure.buttons[1].caption.color = m.c.onFocus,"with the button lit again")
    liveKey("OK")
    takes(m.words.music_converted)
    check(p.way = "converted" and p.failure = invalid and m.tuneNumber = was+1 and m.top.request.body.allowVideoStreamCopy = false,"and a choice asks for it at once")
    failsToCome(500)
    p.failure.index = 2
    liveKey("OK")
    check(m.top.request.kind = "software" and offersReport(),"a report begins with the version of the server")
    onReplyOf("report",{fileName:"upload_1.log"})
    check(m.menu.title = m.words.report_sent,"it says where that is")
    liveKey("back")
    check(m.menu = invalid and p.failure <> invalid,"Back leads to the message again")
    p.failure.index = 0
    was = m.tuneNumber
    liveKey("OK")
    check(p.failure = invalid and m.tuneNumber = was+1 and m.top.request.kind = "liveOpen" and m.top.request.item = "two","Try again asks once more")
    channelComes("at last")
    showStrip()
    check(p.bar.row.visible and p.bar.sign.visible and p.bar.clock.text <> "" and p.failure = invalid,"and once it comes, everything is as usual")

    ' The way on and back.
    p.way = invalid
    retuneStation()
    failsToCome(500)
    liveKey("rewind")
    check(p.failure <> invalid and p.seek = invalid,"there is nothing to wind")
    liveKey("up")
    check(p.station.id = "one" and p.failure = invalid,"Up and Down lead to the other channels, as over a picture")
    watchTick(m.tv.watch.now+1000)
    channelComes("one again")
    liveKey("down")
    watchTick(m.tv.watch.now+1000)
    failsToCome(500)
    showNumber(false)
    check(m.tv.dial <> invalid,"and so do numbers")
    liveKey("back")
    check(m.tv.dial = invalid and p.failure <> invalid,"which leave it there until one is chosen")
    liveKey("back")
    check(m.tv.player = invalid and m.tv.list <> invalid and m.tv.row = 1,"Back leads to the guide, at this channel")

    ' What is no surprise.
    p = channelOn()
    retuneStation()
    failsToCome(403)
    check(p.attempt = 0 and p.failure.message = m.words.player_error_not_allowed and failureNames() = "again","what somebody may not watch is said at once, and is no matter for a report")
    tuneAgain()
    failsToCome(0)
    check(p.failure.message = m.words.error_server_unreachable and failureNames() = "again","a server that is away is no fault of the channel")
    tuneAgain()
    failsToCome(0,"liveList")
    check(p.failure.message = m.words.player_error_channel and failureNames() = "again way report","one that has opened it is there, though nothing comes")
    tuneAgain()
    failsToCome(500,"liveList")
    check(p.failure.message = m.words.player_error_channel_silent and failureNames() = "again","and when the server gets nothing from it, no other way of playing it helps")
    check(m.notice = invalid,"which is all that is said then")
    tuneAgain()
    failsToCome(500,"liveList","mpeg2video")
    check(p.failure.message = m.words.player_error_channel and failureNames() = "again way report","where the server has to convert it, that may be what fails")
    tuneAgain()
    failsToCome(500,"liveList","")
    check(p.failure.message = m.words.player_error_channel_silent,"which nobody knows of a channel before its picture is known")
    tuneAgain()
    told = ""
    for i = 1 to 3
        channelOpens("empty")
        m.top.reply = {kind:"liveList",turn:m.turn,status:500,index:p.ticket,data:invalid}
        onReply()
        if m.notice = invalid then told += "-" else told += "+"
        m.tv.watch.now = p.retry
        watchTick(p.retry)
    end for
    check(told = "-++","that nothing comes yet is said once the first wait was not enough")
    watchKey("down")
    check(m.notice = invalid,"and not over the next channel")
    watchKey("up")
    watchTick(m.tv.watch.now+1000)
    p.way = "converted"
    failsToCome(500,"liveList")
    check(p.failure.message = m.words.player_error_channel and failureNames() = "again way report","who chose to have it converted is offered the other way")
    p.way = invalid
    m.converts = false
    tuneAgain()
    failsToCome(500)
    check(failureNames() = "again report","who may not have anything converted has no other way")
    m.converts = true

    ' While somebody looks at the guide.
    tuneAgain()
    stationAction("guide")
    failsToCome(500)
    check(m.tv.list <> invalid and not p.bar.root.visible and p.failure <> invalid,"the guide stays where it is")
    hideListing()
    showStrip()
    check(p.bar.root.visible,"and the message is behind it")

    ' A page that fails while a channel plays has a report of its own.
    tuneAgain()
    channelComes("for the page")
    stationAction("guide")
    m.tv.pages.push({root:anyNode(),said:{message:"No",buttons:[],index:0}})
    check(offersReport(),"a report about a page over the channel is one")
    m.tv.pages = []
    check(not offersReport(),"and there is none about a channel that plays")
    hideListing()

    ' A recording that is still being made.
    p.recording = {id:"r",name:"News",userData:{},dateCreated:guideIso(10000)}
    p.complete = false
    stationFailed("unplayable")
    check(p.failure.message = m.words.player_error_unplayable and not p.bar.body.visible,"a recording has no strip then, and is no channel")
    leaveWatch()
    m.tv = invalid
end sub

' A channel that plays, with its controls.
function channelOn() as object
    m.pageName = "live"
    m.page = anyNode()
    stations = [{number:"1",id:"one",name:"One",favorite:false},{number:"2",id:"two",name:"Two",favorite:false}]
    m.tv = {words:m.words,place:1,filter:false,all:stations,channels:stations,row:0,now:10000,blocks:{},requests:{},pages:[],cursor:10000,watch:{now:0,totalMilliseconds:keyTime},tick:anyNode(),summaries:{},places:{},filled:{},serial:0,changes:0,version:0,top:0,tab:"guide",mode:"guide",focus:"bar"}
    m.tuneNumber = 0
    chooseStation(stations[0],false)
    channelComes("first")
    return m.tv.player
end function

sub channelOpens(session as string, codec = "h264" as string)
    p = m.tv.player
    streams = [{type:"Video",index:0,codec:codec,width:1920,height:1080},{type:"Audio",index:1,codec:"mp2",channelLayout:"stereo",language:"eng"}]
    streams.append(itemsOf(m.moreStreams))
    onReplyOf("liveOpen",{playSessionId:session,mediaSources:[{id:"source",liveStreamId:"tuner",container:"ts",bitrate:20000000,defaultAudioStreamIndex:1,transcodingUrl:"/live.m3u8",mediaStreams:streams}]},p.ticket)
    onReplyOf("liveStart",{},p.ticket)
end sub

sub channelComes(session as string)
    p = m.tv.player
    channelOpens(session)
    onReplyOf("liveList",{length:60,first:0},p.ticket)
    p.video.state = "playing"
    p.video.position = 30
    p.video.duration = 60
    p.played = true
    p.position = 30
end sub

sub libraryPageChecks()
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.sync = {serial:7}
    m.memory = {kept:{},keptId:"kept"}
    m.menu = invalid
    m.plugin = true
    m.libraries = [{id:"f",name:"Films",collection:"movies"}]
    data = configurationFixture()
    m.configuration = data.configuration
    m.mayChange = true
    data.policy = {isAdministrator:true}
    visits("home")
    sets(m.words.libraries_arrange)
    check(m.options.page = "libraries" and m.options.agenda = invalid,"the libraries are asked for")
    onReplyOf("arrangement",{items:[{id:"f",name:"Films",type:"CollectionFolder",collectionType:"movies",imageTags:{primary:"p"}},{id:"s",name:"Series",type:"CollectionFolder",collectionType:"tvshows"},{id:"b",name:"Books",type:"CollectionFolder",collectionType:"books"}]})
    list = m.options.agenda
    check(list <> invalid and list.lit and list.slots[1].name.text = "Series" and list.slots[1].glyph.text <> "" and list.slots[0].glyph.text = "","all of them are there, with a picture or a sign")
    settingsKey("down")
    settingsKey("OK")
    check(m.options.page = "library" and m.options.name = "Series" and m.options.rows[0].key = "move","each has a page of its own")
    settingsKey("OK")
    list = m.options.agenda
    check(m.options.page = "libraries" and list.carried <> invalid and list.slots[1].detail.text = m.words.move_help_on_tv,"Move leads back to the list with the library in the hand")
    settingsKey("up")
    check(list.slots[0].name.text = "Series" and list.slots[1].name.text = "Films","it goes along with the keys")
    settingsKey("back")
    check(m.options.page = "libraries" and list.carried = invalid and list.slots[0].name.text = "Films" and list.index = 1,"Back puts it where it was")
    m.options.carried = {first:1,last:1}
    drawSettings()
    settingsKey("up")
    settingsKey("OK")
    edit = m.top.request.edit
    check(edit.name = "OrderedViews" and edit.value.join("") = "sfb" and m.options.views[0].id = "s" and m.options.agenda.index = 0,"OK puts it there and tells the server")
    m.viewsTurn = invalid
    m.top.reply = {kind:"configuration",turn:m.turn,status:200,index:7,data:data,edited:true,arranged:true}
    onReply()
    check(m.top.request.kind = "views" and m.refresh,"the bar and Home follow")
    settingsKey("OK")
    settingsKey("down")
    settingsKey("OK")
    edit = m.top.request.edit
    check(edit.key = "listed" and edit.name = "MyMediaExcludes" and edit.id = "s" and edit.value,"a library can be hidden")
    m.top.reply = {kind:"configuration",turn:m.turn,status:200,index:7,data:data,edited:true,arranged:true}
    onReply()
    m.options.index = 3
    settingsKey("OK")
    m.menu.index = 1
    settingsKey("OK")
    check(m.memory.kept["landing-s"] = "suggestions" and m.options.rows[3].chosen = m.words.suggestions,"and open on another tab")
    settingsKey("back")
    check(m.options.page = "libraries" and m.options.agenda.slots[0].detail.text = "Opens on Suggestions","which the list says")
    settingsKey("back")
    check(m.options.page = "home","Back leads to Home's settings")
    onReplyOf("arrangement",invalid)
    settingsKey("back")
    m.libraries = []
end sub

sub liveMoreChecks()
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.here = {}
    m.away = false
    m.converts = true
    m.sleep = invalid
    m.menu = invalid
    m.policy = {}
    p = channelOn()
    names = []
    p.previous = {id:"two",name:"Two"}
    showStrip()
    for each b in p.bar.buttons
        names.push(b.key+":"+b.label)
    end for
    check(names.join(" ") = "list:Channels number: last:Two guide:Guide favorite: more:More","the buttons of a channel stand as in the client, and the last one has its name")
    stationAction("more")
    check(menuNames() = "Quality, Sleep timer, Switch person, Don't note what I watch, How it is played, Playback information","More has what goes with a channel")
    liveKey("back")
    check(m.menu = invalid and p.bar.root.visible,"Back leads to the buttons")

    ' A channel in two languages.
    check(p.sounds.count() = 1,"one sound is no choice")
    m.moreStreams = [{type:"Audio",index:2,codec:"mp2",language:"dan"},{type:"Subtitle",index:3,codec:"DVBSUB",language:"dan",isTextSubtitleStream:false}]
    retuneStation()
    channelComes("two sounds")
    showStrip()
    names = []
    for each b in p.bar.buttons
        names.push(b.key)
    end for
    check(names.join(" ") = "list number last guide audio subtitles favorite more","a channel in two languages has buttons for them")
    stationAction("audio")
    check(m.menu.selected = 0 and m.menu.choices.count() = 2,"the list says what is on")
    check(m.menu.choices[1].detail = m.words.music_converted,"and what the server converts")
    ticket = p.ticket
    takes("English")
    check(p.ticket = ticket and p.video <> invalid,"which goes on when it is chosen again")
    stationAction("audio")
    takes("Dansk")
    check(p.ticket = ticket+1 and m.top.request.body.audioStreamIndex = 2 and m.top.request.body.mediaSourceId = "source" and p.bar.buttons.count() = 8,"another language opens it again, and the buttons stay")
    channelComes("danish")
    check(p.plan.heard = 2,"and is what is on")
    stationAction("subtitles")
    check(m.menu.choices[1].detail = m.words.info_picture_converted,"what it draws into the picture says so")
    takes("Dansk")
    check(m.top.request.body.subtitleStreamIndex = 3 and m.top.request.body.audioStreamIndex = 2,"the server draws the subtitles")
    m.moreStreams = invalid
    p.picked = {}
    retuneStation()
    channelComes("first again")

    ' The information, with how far it is behind.
    stationAction("more")
    takes("Playback information")
    check(m.insight <> invalid and m.top.request.kind = "conversion","a channel has it too")
    onReplyOf("conversion",[{transcodingInfo:{isVideoDirect:true,isAudioDirect:false,videoCodec:"h264",audioCodec:"aac"}}])
    for i = 0 to 2
        m.insight.clock = {ms:i*4000,totalMilliseconds:sinceMark}
        p.video.downloadedSegment = {status:0,segSize:2000000,segType:0,segStart:40+i*4,segDuration:"4"}
        pieceCame()
        p.edgeAt = m.tv.watch.now-2000
        followInsight()
    end for
    check(m.insight.graphs.count() = 3 and m.insight.graphs[1].key = "behind" and m.insight.graphs[1].number.text = "32.0 s" and m.insight.graphs[2].number.text = "22.0 s","and how far it is behind")
    check(instr(1,m.insight.key,"Sound converted by your server") > 0 and instr(1,m.insight.key,"4 Mbps") > 0 and instr(1,m.insight.key,"20 Mbps") = 0,"with the bitrate that was counted")

    ' Another quality and another way open it again.
    plan = p.plan
    p.plan = invalid
    stationAction("more")
    takes("Quality")
    check(m.menu.choices.count() > 3,"the quality can be chosen before the channel is there")
    closeMenu()
    p.plan = plan
    before = p.ticket
    stationAction("more")
    takes("Quality")
    check(m.menu <> invalid,"a choice leads to the next menu")
    m.menu.index = 2
    chosen = m.menu.choices[2].value
    liveKey("OK")
    check(hereSetting(m.here,qualityKey(false)) = chosen and p.ticket = before+1 and p.video = invalid and m.insight = invalid,"another quality opens the channel again")
    channelComes("second")
    check(m.insight <> invalid and p.previous.id = "two","and the information comes back")
    stationAction("more")
    takes("How it is played")
    takes("Converted by your server")
    check(p.way = "converted" and m.top.request.kind = "liveOpen" and m.top.request.body.allowVideoStreamCopy = false,"somebody can ask for another picture")
    channelComes("third")
    check(instr(1,p.plan.url,"AllowVideoStreamCopy=false") > 0,"and gets it")
    chooseStation(m.tv.channels[1],false)
    check(p.way = invalid,"which does not hold for the next channel")
    check(p.picked.audio = invalid and p.sounds.count() = 0,"nor does a language")
    channelComes("fourth")
    switchInsight()

    ' The sleep timer.
    stationAction("more")
    takes("Sleep timer")
    check(menuNames() = "Off, 30 minutes, 60 minutes, 90 minutes","a channel has no end")
    takes("30 minutes")
    check(sleepLeft() > 1700000 and not offerShown(),"it runs")
    m.sleep.watch = {ms:1770000,totalMilliseconds:sinceMark}
    sleepTick()
    check(offerShown() and p.bar.card.time.text <> "" and not offerHasKeys(),"the last minute is told over the channel")
    p.active = true
    watchKey("up")
    check(p.bar.onOffer and p.station.id = "two" and offerHasKeys() and not p.bar.dot.visible,"Up from the line leads to it")
    watchKey("down")
    check(not p.bar.onOffer and p.bar.dot.visible,"and Down back")
    hideStrip()
    check(offerHasKeys(),"without the controls it has the remote")
    liveKey("right")
    liveKey("OK")
    check(not offerShown() and m.sleep.hidden and p.station.id = "two","and can be put away")
    m.sleep.watch.ms = m.sleep.length
    sleepTick()
    check((m.tv = invalid or m.tv.player = invalid) and m.sleep = invalid,"then the channel stops")

    p = channelOn()
    planSleep("30")
    m.sleep.watch = {ms:1770000,totalMilliseconds:sinceMark}
    sleepTick()
    check(offerShown(),"the card is there again")
    m.sleep.watch.ms = m.sleep.length+m.look.durations.sleepGrace+1000
    sleepTick()
    check(m.tv.player <> invalid and not offerShown() and m.sleep = invalid,"it goes when the time came while the TV was off")
    m.sleep = {watch:{ms:1770000,totalMilliseconds:sinceMark},length:1800000,hidden:false}
    hideStrip()
    sleepTick()
    liveKey("OK")
    check(sleepLeft() > 600000 and p.bar.offer = invalid,"or there is more time")
    m.sleep = invalid
    showStrip()
    stationAction("more")
    takes("Switch person")
    check(m.tv <> invalid and p.video <> invalid,"a channel goes on until somebody is chosen")
    takes("Manage people")
    check(m.tv = invalid and m.pageName = "people","somebody else can take over")

    ' A recording that goes on.
    p = channelOn()
    file = {id:"file",name:"Film",overview:"On the sea",dateCreated:guideIso(9000),userData:{}}
    chooseStation(m.tv.channels[0],false,false,file)
    p.played = true
    p.position = 20
    p.edge = 60
    p.paused = true
    showStrip()
    stationAction("more")
    check(menuNames().instr("About") = 0,"a recording says what it is about")
    closeMenu()
    waiting = p.ticket
    p.ticket = invalid
    stationAction("favorite")
    check(m.top.request.kind = "recordMark" and m.top.request.method = "POST","a recording that does not open can be a favourite as well")
    p.ticket = waiting+1
    onReplyOf("recordMark",{},m.top.request.index)
    check(file.userData.isFavorite = true and m.tv.marking = false,"and is one, whatever was tried in the meantime")
    p.ticket = waiting
    playWay("converted")
    check(p.resumeAt = 20 and p.resumePaused = true,"and goes on where it was")

    ' There is one page at a time. Back leads to the list that the recording is in.
    file.people = [{id:"p1",name:"Ann",type:"Actor",role:"Bear"}]
    m.trail = []
    m.item = invalid
    showStrip()
    stationAction("more")
    takes(m.words.about_title)
    check(m.menu.title = "Film" and m.menu.about.rows.count() = 1,"it tells who is in it")
    playKeys("down OK")
    check(m.tv = invalid and instr(1,asked(),"/Items/p1?") > 0,"and leads to the page of somebody")
    onReplyOf("title",{id:"p1",type:"Person",name:"Ann",userData:{}})
    presses("back")
    check(m.tv <> invalid and m.tv.place = 1 and m.tv.tab = "guide" and m.trail.count() = 0,"from which Back leads to live TV")
    disposeLive()
end sub

sub insightPanelChecks()
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.sync = {serial:7}
    m.boot = {device:"a b",version:"1"}
    m.here = {}
    source = {id:"file",container:"mkv",bitrate:9000000,supportsDirectPlay:true,mediaStreams:[{type:"Video",codec:"h264",width:1920,height:1080}]}
    film = {id:"film",name:"Film",type:"Movie",userData:{},runTimeTicks:72000000000&}
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("one",source)
    check(m.insight = invalid and detailOf("Playback information") = "Off","nobody sees it who has not asked for it")
    m.top.request = {}
    playerAction("more")
    takes("Playback information")
    check(m.insight <> invalid and m.current.playbackInfo = "on" and detailOf("Playback information") = "On" and m.top.request.kind <> "conversion" and m.insight.graphs.count() = 0,"it is there, and asks the server nothing about the original file")
    source.supportsDirectPlay = false
    source.transcodingUrl = "/Videos/film/master.m3u8"
    reopenVideo()
    streams("two",source)
    streams("three",source)
    check(m.insight <> invalid,"and stays for what comes next")
    m.top.request = {}
    m.insight.asked = invalid
    followInsight()
    check(m.top.request.kind = "conversion" and m.top.request.url.endsWith("/Sessions?deviceId=a%20b"),"it asks about a conversion")
    m.top.request = {}
    followInsight()
    check(m.top.request.kind = invalid,"not every second")
    onReplyOf("conversion",[{transcodingInfo:{isVideoDirect:false,videoCodec:"h264",width:1280,height:720}}])
    check(m.insight.key.instr("1280") > 0 and m.insight.conversion.width = 1280,"and tells what comes of it")
    m.position = 2
    for i = 0 to 3
        m.insight.clock = {ms:i*4000,totalMilliseconds:sinceMark}
        m.video.downloadedSegment = {status:0,segSize:1000000,segType:0,segStart:i*6,segDuration:"6"}
        pieceCame()
        followInsight()
    end for
    check(m.insight.graphs.count() = 2 and m.insight.graphs[0].number.text = "2.0 Mbps" and m.insight.graphs[1].number.text = "22.0 s","what comes in and what is there has a number")
    shown = 0
    for each stroke in m.insight.graphs[1].lines
        if stroke.visible then shown++
    end for
    check(shown = 4 and m.insight.graphs[1].lines[29].visible and not m.insight.graphs[1].lines[0].visible,"and a line of the last minute")
    m.video.downloadedSegment = {status:1,segSize:1000000,segType:0,segStart:900,segDuration:"6"}
    pieceCame()
    check(m.insight.reach = 24,"a piece that did not come counts for nothing")
    again = identityFor([parseJson("{""server"":""here"",""userid"":""a"",""playbackinfo"":""on""}")],{server:"here",userId:"a"})
    check(again.playbackInfo = "on","who signs in again still has it")
    playerAction("more")
    takes("Playback information")
    check(m.insight = invalid and not insightWanted(),"the same choice takes it away")
    switchInsight()
    stopFilm(false)
    check(m.insight = invalid,"it goes with the video")
    m.current.delete("playbackInfo")
end sub

' What a third look at the player found: quality, places and pauses.
sub playerThirdChecks()
    m.earlier = []
    m.earliest = invalid
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.boot = {device:"a b",version:"1"}
    m.here = {}
    m.refused = {}
    m.away = false
    m.converts = true
    m.sleep = invalid
    m.line = invalid
    m.testing = invalid

    ' An episode from a list only says in the answer what picture it has.
    picture = {type:"Video",codec:"hevc",bitRate:25000000,width:3840,height:2160,bitDepth:10,videoRangeType:"HDR10"}
    sound = {type:"Audio",index:1,codec:"dts",channels:6}
    source = {id:"file",container:"mkv",bitrate:27000000,supportsDirectPlay:false,mediaStreams:[picture,sound],transcodingUrl:"/a.m3u8?VideoCodec=hevc&VideoBitrate=39000000&TranscodeReasons=AudioCodecNotSupported"}
    film = {id:"film",name:"Film",type:"Movie",userData:{},runTimeTicks:72000000000&}
    plays(film)
    onReplyOf("intros",{items:[]})
    m.decoders.video.hevc = true
    m.decoders.uhd = true
    m.decoders.main10 = true
    m.decoders.hdr10 = true
    askStream()
    check(m.top.request.body.deviceProfile.transcodingProfiles[0].videoCodec = "h264,hevc","a film of which nobody knows anything is asked for with all that plays")
    streams("one",source)
    body = m.top.request.body
    check(m.pageName = "loading" and body.deviceProfile.transcodingProfiles[0].videoCodec = "hevc" and body.allowVideoStreamCopy and body.enableDirectPlay,"then with what goes for its own picture")
    streams("two",source)
    check(m.pageName = "video" and m.plan.kept and m.plan.url.endsWith("/a.m3u8?VideoCodec=hevc&VideoBitrate=39000000&TranscodeReasons=AudioCodecNotSupported"),"so 4K with HDR stays that when only its sound cannot be played")
    source.mediaStreams[0].videoRangeType = "DOVI"
    reopenVideo()
    streams("three",source)
    if m.pageName = "loading" and not m.made then streams("three",source)
    check(m.pageName = "loading" and m.made and m.top.request.body.deviceProfile.transcodingProfiles[0].videoCodec = "h264","what it cannot show is made anew")
    streams("four",{id:"file",container:"mkv",mediaStreams:source.mediaStreams,transcodingUrl:"/b.m3u8?VideoCodec=h264&TranscodeReasons=VideoCodecNotSupported"})
    check(m.plan.reasons.count() = 1 and m.plan.reasons[0] = "AudioCodecNotSupported","and the reason is that of the file")
    stopFilm(false)

    ' Where somebody is.
    source = {id:"file",container:"mkv",bitrate:9000000,supportsDirectPlay:true,transcodingUrl:"/a.m3u8?VideoCodec=h264&VideoBitrate=9500000",mediaStreams:[{type:"Video",codec:"h264",bitRate:8000000,width:1920,height:1080}]}
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("one",source)
    playsFrom(600)
    seekVideo(3600)
    m.video.state = "buffering"
    onVideoState()
    lineTooSlow()
    check(m.top.request.body.startTimeTicks = 36000000000&,"a jump that never landed goes on where it led to")
    check(film.userData.playbackPositionTicks = 36000000000&,"and the page of the film knows of it while it loads")
    streams("two",source)
    if m.pageName = "loading" then streams("two",source)
    playsFrom(3600)
    seekVideo(60)
    stopFilm(false)
    check(film.userData.playbackPositionTicks = 600000000,"the same goes for whoever leaves")

    ' A pause stays one.
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("one",source)
    playsFrom(600)
    m.video.state = "paused"
    onVideoState()
    playQuality("4000000")
    streams("two",source)
    if m.pageName = "loading" then streams("two",source)
    m.video.control = ""
    m.video.state = "playing"
    onVideoState()
    check(m.video.control = "pause","a paused film is paused in another quality as well")
    m.video.state = "paused"
    onVideoState()
    check(m.controls.wanted = invalid and m.controls.paused,"once")
    togglePause()
    m.video.state = "playing"
    onVideoState()
    check(not m.controls.paused,"and goes on when they say so")
    stopFilm(false)

    ' What was never on the screen leaves the server with nothing to do.
    source.supportsDirectPlay = false
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("left",source)
    if m.pageName = "loading" then streams("left",source)
    m.top.request = {}
    closeFilm(false)
    check(m.top.request.kind = "encodingEnd" and m.top.request.method = "DELETE" and m.top.request.url.endsWith("/Videos/ActiveEncodings?deviceId=a%20b&playSessionId=left"),"a conversion that nobody waited for ends")
    source.supportsDirectPlay = true

    ' Less than what comes.
    m.here = {}
    source.bitrate = 60000000
    source.mediaStreams[0].bitRate = 58000000
    source.supportsDirectPlay = false
    source.transcodingUrl = "/a.m3u8?VideoCodec=h264&VideoBitrate=10000000"
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("one",source)
    if m.pageName = "loading" then streams("one",source)
    check(m.plan.kept = false and lowerBits() = 6000000,"what the server makes is less than the file already")
    stopFilm(false)
    source.bitrate = 9000000
    source.mediaStreams[0].bitRate = 8000000
    source.supportsDirectPlay = true

    ' The original file by choice.
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("one",source)
    playWay("original")
    streams("two",source)
    playsFrom(20)
    m.video.state = "buffering"
    onVideoState()
    lineTooSlow()
    check(m.way = invalid and m.top.request.body.maxStreamingBitrate = 6000000,"a line that does not carry it does not have to")
    streams("three",source)
    if m.pageName = "loading" then streams("three",source)
    playWay("original")
    streams("four",source)
    playsFrom(20)
    playQuality("4000000")
    check(m.way = invalid and m.top.request.body.maxStreamingBitrate = 4000000,"and neither does whoever chooses a quality")
    streams("five",source)
    if m.pageName = "loading" then streams("five",source)
    stopFilm(false)

    ' Somebody for whom the server converts nothing.
    m.here = {}
    m.away = true
    m.converts = false
    m.top.request = {}
    plays(film)
    onReplyOf("intros",{items:[]})
    check(m.top.request.kind <> "speed" and bitsHere() = invalid,"the line is no matter when there is only the file")
    streams("one",source)
    m.video.state = "error"
    onVideoState()
    check(m.top.request.kind = "stream" and not m.top.request.body.enableDirectPlay,"other packaging may still do")
    onReplyOf("stream",{errorCode:"NotAllowed",mediaSources:[]})
    onKeyEvent("OK",true)
    check(m.top.request.body.enableDirectPlay and m.refused.count() = 0,"and where it does not, the next try is the file again")
    forgetQueue()
    m.converts = true
    m.away = false

    ' A line of subtitles waits with the picture.
    texts = [{type:"Subtitle",index:2,codec:"subrip",isTextSubtitleStream:true,displayTitle:"Danish",language:"dan"}]
    source.defaultSubtitleStreamIndex = 2
    source.mediaStreams.append(texts)
    plays(film)
    onReplyOf("intros",{items:[]})
    streams("one",source)
    m.playing = true
    m.video.state = "playing"
    runCaptions(true)
    onReplyOf("captions",timedTexts({TrackEvents:[{Text:"Goddag",StartPositionTicks:100000000,EndPositionTicks:120000000}]}),2)
    m.video.position = 9.2
    onPosition()
    check(m.captions.timer.control = "start","the next line is planned")
    m.video.state = "buffering"
    onVideoState()
    check(m.captions.timer.control = "stop","and not while the picture stands still")
    stopFilm(false)

    ' Another person may be at another server.
    m.line = {bits:2000000,since:CreateObject("roTimespan")}
    m.away = true
    m.testing = 4
    m.converts = false
    m.sleep = {after:true}
    signedIn({server:"server",userId:"two",token:"b",name:"Two"})
    check(m.line = invalid and m.away = invalid and m.testing = invalid and m.converts = invalid and m.sleep = invalid,"nothing of the line, the rights and the sleep timer of the one before is left")
    m.sleep = {after:true}
    signedIn({server:"server",userId:"two",token:"b",name:"Two"})
    check(m.sleep <> invalid,"it stays for the same person")
    m.sleep = invalid
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.user = "one"
    m.sync = {serial:7}
end sub

sub playsFrom(seconds as double)
    m.video.state = "playing"
    onVideoState()
    m.video.position = seconds
    onPosition()
end sub

' What a third look at the menus found: the sleep timer, the queue and channels.
sub menuMendChecks()
    m.here = {}
    m.away = false
    m.converts = true
    m.sleep = invalid
    m.memory = {kept:{}}
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.earlier = []
    m.earliest = invalid
    m.row = 0
    m.rows = []

    ' The card of a paused film.
    playsEpisode("e1",["e2","e3"])
    sleepsSoon(1770000)
    sleepTick()
    check(m.controls.offer.kind = "sleep" and offerShown(),"the last minute says so")
    m.video.state = "paused"
    onVideoState()
    playerAction("more")
    takes("Sleep timer")
    takes("Off")
    check(offerNames() = "","it goes with the timer, also while the film is paused")
    playKeys("up OK")
    check(m.video <> invalid,"and nothing is left to press")

    ' The time runs out between two episodes.
    sleepsSoon(1799000)
    playerAction("next")
    m.sleep.watch.ms = 1800100
    sleepTick()
    check(m.pageName = "title" and m.playItem = invalid,"the next episode does not begin when the time is over")

    ' The one before the first comes while the queue is open.
    m.earlier = []
    m.earliest = invalid
    m.queue = invalid
    startFilm(true,{id:"e2",name:"e2",type:"Episode",seriesId:"s",runTimeTicks:27000000000&})
    streamsNow("e2")
    items = []
    for each id in ["e2","e3","e4","e5"]
        items.push({id:id,name:id,type:"Episode",seriesId:"s",runTimeTicks:27000000000&})
    end for
    onReplyOf("following",{items:items})
    playerAction("more")
    takes("Queue")
    onReplyOf("earlier",{items:[{id:"e1",name:"e1",type:"Episode",seriesId:"s"},items[0],items[1]]})
    takes("e4")
    check(m.playItem.id = "e4" and m.earlier.count() = 3 and m.queue.count() = 1,"what was chosen in the queue is what plays")
    streamsNow("e4")
    stopFilm(false)

    ' Repeat, at both ends.
    m.earlier = []
    m.queue = invalid
    a = {id:"a",name:"a",type:"Movie",userData:{},runTimeTicks:27000000000&}
    b = {id:"b",name:"b",type:"Movie",userData:{},runTimeTicks:27000000000&}
    startFilm(true,a,[b])
    streamsNow("a")
    check(playerKeys() = "next favorite","nothing is before the first")
    playerAction("more")
    takes("Repeat")
    takes("Everything in the queue")
    check(playerKeys() = "previous next favorite","unless it goes round")
    playerAction("previous")
    check(m.playItem.id = "b" and m.earlier.count() = 1 and m.queue.count() = 0,"then it is the last")
    streamsNow("b")
    stopFilm(false)
    playsEpisode("e1",[])
    m.loop = "all"
    m.controls.following = whatFollows()
    m.controls.line.length = 2700
    reaches(2690)
    check(m.controls.offer = invalid or m.controls.offer.kind <> "next","the same episode is not offered as the next one")
    m.video.state = "finished"
    onVideoState()
    check(m.pageName = "loading" and m.playItem.id = "e1","it begins anew by itself")
    stopsLoading()
    m.loop = "off"

    ' Trailers.
    plays({id:"film",name:"Film",type:"Movie",userData:{},runTimeTicks:72000000000&})
    onReplyOf("intros",{items:[{id:"t1",name:"Trailer",type:"Video",userData:{}}]})
    streamsNow("t1")
    playerAction("more")
    takes("Repeat")
    takes("This one")
    check(playerKeys() = "next favorite","the last trailer can be passed over also when it repeats")
    m.loop = "off"
    stopFilm(false)
    m.film = invalid

    ' The second subtitles.
    texts = [
        {type:"Subtitle",index:2,codec:"subrip",isTextSubtitleStream:true,displayTitle:"Danish",language:"dan"}
        {type:"Subtitle",index:3,codec:"subrip",isTextSubtitleStream:true,displayTitle:"German",language:"ger"}
    ]
    m.chosen = invalid
    startFilm(true,{id:"e1",name:"e1",type:"Episode",seriesId:"s",runTimeTicks:27000000000&},[{id:"e2",name:"e2",type:"Episode",seriesId:"s",runTimeTicks:27000000000&},{id:"e3",name:"e3",type:"Episode",seriesId:"s",runTimeTicks:27000000000&}])
    recalls("one",{id:"e1",container:"mkv",supportsDirectPlay:true,mediaStreams:texts})
    m.playing = true
    m.video.state = "playing"
    playerAction("subtitles")
    takes("Danish")
    onReplyOf("captions",timedTexts({TrackEvents:[]}),2)
    playerAction("subtitles")
    takes("Second subtitles")
    takes("German")
    m.captions.other.since = {ms:60000,totalMilliseconds:sinceMark,totalSeconds:sinceMark}
    reaches(5)
    check(m.captions.note.visible,"they are on their way")
    playerAction("next")
    recalls("two",{id:"e2",container:"mkv",supportsDirectPlay:true,mediaStreams:texts})
    check(m.plan.shown = 2 and m.plan.second = 3,"the next episode has both as well")
    m.captions.other.since = {ms:60000,totalMilliseconds:sinceMark,totalSeconds:sinceMark}
    m.playing = true
    m.captions.wanted = invalid
    reaches(5)
    playerAction("subtitles")
    takes("Second subtitles")
    takes("Off")
    check(not m.captions.note.visible,"nobody waits for what was switched off")
    playerAction("next")
    recalls("three",{id:"e3",container:"mkv",supportsDirectPlay:true,mediaStreams:texts})
    check(m.plan.shown = 2 and m.plan.second = invalid,"and it stays off")
    stopFilm(false)
    m.chosen = invalid
    m.current.delete("tracks")

    ' Somebody else.
    openLibraryFixture("movies")
    playsEpisode("e1",["e2"])
    m.trail = [{item:{id:"old",type:"Movie",name:"Old",userData:{}},details:{rows:[]}}]
    m.find = {}
    m.faces = []
    openMore("person")
    takes("Manage people")
    check(m.pageName = "people" and m.item = invalid and m.grid = invalid and m.find = invalid and m.trail.count() = 0,"the pages of the one before are gone")

    ' A channel that ends by itself.
    p = channelOn()
    sleepsSoon(1799000)
    sleepTick()
    stationAction("more")
    check(m.menu <> invalid,"a menu is open")
    m.sleep.watch.ms = 1800200
    sleepTick()
    check(m.tv.player = invalid and m.tv.list <> invalid and m.menu = invalid,"it goes with the channel")
    p = channelOn()
    sleepsSoon(1800200)
    stationAction("number")
    m.tv.arrival = {cell:{}}
    m.finding = {}
    sleepTick()
    check(m.tv.player = invalid and m.tv.dial = invalid and m.tv.arrival = invalid and m.finding = invalid,"and so do the numbers and what was waited for")

    ' A language that the channel does not have after all.
    p = channelOn()
    m.moreStreams = [{type:"Audio",index:2,codec:"mp2",language:"dan"}]
    retuneStation()
    channelComes("two sounds")
    showStrip()
    stationAction("audio")
    takes("Dansk")
    check(p.picked.audio = 2,"another language is asked for")
    onReplyOf("liveOpen",invalid,p.ticket)
    m.tv.watch.now = p.retry
    watchTick(p.retry)
    check(m.top.request.kind = "liveOpen" and m.top.request.body.lookupCI("audioStreamIndex") = invalid,"where it does not come, the channel comes as usual")
    m.moreStreams = invalid

    ' How large a channel may be.
    m.here = {max_converted_width:"1280"}
    p.way = "converted"
    retuneStation()
    channelComes("small")
    check(instr(1,p.plan.url,"MaxWidth=1280") > 0,"a channel that is made anew keeps to the largest picture")
    p.way = invalid
    retuneStation()
    channelComes("as it is")
    check(instr(1,p.plan.url,"MaxWidth") = 0,"which is no reason to make it anew")
    m.here = {}

    ' The line is measured with nothing on it.
    m.away = true
    m.line = invalid
    m.testing = invalid
    p.played = true
    chooseStation(m.tv.channels[1],false)
    check(m.top.request.kind = "speed" and p.video = invalid and p.ticket = invalid,"the old channel ends before the line is measured")
    m.away = false
    m.testing = invalid

    ' A running recording in another quality.
    p = channelOn()
    m.tv.now = 12700
    file = {id:"file",name:"Film",overview:"On the sea",dateCreated:guideIso(10000),endDate:guideIso(16000),userData:{}}
    chooseStation(m.tv.channels[0],false,false,file)
    recordingComes(2700)
    p.seek = invalid
    p.landing = invalid
    p.openingSeek = false
    p.position = 1200
    p.video.position = 1200
    m.tv.watch.now = 100000
    retuneStation()
    recordingComes(12)
    check(p.resumeAt = 1200 and p.video = invalid,"the new one is not at that place yet")
    m.top.request = {}
    m.tv.watch.now += 2100
    watchTick(m.tv.watch.now)
    check(m.top.request.kind = "liveList","the server is asked how far it is")
    onReplyOf("liveList",{length:1300,first:0},p.ticket)
    check(p.video <> invalid and p.video.content.playStart = 1200,"and it begins there")
    p.video.state = "playing"
    p.played = false
    stationState({getRoSGNode:eventNode,node:p.video})
    p.seek = invalid
    p.landing = invalid
    p.position = 1200
    p.video.position = 1200
    retuneStation()
    recordingComes(12)
    m.tv.watch.now += 30100
    watchTick(m.tv.watch.now)
    onReplyOf("liveList",{length:300,first:0},p.ticket)
    check(p.video <> invalid and p.video.content.playStart = 0,"where that takes too long it begins at the start")
    p.video.isSameNode = sameNode
    p.video.state = "playing"
    stationState({getRoSGNode:eventNode,node:p.video})
    m.tv.watch.now += 20000
    watchTick(m.tv.watch.now)
    check(p.seek = 1200 and p.message = "","and does not give up")
    p.edge = 1201
    m.tv.watch.now += 600
    watchTick(m.tv.watch.now)
    check(p.seek = invalid and p.video.seek = 1200,"until it can go there")
    disposeLive()
    m.sleep = invalid

    ' The playback information after a jump.
    m.current = {userId:"one",name:"One",serverId:"s",playbackInfo:"on"}
    source = {id:"file",container:"mkv",bitrate:9000000,supportsDirectPlay:true,mediaStreams:[{type:"Video",codec:"h264",width:1920,height:1080,bitRate:8000000}]}
    plays({id:"film",name:"Film",type:"Movie",userData:{},runTimeTicks:72000000000&})
    onReplyOf("intros",{items:[]})
    streams("one",source)
    m.playing = true
    m.video.state = "playing"
    for i = 0 to 5
        m.insight.clock = {ms:i*3000,totalMilliseconds:sinceMark}
        m.position = 600+i*3
        m.video.downloadedSegment = {status:0,segSize:4000000,segType:0,segStart:630+i*3,segDuration:3}
        pieceCame()
        followInsight()
    end for
    before = m.insight.looks.peek()
    check(before.incoming > 10000000 and before.buffer = 33,"it says what comes in")
    m.insight.clock.ms = 60000
    followInsight()
    check(m.insight.looks.peek().incoming < 1000000,"and that nothing does any more")
    key = m.insight.key
    seekVideo(15)
    m.position = 15
    followInsight()
    check(m.insight.looks.peek().incoming = invalid and m.insight.looks.peek().buffer = invalid and m.insight.key = key,"a jump leaves nothing of what was ahead, and the video takes what it took")
    stopFilm(false)
    m.current.delete("playbackInfo")
end sub

sub sleepsSoon(gone as integer)
    m.sleep = invalid
    planSleep("30")
    m.sleep.watch = {ms:gone,totalMilliseconds:sinceMark}
end sub

' What was chosen for the series may lead to a second question.
sub recalls(session as string, source as object)
    if m.opening <> invalid then onReplyOf("intros",{items:[]})
    streams(session,source)
    if m.pageName = "loading" then streams(session,source)
end sub

sub stopsLoading()
    m.turn++
    forgetQueue()
    newPage("title")
end sub

sub recordingComes(length as integer)
    p = m.tv.player
    onReplyOf("recordOpen",{playSessionId:"r",mediaSources:[{id:"file",transcodingUrl:"/r.m3u8",mediaStreams:[]}]},p.ticket)
    onReplyOf("liveStart",{},p.ticket)
    onReplyOf("liveList",{length:length,first:0},p.ticket)
    if p.video = invalid then return
    p.video.state = "playing"
    p.video.isSameNode = sameNode
    p.video.duration = 0
    stationState({getRoSGNode:eventNode,node:p.video})
end sub

' Somebody's own account.
sub profilePageChecks()
    m.current = {userId:"one",name:"One",serverId:"s",server:"server",token:"a",serverName:"Home"}
    m.people = [m.current,{userId:"two",name:"Two",serverId:"s",server:"server",token:"b"}]
    m.user = "one"
    m.token = "a"
    m.sync = {serial:7}
    m.here = {}
    m.face = "tag"
    m.menu = invalid
    m.tv = invalid
    m.persist = true
    m.mayChange = true
    m.administers = false
    m.guest = invalid
    m.own = invalid
    visits("profile")
    check(m.pageName = "settings" and m.options.page = "profile" and not m.options.side,"the profile has a page of its own")
    names = []
    for each row in m.options.rows
        names.push(row.name)
    end for
    check(names.join(", ") = "Change password, Remove password, Remove picture, Manage people, Ask who is watching at the start, Sign in another device, Sign out on other devices, Sign out","with what the client has there")
    m.administers = true
    m.face = invalid
    m.people.pop()
    drawSettings()
    check(settingKeys() = "password people approve elsewhere leave","an administrator keeps the password, and nobody asks a single person who they are")
    m.mayChange = false
    drawSettings()
    check(settingKeys() = "people approve leave","who may change nothing sees nothing of it")
    m.mayChange = true

    ' A new password.
    drawSettings()
    m.options.index = 0
    settingsKey("OK")
    check(m.pageName = "typing" and m.typing.isSecret and m.typing.key = "owncurrent","first the one they have")
    textTyped("owncurrent","old")
    textTyped("ownnext","")
    check(m.typing.key = "ownnext","an administrator needs one")
    textTyped("ownnext","new")
    textTyped("ownagain","other")
    check(m.typing.key = "ownnext","both have to be the same")
    textTyped("ownnext","new")
    m.top.request = {}
    m.asked = []
    textTyped("ownagain","new")
    check(m.pageName = "loading" and m.top.request.kind = invalid,"nothing of it stays in the scene")
    onReplyOf("ownPassword",invalid)
    check(m.pageName = "settings" and m.menu.answers.count() = 1 and m.own = invalid,"a server that fails says so")
    settingsKey("OK")
    m.own = {current:"old",next:"new"}
    m.top.reply = {kind:"ownPassword",turn:m.turn,status:403,index:0,wrong:true}
    onReply()
    check(m.pageName = "typing" and m.typing.key = "owncurrent","a wrong one is asked for once more")
    textTyped("owncurrent","older")
    check(m.pageName = "loading" and m.own.current = "older" and m.own.next = "new","the new one is still known")
    late = m.turn
    onKeyEvent("back",true)
    check(m.pageName = "settings" and m.options.page = "profile" and m.own = invalid,"Back leads to the page, and nothing that was typed stays")
    m.top.reply = {kind:"ownPassword",turn:late,status:204,index:0}
    onReply()
    check(m.pageName = "settings" and m.menu = invalid,"a late answer opens nothing")
    m.own = {current:"older",next:"new"}
    sendPassword()
    m.top.reply = {kind:"ownPassword",turn:m.turn,status:204,index:0}
    onReply()
    check(m.pageName = "settings" and m.menu.title = invalid and m.menu.answers.count() = 1 and m.own = invalid,"then it is changed")
    settingsKey("OK")
    check(m.menu = invalid and m.options.page = "profile","and the page is there again")
    m.own = {current:"x"}
    m.top.reply = {kind:"ownPassword",turn:m.turn,status:403,index:0,wrong:false}
    onReply()
    check(m.pageName = "settings" and m.menu <> invalid,"where nobody may change one, nobody is asked again")
    settingsKey("back")
    check(m.menu = invalid and m.pageName = "settings","Back takes the answer away")

    ' Leaving everywhere else.
    m.options.index = 3
    settingsKey("OK")
    check(m.typing.key = "owncurrent" and m.own.isElsewhere,"the same password once more ends the other sign-ins")
    textTyped("owncurrent","same")
    check(m.own.current = "same" and m.own.next = "same" and m.pageName = "loading","in one step")
    m.typing = invalid
    typingLeft("owncurrent")
    check(m.pageName = "settings" and m.own = invalid,"Back from typing leads to the page")

    ' Questions.
    m.administers = false
    m.face = "tag"
    m.current.face = "tag"
    drawSettings()
    m.options.index = 1
    settingsKey("OK")
    check(m.menu.action = "passwordless" and m.menu.index = 0,"nobody goes without a password by accident")
    settingsKey("OK")
    check(m.menu = invalid and m.pageName = "settings","Cancel leaves it")
    settingsKey("OK")
    settingsKey("right")
    settingsKey("OK")
    check(m.pageName = "loading","the other answer takes it away")
    m.top.reply = {kind:"ownPassword",turn:m.turn,status:204,index:0}
    onReply()
    settingsKey("OK")
    m.options.index = 2
    settingsKey("OK")
    settingsKey("right")
    settingsKey("OK")
    check(m.top.request.kind = "ownPicture" and m.top.request.method = "DELETE" and asked().endsWith("/UserImage?userId=one"),"a picture goes after a question")
    m.top.reply = {kind:"ownPicture",turn:m.turn,status:204,index:0}
    onReply()
    check(m.face = invalid and m.current.face = invalid and settingNamed("Remove picture").count() = 0,"and its row with it")

    ' Another device.
    sets("Sign in another device")
    check(m.top.request.kind = "ownApproval","the server has to allow it")
    onReplyOf("ownApproval",false)
    check(m.pageName = "settings" and m.menu <> invalid,"where it does not, the page says so")
    settingsKey("OK")
    settingsKey("OK")
    onReplyOf("ownApproval",true)
    check(m.pageName = "approve" and m.approval.cells.count() = 6 and m.approval.button = invalid,"six digits, and nobody to choose")
    for each digit in ["1","2","3"]
        onKeyEvent("Lit_"+digit,true)
    end for
    check(m.approval.cells[2].text.text = "3" and m.approval.cells[3].text.text = "","each has its place")
    onKeyEvent("backspace",true)
    check(m.approval.cells[2].text.text = "","and can be taken back")
    m.top.request = {}
    for each digit in ["3","4","5","6"]
        onKeyEvent("Lit_"+digit,true)
    end for
    check(m.top.request.kind = "ownApprove" and asked().endsWith("/QuickConnect/Authorize?code=123456&userId=one"),"the last one sends it")
    m.top.request = {}
    onKeyEvent("Lit_7",true)
    check(m.top.request.kind = invalid,"once")
    m.top.reply = {kind:"ownApprove",turn:m.turn,status:404,index:0}
    onReply()
    check(m.approval.message.text = m.words.approve_unknown and m.approval.pad.digits = "","a wrong code can be typed again")
    m.top.reply = {kind:"ownApprove",turn:m.turn,status:401,index:0,off:true}
    onReply()
    check(m.pageName = "approve" and m.approval.message.text = m.words.approve_off and m.token <> "","a server that lets no device in this way signs nobody out")
    onKeyEvent("Lit_1",true)
    check(m.approval.message.text = "","without the words about the one before")
    onKeyEvent("back",true)
    check(m.pageName = "settings" and m.approval = invalid,"Back leads to the profile")
    m.administers = true
    approvePage()
    for i = 1 to 4
        onKeyEvent("down",true)
    end for
    check(m.approval.onGuest,"those who run the server find another button below the keys")
    onKeyEvent("OK",true)
    check(m.top.request.kind = "ownPeople","for everybody there")
    onReplyOf("ownPeople",[{id:"two",name:"Amy"},{id:"one",name:"One"}])
    check(m.menu.selected = 1,"with a tick at themselves")
    onKeyEvent("up",true)
    onKeyEvent("OK",true)
    check(m.guest.name = "Amy" and m.approval.named = "Amy" and m.pageName = "approve","somebody else can be chosen")
    onKeyEvent("up",true)
    for i = 1 to 6
        onKeyEvent("Lit_"+i.toStr(),true)
    end for
    check(asked().endsWith("code=123456&userId=two"),"and is who the device is for")
    onReplyOf("ownApprove",true)
    check(m.menu.answers.count() = 1,"it says who comes in")
    onKeyEvent("OK",true)
    check(m.pageName = "settings" and m.guest = invalid,"and leads back")

    ' Leaving.
    m.options.index = m.options.rows.count()-1
    settingsKey("OK")
    check(m.menu.action = "leave" and m.menu.index = 0,"signing out is a question as well")
    settingsKey("OK")
    check(m.change <> invalid and m.change.remove = 0,"it takes this person off the TV")
    m.change = invalid

    ' Who is there at the start.
    people = [{userId:"one",serverId:"s",server:"x"},{userId:"two",server:"http://y"}]
    check(lastPerson(people,"s/one") = 0 and lastPerson(people,markOf(people[1])) = 1 and lastPerson(people,"") = -1,"whoever was here last is known again")
    m.here = {}
    signedIn({server:"server",serverId:"s",userId:"one",token:"a",name:"One"})
    check(m.here.last_person = "s/one","by their server and themselves")
    m.here = {}
    m.administers = false
end sub

sub opensSeason(episodes as object)
    blankSession()
    m.pageName = "home"
    openTitle("b",false)
    onReplyOf("title",{id:"b",type:"Season",name:"Season 2",seriesName:"Show",seriesId:"show",productionYear:2019,userData:{}})
    onReplyOf("seasonEpisodes",{items:episodes},0)
end sub

sub seenNow()
    m.ms = 0
end sub

' As if nobody had touched the remote for so long.
sub nobodyFor(minutes as integer)
    m.seen = {ms:minutes*60000,totalMilliseconds:sinceMark,mark:seenNow}
    checkRest()
end sub

sub screensaverChecks()
    blankSession()
    m.pageName = "home"
    m.here = {}
    nobodyFor(4)
    check(m.rest = invalid and m.idle.duration > 29,"the screen stays for five minutes")
    nobodyFor(5)
    check(m.rest <> invalid and m.top.request.kind = "show" and asked().instr("sortBy=Random") > 0,"then pictures of the library come")
    first = {id:"a",name:"First",type:"Movie",productionYear:2001,officialRating:"PG",backdropImageTags:["t"]}
    second = {id:"b",name:"Second",type:"Movie",officialRating:"G",backdropImageTags:["t"]}
    onReplyOf("show",{items:[first,second]},m.rest.serial)
    check(m.rest.coming.item.id = "b" and m.rest.titles.count() = 1,"one after the other")
    m.rest.coming.wall.loadStatus = "ready"
    restLoaded()
    check(m.rest.coming = invalid and m.rest.shown <> invalid and m.rest.time.text = clockTime(),"with its name and the time")
    restTick()
    check(m.rest.coming = invalid,"it stays for a while")
    m.rest.since = {ms:40000,totalMilliseconds:sinceMark}
    restTick()
    check(m.rest.coming.item.id = "a","before the next one")
    m.rest.coming.wall.loadStatus = "failed"
    restLoaded()
    check(m.rest.failures = 1 and m.rest.next = 41500 and m.rest.shown <> invalid,"one that does not load is passed over")

    m.top.request = {}
    onKeyEvent("OK",true)
    check(m.rest = invalid and m.hold = invalid and m.pageName = "home","a press ends it and does nothing else")
    onKeyEvent("OK",false)
    check(m.top.request.kind = invalid,"nor does letting go")
    checkRest()
    check(m.rest = invalid,"and the time begins anew")

    ' Without anything to show there is the clock.
    nobodyFor(5)
    for i = 1 to 3
        m.rest.since = {ms:i*700000,totalMilliseconds:sinceMark}
        m.rest.asks = false
        restTick()
        onReplyOf("show",invalid,m.rest.serial)
    end for
    restTick()
    check(m.rest.failures = 3 and m.rest.item = "clock" and m.rest.time <> invalid,"a server without pictures leaves the clock")
    endRest()

    ' What plays is seen, and what stands still is not.
    m.pageName = "video"
    m.video = {state:"playing"}
    nobodyFor(60)
    check(m.rest = invalid,"nothing comes over a film")
    m.video.state = "paused"
    nobodyFor(5)
    check(m.rest <> invalid,"but over one that is paused")
    m.video.state = "playing"
    restTick()
    check(m.rest = invalid,"until it goes on")
    m.video = invalid
    m.pageName = "home"

    ' Music, also for those who want no screensaver.
    m.here = {screensaver:"off"}
    nobodyFor(60)
    check(m.rest = invalid,"whoever wants none gets none")
    m.song = ariaOn("s")
    nobodyFor(5)
    check(m.rest <> invalid and m.rest.verse.text = "One","a song that plays goes from place to place, with the words that are sung")
    m.song.node.position = 10
    restTick()
    check(m.rest.verse.text = "Two","as they come")
    check(not wakes("play",true) and m.rest = invalid,"the keys for what plays need no look")
    m.song = invalid
    m.here = {}
    m.seen = CreateObject("roTimespan")
    m.waking = invalid
    blankSession()
end sub

function ariaOn(id as string) as object
    return {item:{id:id,name:"Aria",artists:["Bach"],type:"Audio"},node:{position:5},offset:0,started:true,paused:false,lines:[{at:1,text:"One"},{at:9,text:"Two"}]}
end function

sub rememberFront(node as object)
    m.front = node
end sub

' From the picture of whoever is watching to everybody else.
sub personMenuChecks()
    blankSession()
    here = {userId:"a",name:"Ann",server:"server",serverId:"one",token:"ta"}
    other = {userId:"b",name:"Bo",server:"other",serverId:"two",serverName:"Cabin",token:"tb",face:"f"}
    third = {userId:"c",name:"Cleo",server:"server",serverId:"one",token:"tc",pin:"x",salt:"y"}
    m.people = [other,here,third]
    m.current = here
    m.user = "a"
    oneOnHome("latest_in",{id:"x",type:"Movie",name:"X"})
    m.bar = 0
    onKeyEvent("OK",true)
    check(m.menu.title = "Ann" and menuNames() = "Bo, Cleo, Add someone, Manage people" and m.menu.choices[0].detail = "Cabin","the picture opens the others here and what else there is")
    slots = m.menu.list.slots
    check(slots[0].face <> invalid and slots[0].glyph.text = "" and slots[2].face = invalid and slots[2].glyph.text <> "","people have their faces, the rest a sign")
    face = slots[0].face
    face.mark = "same"
    onKeyEvent("down",true)
    check(slots[0].face.mark = "same","a face is not fetched again with every press")
    picks("Cleo")
    check(m.pageName = "pin" and m.guard.person.name = "Cleo" and m.current.name = "Ann","a PIN is asked for first")
    onKeyEvent("back",true)
    check(m.pageName = "home" and m.guard = invalid and m.current.name = "Ann","without it everything stays as it was")
    onKeyEvent("options",true)
    picks("Manage people")
    check(m.pageName = "people" and m.current.name = "Ann","everyone is on a page of their own as well")

    oneOnHome("latest_in",{id:"x",type:"Movie",name:"X"})
    openPersonMenu()
    picks("Bo")
    check(m.current.name = "Bo" and m.user = "b" and m.server = "other","OK lets the other one watch")

    m.current = here
    oneOnHome("latest_in",{id:"x",type:"Movie",name:"X"})
    openPersonMenu()
    m.choose = invalid
    picks("Add someone")
    check(m.pageName = "servers" and m.current = invalid,"somebody new signs in")

    ' Nobody new came.
    m.people = [other,here,third]
    m.current = here
    m.user = "a"
    m.server = "server"
    m.policy = {}
    m.unnoted = true
    oneOnHome("latest_in",{id:"x",type:"Movie",name:"X"})
    openPersonMenu()
    picks("Add someone")
    onKeyEvent("back",true)
    check(m.current.name = "Ann" and m.user = "a" and m.server = "server" and m.top.request.kind = "home","Back from the servers leads to whoever was here")
    check(m.unnoted and mayUnnote(),"for whom nothing is noted, as before")

    ' Oneself among all.
    oneOnHome("latest_in",{id:"x",type:"Movie",name:"X"})
    openPersonMenu()
    picks("Manage people")
    check(m.pageName = "people" and m.person = 1,"the one who watches is lit")
    onKeyEvent("OK",true)
    check(m.pageName = "home" and m.unnoted and m.current.name = "Ann","OK on oneself leads back without another word")

    ' From the search, which is there again.
    for each name in ["Manage people","Cleo"]
        m.find = {library:{id:"l",name:"L",collection:"movies"},scope:invalid,scopeIndex:0,focus:"avatar",pad:false,row:0,col:0,selected:0,history:[],recent:0,term:"film",mask:"llll",reading:"film",loaded:true,
            rows:[titleRow("best","Best","poster",[{id:"f1",type:"Movie",name:"Film"}])]}
        showSearch()
        m.find.focus = "avatar"
        onKeyEvent("OK",true)
        picks(name)
        onKeyEvent("back",true)
        check(m.pageName = "search" and m.guard = invalid,"Back from "+name+" leads to the search it was opened from")
    end for
    m.find = invalid

    ' What Home had asked for comes while somebody types.
    oneOnHome("latest_in",{id:"x",type:"Movie",name:"X"})
    before = m.turn
    openPersonMenu()
    picks("Cleo")
    m.top.reply = {kind:"home",turn:before,status:200,index:0,data:{rows:[{kind:"films",items:[{Id:"n",Name:"New",Type:"Movie"}]}]}}
    onReply()
    check(m.pageName = "pin","it does not take the page away")
    onKeyEvent("back",true)
end sub

sub unnotedChecks()
    name = "Don't note what I watch"
    blankSession()
    m.policy = {}
    m.people = []
    playsEpisode("e1",["e2"])
    m.trail = [{item:{id:"s",type:"Series"},details:{before:{id:"e1",target:{id:"e0"},column:0},target:{id:"e1"},episodes:{items:[],column:1},rows:[]}}]
    m.playItem.userData = {playbackPositionTicks:70000000&,playCount:2,played:false,lastPlayedDate:"then"}
    m.marks = serverMarks(m.playItem)
    reaches(100)
    check(m.top.request.path = "/Progress" and not m.controls.unnoted.visible,"what plays is noted")
    playerAction("more")
    check(instr(1,menuNames(),name) > 0,"More says that it need not be")
    picks(name)
    request = m.top.request
    check(m.unnoted and request.kind = "takeBack" and request.steps.count() = 2 and request.steps[0].body.itemId = "e1" and request.last = invalid,"switched on, the server takes back what it noted at once")
    check(request.steps[1].body.playbackPositionTicks = 70000000& and request.steps[1].body.playCount = 2,"and has the place from before")
    check(m.controls.unnoted.visible and m.notice <> invalid,"a sign and a message say so")
    check(m.trail[0].details.target.id = "e0" and m.trail[0].details.episodes.column = 0,"and Play on the series is what it was before")
    m.trail = []
    m.top.request = {}
    reaches(200)
    reaches(202)
    check(m.top.request.kind = invalid,"from then on it hears nothing")
    rememberTrack(m.playItem,{kind:"subtitle",index:-1})
    check(m.memory.taken = invalid and seriesTracks(m.current,"s").count() = 0,"a language that is chosen is not kept for the series")
    m.video.state = "finished"
    onVideoState()
    m.announced.watch = invalid
    playKeys("OK")
    streamsNow("e2")
    check(m.top.request.path <> "" and m.playItem.id = "e2" and m.unnoted,"the next episode goes on in the same way")
    reaches(300)
    playerAction("more")
    picks(name)
    check(not m.unnoted and m.top.request.path = "" and m.top.request.body.itemId = "e2" and m.top.request.body.positionTicks = positionTicks(300) and not m.controls.unnoted.visible,"switched off, it is noted again from where it is")
    endVideo()

    ' It opens once more just then.
    blankSession()
    m.policy = {}
    playsEpisode("e1",[])
    m.playItem.userData = {playCount:0}
    m.marks = serverMarks(m.playItem)
    reaches(100)
    reopenVideo()
    onReplyOf("stream",{playSessionId:"two",mediaSources:[{id:"e1",container:"mp4",supportsDirectPlay:true,mediaStreams:[]}]})
    m.playing = false
    check(m.video <> invalid and m.playItem.userData.playbackPositionTicks = positionTicks(100),"the film opens again, and is noted up to there")
    setUnnoted(true)
    check(m.top.request.kind = "takeBack" and m.top.request.steps[0].body.itemId = "e1" and m.playItem.userData.playbackPositionTicks = 0 and m.playItem.userData.playCount = 0,"what was noted is taken back before it plays")
    m.top.request = {}
    setUnnoted(false)
    check(m.top.request.kind = invalid,"until then there is nothing to note")
    setUnnoted(true)
    check(m.top.request.kind = invalid,"nor to take back twice")
    endVideo()

    ' With a conversion there is something to keep going.
    blankSession()
    m.policy = {}
    playsEpisode("e1",[])
    m.plan.method = "Transcode"
    m.plan.session = "conversion"
    reaches(20)
    setUnnoted(true)
    check(m.top.request.steps.count() = 3 and m.top.request.last.method = "DELETE","a conversion is ended when the app is left")
    reaches(50)
    check(instr(1,asked(),"/Sessions/Playing/Ping?playSessionId=conversion") > 0,"it is kept going while it plays")
    m.playItem.userData = {playbackPositionTicks:5&}
    m.top.request = {}
    stopFilm(false)
    check(m.playItem = invalid or m.playItem.userData.playbackPositionTicks = 5,"the page stays where it was")

    ' Music.
    playsSongs(2)
    m.policy = {}
    m.song.started = true
    reportSong("")
    opensSongMenu()
    check(instr(1,menuNames(),name+"  ·  Off") > 0,"music can go without a note as well")
    picks(name+"  ·  Off")
    check(m.top.request.kind = "takeBack" and m.top.request.steps[0].body.itemId = "s1" and m.top.request.last <> invalid and m.nowPlaying.unnoted.visible,"and what plays is taken back")
    reportSong("/Progress")
    check(instr(1,asked(),"/Sessions/Playing/Ping") > 0,"its conversion goes on")
    m.top.request = {}
    reportSong("/Stopped",true)
    check(m.top.request.kind = invalid,"nothing is kept for the end of the app")
    opensSongMenu()
    check(instr(1,menuNames(),name+"  ·  On") > 0,"the menu says that it is on")
    picks(name+"  ·  On")
    check(m.top.request.path = "" and m.top.request.body.itemId = "s1" and not m.nowPlaying.unnoted.visible,"switched off, it is noted again")
    stopSong()

    ' A channel.
    blankSession()
    m.policy = {}
    p = channelOn()
    p.tuned.userData = {playCount:3}
    p.note.marks = serverMarks(p.tuned)
    showStrip()
    stationAction("more")
    picks(name)
    check(m.top.request.kind = "liveQuiet" and m.top.request.item = "one" and not m.top.request.told and m.top.request.steps[0].body.itemId = "one" and p.bar.unnoted.visible,"a channel is taken back too")
    clock = p.bar.clock
    check(p.bar.unnoted.translation[0] > clock.translation[0] and p.bar.unnoted.translation[0] < clock.translation[0]+clock.width,"with the sign beside the time")
    m.top.request = {}
    liveReport(false)
    check(m.top.request.kind = invalid,"and not reported any more")

    ' One channel up and at once back again.
    setUnnoted(false)
    p.tuned.userData = {playCount:3}
    p.note.marks = serverMarks(p.tuned)
    p.picked.audio = 2
    p.sounds = [{index:1},{index:2}]
    p.previous = {id:"nine"}
    chooseStation(m.tv.channels[1],false,true)
    chooseStation(m.tv.channels[0],false,true)
    tuneStation()
    check(p.picked.audio = 2 and p.sounds.count() = 2 and p.previous.id = "nine" and not p.pending,"it goes on with all that was chosen for it")
    retuneStation()
    m.top.request = {}
    setUnnoted(true)
    check(m.top.request.kind = "liveQuiet" and m.top.request.told and m.top.request.steps.peek().body.playCount = 3,"and what was noted of it can still be taken back")
    channelComes("again")
    chooseStation(m.tv.channels[1],false)
    onReplyOf("liveOpen",{playSessionId:"x",mediaSources:[{id:"source",liveStreamId:"tuner",container:"ts",transcodingUrl:"/live.m3u8",mediaStreams:[]}]},p.ticket)
    check(m.top.request.kind = "liveStart" and m.top.request.quiet,"nor is the next one")
    channelComes("next")
    setUnnoted(false)
    check(m.top.request.kind = "livePulse" and m.top.request.url.endsWith("/Sessions/Playing") and m.top.request.body.itemId = "two" and m.top.request.quiet = false,"until it is switched off")
    p.last = -20000
    liveReport(false)
    check(m.top.request.url.endsWith("/Progress"),"and from there on as usual")
    setUnnoted(true)
    chooseStation(m.tv.channels[0],false)
    opened = {playSessionId:"y",mediaSources:[{id:"source",liveStreamId:"tuner",container:"ts",transcodingUrl:"/live.m3u8",mediaStreams:[]}]}
    onReplyOf("liveOpen",opened,p.ticket)
    setUnnoted(false)
    onReplyOf("liveStart",{},p.ticket)
    onReplyOf("liveList",{length:60,first:0},p.ticket)
    liveReport(false)
    check(m.top.request.url.endsWith("/Sessions/Playing") and m.top.request.body.itemId = "one","switched off before the first picture, the server hears of a start all the same")

    ' It opens once more just then: another quality, or after a fault.
    recorded = {playSessionId:"r",mediaSources:[{id:"file",container:"ts",transcodingUrl:"/r.m3u8",mediaStreams:[{type:"Video",index:0,codec:"h264"}]}]}
    for each way in ["opening","waiting","asleep"]
        m.unnoted = false
        file = {id:"file",name:"Film",dateCreated:guideIso(9000),userData:{playCount:0}}
        chooseStation(m.tv.channels[0],false,false,file)
        p = m.tv.player
        onReplyOf("recordOpen",recorded,p.ticket)
        check(m.top.request.kind = "liveStart" and not m.top.request.quiet,"a recording is noted")
        p.played = true
        p.edge = 60
        if way = "opening"
            retuneStation()
        else
            detachStation()
        end if
        check(file.userData.playCount = 1,"it was on once")
        m.top.request = {}
        setUnnoted(true)
        said = m.top.request
        check(said.kind = "liveQuiet" and said.item = "file" and said.told and said.steps.count() = 3 and said.steps[2].body.playCount = 0,"while it is "+way+", what was noted of it is taken back, with the marks from before the first time")
        check(file.userData.playCount = 0,"here as well")
        m.unnoted = false
        retuneStation()
        onReplyOf("recordOpen",recorded,p.ticket)
        p.played = true
        chooseStation(m.tv.channels[0],false)
        m.top.request = {}
        setUnnoted(true)
        check(m.top.request.kind = invalid,"what is over stays")
    end for
    disposeLive()

    ' Whose it is.
    blankSession()
    here = {userId:"a",name:"Ann",server:"server",serverId:"one",token:"ta"}
    other = {userId:"b",name:"Bo",server:"server",serverId:"one",token:"tb"}
    m.people = [here,other]
    m.current = here
    m.user = "a"
    oneOnHome("latest_in",{id:"x",type:"Movie",name:"X"})
    openPersonMenu()
    check(instr(1,menuNames(),name) = 0,"before it is known who may, it is not offered")
    closeMenu()
    m.policy = {}
    openPersonMenu()
    check(m.menu.choices[1].name = name and m.menu.choices[1].detail = "Off","it is about who is watching, so it stands with them")
    picks(name)
    check(m.unnoted and m.menu = invalid,"OK switches it on")
    m.features = {limits:{minutes:60}}
    checkUnnoted()
    check(not m.unnoted and m.unnoted = false,"whoever is given a limit does not keep it")
    m.features = {}
    setUnnoted(true)
    openPersonMenu()
    picks("Bo")
    check(m.user = "b" and not m.unnoted,"the next one starts without it")
end sub

sub playsSongs(count as integer, source = invalid as dynamic)
    blankSession()
    m.info = deviceFixture()
    m.here = {}
    m.naming = invalid
    m.sleep = invalid
    m.pageName = "home"
    startQueue(musicCards(songsFixture(count),true),0,true,source)
end sub

sub opensSongMenu()
    m.nowPlaying.button = 8
    onKeyEvent("OK",true)
end sub

' What there is under More while a song plays, over whatever page is behind it.
sub songMenuChecks()
    playsSongs(3)
    opensSongMenu()
    check(m.menu.ofSong and menuNames().startsWith("Instant mix, Save the queue as a playlist, Clear the queue, Sleep timer, Sound and lyrics, Stop the music, Add to a playlist"),"More over a song has what is about it and about what plays")
    onKeyEvent("down",true)
    check(m.menu.index = 1 and m.nowPlaying.button = 8,"the keys belong to the menu")
    playSong(1,true)
    check(m.menu <> invalid and m.nowPlaying <> invalid and m.song.item.id = "s2","it stays when the next song begins")
    picks("Clear the queue")
    check(m.menu = invalid and queued() = "s2 @0","only what plays now is left")
    opensSongMenu()
    check(instr(1,menuNames(),"queue") = 0,"which is no queue any more")
    named = m.nowPlaying
    closeMenu()
    below = named.note.translation[0]+named.note.width/2
    check(named.note.text = "More" and below > m.s.canvas.w/2+4*m.s.songButton,"the name of a button is below it")
    onKeyEvent("left",true)
    check(named.note.text = m.words.favorite_add and below-named.note.translation[0]-named.note.width/2 = m.s.songButton+m.s.songGap,"and moves with the remote")
    opensSongMenu()
    picks("Stop the music")
    check(m.song = invalid and m.nowPlaying = invalid and m.pageName = "home","the last of them ends the music")

    playsSongs(2)
    m.pageName = "library"
    m.grid = {view:{name:"Films"},sections:[{}],section:0,pages:{}}
    check(onKeyEvent("down",true) and onKeyEvent("replay",true) and m.nowPlaying <> invalid and m.menu = invalid,"no key reaches the page behind the song")
    onKeyEvent("options",true)
    check(m.menu <> invalid and m.menu.ofSong and menuNames().startsWith("Instant mix"),"the star opens what More does")
    m.grid = invalid

    playsSongs(2)
    opensSongMenu()
    stopSong()
    check(m.menu = invalid,"the menu goes with the music")

    playsSongs(3)
    opensSongMenu()
    picks("Save the queue as a playlist")
    check(m.pageName = "typing" and m.nowPlaying = invalid and m.song <> invalid,"a name is asked for while it plays on")
    listNamed("Rain")
    check(asked() = m.server + "/Playlists" and m.top.request.body.ids.join(" ") = "s1 s2 s3" and m.top.request.body.name = "Rain","the playlist has all of the queue")
    check(m.pageName = "home" and m.nowPlaying <> invalid,"and the song is in front again")

    playsSongs(3,{path:"/Items?a=1",next:3,total:900})
    opensSongMenu()
    picks("Save the queue as a playlist")
    check(m.top.request.kind = "queue" and m.pageName = "typing","of a long queue the rest comes while somebody types")
    listNamed("All")
    check(m.top.request.kind = "queue" and m.nowPlaying <> invalid,"which can take longer than that")
    onReplyOf("queue",{items:[{id:"s4",name:"S4",type:"Audio"}],totalRecordCount:900},m.queueSerial)
    check(m.top.request.kind = "queue" and instr(1,asked(),"limit=296") > 0,"until there is as much as a queue holds")
    m.mix.source.total = m.mix.source.next+1
    onReplyOf("queue",{items:[{id:"s5",name:"S5",type:"Audio"}]},m.queueSerial)
    check(m.top.request.body.name = "All" and m.top.request.body.ids.join(" ") = "s1 s2 s3 s4 s5","then the playlist has all of it")
    playsSongs(3,{path:"/Items?a=1",next:3,total:900})
    m.mix.source.total = 4
    saveQueue()
    onReplyOf("queue",{items:[{id:"s4",name:"S4",type:"Audio"}]},m.queueSerial)
    listNamed("Quick")
    check(m.top.request.body.name = "Quick" and m.top.request.body.ids.count() = 4,"also when the rest was faster than the name")
    playsSongs(3,{path:"/Items?a=1",next:3,total:900})
    saveQueue()
    listNamed("Stopped")
    stopSong()
    check(m.top.request.body.name = "Stopped" and m.top.request.body.ids.count() = 3,"and what is there when the music ends meanwhile")
    playsSongs(3,{path:"/Items?a=1",next:3,total:900})
    opensSongMenu()
    picks("Save the queue as a playlist")
    listNamed("Some")
    onReplyOf("queue",invalid,m.queueSerial)
    check(m.top.request.body.ids.join(" ") = "s1 s2 s3","a server that does not answer is not asked for ever")

    playsSongs(3,{path:"/Items?a=1",next:3,total:900})
    opensSongMenu()
    askQueue(50)
    picks("Clear the queue")
    onReplyOf("queue",songsFixture(4),m.queueSerial)
    check(queued() = "s1 @0","what comes late does not join it any more")

    playsSongs(2)
    opensSongMenu()
    picks("Sleep timer")
    check(menuNames() = "Off, 30 minutes, 60 minutes, 90 minutes, At the end of this song" and m.menu.index = 0,"there is a timer for whoever falls asleep")
    picks("At the end of this song")
    opensSongMenu()
    check(instr(1,menuNames(),"Sleep timer  ·  At the end of this song") > 0,"it says when it ends")
    closeMenu()
    m.song.started = true
    node = m.song.node
    node.isSameNode = sameNode
    node.state = "finished"
    songState({getRoSGNode:eventNode,node:node})
    check(m.song = invalid and m.sleep = invalid,"and the next one does not begin")

    playsSongs(2)
    m.sleep = {after:true}
    startQueue(musicCards(songsFixture(1),true),0,false)
    check(m.sleep = invalid,"whoever starts something else is awake")

    ' Mixed, it stays so.
    playsSongs(3)
    songButton(2)
    m.mix.loop = 1
    opensSongMenu()
    picks("Clear the queue")
    check(m.mix.original <> invalid and m.mix.loop = 1 and m.mix.items.count() = 1,"clearing the queue changes nothing else about it")
    songButton(2)
    check(m.mix.original = invalid and m.mix.index = 0,"and shuffle can be switched off")

    ' The keys for playing are for the music, whatever is lit.
    playsSongs(3)
    opensSongMenu()
    onKeyEvent("down",true)
    onKeyEvent("down",true)
    onKeyEvent("play",true)
    check(m.song.node.control = "pause" and m.mix.items.count() = 3 and m.menu <> invalid,"play over the menu pauses")
    onKeyEvent("fastforward",true)
    check(m.mix.index = 1 and m.menu <> invalid,"and the next song is the next song")

    ' While the queue gets its name.
    picks("Save the queue as a playlist")
    m.typing.text = "Rainn"
    onKeyEvent("replay",true)
    check(m.typing.text = "Rain" and m.nowPlaying = invalid,"the keys are for the letters")
    showSong()
    opensSongMenu()
    picks("Sound and lyrics")
    check(m.naming = invalid and m.typing = invalid,"whoever goes elsewhere has given it up")
    m.options.busy = false
    settingsKey("back")
    check(m.pageName = "home" and m.nowPlaying <> invalid,"and comes back to the song over Home")

    ' Over the settings.
    playsSongs(1)
    m.configuration = configurationFixture()
    m.current = {userId:"one",name:"One",serverId:"s"}
    enterSettings()
    was = m.options
    onKeyEvent("options",true)
    onKeyEvent("options",true)
    picks("Sound and lyrics")
    check(m.pageName = "settings" and m.options.subjects <> invalid and m.nowPlaying = invalid,"the settings of music open over other settings")
    settingsKey("back")
    check(m.pageName = "settings" and m.nowPlaying <> invalid and isBeside() = (was.trail.count() = 0) and m.options.place = was.place,"and Back leads to those, below the song")
    stopSong()

    ' Over the guide.
    playsSongs(1)
    enterLive(3,invalid,false,"schedule")
    m.tv.origin = "library"
    showSong()
    opensSongMenu()
    picks("Sound and lyrics")
    check(m.tv = invalid,"the guide is closed meanwhile")
    settingsKey("back")
    check(m.tv <> invalid and m.tv.place = 3 and m.tv.tab = "schedule" and m.tv.origin = "library" and m.nowPlaying <> invalid,"and is there again")
    disposeLive()

    ' What it leads to leads back to it.
    playsSongs(1)
    oneOnHome("latest_in",{id:"x",type:"Movie",name:"X"})
    m.trail = []
    goesToAlbum()
    check(m.pageName = "loading","its album has a page of its own")
    onKeyEvent("back",true)
    check(m.pageName = "home" and m.nowPlaying <> invalid and m.trail.count() = 0,"Back leads to the song before the album is there")
    goesToAlbum()
    m.pageName = "error"
    onKeyEvent("back",true)
    check(m.pageName = "home" and m.nowPlaying <> invalid,"also when it does not come")
    goesToAlbum()
    m.pageName = "title"
    m.item = {id:"record",type:"MusicAlbum",name:"Record"}
    m.details = {}
    newPage("library")
    newPage("settings")
    m.pageName = "title"
    leaveTitle()
    check(m.pageName = "home" and m.nowPlaying <> invalid and m.trail.count() = 0,"and after lists and settings that were opened from there")
    hideSong()

    ' From a song over a guide that was opened from the page of a film.
    m.pageName = "title"
    m.item = {id:"film",type:"Movie",name:"Film"}
    m.details = {rows:[]}
    m.tv = {place:3,tab:"guide",origin:"title",tick:anyNode()}
    m.pageName = "live"
    showSong()
    goesToAlbum()
    check(m.tv = invalid and m.trail.count() = 1 and m.trail[0].item.id = "film","the guide makes room")
    onKeyEvent("back",true)
    check(m.tv <> invalid and m.tv.origin = "title" and m.item.id = "film" and m.nowPlaying <> invalid,"Back leads to the song over that guide, with the film below")
    hideSong()
    disposeLive()
    m.trail = []
    m.item = invalid
    m.pageName = "home"

    ' Signing in another device, over which a song leads to its settings.
    m.options = {page:"profile",name:"One",index:2,trail:[]}
    m.guest = {id:"zed",name:"Zed"}
    m.pageName = "approve"
    showSong()
    behind = leaveSong()
    check(m.guest = invalid and m.approval = invalid,"nobody is chosen there meanwhile")
    m.options = {page:"song",name:"Sound",index:0,trail:[]}
    backToSong(behind)
    check(m.pageName = "approve" and m.guest.name = "Zed" and m.options.page = "profile" and m.nowPlaying <> invalid,"and it is as before afterwards")
    hideSong()
    m.approval = invalid
    m.guest = invalid
    m.pageName = "home"

    ' What stops after this song does so whatever page is looked at.
    planSleep("after")
    openTitle("film",false)
    onKeyEvent("back",true)
    check(sleepsAfterThis(),"a page that is left before it is there does not change that")
    m.sleep = invalid

    ' The screensaver over a keyboard.
    m.pageName = "typing"
    m.typing = {title:"Name",text:"Rai",row:0,column:0,rows:[]}
    m.rest = {root:anyNode(),tick:anyNode(),kind:"black"}
    m.song.node.control = ""
    check(wakes("play",true) and m.song.node.control = "pause" and m.typing.text = "Rai","Play is for the music, and not for a name that nobody sees")
    m.typing = invalid
    m.waking = invalid
    m.pageName = "home"
    showSong()

    ' Its last minute.
    m.menu = invalid
    hideSong()
    sleepsSoon(1755000)
    sleepTick()
    check(m.notice <> invalid and m.sleep.said and m.nowPlaying = invalid,"on another page it is said that the music stops")
    showSong()
    sleepTick()
    v = m.nowPlaying
    check(v.card <> invalid and v.asks and v.card.time.text = "Stops in 0:45" and v.note.text = "","on the page of the song it is a question")
    onKeyEvent("down",true)
    check(not v.asks and v.button = -1 and v.last = 4,"Down leads to the line")
    onKeyEvent("up",true)
    check(v.asks,"and Up back")
    songSide("queue")
    v.asks = false
    v.button = 4
    songKeys("up up")
    check(v.asks and not v.browsing,"the question is nearer than the queue")
    onKeyEvent("up",true)
    check(v.browsing and not v.asks,"which is the next one")
    songSide("")
    v.asks = true
    onKeyEvent("right",true)
    check(v.card.index = 1,"it has two answers")
    onKeyEvent("left",true)
    onKeyEvent("OK",true)
    check(v.card = invalid and not v.asks and v.button = 4 and sleepLeft() > 600000,"ten minutes more, with the remote on the buttons")
    m.sleep.watch = {ms:m.sleep.length-50000,totalMilliseconds:sinceMark}
    sleepTick()
    onKeyEvent("right",true)
    onKeyEvent("OK",true)
    check(v.card = invalid and m.sleep.hidden and m.song <> invalid,"or it is put away")
    m.sleep.watch.ms = m.sleep.length
    sleepTick()
    check(m.song = invalid,"and then the music stops")

    ' The buttons say what they are for.
    playsSongs(2)
    v = m.nowPlaying
    says = []
    for i = 0 to 8
        v.button = i
        paintSong()
        says.push(v.note.text)
    end for
    check(says.join(", ") = "No lyrics for this song, Queue, Shuffle is off, Previous song, Pause, Next song, Repeat is off, Add to favourites, More","like in the other apps")
    m.song.item.userData = {isFavorite:true}
    songButton(2)
    songButton(6)
    says = []
    for each i in [2,6,7]
        v.button = i
        paintSong()
        says.push(v.note.text)
    end for
    v.button = 0
    paintSong()
    check(says.join(", ") = "Shuffle is on, Repeat everything, Remove from favourites" and v.buttons[7].icon.color = m.c.accent,"also once they were used")
    songButton(6)
    songButton(6)
    m.song.length = 200
    m.song.position = 60
    playSong(1,true)
    m.song.length = 200
    m.song.position = 60
    songButton(3)
    check(m.mix.index = 1 and m.song.offset = 0,"a minute into a song, the way back leads to its start")
    m.song.position = 2
    songButton(3)
    check(m.mix.index = 0,"and from there to the one before")
    m.song.length = 200
    songButton(3)
    check(m.mix.index = 0,"which has none before it")
    songButton(5)
    songButton(5)
    check(m.mix.index = 1 and m.song <> invalid and m.nowPlaying.buttons[5].icon.color = m.c.nothing,"nor is there one after the last")

    playsSongs(4)
    songButton(1)
    onKeyEvent("right",true)
    skipSong(1)
    v = m.nowPlaying
    v.side = "lyrics"
    m.song.lines = [{at:1,text:"One"},{at:2,text:"Two"},{at:90,text:"Three"}]
    v.line = 0
    v.watch = {ms:0,totalMilliseconds:sinceMark,mark:seenNow}
    songKeys("up up down")
    check(v.browsing and v.line = 1,"the words are above the line")
    v.watch.ms = 9000
    paintSong()
    check(v.browsing and v.line = 0,"they follow the song again after a while, with the remote still on them")
    songKeys("down")
    m.song.length = 200
    m.song.paused = true
    songKeys("OK")
    check(m.song.position = 2 and v.browsing and v.line = 1 and m.song.hold = false,"OK plays from a line, and the remote stays there")
    m.song.position = 100
    paintSong()
    check(v.line = 2,"from which they follow the song at once")
    songKeys("up up")
    songKeys("down down down")
    check(not v.browsing and v.button = 5,"below the last one are the buttons")
    songKeys("up up left")
    check(not v.browsing and v.button = 5,"and so they are with Left")
    m.song.lines = []
    v.side = "queue"
    check(m.mix.index = 1 and v.button = 5 and v.side = "queue" and not v.browsing,"the next song leaves the remote and the queue where they were")
    onKeyEvent("up",true)
    onKeyEvent("down",true)
    check(v.button = 5 and v.last = 5,"Down leads back to the button that was lit")
    onKeyEvent("up",true)
    onKeyEvent("up",true)
    skipSong(1)
    v = m.nowPlaying
    check(v.browsing and v.side = "queue","also inside the queue")
    onKeyEvent("left",true)
    check(not v.browsing and v.button = 5,"which Left leaves for the buttons")
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.sync = {serial:m.turn}
    m.song.lines = [{text:"One"},{text:"Two"}]
    songButton(0)
    onKeyEvent("up",true)
    onKeyEvent("up",true)
    skipSong(1)
    check(not m.nowPlaying.browsing and m.nowPlaying.button = 5,"words that are gone give the remote back to the buttons")

    ' A song that cannot be played, while somebody types a PIN.
    m.pageName = "pin"
    m.notice = invalid
    m.song.node.isSameNode = sameNode
    m.song.node.state = "error"
    songState({getRoSGNode:eventNode,node:m.song.node})
    check(m.song = invalid and m.menu = invalid and m.notice <> invalid,"it is said without taking the keys")

    playsSongs(1)
    m.pageName = "library"
    m.grid = {view:{name:"Films"},sections:[{}],section:0,pages:{}}
    m.nowPlaying.side = "lyrics"
    m.tv = {tick:anyNode()}
    opensSongMenu()
    m.menu.card.albumId = "record"
    m.menu.choices = cardChoices(m.menu.card,m.menu.facts,m.words)
    picks("Go to the album")
    check(m.tv = invalid and m.nowPlaying = invalid and m.song <> invalid and m.pageName = "loading" and instr(1,asked(),"/Items/record") > 0,"its album is opened below it, and no guide stays behind that")
    stopSong()
end sub

' The queue beside the cover.
sub songQueueChecks()
    playsSongs(12)
    m.mix.items[1].artists = ["Ann"]
    m.lit = {mark:"below"}
    showsAgain()
    songButton(1)
    list = queueShown()
    check(list <> invalid and list.entries.count() = 12 and m.nowPlaying.queue.note.text = "1 of 12","the queue says where in it this is")
    check(list.playing = 0 and not list.lit and list.slots[1].detail.text = "Ann","with who made each song")
    songKeys("up up down down down")
    check(m.nowPlaying.browsing and list.index = 3 and list.lit and m.mix.index = 0,"the remote goes through it")
    onKeyEvent("OK",true)
    letGo("OK")
    check(m.mix.index = 3 and m.nowPlaying.browsing and queueShown().index = 3 and m.nowPlaying.queue.note.text = "4 of 12","OK plays the one that is lit, and the remote stays there")
    skipSong(1)
    check(queueShown().playing = 4 and queueShown().index = 3,"the next one does not take the highlight along")
    onKeyEvent("left",true)
    check(not queueShown().lit,"Left leads out of it")
    skipSong(1)
    check(queueShown().index = 5,"and then it goes with the music")
    songButton(2)
    paintSong()
    check(queueShown().index = 0 and queueShown().playing = 0,"to the first one when they are mixed")
    songButton(2)
    paintSong()
    check(queueShown().index = 5 and m.mix.index = 5,"and back to its place in the order of its own")
    songKeys("up up")
    for i = 1 to 6
        onKeyEvent("down",true)
    end for
    check(m.nowPlaying.browsing and queueShown().index = 11,"down to the last one")
    onKeyEvent("down",true)
    check(not m.nowPlaying.browsing and m.nowPlaying.button = -1,"and from there to the line")
    hideSong()
    check(m.lit.mark = "below","the page below has its highlight back")

    ' What can be done with one of them.
    playsSongs(4)
    m.mix.items[0].userData = {isFavorite:true}
    songButton(1)
    songKeys("up up down options")
    check(m.menu.title = "S2" and menuNames().startsWith("Play, Play next, Move, Take out of the queue, Add to favourites, Save the queue as a playlist, Clear the queue, Add to a playlist"),"the star opens the menu of a song in the queue")
    songKeys("back up OK")
    heldOK()
    check(m.menu.title = "S1" and menuNames().startsWith("Move, Remove from favourites, Save"),"holding OK does as well, and what plays can only be moved")
    closeMenu()
    songKeys("down down down options")
    picks("Play next")
    check(queued() = "s1 s4 s2 s3 @0" and queueShown().index = 1,"what plays next comes after this one, and the remote stays on it")
    onKeyEvent("options",true)
    picks("Take out of the queue")
    check(queued() = "s1 s2 s3 @0" and queueShown().index = 1 and m.nowPlaying.browsing,"what is taken out leaves its place to the next one")
    onKeyEvent("options",true)
    picks("Move")
    songKeys("down down down")
    check(m.nowPlaying.queue.note.text = m.words.move_help_on_tv and queueShown().index = 2 and queued() = "s1 s3 s2 @0","one is moved along with the remote")
    check(shownAt(1) = "s3" and shownAt(2) = "s2" and queueShown().slots[2].heart.visible,"and has a sign meanwhile")
    onKeyEvent("back",true)
    check(queued() = "s1 s2 s3 @0" and shownAt(1) = "s2" and queueShown().index = 1 and m.nowPlaying <> invalid,"Back puts it where it was")
    songKeys("up options")
    picks("Move")
    onKeyEvent("down",true)
    check(queueShown().playing = 1,"what plays keeps its sign on the way")
    skipSong(1)
    check(queueShown().carried <> invalid and queueShown().index = 1 and m.nowPlaying.browsing and m.song.item.id = "s3","a song that begins meanwhile is the one that is shown next")
    onKeyEvent("OK",true)
    check(queued() = "s2 s1 s3 @2" and queueShown().carried = invalid and queueShown().index = 1,"OK puts it there")
    onKeyEvent("options",true)
    picks("Remove from favourites")
    check(m.top.request.kind = "songMark" and m.top.request.method = "DELETE" and m.mix.items[1].userData.isFavorite = false and queueShown().index = 1,"a heart changes at once")
    m.notice = invalid
    onReplyOf("songMark",invalid,m.likes.serial)
    check(m.mix.items[1].userData.isFavorite and m.notice <> invalid,"and comes back when the server refuses")
    onKeyEvent("options",true)
    picks("Clear the queue")
    check(queued() = "s3 @0" and queueShown().index = 0 and m.nowPlaying.browsing,"only what plays is left")
    stopSong()
    songQueueTimingChecks()
    partQueueChecks()

    ' While a song loads.
    playsSongs(2)
    v = m.nowPlaying
    check(v.fins <> invalid and v.fins.tones = "inked" and v.buttons[4].icon.visible,"what loads has the fins after a moment")
    lightFins()
    check(v.fins.root.visible and not v.buttons[4].icon.visible,"in place of the sign")
    onKeyEvent("right",true)
    check(v.fins.tones = "colours" and v.fins.root.visible and v.buttons[4].ring.visible,"in their own colours on the dark button")
    m.song.started = true
    paintSong()
    check(v.fins = invalid and v.buttons[4].icon.visible and v.before.color = m.c.textMuted,"until it plays")
    onKeyEvent("up",true)
    check(v.before.color = m.c.text and v.rail.ahead.height = m.s.songLineLit*m.scale and instr(1,v.rail.first.uri,"songLineLit-left") > 0,"the line is thicker with the remote on it")
    check(v.dot.visible and v.dot.width = m.s.songKnob and v.dot.translation[0] = v.track.x*m.scale,"and has a mark that stays within it")
    check(v.rail.first.blendColor = m.c.ahead and v.rail.last.blendColor = m.c.ahead,"its round ends are still to come")
    m.song.length = 200
    m.song.position = 100
    paintSong()
    check(v.rail.first.blendColor = m.c.accent and v.rail.last.blendColor = m.c.ahead,"the first one is over soon")
    stopSong()

    ' Mixed while a part is on its way.
    playsSongs(45,{path:"/Songs?a=b",next:45,total:200})
    songButton(2)
    paintSong()
    check(m.mix.original = invalid and m.nowPlaying.buttons[2].icon.color = m.c.accent and m.top.request.kind = "queue","a long queue is mixed once more of it is there")
    songButton(2)
    paintSong()
    check(m.nowPlaying.buttons[2].icon.color <> m.c.accent,"pressed again, it stays as it is")
    songButton(2)
    onReplyOf("queue",songsFixture(100),m.queueSerial)
    check(m.mix.shuffling and instr(1,asked(),"limit=155") > 0,"until there are three hundred")
    onReplyOf("queue",songsFixture(55),m.queueSerial)
    check(m.mix.original <> invalid and m.mix.items.count() = 200 and m.mix.order.count() = 200,"or no more to come")
    m.mix.source.total = 400
    m.mix.source.asked = true
    onReplyOf("queue",songsFixture(20),m.queueSerial)
    playSong(219,true)
    songButton(2)
    check(m.mix.original = invalid and m.mix.items.count() = 220 and m.mix.index = 219,"what comes later has its place in both orders")
    stopSong()

    ' Of a long queue, what is long gone makes room.
    playsSongs(300,{path:"/Songs?a=b",next:300,total:400})
    songButton(1)
    playSong(200,true)
    songKeys("up up up")
    held = m.mix.items[199].id
    m.mix.serial = 7
    queueReply({index:7,data:songsFixture(50)},true)
    check(m.mix.items.count() = 250 and m.mix.items[queueShown().index].id = held,"the highlight stays on its song")
    stopSong()
end sub

sub songEnds()
    m.song.started = true
    m.song.node.isSameNode = sameNode
    m.song.node.state = "finished"
    songState({getRoSGNode:eventNode,node:m.song.node})
end sub

' What happens while somebody is busy with the queue.
sub songQueueTimingChecks()
    playsSongs(6)
    songButton(1)
    songKeys("up up down down down down options")
    picks("Move")
    songKeys("up up up")
    songEnds()
    check(m.song.item.id = "s5" and queued() = "s1 s5 s2 s3 s4 s6 @1","what is carried behind the song that ends comes next")
    onKeyEvent("back",true)
    check(queued() = "s1 s2 s3 s4 s5 s6 @4" and queueShown().carried = invalid,"Back still puts it where it was")

    ' The same song twice.
    joinSongs([m.mix.items[0]],"next")
    check(queued() = "s1 s2 s3 s4 s5 s1 s6 @4","a song can be there twice")
    songKeys("down options")
    check(m.menu.title = "S1","the second one is lit")
    picks("Take out of the queue")
    check(queued() = "s1 s2 s3 s4 s5 s6 @4" and queueShown().index = 5,"the highlight stays there when it is taken out")

    ' A heart that the server refuses while the menu is open.
    onKeyEvent("options",true)
    picks("Add to favourites")
    onKeyEvent("options",true)
    onReplyOf("songMark",invalid,m.likes.serial)
    picks("Take out of the queue")
    check(queued() = "s1 s2 s3 s4 s5 @4","the menu goes on working")

    ' The card of the sleep timer.
    m.sleep = {watch:CreateObject("roTimespan"),length:30000,hidden:false}
    onKeyEvent("OK",true)
    warnOverMusic()
    check(m.nowPlaying.asks = true and m.hold = invalid,"what was pressed on the queue before the card came is over")
    m.sleep = invalid
    warnOverMusic()

    ' Other songs in place of these.
    songButton(1)
    songButton(1)
    m.nowPlaying.button = 8
    startQueue(musicCards(songsFixture(3),true),0)
    check(m.nowPlaying.queue <> invalid and m.nowPlaying.button = 8 and queued() = "s1 s2 s3 @0","the queue stays open for them, and the remote where it was")
    onKeyEvent("up",true)
    songKeys("up up")
    playSong(2,true)
    onKeyEvent("OK",true)
    songEnds()
    check(m.song = invalid and m.nowPlaying = invalid and m.hold = invalid,"after the last song nothing of the page behind was pressed")
end sub

' Only a part of it is loaded. The rest comes in where that ends.
sub partQueueChecks()
    playsSongs(45,{path:"/Songs?a=b",next:45,total:200})
    joinSongs(musicCards({items:[{id:"added",name:"Added",type:"Audio"}]},true),"end")
    songButton(1)
    playSong(35,true)
    check(m.mix.source.asked = true,"the last ones of those that are there need more")
    playSong(45,true)
    onReplyOf("queue",songsFixture(50),m.queueSerial)
    check(m.mix.index = 95 and m.mix.items[95].id = "added" and queueShown().playing = 95,"what plays keeps its place behind the new ones")

    playsSongs(45,{path:"/Songs?a=b",next:45,total:2000})
    joinSongs(musicCards({items:[{id:"added",name:"Added",type:"Audio"}]},true),"end")
    songButton(1)
    playSong(45,true)
    songKeys("up up up up up up")
    check(m.mix.source.asked <> true and shownAt(queueShown().index) = "s42","what stands behind the new ones needs none of them, whatever is pressed")
    songKeys("down down down OK")
    entryChosen()
    check(m.song.item.id = "s45" and m.mix.source.asked = true,"until somebody goes back in front of them")

    ' Back while one is moved, with a part that came meanwhile, or that comes later.
    for each one in [["x1","up up",95],["x2","up",96],["s45","down",44],["s45","up up",44]]
        for each comes in ["meanwhile","later"]
            playsSongs(45,{path:"/Songs?a=b",next:45,total:200})
            joinSongs(musicCards({items:[{id:"x1",name:"X1",type:"Audio"},{id:"x2",name:"X2",type:"Audio"}]},true),"end")
            songButton(1)
            songKeys("up up")
            while shownAt(queueShown().index) <> one[0]
                onKeyEvent("down",true)
            end while
            onKeyEvent("options",true)
            picks("Move")
            songKeys(one[1])
            if comes = "later" then onKeyEvent("back",true)
            playSong(36,true)
            part = songsFixture(50)
            for each song in part.items
                song.id = "n" + song.id
            end for
            onReplyOf("queue",part,m.queueSerial)
            if comes = "meanwhile" then onKeyEvent("back",true)
            check(m.mix.items.count() = 97 and m.mix.items[one[2]].id = one[0] and m.mix.items[45].id = "ns1" and shownAt(queueShown().index) = one[0],"Back puts " + one[0] + " where it was, and what comes " + comes + " goes in at its place")
        end for
    end for

    playsSongs(45,{path:"/Songs?a=b",next:45,total:200})
    playSong(30,true)
    songButton(1)
    songKeys("up up options")
    picks("Move")
    m.top.request = {}
    for i = 1 to 14
        onKeyEvent("down",true)
    end for
    onKeyEvent("OK",true)
    check(m.mix.index = 44 and m.mix.source.asked = true,"whoever moves what plays to the end of them gets the next part")
    onReplyOf("queue",{items:[{id:"n1",name:"N1",type:"Audio"}]},m.queueSerial)
    songEnds()
    check(m.song.item.id = "n1","so that the music goes on")

    playsSongs(45,{path:"/Songs?a=b",next:45,total:200})
    playSong(34,true)
    check(m.mix.source.asked <> true,"with ten to come there is time")
    songButton(1)
    songKeys("up up down")
    for i = 1 to 10
        onKeyEvent("options",true)
        picks("Take out of the queue")
    end for
    check(m.mix.items.count() = 35 and m.mix.source.asked = true,"taking them out needs more as well")
    stopSong()
end sub

sub songKeys(keys as string)
    for each key in keys.split(" ")
        onKeyEvent(key,true)
    end for
end sub

' Bo, Ann, who is watching, and Cleo, who has a PIN.
sub household()
    blankSession()
    m.info = deviceFixture()
    m.persist = true
    m.here = {}
    for each key in ["change","naming","typing","cameFrom","peopleBehind","guard","door","choose","sleep","leaving","late","guest","entry","find"]
        m[key] = invalid
    end for
    m.people = []
    for each person in [["b","Bo"],["a","Ann"],["c","Cleo"]]
        m.people.push({userId:person[0],name:person[1],server:"http://home",serverId:"one",serverName:"Home",token:"t" + person[0]})
    end for
    m.people[2].append({pin:"x",salt:"y"})
    signedIn(m.people[1])
    onReplyOf("home",{rows:[{kind:"films",items:[{id:"n",name:"New",type:"Movie"}]}]})
    m.policy = {}
    m.features = {}
end sub

function watching() as string
    if m.current = invalid then return m.pageName + ", nobody"
    if m.unnoted then return m.pageName + ", " + m.current.name + " unnoted"
    return m.pageName + ", " + m.current.name
end function

' Who is there stays there until somebody else came.
sub stayingChecks()
    household()
    onKeyEvent("options",true)
    setUnnoted(true)
    picks("Manage people")
    check(watching() = "people, Ann unnoted" and m.person = 1,"looking at everybody changes nothing")
    songKeys("right right OK")
    check(m.pageName = "servers" and m.current = invalid,"somebody is added from there")
    onKeyEvent("back",true)
    check(watching() = "people, Ann unnoted" and m.person = 3,"or not, and then Back leads to the page with everybody")
    onKeyEvent("back",true)
    check(watching() = "home, Ann unnoted" and m.rows.count() = 1,"and to Home")

    ' A phone brings the same person once more, which ends the sign-in from before.
    household()
    onKeyEvent("options",true)
    picks("Add someone")
    m.top.reply = {kind:"entryCode",turn:0,status:200,index:m.choose.letters,data:{address:"https://everyfin.org/in#x",canMeet:true,number:"",isSure:false}}
    onReply()
    m.top.reply = {kind:"entry",turn:0,status:200,index:m.choose.letters,data:{serverId:"one",addresses:["http://home"],secrets:["s1"]}}
    onReply()
    onReplyOf("entryServer",{id:"one",version:"10.11.0",serverName:"Home",startupWizardCompleted:true})
    onReplyOf("entryState",{authenticated:true},0)
    before = m.turn
    onKeyEvent("back",true)
    check(m.current.name = "Ann" and m.top.request.kind = "home" and m.leaving <> invalid,"Back with their sign-in on its way")
    onReplyOf("home",invalid)
    m.top.reply = {kind:"home",turn:m.turn,status:401,index:0}
    onReply()
    check(m.current <> invalid and m.people.count() = 3,"a refusal of the one from before removes nobody")
    m.top.reply = {kind:"entryIn",turn:before,status:200,index:0,data:{accessToken:"new",user:{id:"a",name:"Ann",serverId:"one"}}}
    onReply()
    check(m.token = "new" and m.current.token = "new" and m.people.count() = 3 and m.top.request.kind = "home" and instr(1,m.top.request.auth,"new") > 0,"and Home comes with the new one")

    ' From the search, with the music about to end.
    household()
    planSleep("30")
    openSearch()
    m.find.term = "rain"
    usePerson({value:"add"})
    onKeyEvent("back",true)
    check(m.pageName = "search" and m.find <> invalid and m.find.term = "rain" and m.sleep <> invalid and m.rows.count() = 1,"Back leads to the search as it was, and the timer goes on")

    ' People who cannot be saved, or are being checked.
    household()
    onKeyEvent("options",true)
    picks("Add someone")
    m.change = {account:{name:"New"}}
    m.pageName = "error"
    onKeyEvent("back",true)
    check(m.change = invalid and m.current.name = "Ann","after a failure whoever was here is here")
    showPeople()
    m.change = {account:{name:"New"}}
    m.pageName = "error"
    onKeyEvent("back",true)
    check(m.pageName = "people" and m.cameFrom = invalid,"or everybody can be chosen")
    household()
    m.change = {checking:"c",fromHere:true}
    m.pageName = "loading"
    onKeyEvent("back",true)
    check(watching() = "home, Ann","Back while somebody is looked at leads to where it began")

    ' From the settings, and with a PIN of their own.
    household()
    m.options = {page:"profile",name:"Ann",index:0,trail:[{}],busy:false,failed:false}
    m.pageName = "settings"
    chosenInProfile({key:"people"})
    onKeyEvent("back",true)
    check(m.pageName = "settings" and m.options.page = "profile","from the settings it is there and back")
    household()
    showPeople()
    m.change = {managed:true,account:{userId:"a",name:"Ann",server:"http://home",serverId:"one",token:"ta",pin:"p",salt:"s"}}
    m.change.people = [m.people[0],m.change.account,m.people[2]]
    savedPeople(true)
    check(watching() = "people, Ann" and m.current.pin = "p","whoever sets a PIN is still here")
    onKeyEvent("back",true)
    check(watching() = "home, Ann","and goes on")
    showPeople()
    check(watching() = "people, nobody","until they look at everybody again")
    comingBackChecks()
    peoplePageChecks()
    m.people = []
end sub

' The page to sign in, opened by whoever is watching.
sub goesToDoor()
    household()
    m.memory = {kept:{}}
    onKeyEvent("options",true)
    picks("Add someone")
    m.choose.index = 0
    onKeyEvent("OK",true)
    onReplyOf("probe",{id:"one",version:"10.11.0",serverName:"Home",startupWizardCompleted:true})
    for i = 0 to 5
        onReplyOf("code",{code:"12345" + i.toStr(),secret:"s" + i.toStr()},i)
    end for
    people = []
    for each person in [["a","Ann"],["b","Bo"],["c","Cleo"],["z","Zoe"]]
        people.push({id:person[0],name:person[1],hasPassword:false})
    end for
    onReplyOf("public",people)
end sub

sub entersAs(index as integer)
    goesToDoor()
    m.door.index = index
    onKeyEvent("OK",true)
end sub

sub hearsSignIn(turn as integer, id as string, name as string)
    m.top.reply = {kind:"signIn",turn:turn,status:200,index:0,data:{accessToken:"new",user:{id:id,name:name,serverId:"one"}}}
    onReply()
end sub

sub hearsFilms()
    onReplyOf("home",{rows:[{kind:"films",items:[{id:"n",name:"New",type:"Movie"}]}]})
end sub

function tokensHere() as string
    tokens = []
    for each person in m.people
        tokens.push(person.token)
    end for
    return tokens.join(" ")
end function

sub refusedWith(kind as string, token as string)
    m.top.reply = {kind:kind,turn:m.turn,status:401,index:0,auth:authorization(token)}
    onReply()
end sub

' A server ends the sign-in from before as soon as somebody signs in again on the same TV.
sub comingBackChecks()
    entersAs(2)
    check(m.pageName = "code" and m.door.signing,"somebody without a password comes in at once")
    hearsSignIn(m.turn,"c","Cleo")
    check(m.pageName = "pin","whoever has a PIN here is asked for it")
    onKeyEvent("back",true)
    check(tokensHere() = "tb ta new","and Back keeps their new sign-in, as the old one is over")
    check(watching() = "people, nobody" and m.person = 2,"with the highlight on them")

    entersAs(0)
    before = m.turn
    onKeyEvent("back",true)
    check(m.pageName = "servers" and m.leaving <> invalid,"Back while a sign-in is on its way")
    hearsSignIn(before,"a","Ann")
    onKeyEvent("back",true)
    check(tokensHere() = "tb new tc" and m.token = "new" and watching() = "loading, Ann","keeps the answer for whoever is known here")

    entersAs(3)
    before = m.turn
    songKeys("back back")
    hearsFilms()
    onKeyEvent("play",true)
    check(m.top.request.kind = "title","meanwhile somebody opens a film")
    hearsSignIn(before,"z","Zoe")
    check(m.pageName = "loading" and m.retry.kind = "title" and m.people.count() = 3,"which still comes when a stranger is sent away")
    entersAs(0)
    before = m.turn
    songKeys("back back")
    hearsFilms()
    onKeyEvent("play",true)
    refusedWith("title","ta")
    m.top.request = {}
    hearsSignIn(before,"a","Ann")
    check(m.top.request.kind = "title" and instr(1,m.top.request.auth,"new") > 0,"what was refused meanwhile is asked for again")

    ' A question from before the new sign-in, refused after it.
    household()
    openTitle("n",false)
    onReplyOf("title",{id:"n",name:"New",type:"Movie",userData:{}})
    m.token = "new"
    m.current.token = "new"
    refusedWith("similar","ta")
    check(watching() = "title, Ann" and m.people.count() = 3,"an old refusal is about the old sign-in")
    openTitle("n",false)
    m.top.request = {}
    refusedWith("title","ta")
    check(watching() = "loading, Ann" and m.top.request.kind = "title","and a page that waits is asked for again")
    refusedWith("title","new")
    onReplyOf("refuser",{id:m.current.serverId,version:"12.4.0"})
    check(m.current = invalid,"a refusal of the present one still signs out")

    ' People who cannot be saved.
    entersAs(0)
    hearsSignIn(m.turn,"a","Ann")
    savedPeople(false)
    onKeyEvent("back",true)
    check(m.token = "new" and tokensHere() = "tb new tc","after a failure whoever was here goes on with the new sign-in")
    ' Several at once, of whom the first or the second cannot be saved.
    for each saved in [0,1]
        goesToDoor()
        for i = 0 to 1
            m.door.numbers[i].open = false
            m.door.numbers[i].account = newAccount({accessToken:"new" + i.toStr(),user:{id:["b","a"][i],name:["Bo","Ann"][i],serverId:"one"}},m)
        end for
        enterGuests()
        if saved = 1 then savedPeople(true)
        savedPeople(false)
        onKeyEvent("back",true)
        check(tokensHere() = "new0 new1 tc" and watching() = "loading, Ann" and m.token = "new1","after a failure everybody who was let in keeps the new sign-in")
    end for
end sub

' What is known about somebody stays so while they look at the pages for people.
sub peoplePageChecks()
    household()
    m.features = {limits:{minutes:60}}
    m.mayChange = true
    m.profile = {subtitleLanguagePreference:"dan"}
    openSearch()
    check(not mayUnnote(),"with a limit nothing goes unnoted")
    usePerson({value:"add"})
    onKeyEvent("back",true)
    check(m.pageName = "search" and not mayUnnote() and m.mayChange and m.profile.subtitleLanguagePreference = "dan","neither after a look at the servers")

    household()
    m.mayChange = true
    m.options = {page:"profile",name:"Ann",index:0,trail:[{}],busy:false,failed:false}
    m.pageName = "settings"
    chosenInProfile({key:"people"})
    songKeys("right right OK")
    check(m.pageName = "servers","somebody else is added from the settings")
    onKeyEvent("back",true)
    check(watching() = "people, Ann","and Back leads to everybody")
    onKeyEvent("back",true)
    check(m.pageName = "settings" and m.mayChange,"and to the settings")

    for each way in ["pin","add","remove","cancel"]
        household()
        showPeople()
        ann = {userId:"a",name:"Ann",server:"http://home",serverId:"one",token:"ta",pin:"p",salt:"s"}
        m.change = {managed:true,account:ann,people:[m.people[0],ann,m.people[2]]}
        savedPeople(true)
        if way = "pin"
            songKeys("left down OK")
            check(m.pageName = "pin","somebody sets a PIN for another one")
            onKeyEvent("back",true)
            check(m.person = 0 and m.management = 0,"and thinks better of it, with the highlight still on that")
            onKeyEvent("up",true)
        else if way = "add"
            songKeys("right right OK back")
        else if way = "cancel"
            songKeys("left down right OK")
            check(m.pageName = "remove","or thinks of removing them")
            onKeyEvent("back",true)
            check(m.person = 0 and m.management = 1,"and leaves it, with the highlight still on that")
            onKeyEvent("up",true)
        else
            savePeople({remove:0})
            savedPeople(true)
            check(m.people.count() = 2,"or does")
        end if
        check(watching() = "people, Ann","whoever has a PIN is not asked for it on the way back")
        onKeyEvent("back",true)
        check(watching() = "home, Ann","and goes on")
    end for

    ' A page whose content did not come.
    household()
    openTitle("x",false)
    onReplyOf("title",{id:"x",type:"BoxSet",name:"X",userData:{}})
    m.top.reply = {kind:"contents",turn:m.turn,status:500,index:-1}
    onReply()
    check(m.pageName = "error","a collection can fail")
    onKeyEvent("back",true)
    check(m.pageName = "home","and Back leads away from it")
end sub

sub goesToAlbum()
    opensSongMenu()
    m.menu.card.albumId = "record"
    m.menu.choices = cardChoices(m.menu.card,m.menu.facts,m.words)
    picks("Go to the album")
end sub

function shownAt(index as integer) as string
    return agendaEntry(queueShown(),index).id
end function

' The queue of a series, with the second of its episodes on.
sub videoQueueChecks()
    blankSession()
    m.people = []
    m.memory = {kept:{}}
    m.here = {}
    m.away = false
    m.converts = true
    m.sleep = invalid
    m.earliest = invalid
    m.loop = "off"
    playsEpisode("e2",["e3","e4"])
    m.earlier = [{id:"e1",name:"e1",type:"Episode"}]
    playerAction("more")
    takes("Queue")
    check(m.menu.index = 1 and m.menu.note.text = "2 of 4","the list opens where it is")
    videoKeys("down OK")
    check(m.menu.title = m.words.queue,"OK waits for being let go")
    heldOK()
    check(m.menu.title = "e3" and menuNames() = "Play, Play next, Move, Take out of the queue, Clear the queue","held, it opens what can be done with one")
    videoKeys("back")
    check(m.menu.title = m.words.queue and m.menu.index = 2,"from which Back leads to the list")
    videoKeys("down OK")
    heldOK()
    picks("Play next")
    check(seriesQueued() = "e1 (e2) e4 e3" and m.controls.following.id = "e4" and m.menu.index = 2,"it is the next one then, also for the button")
    videoKeys("up up OK")
    heldOK()
    picks("Play next")
    check(seriesQueued() = "(e2) e1 e4 e3" and m.menu.index = 1,"one from before comes again")
    videoKeys("OK")
    heldOK()
    picks("Move")
    check(m.menu.note.text = m.words.move_help_on_tv and m.menu.choices[1].moved,"or one is moved")
    slot = m.menu.list.slots[1]
    check(slot.tick.visible and slot.tick.text = chr(m.icons.move) and slot.tick.color = m.c.onFocus,"with a sign")
    check(slot.tick.width = m.s.songHeart and slot.tick.translation[0] = m.s.panelRow - m.s.songInset - m.s.songHeart,"where the heart of a song is")
    check(slot.name.width = (slot.tick.translation[0] - m.s.songInset - m.s.queueStill.w - m.s.songWords) * m.scale,"which the name leaves room for")
    check(slot.detail.color = m.c.surfaceRaised,"on the highlight a detail is as dark as in the other apps")
    videoKeys("down down down")
    check(m.menu.index = 3 and m.menu.choices[3].name = "e1" and seriesQueued() = "(e2) e4 e3 e1" and m.controls.following.id = "e4","along with the remote, and counts at once")
    videoKeys("OK")
    check(seriesQueued() = "(e2) e4 e3 e1" and m.menu.index = 3 and m.menu.carried = invalid,"OK leaves it there")
    videoKeys("OK")
    heldOK()
    picks("Take out of the queue")
    check(seriesQueued() = "(e2) e4 e3" and m.menu.index = 2 and m.menu.note.text = "1 of 3","or taken out")
    videoKeys("up up OK")
    heldOK()
    check(menuNames() = "Move, Clear the queue","what plays stays")
    picks("Move")
    videoKeys("down back")
    check(seriesQueued() = "(e2) e4 e3" and m.menu.index = 0,"Back puts it where it was")
    videoKeys("OK")
    heldOK()
    picks("Clear the queue")
    check(seriesQueued() = "(e2)" and m.controls.following = invalid and m.pageName = "video","only what plays is left")
    closeMenu()

    ' The one before was asked for once, and does not come back into a queue that somebody has changed.
    playsEpisode("e2",["e3"])
    m.top.request = {}
    reopenVideo()
    streamsNow("e2")
    check(instr(1,asked(),"adjacentTo=e2") > 0,"an episode by itself gets the one before it")
    onReplyOf("earlier",{items:[{id:"e1",name:"e1",type:"Episode"},{id:"e2",name:"e2",type:"Episode"}]})
    check(seriesQueued() = "e1 (e2) e3" and m.earliest = "e1","as in the other apps")
    playerAction("more")
    takes("Queue")
    videoKeys("OK")
    heldOK()
    picks("Clear the queue")
    closeMenu()
    m.top.request = {}
    reopenVideo()
    streamsNow("e2")
    check(instr(1,asked(),"adjacentTo") = 0,"a queue that was cleared stays so")

    ' The card of the next one follows the queue.
    playsEpisode("e1",["e2","e3"])
    reaches(2590)
    m.controls.card.seen = true
    check(offerNames() = "Play now Hide" and m.controls.offer.id = "e2","the next one is offered")
    setQueue([m.playItem,m.queue[1],m.queue[0]],0)
    reaches(2591)
    check(m.controls.offer.id = "e3" and m.controls.card.seen <> true,"and another one once that comes first")
    closeMenu()
end sub

sub videoKeys(keys as string)
    for each key in keys.split(" ")
        videoKey(key,true)
    end for
end sub

function seriesQueued() as string
    names = []
    for each entry in m.earlier
        names.push(entry.id)
    end for
    names.push("(" + m.playItem.id + ")")
    for each entry in m.queue
        names.push(entry.id)
    end for
    return names.join(" ")
end function

function queueShown() as dynamic
    if m.nowPlaying.queue = invalid then return invalid
    return m.nowPlaying.queue.list
end function

' The page as it is with what is lit now behind it.
sub showsAgain()
    behind = m.lit
    hideSong()
    m.lit = behind
    showSong()
end sub

' The screensaver while songs come and go.
sub songOverScreenChecks()
    blankSession()
    m.info = deviceFixture()
    m.pageName = "home"
    m.here = {}
    m.trackSerial = 1
    m.song = ariaOn("s")
    nobodyFor(5)
    r = m.rest
    r.root.mark = "rest"
    m.song = ariaOn("s")
    m.song.lines = []
    m.song.started = invalid
    m.trackSerial = 2
    m.top.request = {}
    restTick()
    check(r.isSong and m.top.request.kind = invalid and r.verse.text = "","the same song once more, which has no words yet and is still loading")
    m.song.lines = [{at:1,text:"One"}]
    restTick()
    check(r.verse.text = "One","they come as soon as they are there")
    m.top.appendChild = rememberFront
    notify("Something")
    check(m.top.front <> invalid and m.top.front.mark = "rest","a message stays behind the screensaver")
    m.top.front = invalid
    m.nowPlaying = invalid
    m.song.node = anyNode()
    m.mix = {items:[{id:"s",name:"Aria",type:"Audio"},{id:"t",name:"Next",type:"Audio"}],index:0,loop:0,failures:0,source:{next:2,total:2}}
    playSong(1,false)
    check(m.top.front <> invalid and m.top.front.mark = "rest","and so does the next song")
    m.mix = invalid
    endRest()

    m.here = {screensaver:"black"}
    m.song = ariaOn("s")
    nobodyFor(5)
    check(m.rest <> invalid and m.rest.shown = invalid,"a black screen shows nothing, not even what is playing")
    endRest()
    m.here = {screensaver:"off"}
    nobodyFor(5)
    m.song = invalid
    restTick()
    check(m.rest.item = "clock","once the music is over there is the clock for those who want no screensaver")
    endRest()

    ' What is read needs longer.
    m.here = {screensaver_minutes:"1"}
    m.pageName = "code"
    nobodyFor(9)
    check(m.rest = invalid,"the number for signing in stays for ten minutes")
    nobodyFor(10)
    check(m.rest <> invalid,"and not without end")
    endRest()
    m.pageName = "servers"
    m.choose = {code:"https://everyfin.org/in#a"}
    nobodyFor(9)
    check(m.rest = invalid,"and so does the code for a phone")
    m.choose.code = ""
    nobodyFor(1)
    check(m.rest <> invalid,"where there is one")
    endRest()
    m.pageName = "home"
    m.menu = {lines:["Long"]}
    nobodyFor(9)
    check(m.rest = invalid,"so does a long text")
    m.menu = invalid
    m.song = ariaOn("s")
    m.song.sign = anyNode()
    m.song.words = [anyNode(),anyNode()]
    m.song.indicator = anyNode()
    m.nowPlaying = {asks:false,side:"lyrics",browsing:false,root:anyNode()}
    check(songKey("back") and m.nowPlaying = invalid and m.song <> invalid,"Back leaves the page of a song at once, also from its words")
    m.song = invalid
    m.nowPlaying = {asks:false,side:"lyrics"}
    nobodyFor(4)
    check(m.rest = invalid,"words of a song stay for five")
    nobodyFor(5)
    check(m.rest <> invalid,"and no longer")
    endRest()
    m.nowPlaying = invalid

    ' A channel is a video as well.
    m.here = {}
    p = channelOn()
    m.pageName = "live"
    p.paused = true
    nobodyFor(5)
    check(m.rest <> invalid and not wakes("play",true),"Play goes on with a channel at the first press")
    m.tv = invalid
    m.waking = invalid
    m.seen = CreateObject("roTimespan")
    blankSession()
end sub

function rowNames() as string
    names = []
    for each row in m.options.rows
        names.push(row.name)
    end for
    return names.join(", ")
end function

' What happens to a change that the server has not taken.
sub lostChangeChecks()
    blankSession()
    m.current = {userId:"one",name:"One",serverId:"s"}
    m.sync = {serial:7}
    m.languages = invalid
    m.memory = {}
    data = {id:"u",client:"emby",showBackdrop:true,showSidebar:false,rememberIndexing:false,rememberSorting:false,primaryImageHeight:250,primaryImageWidth:250,sortBy:"SortName",sortOrder:"Ascending",scrollDirection:"Horizontal",customPrefs:{skipBackLength:"20000"}}
    onReplyOf("kept",data,7)
    keepShared("skipBackLength","5000")
    first = m.top.request.edit
    keepShared("skipBackLength","15000")
    second = m.top.request.edit
    sharedLost(first,500)
    check(m.memory.kept.skipBackLength = "15000","the later change is still under way")
    sharedLost(second,500)
    check(m.memory.kept.skipBackLength = "20000","when both are lost there is what the server has")
    keepShared("skipBackLength","5000")
    m.top.reply = {kind:"sections",turn:0,status:200,index:7,edited:true,quiet:true,data:data,edit:m.top.request.edit}
    onReply()
    keepShared("skipBackLength","15000")
    sharedLost(m.top.request.edit,500)
    check(m.memory.kept.skipBackLength = "5000","which is what it took last")

    data = configurationFixture()
    data.policy = {enableUserPreferenceAccess:true,enableVideoPlaybackTranscoding:false,enableAudioPlaybackTranscoding:true}
    knowPerson(data)
    visits("playback")
    m.options.busy = false
    sets("Skip back","15 seconds")
    edit = m.top.request.edit
    sets("Skip forward")
    m.notice = invalid
    m.top.reply = {kind:"sections",turn:0,status:502,index:7,edited:true,quiet:true,edit:edit}
    onReply()
    check(m.menu <> invalid and m.notice <> invalid,"a menu that is open stays, with a message")
    settingsKey("back")
    check(m.menu = invalid and settingNamed("Skip back").chosen = "5 seconds","and the row behind it is right")
    m.notice = invalid

    visits("music")
    check(rowNames().instr(m.words.music_quality) >= 0,"whoever may have sounds converted, but no videos, can choose the quality of music")
    data.policy.enableVideoPlaybackTranscoding = true
    data.policy.enableAudioPlaybackTranscoding = false
    knowPerson(data)
    drawSettings()
    check(rowNames().instr(m.words.music_quality) < 0,"and the other way round there is nothing to choose")
    visits("playback")
    sets(m.words.converting)
    check(m.options.page = "converting" and m.options.text.instr("your server converts it") > 0 and m.options.text.instr("{device}") < 0,"what the server makes is explained")

    ' A pinned row that moves.
    m.persist = false
    savePinned([{id:"c",name:"Mine",type:"BoxSet",above:3}])
    m.options = {page:"rows",name:"Rows",index:0,trail:[{}],busy:false,failed:false,sections:{id:"display",customPrefs:{}}}
    drawSettings()
    sets("Mine",m.words.home_place_top)
    check(pinnedRows(m.current)[0].above = 0,"a pinned row can go to the top")

    ' An answer that comes while the remote goes on along the names.
    m.languages = invalid
    enterSettings()
    settingsKey("down")
    while m.options.subjects[m.options.place].key <> "playback"
        settingsKey("down")
    end while
    settingsCalm()
    settingsKey("down")
    onReplyOf("cultures",[{threeLetterISOLanguageName:"ger",displayName:"German"}],7)
    check(m.options.place <> m.options.open and m.options.calm.control = "start","the page of the name that the remote is on still comes")

    ' Hiding a library fails, and then Back.
    data.policy = {isAdministrator:true}
    knowPerson(data)
    visits("home")
    sets(m.words.libraries_arrange)
    views = {items:[{id:"f",name:"Films",type:"CollectionFolder"},{id:"s",name:"Series",type:"CollectionFolder"}]}
    onReplyOf("arrangement",views)
    settingsKey("OK")
    m.top.reply = {kind:"configuration",turn:m.turn,status:502,index:7,edited:true}
    onReply()
    check(m.options.rows[0].key = "retry","what failed can be tried again")
    m.top.request = {}
    settingsKey("back")
    check(m.options.page = "libraries" and m.top.request.document = "configuration","the page before asks again for what it needs")
    m.top.reply = {kind:"configuration",turn:m.turn,status:200,index:7,data:data}
    onReply()
    m.options.carried = {first:1,last:1}
    drawSettings()
    settingsKey("up")
    settingsKey("OK")
    m.top.reply = {kind:"configuration",turn:m.turn,status:200,index:7,data:data,edited:true,refused:true,arranged:true}
    onReply()
    onReplyOf("arrangement",views)
    check(m.options.views[0].id = "f" and m.menu = invalid and tells(m.words.error_unexpected),"a library that the server has not moved goes back")
    blankSession()
end sub

sub seasonPageChecks()
    seen = {id:"e1",type:"Episode",name:"E1",seriesId:"show",indexNumber:1,overview:"First.",userData:{played:true}}
    gone = {id:"e2",type:"Episode",name:"E2",seriesId:"show",indexNumber:2,locationType:"Virtual",userData:{}}
    fresh = {id:"e3",type:"Episode",name:"E3",seriesId:"show",indexNumber:3,userData:{}}
    opensSeason([seen,gone,fresh])
    page = m.details
    check(asked().instr("isMissing") < 0 and asked().instr("fields=Overview") > 0,"the server says which episodes somebody wants to see")
    check(page.inList and page.agenda.index = 2 and page.target.id = "e3","the remote is on the first one to watch that is there")
    check(m.pageName = "title" and page.choices[0].name = m.words.play and buttonKeys() = "play shuffle watched more","what can be done stands beside the list")
    check(page.choices[2].name = m.words.mark_watched,"in whole words")
    page.agenda.index = 0
    seasonKey("up")
    check(inCorner() and not page.agenda.lit,"above the first episode is the way to other people")
    cornerKey("down")
    page.agenda.index = 2
    seasonKey("up")
    check(page.agenda.index = 1 and page.episodes.column = 1 and cardHere().id = "e2","up goes to the one that is missing")
    seasonKey("play")
    check(m.pageName = "title","which cannot be played")
    serial = seen.serial
    seasonKey("left")
    seasonKey("down")
    seasonKey("down")
    check(not page.inList and page.action = 2 and page.agenda.index = 1,"left leads to what can be done, and the list stays")
    seasonKey("OK")
    onReplyOf("mark",{})
    check(m.item.userData.played = true and page.choices[2].name = m.words.mark_unwatched and page.action = 2,"a mark is there at once")
    check(page.episodes.items[0].serial <> serial,"and its rows are drawn anew")
    seasonKey("right")
    seasonKey("OK")
    check(asked().instr("/Items/e2?") > 0,"the missing one can be looked at")
    onReplyOf("title",gone)
    onReplyOf("seasons",{items:[]})
    check(m.pageName = "title" and buttonKeys() = "favorite more","on its page there is nothing to play")
    presses("play")
    check(m.pageName = "title","with no key either")

    ' In the menu of an episode, over the page of its season.
    opensSeason([fresh,seen])
    serial = fresh.serial
    openCardMenu(fresh)
    picks("Mark as watched")
    hears("cardMark")
    marked = m.details.episodes.items[0]
    check(marked.userData.played = true and marked.serial <> serial and m.details.agenda.entries[0].serial = marked.serial,"what is marked in the list is drawn anew")
    opensSeason([gone,seen])
    check(m.details.target.id = "e1" and buttonKeys() = "play shuffle watched more","a season watched to its end plays from the first one that is there")

    opensSeason([])
    check(m.details.inList = false and buttonKeys() = "watched more","a season without any says so")
    opensSeason([gone])
    check(m.details.target = invalid and m.details.inList and buttonKeys() = "watched more","one that has only what is missing plays nothing")
    blankSession()
end sub

' The server does not answer.
sub lose(kind as string, index = 0 as integer)
    m.top.reply = {kind:kind,turn:m.turn,status:503,index:index}
    onReply()
end sub

' What is asked for once the pause is over, and that no page is drawn for it.
function askedAgain() as string
    m.top.request = {}
    m.again.control = ""
    before = m.drawnPages
    askMissing()
    check(m.drawnPages = before,"nothing on the page changes while it asks again")
    if m.top.request.kind = invalid then return ""
    return m.top.request.kind
end function

sub againChecks()
    openLiveFixture(false)
    m.current = {userId:"one",name:"One"}
    m.tv = invalid
    m.memory = {}
    m.item = invalid
    m.details = invalid
    m.trail = []
    m.lacking = false
    openLibraryFixture("movies")
    m.grid.focus = "cards"
    m.again.control = ""
    lose("library")
    check(m.catalog.quiet.message = m.words.error_server_unreachable and m.again.control = "start","a list that did not come waits to ask again")
    said = m.catalog.quiet
    check(askedAgain() = "library" and m.grid.focus = "cards","and does so by itself")
    check(askedAgain() = "","one that is on its way is not asked for twice")
    lose("library")
    said.mine = true
    check(m.catalog.quiet.mine = true and m.again.control = "start","as often as it takes, with the same words in place")
    check(askedAgain() = "library","again")
    givePage("f",14,60)
    check(m.catalog.quiet.message = "" and gridCard(m.grid,0).id = "f0" and m.grid.focus = "cards" and m.grid.index = 0,"and is there once the server is back")
    check(askedAgain() = "","then nothing is missing")
    m.grid.index = 21
    refreshLibrary()
    lose("library",42)
    lose("library",21)
    check(askedAgain() = "library" and m.grid.index = 21,"the pages in sight are asked for, and the highlight stays")
    m.top.request = {}
    libraryKey("OK")
    check(m.top.request.kind = "library","Try again does not wait for that")
    onReplyOf("library",invalid,21)
    check(askedAgain() = "","what the server has refused is not asked for again")

    openLibraryFixture("movies")
    lose("library")
    openLibrary(m.libraries.count()+3)
    m.top.request = {}
    askMissing()
    check(m.top.request.kind <> "library","nothing goes on once somebody has left")

    openLibraryFixture("movies")
    givePage("f",14,60)
    chooseOrder(m.grid,"random",m.words)
    reloadLibrary()
    lose("mixed")
    check(askedAgain() = "mixed","a mixed list asks for its order")
    onReplyOf("mixed",{items:[{id:"a"}]})
    check(m.top.request.kind = "library","and then for what is in it")

    m.launched = true
    openLibraryFixture("tvshows")
    pressAll("down right")
    g = m.grid
    lose("shelf",0)
    onReplyOf("shelf",[{id:"n",name:"N",type:"Series"},{id:"o",name:"O",type:"Series"}],2)
    onReplyOf("shelf",invalid,1)
    onReplyOf("shelf",{items:[]},3)
    check(g.rows.count() = 1 and g.failed = 0,"the rows that came are shown")
    pressAll("down right")
    check(askedAgain() = "shelf" and m.top.request.index = 0,"only the one that did not come is asked for")
    onReplyOf("shelf",{items:[{id:"next",name:"Next",type:"Episode",seriesId:"s",seriesName:"S"}]},0)
    check(g.rows.count() = 2 and g.rows[0].items[0].id = "next" and g.row = 1 and g.rows[1].column = 1,"it takes its place, and the highlight stays with its card")
    g.rows = invalid
    askRows()
    for i = 0 to 3
        lose("shelf",i)
    end for
    check(m.catalog.quiet.message = m.words.error_server_unreachable,"without any row the page says why")
    check(askedAgain() = "shelf" and m.catalog.quiet.message = m.words.error_server_unreachable,"until there is one")

    openLibraryFixture("movies")
    openLibrary(m.libraries.count()+2)
    onReplyOf("liked",{items:[{id:"a",type:"Movie",name:"A"}]},0)
    for i = 1 to m.grid.parts.count()-1
        lose("liked",i)
    end for
    favoritesKey("down")
    check(m.grid.rows.count() = 1 and askedAgain() = "liked" and m.grid.remaining = 11,"the kinds of favourites that did not come are asked for")
    onReplyOf("liked",{items:[{id:"s",type:"Series",name:"S"}]},1)
    for i = 2 to m.grid.parts.count()-1
        onReplyOf("liked",{items:[]},i)
    end for
    check(m.grid.rows.count() = 2 and m.grid.row = 0 and not m.grid.failed,"and come below the others")

    openLibraryFixture("movies")
    givePage("f",14,14)
    openMenu("Genres",[])
    m.menu.request = {kind:"offered",path:"/Genres"}
    requestMenu()
    m.menu.within = {group:"genres",index:0,source:"/Genres",before:{}}
    m.top.reply = {kind:"offered",turn:m.turn,status:503,index:m.menu.serial}
    onReply()
    said = m.menu.said
    check(said.message = m.words.error_server_unreachable and askedAgain() = "offered" and m.menu.said.message = said.message,"a panel asks again as well")
    closeMenu()

    m.grid = invalid
    m.pageName = "search"
    m.find = {term:"wing",reading:"wing",mask:"llll",focus:"keys",history:[],recent:0,loaded:false,started:true,rows:[],selected:0,parts:[],scope:invalid,library:invalid}
    m.keyboardView = {top:0,shelves:[],stack:anyNode(),note:anyNode()}
    startSearch()
    count = m.find.parts.count()
    onReplyOf("find",{items:[{id:"w",type:"Movie",name:"Wing It!"}]},0)
    for i = 1 to count-1
        lose("find",i)
    end for
    m.find.focus = "results"
    row = m.find.rows.count()
    check(m.find.failed and askedAgain() = "find" and m.find.waiting = count-1 and m.find.rows.count() = row,"a search asks for the kinds that did not come")
    for i = 1 to count-1
        onReplyOf("find",{items:[]},i)
    end for
    check(m.find.failed = false and m.find.focus = "results" and m.find.rows.count() = row,"and the highlight stays in what was found")
    m.find = invalid

    m.sync = {serial:7}
    m.mayChange = false
    m.configuration = configurationFixture()
    visits("home")
    m.configuration = invalid
    m.options.configuration = invalid
    drawSettings()
    m.top.reply = {kind:"configuration",turn:m.turn,index:7,status:503}
    onReply()
    check(m.options.rows.peek().key = "retry" and askedAgain() = "document","a page of the settings asks again")
    check(m.options.failed and m.options.rows.peek().key = "retry" and not m.options.busy,"and its way to do that works meanwhile")
    before = m.drawnPages
    m.top.reply = {kind:"configuration",turn:m.turn,index:7,status:503}
    onReply()
    check(m.drawnPages = before and askedAgain() = "document","as long as it takes")
end sub

sub againOnTitleChecks()
    openLiveFixture(false)
    m.tv = invalid
    m.memory = {}
    m.info = deviceFixture()
    m.configuration = invalid
    m.item = invalid
    m.details = invalid
    m.trail = []
    m.find = invalid
    m.plugin = false
    openLibraryFixture("movies")
    givePage("f",14,14)
    openTitle("x",false)
    lose("title")
    check(m.pageName = "error" and m.trouble.message = m.words.error_server_unreachable and troubleNames() = "again","a page that did not come says why")
    said = m.trouble
    check(askedAgain() = "title" and instr(1,asked(),"/Items/x?") > 0 and m.pageName = "error","and asks again without a change")
    check(askedAgain() = "","once at a time")
    lose("title")
    check(said.asking = false and askedAgain() = "title","for as long as it takes")
    onKeyEvent("OK",true)
    check(m.pageName = "loading" and m.top.request.kind = "title","Try again shows at once that it does")
    lose("title")
    askedAgain()
    onReplyOf("title",{id:"x",name:"X",type:"Movie",userData:{},genres:["Folk"],genreItems:[{id:"folk",name:"Folk"}]})
    check(m.pageName = "title","the page is there with the first answer")
    lose("similar")
    onReplyOf("example",{items:[{id:"y",name:"Y",type:"Movie",imageTags:{primary:"p"}}],totalRecordCount:1})
    count = m.details.rows.count()
    m.details.section = count
    kind = m.details.rows[count-1].kind
    check(kind = "shared" and askedAgain() = "similar","a row that is missing is asked for")
    onReplyOf("similar",{items:[{id:"z",name:"Z",type:"Movie"}]})
    check(m.details.rows[m.details.section-1].kind = kind and m.details.rows[m.details.section-2].kind = "similar","and comes in its place, below or above the highlight")
    tile = makeTile(anyNode())
    bindTile(tile,m.details.rows[m.details.section-1].items[0],m.details.rows[m.details.section-1])
    check(tile.shade.visible,"the name of what is shared stands on its picture")
    bindTile(tile,m.details.rows[m.details.section-2].items[0],m.details.rows[m.details.section-2])
    check(not tile.shade.visible,"and not on the card that takes its place")
    check(askedAgain() = "","then the page is whole")

    openTitle("other",false)
    lose("title")
    onKeyEvent("back",true)
    m.top.request = {}
    askMissing()
    check(m.pageName = "title" and m.top.request.kind = invalid,"whoever has gone back is left alone")

    openTitle("other",false)
    lose("title")
    askedAgain()
    m.trouble.index = 0
    onReplyOf("title",invalid)
    check(m.pageName = "error" and m.trouble.message = m.words.error_unexpected and troubleNames() = "again report","another reason is said")
    check(askedAgain() = "","and is not asked about again")

    for each kind in ["BoxSet","Playlist","MusicAlbum"]
        openTitle("set",false)
        onReplyOf("title",{id:"set",name:"Set",type:kind,userData:{}})
        first = {BoxSet:"contents",Playlist:"entries",MusicAlbum:"songs"}[kind]
        place = 0
        if kind = "BoxSet" then place = -1
        lose(first,place)
        check(m.pageName = "error" and askedAgain() <> "" and m.pageName = "error","what is in a "+kind+" is asked for again")
        lose(first,place)
        check(askedAgain() <> "","and again")
        leaveTitle()
    end for

    openTitle("artist",false)
    onReplyOf("title",{id:"artist",name:"Ann",type:"MusicArtist"})
    onReplyOf("songs",{items:[{id:"s1",name:"One",type:"Audio"}]})
    onReplyOf("recordPart",{items:[]},1)
    lose("recordPart",2)
    onReplyOf("recordPart",{items:[]},3)
    onReplyOf("recordPart",{items:[{id:"b",name:"B",type:"MusicArtist"}]},4)
    m.details.section = 2
    check(m.details.rows.count() = 2 and askedAgain() = "recordPart" and m.top.request.index = 2,"a row of an artist is asked for")
    onReplyOf("recordPart",{items:[{id:"r",name:"R",type:"MusicAlbum"}]},2)
    check(m.details.rows.count() = 3 and m.details.section = 3 and m.details.rows[1].items[0].id = "r","and moves nothing under the highlight")

    openTitle("p",false)
    onReplyOf("title",{id:"p",type:"Person",name:"Ann",userData:{}})
    for i = 0 to 5
        lose("work",i)
    end for
    presses("down")
    check(m.details.section = 1 and m.details.said.message = m.words.error_server_unreachable and askedAgain() = "work" and m.details.section = 1,"what somebody is in is asked for again")
    for i = 0 to 5
        lose("work",i)
    end for
    check(askedAgain() = "work","as long as it takes")
    onReplyOf("work",{items:[{id:"new",type:"Movie",name:"New"}],totalRecordCount:1},0)
    for i = 1 to 5
        onReplyOf("work",{items:[],totalRecordCount:0},i)
    end for
    check(m.details.rows.count() = 1 and m.details.section = 1 and m.details.said = invalid,"and the light goes from the button to the first card")

    ' One row is on its way again while somebody goes on to a film.
    preparePerson()
    onReplyOf("work",{items:[{id:"w0",type:"Movie",name:"W0",userData:{}},{id:"w1",type:"Movie",name:"W1",userData:{}}],totalRecordCount:2},0)
    for i = 1 to 5
        lose("work",i)
    end for
    m.details.section = 1
    m.details.rows[0].column = 1
    askedAgain()
    openRelated(m.details.rows[0].items[1],false)
    onReplyOf("title",{id:"w1",type:"Movie",name:"W1",userData:{}})
    m.top.request = {}
    onKeyEvent("back",true)
    check(m.item.id = "p" and m.details.rows.count() = 1 and m.details.section = 1 and m.details.rows[0].column = 1 and m.top.request.kind = invalid,"what somebody is in stays as it was, whatever was on its way")
    check(askedAgain() = "work" and m.details.remaining = 5,"and the row that is missing is asked for again")
    leaveTitle()

    ' Somebody types the name of a new playlist while the page lacks something.
    openTitle("artist",false)
    onReplyOf("title",{id:"artist",name:"Ann",type:"MusicArtist"})
    lose("songs")
    for i = 1 to 4
        onReplyOf("recordPart",{items:[]},i)
    end for
    askedAgain()
    typesOver("songs",0,songsFixture(3))
    check(askedAgain() = "songs","the songs of an artist come after somebody has typed")
    leaveTitle()

    openTitle("set",false)
    onReplyOf("title",{id:"set",name:"Set",type:"BoxSet",userData:{}})
    giveContents(heldFixture("Movie Movie"))
    m.lastStop = invalid
    m.details.stale = true
    renewContents()
    m.top.request = {}
    typesOver("contents",-1,{items:heldFixture("Movie Series"),totalRecordCount:2})
    check(m.top.request.kind = "contents" and m.top.request.index = -1,"what is in a collection is asked for anew after that")
    leaveTitle()

    openTitle("list",false)
    onReplyOf("title",{id:"list",name:"List",type:"Playlist",userData:{}})
    onReplyOf("entries",{items:[{id:"a",name:"A",type:"Movie",playlistItemId:"1"}],totalRecordCount:1},0)
    renewEntries(m.details)
    m.top.request = {}
    typesOver("entries",0,invalid)
    check(m.details.book.pages["0"].items.count() = 1 and m.top.request.kind = "entries","and so is what is in a playlist")
    m.item = invalid
    m.details = invalid
    m.trail = []
    m.grid = invalid
end sub

' An answer comes while somebody types over the page, and then they are back.
sub typesOver(kind as string, index as integer, data as dynamic)
    was = m.turn
    askListName("Playlist",["x"])
    typing = m.typing
    status = 200
    if data = invalid then status = 503
    m.top.reply = {kind:kind,turn:was,status:status,index:index,data:data}
    onReply()
    check(m.pageName = "typing" and typing.key = "list" and m.naming <> invalid,"what comes for the page behind it leaves alone what somebody types: "+kind)
    listNamed("")
    check(m.pageName = "title","and the page is there after it")
end sub

' The first answer did not come, and the others take longer than the pause.
sub pauseIsOver(about as string)
    m.top.request = {}
    m.again.control = ""
    askMissing()
    check(m.top.request.kind = invalid and m.again.control = "start",about + " is asked for once the rest is here")
end sub

sub freshPage()
    blankSession()
    m.top.request = {}
    m.info = deviceFixture()
    m.here = {}
    m.memory = {}
    m.plugin = false
    m.token = "test"
    m.lacking = false
    m.autoPlay = false
    m.playItem = invalid
    m.retry = invalid
    m.configuration = invalid
end sub

sub othersOnTheirWayChecks()
    freshPage()
    openLibraryFixture("movies")
    openLibrary(m.libraries.count()+2)
    lose("liked",0)
    pauseIsOver("a kind of favourites")
    for i = 1 to m.grid.parts.count()-1
        onReplyOf("liked",{items:[{id:"s"+i.toStr(),type:"Series",name:"S"}]},i)
    end for
    check(askedAgain() = "liked","then it is")

    openLibraryFixture("tvshows")
    pressAll("down right")
    lose("shelf",0)
    pauseIsOver("a suggestion")
    for i = 1 to 3
        onReplyOf("shelf",[{id:"n"+i.toStr(),name:"N",type:"Series"}],i)
    end for
    check(m.grid.rows.count() > 0 and askedAgain() = "shelf","then it is")

    freshPage()
    m.libraries = [{id:"l",name:"L",collection:"movies"}]
    loadHome()
    answer("home",404)
    lose("row",0)
    pauseIsOver("a row of a Home that is not there yet")
    for i = 1 to 3
        answer("row",200,{items:[{id:"a"+i.toStr(),name:"A",type:"Movie",userData:{}}]},i)
    end for
    check(m.pageName = "home" and askedAgain() = "home","then it is")
    answer("home",404)
    lose("row",0)
    pauseIsOver("a row of the Home that is open")
    m.parts = invalid
    m.current.settings = {home_suggestions:["on",1]}
    m.suggested = {user:"one",waiting:2,rows:[],parts:[],lost:true}
    pauseIsOver("a suggestion on Home")
    m.suggested = invalid

    freshPage()
    openLibraryFixture("movies")
    openTitle("p",false)
    onReplyOf("title",{id:"p",type:"Person",name:"Ann",userData:{}})
    lose("work",0)
    pauseIsOver("what somebody is in")
    for i = 1 to 5
        onReplyOf("work",{items:[{id:"w"+i.toStr(),type:"Movie",name:"W"}],totalRecordCount:1},i)
    end for
    check(askedAgain() = "work","then it is")

    openTitle("artist",false)
    onReplyOf("title",{id:"artist",name:"Ann",type:"MusicArtist"})
    onReplyOf("songs",{items:[{id:"s1",name:"One",type:"Audio"}]})
    lose("recordPart",2)
    pauseIsOver("a row of an artist")
    for each i in [1,3,4]
        onReplyOf("recordPart",{items:[]},i)
    end for
    check(askedAgain() = "recordPart","then it is")
    lose("recordPart",2)
    check(askedAgain() = "recordPart","again and again")

    openTitle("x",false)
    onReplyOf("title",{id:"x",name:"X",type:"Movie",userData:{},genres:["Folk","Jazz"],genreItems:[{id:"folk",name:"Folk"},{id:"jazz",name:"Jazz"}]})
    onReplyOf("similar",{items:[]})
    lose("example",0)
    pauseIsOver("a way to more of the kind")
    for i = 1 to m.details.groups.count()-1
        onReplyOf("example",{items:[],totalRecordCount:0},i)
    end for
    check(askedAgain() = "example","then it is")

    freshPage()
    m.pageName = "search"
    m.find = {term:"wing",reading:"wing",mask:"llll",focus:"keys",history:[],recent:0,loaded:false,started:true,rows:[],selected:0,parts:[],scope:invalid,library:invalid}
    m.keyboardView = {top:0,shelves:[],stack:anyNode(),note:anyNode()}
    startSearch()
    lose("find",0)
    pauseIsOver("a kind of what was searched for")
    for i = 1 to m.find.parts.count()-1
        onReplyOf("find",{items:[]},i)
    end for
    check(askedAgain() = "find","then it is")
    m.find = invalid

    openLiveFixture(true)
    m.token = "test"
    tv = m.tv
    tv.tab = "programmes"
    showListing()
    m.refusal = 503
    lose("onShelf",tv.list.serial)
    pauseIsOver("a row of programmes")
    tv.tab = "schedule"
    showListing()
    lose("plans",tv.list.serial)
    pauseIsOver("a part of what is planned")
    rulePage("r","Rule")
    lose("rule",topPage().serial)
    pauseIsOver("a series that is recorded")
    lose("rulePlans",topPage().serial)
    check(askedAgain() = "rulePlans","then it is")
    m.tv = invalid
end sub

function rowKinds() as string
    kinds = []
    for each row in m.details.rows
        kinds.push(row.kind)
    end for
    return kinds.join(" ")
end function

' The page is good for much without its seasons.
sub withoutSeasonsChecks()
    freshPage()
    openLibraryFixture("movies")
    actor = {id:"ann",name:"Ann",type:"Actor"}
    openTitle("e",false)
    onReplyOf("title",{id:"e",name:"E",type:"Episode",seriesId:"s",seriesName:"S",userData:{},people:[actor]})
    lose("seasons")
    check(m.pageName = "title" and buttonKeys().startsWith("play") and rowKinds() = "cast","an episode is there without its seasons, and can be played")
    m.details.section = 1
    check(askedAgain() = "seasons" and askedAgain() = "","they are asked for again, once at a time")
    lose("seasons")
    check(m.pageName = "title" and askedAgain() = "seasons","as long as it takes")
    onReplyOf("seasons",{items:[{id:"a",type:"Season",name:"One"}]})
    lose("seasonEpisodes",0)
    check(rowKinds() = "cast" and askedAgain() = "seasons","so are the episodes of the season")
    onReplyOf("seasons",{items:[{id:"a",type:"Season",name:"One"}]})
    before = m.drawnPages
    m.detailsView.shelves[0].mine = true
    onReplyOf("seasonEpisodes",{items:[{id:"e",type:"Episode",name:"E",seriesId:"s"}]},0)
    check(rowKinds() = "seasons episodes_in_season cast" and m.details.section = 3 and m.drawnPages = before,"they come above the others, and the highlight stays with its card")
    check(m.detailsView.shelves[0] = invalid and m.detailsView.shelves.count() = 3 and m.detailsView.shelves[2].mine = true,"whose pictures are not fetched anew")
    check(askedAgain() = "","then the page is whole")

    openTitle("s",false)
    onReplyOf("title",{id:"s",name:"S",type:"Series",userData:{}})
    onReplyOf("nextEpisode",{items:[{id:"e1",name:"E1",type:"Episode",seriesId:"s",userData:{},indexNumber:1,parentIndexNumber:1}]})
    lose("seasons")
    check(m.pageName = "title" and buttonKeys().startsWith("play"),"a series plays its next episode without them")
    openTitle("s",false)
    onReplyOf("title",{id:"s",name:"S",type:"Series",userData:{}})
    lose("seasons")
    check(m.pageName = "loading","that one is waited for")
    lose("nextEpisode")
    check(m.pageName = "title" and buttonKeys().startsWith("watched"),"without both it can still be marked")
    openTitle("elsewhere",false)
    onReplyOf("title",{id:"elsewhere",name:"X",type:"Movie",userData:{}})
    leaveTitle()
    check(askedAgain() = "seasons","whoever comes back to such a page gets them as well")
    openTitle("s",true)
    onReplyOf("title",{id:"s",name:"S",type:"Series",userData:{}})
    lose("seasons")
    lose("nextEpisode")
    check(m.pageName = "error" and askedAgain() <> "","with nothing to play for whoever pressed Play the page says why")
    openTitle("one",false)
    onReplyOf("title",{id:"one",name:"One",type:"Season",seriesId:"s",userData:{}})
    lose("seasonEpisodes",0)
    check(m.pageName = "error","a season is nothing without its episodes")
end sub

function tooLong() as integer
    return m.look.durations.outageLimit+1
end function

' Nobody expects a picture or a sound a long time after they have asked for it.
sub wishToPlayChecks()
    freshPage()
    oneOnHome("films",{id:"film",type:"Movie",name:"Film",userData:{}})
    presses("play")
    lose("title")
    check(askedAgain() = "title","what somebody wants to play is asked for again")
    lose("title")
    m.outage = {ms:m.look.durations.outageLimit,totalMilliseconds:sinceMark}
    check(askedAgain() = "title","for ten minutes")
    lose("title")
    m.outage.ms++
    check(askedAgain() = "" and m.pageName = "error","after that it waits for a key")
    onKeyEvent("OK",true)
    check(m.top.request.kind = "title","which asks at once")
    lose("title")
    check(askedAgain() = "","and nothing begins later without another one")
    onKeyEvent("OK",true)
    onReplyOf("title",{id:"film",name:"Film",type:"Movie",userData:{},mediaSources:[{id:"film"}]})
    lose("stream")
    check(m.playItem <> invalid and askedAgain() = "","nor does a stream")
    onKeyEvent("back",true)
    presses("play")
    lose("stream")
    before = m.drawnPages
    check(m.pageName = "error" and askedAgain() = "stream" and askedAgain() = "","another wish has its own ten minutes, also when only the stream did not come")
    lose("stream")
    check(m.drawnPages = before and askedAgain() = "stream","with the page as it is")
    m.outage = {ms:m.look.durations.outageLimit+1,totalMilliseconds:sinceMark}
    lose("stream")
    check(askedAgain() = "","also for ten minutes")
    m.playItem = invalid
    m.autoPlay = false

    openTitle("film",false)
    lose("title")
    m.outage = {ms:m.look.durations.outageLimit+1,totalMilliseconds:sinceMark}
    check(askedAgain() = "title","a page that only opens may come at any time")

    freshPage()
    m.nav = {places:[],search:actionButton(anyNode(),{key:"search",icon:"search",label:""},0,0,true),strip:anyNode(),width:0,offset:0}
    enterLive(0,{type:"TvChannel",id:"one"},true)
    lose("stations")
    check(askedAgain() = "stations","so is a channel")
    lose("stations")
    m.tv.outage = {ms:m.look.durations.outageLimit+1,totalMilliseconds:sinceMark}
    check(askedAgain() = "","for as long")
    liveKey("OK")
    check(m.top.request.kind = "stations","a key asks at once")
    lose("stations")
    check(askedAgain() = "","and starts no other ten minutes")
    enterLive(2)
    lose("stations")
    m.tv.outage = {ms:m.look.durations.outageLimit+1,totalMilliseconds:sinceMark}
    check(askedAgain() = "stations","the guide may come at any time")
    m.tv = invalid
end sub

' Roku does not say whether a server is away or only slow.
sub slowServerChecks()
    freshPage()
    ask("similar","/Items/a/Similar")
    check(m.top.request.server = m.server,"a question names its server")
    m.candidates = ["http://other"]
    ask("probe","/System/Info/Public")
    check(m.top.request.server = invalid,"unless it goes elsewhere")
    slow = {kind:"similar",timeout:8000,server:"http://nas"}
    other = {kind:"title",timeout:8000,server:"http://other"}
    pending = {a:slow,b:other}
    check(not isDoubted(pending,slow,3999),"an answer may take a while")
    check(isDoubted(pending,slow,4000) and not isDoubted(pending,slow,4100),"then somebody asks once whether the server is there at all")
    late = {kind:"example",timeout:8000,server:"http://nas"}
    pending.c = late
    pending.d = {kind:"alive",timeout:3500,server:"http://nas"}
    check(not isDoubted(pending,late,4000),"one question is enough for all of them")
    check(transferExpired(slow,8000),"without an answer it is away")
    noteAlive(pending,"http://nas")
    check(not transferExpired(slow,8000) and not transferExpired(slow,29999) and transferExpired(slow,30000),"one that is only slow gets as long as in the other clients")
    check(not transferExpired(late,8000) and transferExpired(other,8000),"that goes for all that it was asked")
    check(not isDoubted(pending,slow,20000),"and is not in doubt any more")
    list = {kind:"liveList",timeout:8000}
    check(not isDoubted({a:list},list,5000),"what has a deadline of its own keeps that")
    call = {kind:"alive",turn:1,index:0}
    m.top.reply = {}
    deliver(m.top,{reports:[]},call,200,{})
    check(m.top.reply.kind = invalid,"the page hears nothing of it")
end sub

' What comes while somebody reads a menu changes the page once that is closed.
sub menuOverChangeChecks()
    freshPage()
    m.sync = {serial:7}
    m.mayChange = false
    m.configuration = invalid
    visits("home")
    m.top.reply = {kind:"configuration",turn:m.turn,index:7,status:503}
    onReply()
    askedAgain()
    openMenu("Clock",[{name:"a"},{name:"b"}])
    before = m.drawnPages
    data = configurationFixture()
    data.id = "one"
    m.top.reply = {kind:"configuration",turn:m.turn,index:7,status:200,data:data}
    onReply()
    check(m.menu <> invalid and m.drawnPages = before and not m.options.failed,"the choices of a setting stay when the server is back")
    onKeyEvent("back",true)
    check(m.menu = invalid and m.drawnPages = before+1,"the page behind them follows once they are closed")

    freshPage()
    openLibraryFixture("movies")
    openTitle("p",false)
    onReplyOf("title",{id:"p",type:"Person",name:"Ann",userData:{}})
    onReplyOf("work",{items:[{id:"w",type:"Movie",name:"W",userData:{}}],totalRecordCount:1},0)
    for i = 1 to 5
        lose("work",i)
    end for
    m.details.section = 1
    askedAgain()
    onKeyEvent("options",true)
    menu = m.menu.card.id
    for i = 1 to 5
        onReplyOf("work",{items:[],totalRecordCount:0},i)
    end for
    check(m.menu <> invalid and m.menu.card.id = menu and m.details.missing = invalid,"so does the menu of a card on the page of a person")
    check(m.detailsView.shelves[0].isBehind,"and the card behind it stays without its light")
    onKeyEvent("back",true)
    check(m.menu = invalid and m.details.section = 1,"with the page after it")

    openTitle("artist",false)
    onReplyOf("title",{id:"artist",name:"Ann",type:"MusicArtist"})
    lose("songs")
    onReplyOf("recordPart",{items:[{id:"r",name:"R",type:"MusicAlbum"}]},1)
    for i = 2 to 4
        onReplyOf("recordPart",{items:[]},i)
    end for
    m.details.section = 1
    askedAgain()
    onKeyEvent("options",true)
    onReplyOf("songs",{items:[{id:"s1",name:"One",type:"Audio"}]})
    check(m.menu <> invalid and m.menu.card.id = "r","and that of an artist")
    onKeyEvent("back",true)
    check(m.menu = invalid and m.details.rows[0].kind = "songs" and m.details.section = 2,"whose songs are there then")
    openLiveFixture(true)
    m.token = "test"
    programmePage(programmeCell(showingFixture(m.tv.now,{})))
    page = topPage()
    page.action = 1
    m.tv.cursor = m.tv.now
    lose("showing",page.serial)
    check(page.buttons.count() = 1 and page.buttons[0].key = "again" and page.action = 0,"a programme that did not come has a button to try again")
    m.top.request = {}
    liveKey("OK")
    check(m.top.request.kind = "showing" and page.buttons[0].key <> "again","and nothing else does until there is an answer")
    lose("showing",page.serial)
    check(page.buttons[0].key = "again" and askedAgain() = "showing","and is there again when that does not help")
    m.tv = invalid
    m.sync = {serial:7}
end sub

sub againOnHomeChecks()
    m.item = invalid
    m.details = invalid
    m.pins = invalid
    m.suggested = invalid
    m.find = invalid
    m.grid = invalid
    m.naming = invalid
    m.libraries = []
    m.current = {userId:"one",name:"One"}
    m.configuration = invalid
    m.lastStop = invalid
    loadHome()
    lose("home")
    lose("views")
    for i = 0 to 2
        lose("row",i)
    end for
    check(m.pageName = "error" and m.trouble.message = m.words.error_server_unreachable,"Home without a server says so")
    check(askedAgain() = "home" and m.pageName = "error","and looks for it")
    lose("home")
    lose("views")
    for i = 0 to 2
        lose("row",i)
    end for
    onKeyEvent("right",true)
    index = m.trouble.index
    check(askedAgain() = "home" and m.trouble.index = index,"again and again")
    data = {rows:[{kind:"continue_watching",items:[{id:"a",name:"A",type:"Movie"},{id:"b",name:"B",type:"Movie"}]}],allLibraries:true,libraries:[]}
    answer("home",200,data)
    check(m.pageName = "home" and m.rows.count() = 1,"until it is there")
    m.rows[0].column = 1
    m.refresh = true
    refreshAfterStop()
    lose("home")
    check(m.pageName = "home" and askedAgain() = "home" and m.rows[0].column = 1,"rows that could not be renewed are asked for again")
    check(askedAgain() = "","one at a time")
    answer("home",200,data)
    check(askedAgain() = "","and only until they came")
    m.rows = []
    loadHome()
    answer("home",404)
    answer("row",200,{items:[{id:"a",name:"A",type:"Movie",userData:{}}]},0)
    lose("row",1)
    answer("row",200,{items:[]},2)
    answer("row",200,{items:[]},3)
    check(m.pageName = "home" and m.rows.count() = 1 and askedAgain() = "home","a row that is missing without the plugin is asked for too")
    m.viewsTurn = invalid
    m.lostViews = false
    m.refresh = false
    m.current.settings = {pinned_rows:[formatJson([{id:"pin",name:"Pin",type:"BoxSet",above:0},{id:"slow",name:"Slow",type:"BoxSet",above:0}]),1]}
    fetchPinned()
    serial = m.pins.serial
    for i = 1 to 2
        m.top.reply = {kind:"pin",turn:0,status:503,index:serial*100}
        onReply()
        check(askedAgain() = "pin" and instr(1,asked(),"/Items/pin?") > 0 and m.pins.serial = serial,"and what somebody has put there, but nothing else of it")
    end for
    m.top.reply = {kind:"pin",turn:0,status:200,index:serial*100+1,data:{id:"slow",name:"Slow",type:"BoxSet"}}
    onReply()
    check(m.top.request.kind = "pinned","so that a slow one still comes")
    m.pins = invalid
    m.current.settings = {}
    m.rows = []
end sub

' The server somebody is on has another address by now, or something else has its old one.
sub seekChecks()
    m.people = [{server:"http://nas:8096",serverId:"k",serverName:"Attic",userId:"one",name:"One",token:"secret"},{server:"http://nas:8096",serverId:"k",serverName:"Attic",userId:"two",name:"Two",token:"other"}]
    m.current = m.people[0]
    m.server = "http://nas:8096"
    m.token = "secret"
    failHome()
    check(m.trouble.buttons.count() = 3 and m.trouble.buttons[1].key = "find","a Home that cannot reach its server offers to find it")
    seekAgain()
    check(m.top.request.kind = "seek" and asked() = "http://nas:8096/System/Info/Public" and instr(1,m.top.request.auth,"Token") = 0,"it is asked where it was, without the sign-in")
    check(m.written = "Looking for Attic" and m.fins <> invalid and m.trouble.buttons[1].caption.color = m.c.text,"with a word about it over the page")
    onKeyEvent("OK",true)
    check(askedAgain() = "" and m.menu <> invalid,"nothing else is pressed or asked for meanwhile")
    onKeyEvent("back",true)
    check(m.menu = invalid and m.seek = invalid and m.fins = invalid and m.top.request.kind = "lookEnd" and m.pageName = "error" and m.trouble.index = 1,"Back calls it off")
    check(askedAgain() = "home","and the page goes on trying")
    lose("home")
    lose("views")
    for i = 0 to 2
        lose("row",i)
    end for
    seekAgain()
    seekAnswer("k","Attic")
    check(m.pageName = "loading" and m.top.request.kind = "home" and m.seek = invalid,"one that is back opens Home")

    failHome()
    seekAgain()
    lose("seek")
    check(m.top.request.kind = "look","one that is silent there is looked for at home")
    nearby("other","http://10.0.0.7:8096")
    check(m.top.request.kind = "look","another server is of no use")
    nearby("k","http://10.0.0.9:8096")
    check(m.top.request.kind = "seek" and asked() = "http://10.0.0.9:8096/System/Info/Public" and instr(1,m.top.request.auth,"Token") = 0,"whoever says that it is this one has to show it")
    looked()
    check(m.menu.answers = invalid,"which may take longer than the search")
    seekAnswer("k","Attic")
    check(m.menu.action = "moved" and m.menu.answers.count() = 2 and m.people[0].server = "http://nas:8096","then somebody is asked first")
    onKeyEvent("back",true)
    check(m.menu = invalid and m.pageName = "error" and m.server = "http://nas:8096","nobody has to")
    seekAgain()
    lose("seek")
    nearby("k","http://10.0.0.9:8096")
    seekAnswer("k","Attic")
    onKeyEvent("OK",true)
    check(m.server = "http://10.0.0.9:8096" and m.people[0].server = m.server and m.people[1].server = m.server and m.current.server = m.server,"everybody on it moves along")
    check(m.pageName = "loading" and asked().startsWith("http://10.0.0.9:8096/"),"and Home comes from there")

    failHome()
    seekAgain()
    lose("seek")
    nearby("k","http://nas:8096")
    lose("seek")
    check(m.menu.answers = invalid,"one that says so but is silent changes nothing")
    looked()
    check(m.menu.action = "silent" and m.menu.answers.count() = 3,"with none anywhere the page says so")
    onKeyEvent("OK",true)
    check(m.top.request.kind = "seek" and m.menu.answers = invalid,"and looks again when asked")
    lose("seek")
    looked()
    onKeyEvent("right",true)
    onKeyEvent("right",true)
    onKeyEvent("OK",true)
    check(m.menu = invalid and m.seek = invalid and m.pageName = "error","or leaves it at that")

    seekAgain()
    lose("seek")
    looked()
    onKeyEvent("right",true)
    onKeyEvent("OK",true)
    check(m.pageName = "typing" and m.typing.text = m.server and m.typing.shortcuts.count() = 6,"an address can be typed, beginning with the one that is known")
    m.typing.text = "not an address"
    finishTyping()
    check(m.pageName = "typing" and m.typing.text = "not an address" and m.menu = invalid,"one that is none is there to be corrected")
    m.typing.text = "http://attic:8096"
    finishTyping()
    check(asked() = "http://attic:8096/System/Info/Public" and m.fins <> invalid,"it is asked there")
    onKeyEvent("back",true)
    check(m.menu <> invalid,"nothing is pressed until it has answered")
    seekAnswer("other","Cellar")
    check(m.typing.text = "http://attic:8096" and m.seek <> invalid,"another server there is refused")
    m.typing.text = "attic"
    finishTyping()
    before = m.turn
    check(m.candidates.count() = 3,"an address without its beginning is asked in several ways")
    seekAnswer("other","Cellar")
    m.typing.text = "http://10.0.0.12"
    m.top.reply = {kind:"seek",turn:before,status:0,index:1}
    onReply()
    check(m.typing.text = "http://10.0.0.12","what is typed after that stays, whatever else still answers")
    onKeyEvent("back",true)
    check(m.pageName = "error" and m.trouble.index = 1 and m.seek = invalid and askedAgain() = "home","Back leads to the button")
    seekAgain()
    lose("seek")
    looked()
    onKeyEvent("right",true)
    onKeyEvent("OK",true)
    m.typing.text = "http://attic:8096"
    finishTyping()
    seekAnswer("k","Attic")
    check(m.pageName = "loading" and m.people[1].server = "http://attic:8096","the right one is used without a question")

    failHome()
    seekAgain()
    onReplyOf("seek",{id:"other",version:"12.4.0",startupWizardCompleted:true})
    check(m.menu.action = "replaced","also one without a name")
    onKeyEvent("back",true)
    seekAgain()
    seekAnswer("other","Cellar")
    check(m.menu.action = "replaced" and m.top.request.kind = "lookEnd","another server at the old address is named")
    onKeyEvent("OK",true)
    check(m.pageName = "servers" and asked() = "http://attic:8096/System/Info/Public" and m.cameFrom.account.userId = "one","and leads to signing in there")
    onReplyOf("probe",{id:"other",version:"12.4.0",serverName:"Cellar",startupWizardCompleted:true})
    check(m.door <> invalid and m.serverId = "other" and m.people[0].server = "http://attic:8096","nobody else is moved there")
    m.cameFrom = invalid
    m.current = m.people[0]
    m.server = m.current.server
    m.token = "secret"
    m.user = "one"
    m.door = invalid
    m.persist = true
    loadHome()
    refusedWith("home","secret")
    check(m.top.request.kind = "refuser" and instr(1,m.top.request.auth,"Token") = 0 and m.people.count() = 2,"whoever is refused is not gone before it is known who refuses them")
    onReplyOf("refuser",{id:"other",version:"12.4.0",serverName:"Cellar",startupWizardCompleted:true})
    check(m.trouble.message = m.words.error_signed_out and m.trouble.buttons[1].key = "find" and m.people.count() = 2 and askedAgain() = "","another server at the old address signs nobody out")
    loadHome()
    refusedWith("home","secret")
    before = m.turn
    refusedWith("refuser","")
    check(m.turn = before and m.pageName = "error" and m.trouble.message = m.words.error_signed_out and m.trouble.buttons[1].key = "find" and m.people.count() = 2,"nor does something that refuses everything, and it is asked only once")
    onKeyEvent("OK",true)
    check(m.pageName = "loading" and m.top.request.kind = "home","until somebody tries again")
    oneOnHome("films",{id:"film",type:"Movie",name:"Film",userData:{}})
    m.refresh = true
    refreshAfterStop()
    m.again.control = ""
    refusedWith("home","secret")
    onReplyOf("refuser",{id:"other",version:"12.4.0",serverName:"Cellar",startupWizardCompleted:true})
    check(m.pageName = "home" and m.rows.count() = 1 and m.people.count() = 2 and m.again.control = "","a Home that is there already stays")
    for each kind in ["Movie","Person"]
        openTitle("x",false)
        onReplyOf("title",{id:"x",type:kind,name:"X",userData:{}})
        what = m.top.request.kind
        refusedWith(what,"secret")
        onReplyOf("refuser",{id:"other",version:"12.4.0",serverName:"Cellar",startupWizardCompleted:true})
        if kind = "Movie"
            check(m.pageName = "title" and m.item.id = "x" and what <> "title","and so does the page of a film")
        else
            check(m.pageName = "error","while one without anything in it yet says what is wrong")
        end if
        m.trail = []
        m.item = invalid
        m.details = invalid
        m.pageName = "home"
    end for
    m.rows = []
    loadHome()
    refusedWith("home","secret")
    onReplyOf("refuser",{id:"k",version:"12.4.0",serverName:"Attic",startupWizardCompleted:true})
    check(m.top.request.kind = "remember" and m.change.people.count() = 1,"their own one does")
    m.change = invalid
    m.persist = false
    m.current = {server:"http://nas:8096",userId:"one",name:"One",token:"secret"}
    m.token = "secret"
    m.user = "one"
    m.door = invalid
    failHome()
    check(m.trouble.buttons.count() = 2,"nobody can tell a server that has never given its ID")
    m.people = []
end sub

sub failHome()
    m.rows = []
    loadHome()
    lose("home")
    lose("views")
    for i = 0 to 2
        lose("row",i)
    end for
end sub

' The button is the second one.
sub seekAgain()
    m.trouble.index = 1
    onKeyEvent("OK",true)
end sub

sub seekAnswer(id as string, name as string)
    onReplyOf("seek",{id:id,version:"12.4.0",serverName:name,startupWizardCompleted:true})
end sub

sub nearby(id as string, address as string)
    m.top.reply = {kind:"neighbour",turn:0,status:200,index:m.turn,data:{id:id,name:id,address:address}}
    onReply()
end sub

sub looked()
    m.top.reply = {kind:"looked",turn:0,status:200,index:m.turn}
    onReply()
end sub

sub againInLiveChecks()
    openLiveFixture(true)
    m.item = invalid
    m.tv = invalid
    m.libraries = [{live:true,id:"tv",name:"TV"}]
    m.persist = false
    enterLive(2)
    m.top.reply = {kind:"tvAccess",turn:m.turn,status:503,index:0}
    onReply()
    lose("stations")
    tv = m.tv
    check(tv.sorry.quiet.message = m.words.error_server_unreachable and tv.sorry.quiet.action <> invalid,"a guide without channels says why")
    liveKey("down")
    check(tv.focus = "cells" and tv.sorry.quiet.action.caption.color = m.c.onFocus,"Down leads to Try again")
    liveKey("up")
    check(tv.focus = "bar" and tv.sorry.quiet.action.caption.color = m.c.text,"and Up to the bar")
    askedAgain()
    check(tv.lost.count() = 0 and tv.error,"the channels and the rights are asked for again")
    lose("stations")
    check(askedAgain() = "stations","as long as it takes")
    onReplyOf("stations",{items:[{id:"one",name:"One",number:"1"}],totalRecordCount:1})
    check(tv.error = false and tv.channels.count() = 1 and tv.list <> invalid and tv.sorry.quiet.message = "","then the guide is there")
    tv.tab = "programmes"
    showListing()
    view = tv.list
    tv.focus = "cells"
    m.refusal = 503
    for i = 0 to 5
        lose("onShelf",view.serial+i)
    end for
    check(view.failed and askedAgain() = "onShelf" and view.quiet.message = m.words.error_server_unreachable,"rows of programmes ask again")
    liveReply({kind:"onShelf",index:view.serial,status:200,data:cardsFixture(["z"],tv.now+600)},true)
    for i = 1 to 5
        lose("onShelf",view.serial+i)
    end for
    check(view.rows.count() = 1 and view.failed and askedAgain() = "onShelf","also those below the ones that came")
    for i = 1 to 5
        liveReply({kind:"onShelf",index:view.serial+i,status:200,data:{items:[]}},true)
    end for
    check(not view.failed and view.rows.count() = 1 and askedAgain() = "","until all are there")
    tv.tab = "schedule"
    showListing()
    view = tv.list
    lose("plans",view.serial)
    lose("plans",view.serial+1)
    check(view.failed and askedAgain() = "plans" and view.quiet.message = m.words.error_server_unreachable,"what is planned as well")
    liveKey("OK")
    check(tv.list.serial <> view.serial,"Try again does not wait for that")
    channelPage(tv.all[0])
    page = topPage()
    lose("coming",page.serial)
    page.side = false
    check(page.said.message = m.words.error_server_unreachable and askedAgain() = "coming" and not page.side,"the page of a channel")
    lose("coming",page.serial)
    check(not page.side and askedAgain() = "coming","without a move of the highlight")
    popPage()
    rulePage("r","Rule")
    page = topPage()
    lose("rule",page.serial)
    lose("rulePlans",page.serial)
    check(askedAgain() = "rulePlans" and page.waiting = 2,"and that of a series")
    popPage()
    programmePage(programmeCell(showingFixture(tv.now,{})))
    lose("showing",topPage().serial)
    check(topPage().isAway and topPage().gone <> true and askedAgain() = "showing","and that of a programme")
    m.tv = invalid
end sub

sub colourChecks()
    blankSession()
    film = {id:"a",type:"Movie",name:"A",width:3840,height:1600}
    m.pageName = "home"
    m.rows = [{column:0,items:[film]},{column:0,items:[{id:"b",type:"Movie",name:"B",width:1920,height:800}]},{column:0,items:[{id:"c",type:"Movie",name:"C",width:1920,height:800}]}]
    m.facts = factsLine(anyNode(),0,0,1000)
    forgetColours()
    askColours()
    check(m.top.request.kind = "colours" and asked().instr("/Items?ids=a,b&userId=one&fields=MediaStreams&") > 0,"Home asks how the films of two rows are coloured")
    m.top.request = {}
    m.row = 1
    askColours()
    check(asked() = "","one request at a time")
    m.row = 0
    onReplyOf("colours",{a:{videoRangeType:"DOVI"}},m.colours.serial)
    check(m.facts.before.text = "4K     Dolby Vision","and the line under the name says so")
    check(asked() = "","one that the server does not have is not asked for again")
    m.row = 1
    askColours()
    check(asked().instr("ids=c&") > 0,"the next row follows")
    onReplyOf("colours",invalid,m.colours.serial)
    m.top.request = {}
    askColours()
    check(asked().instr("ids=c&") > 0,"what did not come is asked for again with the next move")
    before = m.colours.serial
    forgetColours()
    askColours()
    m.top.request = {}
    onReplyOf("colours",{b:{videoRangeType:"HLG"}},before)
    check(m.colours.known.count() = 0 and m.colours.asked <> invalid,"an answer for the person before changes nothing")
    m.pageName = "title"
    m.facts = invalid
    onReplyOf("colours",{b:{videoRangeType:"HLG"}},m.colours.serial)
    check(m.colours.known.b.videoRangeType = "HLG" and asked() = "","behind another page the colours are only kept")
    blankSession()
end sub

function guideIsOff() as boolean
    return false
end function

function noParent() as dynamic
    return invalid
end function

function guideIsOn() as boolean
    return true
end function

' How much of what is lit goes past after a second.
function passed() as integer
    if m.passing.timer.control <> "start" then return 0
    passLines()
    return m.passing.lines.count()
end function

sub passingChecks()
    blankSession()
    m.info = {isAudioGuideEnabled:guideIsOff}
    m.passing = invalid
    long = "The Extraordinary Voyages of a Lighthouse Keeper"
    row = {shape:"poster",kind:"movies"}
    m.pageName = "library"
    m.smooth = false
    tile = makeTile(anyNode())
    bindTile(tile,{id:"a",type:"Movie",name:long,productionYear:2019},row)
    zoomTile(tile,true)
    check(m.passing = invalid,"on a slow player nothing moves")

    m.smooth = true
    tile = makeTile(anyNode())
    bindTile(tile,{id:"a",type:"Movie",name:long,productionYear:2019},row)
    zoomTile(tile,false)
    zoomTile(tile,true)
    check(m.passing.lines.count() = 0 and m.passing.timer.duration = 1,"a name rests for a second first")
    check(passed() = 1 and tile.name.opacity = 0 and tile.detail.opacity = invalid,"then the one that is too long goes past")
    line = m.passing.lines[0]
    beyond = textWidth(long,m.t.small) - m.s.poster.w
    check(abs(line.animation.duration - beyond / 45 - 1.7) < .1 and line.clip.clippingRect[2] = tile.name.width,"within its place, slowly enough to read along")
    line.animation.state = "running"
    linePassed()
    check(m.passing.lines.count() = 1,"until it is back")
    line.animation.state = "stopped"
    linePassed()
    check(m.passing.lines.count() = 0 and tile.name.opacity = 1,"it goes past once, and has its dots again")
    zoomTile(tile,false)
    zoomTile(tile,true)
    passed()
    zoomTile(tile,false)
    check(m.passing.lines.count() = 0 and tile.name.opacity = 1 and m.passing.timer.control = "stop","nothing goes on once the remote is elsewhere")
    zoomTile(tile,true)
    bindTile(tile,{id:"b",type:"Movie",name:"Low Tide",productionYear:2019},row)
    zoomTile(tile,true)
    check(passed() = 0,"a name that fits stays where it is")
    m.info = {isAudioGuideEnabled:guideIsOn}
    bindTile(tile,{id:"a",type:"Movie",name:long},row)
    zoomTile(tile,true)
    check(passed() = 0,"and so does every name with a screen reader")
    m.info = {isAudioGuideEnabled:guideIsOff}

    other = makeTile(anyNode())
    bindTile(other,{id:"c",type:"Movie",name:long},row)
    zoomTile(other,true)
    zoomTile(tile,false)
    check(passed() = 1,"the card before does not stop the one after it")
    line = m.passing.lines[0]
    bindAgain([{tiles:[other]}])
    bindTile(other,{id:"c",type:"Movie",name:long},row)
    zoomTile(other,true)
    check(m.passing.lines.count() = 1 and m.passing.timer.control = "start","and goes on when its card is looked at again")
    line.animation.state = "stopped"
    linePassed()
    m.passing.timer.control = ""
    bindAgain([{tiles:[other]}])
    bindTile(other,{id:"c",type:"Movie",name:long},row)
    zoomTile(other,true)
    check(m.passing.timer.control = "","once it is past it rests, however often that happens")
    bindTile(other,{id:"d",type:"Movie",name:long + " II"},row)
    zoomTile(other,true)
    check(passed() = 1,"another name there goes past")

    choices = [{name:long + ", " + long + ", " + long,detail:"2019"},{name:"Low Tide",detail:long + ", " + long + ", " + long}]
    m.pageName = "people"
    openMenu("Films",choices)
    check(other.name.opacity = 1,"behind a menu nothing goes past")
    check(passed() = 1 and m.menu.list.slots[0].name.opacity = 0,"in a menu it is the row that is lit")
    paintMenu()
    check(m.passing.lines.count() = 1,"which goes on when it is painted again")
    menuKey("down")
    check(m.passing.lines.count() = 0 and m.menu.list.slots[0].name.opacity = 1,"and stops when the remote moves on")
    check(passed() = 1 and m.menu.list.slots[1].detail.opacity = 0,"what stands below a name goes past as well")
    closeMenu()
    check(m.passing.lines.count() = 0 and m.passing.timer.control = "stop","with the menu it is over")

    openLiveFixture(true)
    m.pageName = "live"
    m.smooth = true
    m.tv.tab = "series"
    liveNow(m.tv)
    showListing()
    rulePage("r","Boats")
    page = topPage()
    page.waiting = 1
    ruleReply(page,{kind:"rule",data:planFixture("r")},true)
    check(m.passing.timer.control = "start","the lit row of a page over live TV waits for its second")
    lone = m.passing.labels.label
    overKey("back")
    check(m.passing.timer.control = "stop","and no longer once the page is gone")
    lone.getParent = noParent
    passLines()
    check(m.passing.lines.count() = 0,"what is on no page any more does not go past")
    for each way in ["hidden","renewed"]
        lightLines({label:lone})
        if way = "hidden" then hideListing() else showListing()
        check(m.passing.timer.control = "stop","nor does anything of a list that is " + way)
    end for
    m.passing = invalid
    m.smooth = false
    blankSession()
end sub

sub guideSettingChecks()
    blankSession()
    openLiveFixture(true)
    m.menu = invalid
    tv = m.tv
    tv.cursor = tv.now
    tv.start = tv.now - tv.now mod 1800
    tv.limit = tv.now + 90000
    shows = {}
    shows.one = [{id:"on",name:"News",channelId:"one",first:tv.start,last:tv.start + 3600,live:true,fresh:true,detail:""}]
    tv.blocks[scheduleKey(0,tv.start)] = {rows:shows}
    showListing()
    tv.focus = "tools"
    tv.tool = 3
    drawListing()
    listingKey("OK")
    check(m.menu.title = m.words.guide_settings and choiceNames(m.menu.choices) = m.words.guide_badge_live + ", " + m.words.guide_badge_new,"the settings of the guide have the order of the client")
    check(m.menu.choices[0].isOn and m.menu.choices[1].isOn and tv.list.rows[0].cells[0].badge.text = m.words.live,"both are on, and Live goes before New")
    listingMenuKey("OK")
    check(m.menu <> invalid and m.menu.index = 0 and not m.menu.choices[0].isOn and not tv.showLive,"a choice switches one off, and the panel stays")
    check(tv.list.rows[0].cells[0].badge.text = m.words.new,"the guide beside it shows that at once")
    listingMenuKey("down")
    listingMenuKey("OK")
    check(m.menu.index = 1 and not tv.showNew and not tv.list.rows[0].cells[0].badge.visible,"the next one can follow")
    listingMenuKey("up")
    listingMenuKey("OK")
    check(tv.showLive and m.menu.choices[0].isOn and tv.list.rows[0].cells[0].badge.text = m.words.live,"and the first one be taken back")
    listingMenuKey("back")
    check(m.menu = invalid and tv.focus = "tools" and tv.tool = 3 and tv.showLive and not tv.showNew,"Back leads to where it was opened")
    m.tv = invalid
    blankSession()
end sub
