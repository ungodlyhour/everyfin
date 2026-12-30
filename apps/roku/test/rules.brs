sub check(value as boolean, description as string)
    if not value
        print "FAIL "; description
        m.failed++
    end if
    m.total++
end sub

sub main()
    m.total = 0
    m.failed = 0
    for each test in parseJson(readAsciiFile("pkg:/conformance/address_candidates.json"))
        check(addressCandidates(test.input).join("|") = test.expected.join("|"), "addresses for " + test.input)
    end for
    film = {Id: "f", Name: "Film", Type: "Movie", UserData: {PlaybackPositionTicks: 56000000000&}}
    episode = {Id: "e", Name: "First", SeriesName: "Series", Type: "Episode"}
    answer = parseJson(readAsciiFile("pkg:/plugin/examples/home/rows.json"))
    rows = homeRows(answer.rows, {latest_in: "New in {library}", continue_watching: "Continue watching"})
    check(rows.count() = 2 and rows[0].items[0].name = "Island", "the plugin supplies both rows")
    check(homeRows(answer.rows, {}).count() = 0, "an unknown kind stays out")
    check(not playable({Id: 123, Type: "Movie", Name: "Film"}), "a malformed card cannot open a URL")
    for each example in parseJson(readAsciiFile("pkg:/plugin/examples/home/order.json"))
        supplied = []
        names = {}
        for each kind in example.rows
            supplied.push({kind:kind, items:[film]})
            names[kind] = kind
        end for
        displayed = []
        for each row in homeRows(supplied, names)
            displayed.push(row.kind)
        end for
        check(displayed.join(",") = example.rows.join(","), "follow the server's order")
    end for
    check(quality({width:1280,height:536}, "SD") = "720p", "wide films keep their resolution")
    check(hasRoom("4800X") and not hasRoom("3840X") and not hasRoom("0000"), "only known larger players use transitions")
    many = []
    for i = 1 to 24
        many.push(film)
    end for
    check(homeRows([{kind: "films", items: many}], {films: "Films"})[0].items.count() = 20, "long lists stop after twenty")
    lists = [{kind: "empty", items: [{}]}, {kind: "one", items: [film, episode]}, {kind: "two", items: [episode]}]
    rows = homeRows(lists, {one: "one", two: "two", empty: "empty"})
    check(rows.count() = 2 and rows[0].title = "one", "empty rows disappear")
    check(titleOf(episode) = "Series   /   First", "the episode says which series")
    row = moveFocus(rows, 0, "right")
    row = moveFocus(rows, row, "right")
    row = moveFocus(rows, row, "down")
    check(rows[row].column = 0, "the next row starts at its first title")
    row = moveFocus(rows, row, "up")
    check(rows[row].column = 1, "the highlight returns to the same title")
    check(playAt(film, true) = 0 and playAt(film, false) = 56000000000&, "play from the start or carry on")
    check(playAt(episode, false) = 0, "nothing to resume")
    check(watchedFraction(film) = 0, "no progress bar without a running time")
    film.runTimeTicks = 112000000000&
    check(watchedFraction(film) = 0.5, "the progress bar shows half of a long film")
    film.runTimeTicks = 56000000000&
    check(resumeAt(film) = 0, "a finished film starts over")
    facts = {video: {h264: true, hevc: false}, audio: {aac: 2, ac3: 0}, main10: false, uhd: false}
    profile = deviceProfile(facts)
    direct = profile.directPlayProfiles[0]
    check(direct.videoCodec = "h264" and direct.audioCodec = "aac", "HD TV without Dolby or HEVC")
    facts.video.hevc = true
    facts.uhd = true
    facts.hdr10 = true
    facts.hlg = false
    facts.main10 = true
    facts.audio.ac3 = 6
    profile = deviceProfile(facts)
    checks = profile.codecProfiles.peek().conditions
    check(checks[0].value = "3840" and checks[3].value = "SDR|HDR10", "4K with HDR10 only")
    check(profile.directPlayProfiles[0].audioCodec.instr("ac3") >= 0, "surround sound available")
    facts.uhd = false
    profile = playbackRequest(facts, "one", 56000000000&).deviceProfile
    checks = profile.codecProfiles.peek().conditions
    check(checks[0].value = "1920" and checks[3].value = "SDR", "the screen limits the decoder")
    facts.audio = {aac: 0}
    check(deviceProfile(facts).directPlayProfiles[0].container = "none", "no audio answer never means all files")
    source = {id: "s", container: "mkv", supportsDirectPlay: true}
    source.mediaStreams = [{type: "Subtitle", index: 1, isTextSubtitleStream: true}, {type: "Subtitle", index: 2}]
    answer = {mediaSources: [source], playSessionId: "session"}
    plan = streamPlan(answer, "https://example.org/base", "f")
    check(plan.method = "DirectPlay" and plan.format = "mkv", "original file")
    check(plan.tracks.count() = 1 and plan.tracks[0].trackName = "https://example.org/base/Videos/f/s/Subtitles/1/0/Stream.srt", "text tracks only")
    source.supportsDirectPlay = false
    check(streamPlan(answer, "", "f") = invalid, "no stream")
    source.transcodingUrl = "https://elsewhere.example.org"
    check(streamPlan(answer, "", "f") = invalid, "keep the sign-in on the same server")
    source.transcodingUrl = "/Videos/f/master.m3u8?VideoCodec=h264"
    source.supportsDirectStream = true
    plan = streamPlan(answer, "https://example.org/base", "f")
    check(plan.method = "DirectStream" and plan.url = "https://example.org/base" + source.transcodingUrl, "repackaged")
    source.supportsDirectStream = false
    plan = streamPlan(answer, "", "f")
    check(plan.method = "Transcode" and plan.format = "hls", "converted")
    progress = progressBody(plan, "f", 5555.5, true)
    check(progress.positionTicks = 55555000000& and progress.isPaused and progress.playSessionId = "session", "paused after more than an hour")
    source.transcodingUrl = "/Videos/f/master.m3u8?ApiKey=test&VideoCodec=h264&api_key=test&DeviceId=a%26b&ACCESS_TOKEN=test"
    check(streamPlan(answer, "", "f").url = "/Videos/f/master.m3u8?VideoCodec=h264&DeviceId=a%26b", "server credentials stay out of HLS addresses")
    facts.video.hevc = false
    check(playbackRequest(facts, "one", 0).maxStreamingBitrate = 10000000, "HD AVC stays within ten megabits")
    facts.video.hevc = true
    facts.uhd = true
    check(playbackRequest(facts, "one", 0).maxStreamingBitrate = 40000000, "higher rate originals need HEVC")
    converted = playbackRequest(facts, "one", 0, "cut", true)
    check(converted.maxStreamingBitrate = 10000000 and converted.deviceProfile.maxStreamingBitrate = 10000000 and converted.mediaSourceId = "cut", "an AVC conversion on a 4K player keeps its own lower limit and cut")
    for each limit in deviceProfile(facts).codecProfiles
        if limit.type = "Video"
            rate = limit.conditions.peek()
            expected = "10000000"
            if limit.codec = "hevc" then expected = "40000000"
            check(rate.property = "VideoBitrate" and rate.value = expected, "codec ceiling for " + limit.codec)
        end if
    end for
    film.userData.lastPlayedDate = "2026-01-01"
    another = {id:"other", runTimeTicks:98000000000&, userData:{lastPlayedDate:"2026-01-02", playbackPositionTicks:42000000000&}}
    chooseVersion(film, another)
    check(resumeAt(film) = 42000000000& and film.runTimeTicks = 98000000000&, "the latest cut has its own position and length")
    check(playbackRequest(facts, "one", resumeAt(film), film.sourceId).mediaSourceId = "other", "ask for the cut that owns the position")
    check(streamPlan(answer, "", "f", "other") = invalid, "never seek in the wrong cut")
    check(canForget("signed", invalid, []) and not canForget("", invalid, []), "leave an empty or unreachable saved Home")
    check(keepPaused("Transcode", "paused") and not keepPaused("DirectPlay", "paused") and not keepPaused("Transcode", "stopped"), "only paused conversions need the timer")
    check(not acceptsTrialReply("done") and not acceptsTrialReply("sent") and acceptsTrialReply("film"), "the deadline closes pending playback requests")
    q = []
    for each path in ["", "/Progress", "/Progress", "/Stopped"]
        queueReport(q, {path:path})
    end for
    check(q.count() = 2 and q[0].path = "" and q[1].path = "/Stopped", "only start and the final stop survive a slow connection")
    check(streamPath("/m?api-key=s&&A=b&X-MediaBrowser-Token=t") = "/m?A=b", "alternate header names are not part of the address")
    check(streamPlan(answer, "", "f", "S") <> invalid, "a media source remains the same across differently written IDs")
    words = {runtime_hours:"{hours}h {minutes}m", runtime_minutes:"{minutes}m", runtime_whole_hours:"{hours}h"}
    check(durationText(36000000000&, words) = "1h" and durationText(36600000000&, words) = "1h 1m", "whole hours leave out the minutes")
    people = rememberPerson([], {server:"a", userId:"one", name:"A"})
    people = rememberPerson(people, {server:"b", userId:"one", name:"B"})
    people = rememberPerson(people, {server:"a", userId:"one", name:"C"})
    check(people.count() = 2 and people[0].name = "C" and people[1].name = "B", "refreshing one sign-in leaves the other server alone")
    m.boot = {elapsed:90001}
    m.clock = CreateObject("roTimespan")
    m.report = {firstPageMs:10, errors:[]}
    m.stage = "film"
    m.poll = {control:"start"}
    m.tick = {}
    m.after = {}
    m.top = {}
    m.turn = 9
    m.trial = {post:"local"}
    m.sending = false
    trialTick()
    check(m.turn = 10 and m.poll.control = "stop" and m.top.request.kind = "report" and m.stage = "sent", "timeout invalidates outstanding calls before sending the report")
    check(rowOffset(4, 2, 280, 1168) = 0 and rowOffset(10, 2, 280, 1168) = 560, "a long row brings the selection to the left margin")
    check(rowOffset(10, 9, 280, 1168) = 1632, "the last card stops at the right margin")
    check(homeDestination(-1, 4, "back") = "bar" and homeDestination(1, 4, "back") = "exit", "Back from a lower row visits the TV bar before leaving")
    check(homeDestination(-1, 0, "up") = "bar" and homeDestination(-1, 1, "up") = "row", "only Up from the top leads straight to the bar")
    check(homeDestination(1, 3, "down") = "top", "Down on Home opens its top row")
    delivery = {reports:[], sending:true}
    report = {path:"/Progress",url:"/Sessions/Playing/Progress",body:{positionTicks:1},kind:"progress"}
    rememberPlayback(delivery, report)
    rememberPlayback(delivery, {kind:"snapshot",path:"/Stopped",url:"/Sessions/Playing/Stopped",body:{positionTicks:2}})
    closePlayback(delivery)
    closePlayback(delivery)
    check(delivery.reports.count() = 1 and delivery.reports[0].path = "/Stopped" and delivery.reports[0].body.positionTicks = 2, "leaving behind a slow progress call sends the last position once")
    check(not mayLeave(delivery, 150) and mayLeave(delivery, 2200), "exit allows time for the stop and has a deadline")
    delivery.reports = []
    delivery.sending = false
    rememberPlayback(delivery, {path:"",url:"/Sessions/Playing",body:{positionTicks:3},kind:"progress"})
    closePlayback(delivery)
    check(delivery.reports.count() = 2 and delivery.reports[1].url = "/Sessions/Playing/Stopped", "leaving just after play still stops the session")
    check(firstPicture(0, 164, 20, 10) = 0 and firstPicture(328, 164, 20, 10) = 1, "a sideways move keeps the previous poster in reach")
    check(firstPicture(1470, 164, 16, 10) = 6, "at the end only the last pool of cards is needed")
    detailsChecks()
    seriesChecks()
    playerChecks()
    choicesChecks()
    libraryChecks()
    print m.total; " checks,"; m.failed; " failures"
