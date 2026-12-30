' Use the actual event handlers with a mailbox in place of a screen.
sub main()
    m.failed = 0
    m.total = 0
    m.turn = 1
    m.server = "server"
    m.token = "test"
    m.user = "one"
    m.boot = {device:"test",version:"1"}
    m.top = {}
    m.words = {people_save_failed:"save", page_failed:"failed", error_signed_out:"expired"}
    m.shelves = []
    m.trail = []
    m.launched = true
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
    liveReport(false)
    check(m.top.request.body.itemId = "file" and m.top.request.body.liveStreamId = invalid,"progress belongs to the recording alone")
    m.tv = invalid
end sub

sub liveExitChecks()
    m.page = {removeChild:removeSound}
    m.look = {durations:{controlsTimeout:1000}}
    m.top = {setFocus:ignoreFocus,request:{}}
    node = {state:"stopped",isSameNode:sameNode,unobserveField:ignoreField}
    p = {video:node,played:true,ticket:77,attempt:0,changed:0,pending:false,bar:{root:{}}}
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
    tv.side = {rows:[]}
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
    m.playItem = m.item
    ask("stream", "/Items/film/PlaybackInfo", {StartTimeTicks:0,MediaSourceId:"other"})
    answer("stream", 503)
    turn = m.turn
    onKeyEvent("OK", true)
    check(m.top.request.kind = "stream" and m.top.request.body.startTimeTicks = 0 and m.top.request.body.mediaSourceId = "other" and m.turn > turn, "a stream retry keeps the cut and Play from the start")
    answer("stream", 503)
    onKeyEvent("back", true)
    check(m.pageName = "title" and m.retry = invalid, "Back from failed playback keeps the film")
end sub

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
    check(m.pageName = "loading" and m.top.request.kind = "views", "an empty Home waits for the list of libraries on older servers")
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
    known = [parseJson("{""server"":""here"",""userid"":""a"",""serverid"":""one"",""servername"":""Home"",""musicrate"":""128000""}")]
    again = identityFor(known,{server:"here",userId:"a"})
    check(again.serverId = "one" and again.serverName = "Home" and again.musicRate = "128000","signing in again keeps what is known about the server")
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

sub waiting()
    m.pageName = "loading"
end sub

sub trouble(message as string)
    m.pageName = "error"
end sub

sub drawHome(initial = false as boolean)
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

sub showTitle()
    m.pageName = "title"
end sub

sub registryChecks()
    registry = {saved:"", legacy:true, writable:false, commits:false}
    registry.read = function(key)
        if key = "people" then return m.saved
        if m.legacy then return "old"
        return ""
    end function
    registry.write = function(key, value)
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
        return true
    end function
    check(not storePeople(registry, []) and registry.legacy, "a full registry keeps the original account")
    registry.writable = true
    check(not storePeople(registry, []) and registry.legacy and registry.saved = "", "a failed flush leaves the legacy account readable")
    registry.saved = "previous"
    check(not storePeople(registry, []) and registry.saved = "previous", "a failed flush restores the last list")
    registry.commits = true
    check(storePeople(registry, []) and not registry.legacy and registry.saved = "[]", "the new list takes over only once stored")
end sub

function keyTime() as integer
    return m.now
end function

