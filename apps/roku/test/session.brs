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
    deliveryChecks()
    programmeChecks()
    peopleChecks()
    registryChecks()
    controlChecks()
    identityChecks()
    print m.total; " checks,"; m.failed; " failures"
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
    fresh = identityFor([person],{userId:"a",server:"other",serverId:"stable"})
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
    check(m.door.proof and m.top.request.body.Pw = "temporary" and instr(1,m.top.request.url,"temporary") = 0, "only the body carries the typed password")
    answer("signIn",200,{user:{name:"Viewer",id:"a"},accessToken:"new"})
    check(m.change.account.pin = person.pin and m.change.account.token = "new", "a password sign-in refreshes the session and keeps the PIN")
    m.change = invalid
    m.door = {username:"Viewer",proof:true}
    submitLogin("")
    check(not m.door.proof, "a blank password cannot stand in for a PIN")
    m.secret = "sample"
    old = m.turn
    m.turn++
    m.top.reply = {kind:"poll",turn:old,status:200,data:{authenticated:true}}
    onReply()
    check(m.secret = "sample", "a late Quick Connect reply cannot replace a password sign-in")
end sub