end sub

sub detailsChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    item = {id:"film", type:"Movie", name:"A", userData:{playbackPositionTicks:200000000}, genres:["A","B","C","D"], people:[{type:"Director", name:"D"}]}
    check(clockLabel(20) = "0:20" and clockLabel(3661) = "1:01:01", "running times show the seconds")
    check(creditsLine(item, words) = "A, B, C   ·   Directed by D", "the credit line ends with the director")
    check(titleActions(item, words)[0].label = "Resume from 0:20" and titleActions(item, words)[1].key = "restart", "a film with a position offers both starts")
    item.userData = {played:true}
    check(titleActions(item, words)[0].label = "Play" and titleActions(item, words)[1].key = "watched", "a watched film has only one play button")
    item.mediaSources = [{id:"short",container:"mkv"},{id:"long",container:"mp4",bitrate:485033,mediaStreams:[{type:"Video", codec:"h264",width:1280,height:536},{type:"Audio",codec:"aac",channels:2}]}]
    item.sourceId = "long"
    check(fileBadges(item, words).join("|") = "720p|H.264|AAC Stereo|MP4 · 485 kbps", "badges describe the cut that will play")
    item.genreItems = [{name:"A",id:"a"},{name:"B",id:"b"}]
    item.studios = [{name:"C",id:"c"}]
    groups = sharedQueries(item)
    check(groups.count() = 3 and groups[2].query = "studioIds=c", "studios come after genres")
    x = {id:"x",type:"Movie",name:"X",imageTags:{thumb:"a"}}
    y = {id:"y",type:"Movie",name:"Y",imageTags:{thumb:"b"}}
    groups[0].answer = {items:[item,x,y],totalRecordCount:10}
    groups[1].answer = groups[0].answer
    groups[2].answer = {items:[item]}
    found = sharedCards(groups, item.id, words)
    check(found.count() = 2 and found[0].example.id = "x" and found[1].example.id = "y", "omit empty lists and pick different pictures for Find more")
    check(found[0].caption = "Genre · 10 titles", "the card gives the number of titles on the server")
    check(markRequest(item, "watched").method = "DELETE" and markRequest(item, "watched").path = "/UserPlayedItems/long", "change watched on the selected version")
    check(markRequest(item, "favorite").path = "/UserFavoriteItems/film", "favourite belongs to the whole film")
    page = {section:0, action:0, rows:[{items:[x,y],column:0}]}
    moveInTitle(page, "right", 2, true)
    moveInTitle(page, "right", 2, true)
    moveInTitle(page, "down", 2, true)
    moveInTitle(page, "right", 2, true)
    moveInTitle(page, "down", 2, true)
    check(page.section = 1 and page.rows[0].column = 1, "the last row keeps the selected card on Down")
    moveInTitle(page, "up", 2, true)
    check(page.section = 0 and page.action = 1, "Up restores the last button")
    moveInTitle(page, "up", 2, false)
    check(page.section = 0, "without a description the buttons are the top")
    moveInTitle(page, "up", 2, true)
    check(page.section = -1, "Up from the buttons reaches the description")
    dto = parseJson("{""Id"":""film"",""RunTimeTicks"":800000000,""UserData"":{""Played"":false,""IsFavorite"":true,""PlaybackPositionTicks"":200000000}}")
    film = editableTitle(dto)
    applyMark(film, markRequest(film, "favorite"))
    applyMark(film, markRequest(film, "watched"))
    check(markRequest(film,"favorite").method = "POST", "removing a favourite offers to add it again")
    check(markRequest(film,"watched").method = "DELETE" and resumeAt(film) = 0, "marking a Jellyfin film watched clears Resume and can be undone")
    dto.name = "Example"
    dto.type = "Movie"
    rows = [{items:[dto]}]
    updateCards(rows, film)
    check(rows[0].items[0].userData.played and resumeAt(rows[0].items[0]) = 0, "returning shows the change on the same card")
    check(aboutLines(item, words).join("|") = "Directed by|D|Genres|A, B, C, D|Studios|C", "About the title includes every genre and studio")
    check(aboutLines({}, words).count() = 0, "there is no empty description to open")
    check(titleActions(dto, words).peek().key <> "more", "there is no More button for a title with no further information")
    item.tags = ["Art & craft"]
    groups = sharedQueries(item)
    check(groups.peek().tag = "Art & craft", "the complete tag reaches the URL encoder")
    check(castCards([{id:"a", name:"A", type:"Director"}, {id:"b", name:"B", role:"Bear"}], words)[1].caption = "Bear", "an actor has the name of the part")
    icons = clientLook().icons
    for each action in titleActions(item, words)
        check(icons[action.icon] <> invalid, "a picture for the " + action.key + " action")
    end for
    for each group in groups
        check(icons[group.kind] <> invalid, "a picture for " + group.kind)
    end for
    check(sharedQueries({type:"Episode", genres:["Animals"]}).count() = 0, "episodes have no Find more row")
    check(filmFacts({runTimeTicks:480000000, productionYear:2019}, words, "11:23") = "2019     1m     Ends at 11:23", "the heading says when the film ends")
    check(sectionOffset([276,327,255], 2, clientLook().sizes) = 670, "More like this leaves the last caption in sight")