sub controlChecks()
    m.pageName = "video"
    m.icons = {play:1,pause:2}
    m.video = {}
    line = seekLine(100, true, [])
    watch = {now:100,totalMilliseconds:keyTime}
    bar = {watch:watch,line:line,root:{visible:true},sign:{},tick:{},timeout:{},index:-1,paused:true}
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
    m.plan = {source:"episode"}
    m.scale = 1
    m.s = {playerPreview:250}
    m.playItem = {id:"episode",type:"Episode"}
    info = {Width:320,Height:180,TileWidth:4,TileHeight:3,ThumbnailCount:17,Interval:5000}
    playerReply("timeline",true,{Id:"episode",Chapters:[{StartPositionTicks:90000000}],Trickplay:{episode:{"320":info}}})
    check(bar.sheet <> invalid and bar.line.edges.count() = 1, "a play from the season gains preview pictures and chapters after the stream starts")
    selectTrack({audio:true,track:"2"})
    selectTrack({audio:false,track:"captions"})
    check(m.video.audioTrack = "2" and m.video.subtitleTrack = "captions" and m.video.globalCaptionMode = "On", "the player receives the selected tracks")
    selectTrack({audio:false,track:""})
    check(m.video.globalCaptionMode = "Off", "Off turns the captions off")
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
    check(moveDigit(6,"down") = 10 and moveDigit(10,"left") = 10 and moveDigit(10,"right") = 11, "the cursor skips the empty key below seven")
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
    m.door = {username:"Viewer",proof:false}
    m.server = "one"
    m.token = ""
    submitLogin("temporary")
    check(m.door.proof and m.top.request.body = invalid and m.top.request.kind = invalid, "the sign-in request leaves no password in the scene while waiting for the server")
    answer("signIn",200,{user:{name:"Viewer",id:"a"},accessToken:"new"})
    check(m.change.account.pin = person.pin and m.change.account.token = "new", "a password sign-in refreshes the session and keeps the PIN")
    m.change = invalid
    m.door = {username:"Viewer",proof:true}
    submitLogin("")
    check(not m.door.proof, "a blank password cannot stand in for a PIN")
    m.secret = invalid
    m.door = {username:"Viewer",code:""}
    submitLogin("temporary")
    m.turn++
    m.top.reply = {kind:"signIn",turn:m.turn-1,status:401}
    onReply()
    check(m.top.request.body = invalid, "cancelling a sign-in with Quick Connect off leaves no password for a late failure")
    m.secret = "sample"
    old = m.turn
    m.turn++
    m.top.reply = {kind:"poll",turn:old,status:200,data:{authenticated:true}}
    onReply()
    check(m.secret = "sample", "a late Quick Connect reply cannot replace a password sign-in")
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
    enterResults()
    check(m.turn > before and f.focus = "keys" and f.choices.count() = 0,"retry leaves the word strip and ignores answers from the failed search")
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
        following = playNext(m.details,first,invalid)
        check(m.autoPlay and following <> invalid and following.id = "b", "Play from " + kind + " keeps the next episode while opening the stream")
    end for
    m.trail = []
    m.item = {id:"film",type:"Movie",name:"Film"}
    returnToTitle()
    check(m.details = invalid, "a directly played title cannot reuse a temporary episode row as its page")
end sub

sub filteredLibraryChecks()
    m.find = invalid
    m.rows = []
    for each origin in ["mark","videoMark","songMark","stationMark"]
        m.grid = libraryList({},7)
        m.grid.heart = true
        ask(origin,"/item",invalid,0,markRequest({id:"a"},"favorite"))
        check(pageWindow(m.grid).count() = 0 and librarySettled(m.grid,origin,m.turn),"the heart waits for the "+origin+" change after Back")
    end for
    for each kind in ["favorite","watched","playback"]
        g = libraryList({id:"films",series:false},1)
        m.grid = g
        g.filter = "IsUnplayed"
        if kind = "favorite"
            g.filter = ""
            g.section = 1
        end if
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

function picture(parent as object,x as float,y as float,w as float,h as float,path as string) as object
    return {}
end function

function panel(parent as object,x as float,y as float,w as float,h as float) as object
    return {}
end function

function label(parent as object,words as string,x as float,y as float,w as float,style as object) as object
    return {}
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
    m.page = {}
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
    m.page = {removeChild:removeSound}
    m.user = "a"
    m.sync = {serial:77}
    for each value in ["smalllibrarytiles","librarybuttons","activerecordings","future","none"]
        m.top = {}
        m.options = {page:"rows",failed:false,sections:{id:"display",customPrefs:{homesection0:value}}}
        row = settingsRows(m.options,{},[],m.words)[0]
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
    m.options = {page:"home",configuration:{hidePlayedInLatest:true,subtitleMode:"Smart"}}
    saveOption({key:"latest"},"off")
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
    saveOption({key:"subtitleMode"},"None")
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
    saveOption({key:"x",hidden:false},"")
    d.documents.push(parseJson(formatJson(m.top.request)))
    get = nextDocument(d)
    deliver(m.top,d,get,200,configurationFixture())
    check(nextDocument(d) = invalid and m.top.reply.status = 200,"another device has already hidden the same library so it stays hidden")
    saveOption({key:"y",hidden:false},"")
    d.documents.push(parseJson(formatJson(m.top.request)))
    get = nextDocument(d)
    deliver(invalid,d,get,200,configurationFixture())
    posted = nextDocument(d)
    check(libraryHidden(posted.body,"x") and libraryHidden(posted.body,"y"),"hiding another library keeps the latest exclusions even after leaving")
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
    m.options = {page:"rows",sections:{id:"display",customPrefs:{homesection0:"old"}}}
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