end sub

sub seriesChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    show = {id:"one", type:"Series", name:"A", childCount:1, productionYear:2013}
    seasons = [{id:"extra", indexNumber:0},{id:"first", indexNumber:1},{id:"second", indexNumber:2}]
    first = {id:"a", type:"Episode", seriesId:"one", seasonId:"first", parentIndexNumber:1, indexNumber:1, name:"A", userData:{played:true}}
    second = {id:"b", type:"Episode", seriesId:"one", parentIndexNumber:1, indexNumber:2, name:"B"}
    check(homeTitle(first,"latest_in",false) = "one" and homeTitle(first,"next_up",false) = "a", "a grouped series opens the series and Next up opens the episode")
    check(homeTitle(first,"latest_in",true) = "a", "Play on a grouped card starts the episode")
    check(seasonIndex(seasons, invalid) = 1 and seasonIndex(seasons, second) = 1, "without a season ID look for its number and start before specials")
    check(seasonIndex(seasons, {seasonId:"second"}) = 2, "the next episode chooses its season")
    check(episodeIndex([first,second], second) = 1 and episodeIndex([first,second],invalid,true) = 1, "the episode row starts at the next episode")
    check(episodeIndex([first], invalid,true) = 0, "after the last episode the season opens on the first")
    check(titleActions(show,words,second)[0].label = "Play S1 E2" and titleActions(show,words,second)[1].icon = "shuffle", "the series says where Play starts")
    second.userData = {playbackPositionTicks:100000000}
    check(titleActions(show,words,second)[0].label = "Resume S1 E2" and titleActions(show,words,second)[1].key = "restart", "an unfinished episode has both starts")
    check(filmFacts(show,words,"") = "2013     1 season", "series facts have a season count instead of an end time")
    check(titleActions(show,words)[0].key = "watched", "a series without episodes offers no play button")
    page = {episodes:titleRow("episodes_in_season","Episodes","wide",[first,second])}
    advanceSeries(page, first, true)
    check(page.target.id = "b" and page.episodes.column = 1, "finishing moves the button and highlight together")
    advanceSeries(page, first, false)
    check(page.target.id = "a" and page.episodes.column = 0, "leaving halfway offers the same episode")
    check(shufflePath("one","person").endsWith("sortBy=Random&limit=100"), "Shuffle asks for a random series order")
    check(shufflePath("one","person","two").endsWith("seasonId=two&sortBy=Random&limit=300"), "a shuffled season stays in that season")
    check(releaseDate("2016-01-30T00:00:00Z",words) = "30 January 2016" and releaseDate("2016",words) = "2016", "the date is readable even with only a year")
    check(episodesOf({items:[first,{id:"m",name:"Later",type:"Episode",isMissing:true},show]}, "one").count() = 1, "a missing episode cannot start playback")
end sub

sub playerChecks()
    line = seekLine(7200, true, [{StartPositionTicks:1300000000#}])
    moveMark(line, 60, 1, 0)
    releaseMark(line, 1, 90)
    check(line.place = 90 and not jumpReady(line, 399) and jumpReady(line, 400), "one forward tap waits less for a file")
    moveMark(line, 62, -1, 400)
    check(line.place = 80 and not jumpReady(line, 2399) and jumpReady(line, 2400), "another tap goes from the mark, a missing key-up expires")
    line = seekLine(7200, false, [])
    moveMark(line, 60, 1, 0)
    moveMark(line, 60, 1, 200)
    moveMark(line, 60, 1, 600)
    check(abs(runAt(line, 600).speed - 60) < .01 and runAt(line, 600).pace = 1, "a held arrow doubles speed every 400 ms")
    line.edges = [106]
    releaseMark(line, 1, 850)
    check(line.place = 106 and not jumpReady(line, 2349) and jumpReady(line, 2350), "release goes back a quarter second and finds the chapter")
    moveMark(line, 62, -1, 1200)
    check(line.place = 101, "the first turn after a slow run moves five seconds")
    moveMark(line, 62, 1, 1210)
    check(line.place = 103, "another turn moves two seconds")
    line = seekLine(47, false, [])
    moveMark(line, 20, 1, 100)
    releaseMark(line, 1, 120)
    check(line.place = 45 and jumpReady(line,800) and not jumpReady(line,799), "a converted video waits longer and stops short of the end")
    moveMark(line, 20, -1, 900)
    moveMark(line, 20, -1, 1300)
    check(runAt(line,1700).speed < 10 and not jumpReady(line,1800) and line.place = 35, "a short video never races, a lost release stops at the last repeat")
    moveMark(line, 20, -1, 2000)
    moveMark(line, 20, -1, 2400)
    moveMark(line, 20, -1, 2800)
    check(jumpReady(line,3300) = false and line.place < 22 and line.place > 20, "loss of repeats ends a run where the last one came")
    info = {Width:320,Height:180,TileWidth:4,TileHeight:3,ThumbnailCount:17,Interval:5000}
    layout = previewLayout({Trickplay:{"real": {"320":info}}}, "real", 256)
    tile = previewTile(layout, 85)
    check(tile.sheet = 1 and tile.x = 0 and tile.y = 1, "the last preview is inside a partly filled sheet")
    check(previewLayout({Trickplay:{"real": {"320":info}}}, "other", 256) = invalid, "another cut has different previews")
    info.interval = 0
    check(previewLayout({Trickplay:{"real": {"320":info}}}, "real", 256) = invalid, "broken preview data leaves just the time")
end sub

sub choicesChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    audio = trackChoices([{Track:"0", Language:"eng"}, {Track:"1", Description:"Commentary"}], true, words)
    subs = trackChoices([{TrackName:"captions", Description:"English"}, {}], false, words)
    check(audio[0].name = "eng" and audio[1].name = "Commentary" and audio[1].track = "1", "the audio panel selects the player's track identifier")
    check(subs.count() = 2 and subs[0].track = "" and subs[1].name = "English", "subtitles can be switched off and broken entries are left out")
    a = {type:"Episode",id:"a",userData:{}}
    b = {type:"Episode",id:"b",userData:{}}
    page = {episodes:{items:[a,b]}}
    check(playNext(page,a,invalid).id = "b" and playNext(page,b,invalid) = invalid, "the last episode has no next button")
    check(playNext(page,b,[a]).id = "a" and playNext(page,a,[]) = invalid, "Shuffle keeps its order to the end")
    choices = playerActions(a, subs, audio, words, b)
    check(choices[0].key = "subtitles" and choices[1].key = "audio" and choices[3].key = "next", "only available controls on the TV")
    choices = playerActions(b, [], [audio[0]], words, invalid)
    check(choices.count() = 1 and choices[0].key = "favorite", "one sound track and no text need no panels")
    line = seekLine(1000, true, [])
    addSegments(line, {Items:[{Type:"Intro", StartTicks:10000000, EndTicks:90000000},{Type:"Intro"}]})
    check(line.edges.count() = 2 and line.intro.last = 9, "Skip intro and the mark share the boundaries")
end sub

sub libraryChecks()
    places = videoLibraries({Items:[{id:"c",name:"Other",collectionType:"music"},{id:"b",name:"Shows",collectionType:"TvShows"},{id:"a",name:"Films",collectionType:"movies"}]})
    check(places.count() = 2 and places[0].series and places[1].id = "a", "only film and series libraries, in the person's order")
    grid = libraryList(places[1],7)
    grid.total = 5000
    grid.index = 4997
    check(nextCard(grid,"down") = 4999 and nextCard(grid,"right") = 4997, "the last column leads down to the last card of a short row")
    grid.index = 0
    check(nextCard(grid,"channelup") = 0 and nextCard(grid,"channeldown") = 14, "the page keys move two rows")
    for i = 0 to 4999 step 7
        grid.index = i
        for each start in pageWindow(grid)
            grid.pages[pageKey(grid,start)] = {items:[{id:start}]}
        end for
        if grid.pages.count() > 3 then exit for
    end for
    check(grid.index = 4998 and grid.pages.count() = 2 and gridCard(grid,4998).id = 4998, "five thousand films keep at most three pages")
    grid.section = 1
    grid.filter = "IsUnplayed"
    path = listPath(grid,"one",4998)
    check(instr(1,path,"startIndex=4998&limit=21") > 0 and instr(1,path,"isFavorite=true&filters=IsUnplayed") > 0, "a page is sorted and filtered on the server")
    check(letterPlace(grid, 938, 12) = 938 and letterPlace(grid,5000,0) = 4999, "a letter jumps by count even when the letter is absent")
    grid.descending = true
    check(letterPlace(grid,938,12) = 4050 and instr(1,listPath(grid,"one",0,"nameLessThan=H"),"limit=1&enableImages=false&nameLessThan=H") > 0, "letters run backwards too without fetching earlier pages")
end sub
