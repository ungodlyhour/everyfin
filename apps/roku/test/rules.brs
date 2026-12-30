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
    settingsChecks()
    answerChecks()
    guideChecks()
    tunerChecks()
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
    source.defaultSubtitleStreamIndex = 1
    check(streamPlan(answer,"base","f").subtitle = "base/Videos/f/s/Subtitles/1/0/Stream.srt","Jellyfin's preferred text track reaches the player")
    source.defaultSubtitleStreamIndex = 2
    check(streamPlan(answer,"base","f").subtitle = invalid,"an unsupported default track does not select the first text track")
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
    searchChecks()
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
    audio = trackChoices([{Track:"0", Language:"eng",Name:"Original"}, {Track:"1", Language:"eng",Name:"Commentary"}], true, words)
    duplicate = trackChoices([{Track:"0",Language:"eng"},{Track:"1",Language:"eng"},{Track:"2"}],true,words)
    check(duplicate[0].name <> duplicate[1].name and duplicate[2].name <> "", "tracks with identical or absent language labels have distinct choices")
    subs = trackChoices([{TrackName:"captions", Description:"English"}, {}], false, words)
    check(audio[0].name = "Original" and audio[1].name = "Commentary" and audio[1].track = "1", "the audio panel selects the player's track identifier")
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
            grid.pages[pageKey(grid,start)] = {items:[{id:start.toStr(),name:"Title",type:"Movie"}]}
        end for
        if grid.pages.count() > 3 then exit for
    end for
    check(grid.index = 4998 and grid.pages.count() = 2 and gridCard(grid,4998).id = "4998", "five thousand films keep at most three pages")
    grid.section = 1
    grid.filter = "IsUnplayed"
    path = listPath(grid,"one",4998)
    check(instr(1,path,"collapseBoxSetItems=false") > 0 and instr(1,listPath(grid,"one",0,"nameLessThan=C"),"collapseBoxSetItems=false") > 0, "collections expand for both posters and letter counts")
    grid.pages["0"] = {items:[{id:"bad",type:"Movie"},{name:"Missing ID",type:"Movie"},{id:"x",name:"Good",type:"Movie"}]}
    check(not validLibraryPage(grid.pages["0"].items) and not validLibraryPage([{id:" ",name:"Title",type:"Movie"}]), "a malformed library page offers a retry without compacting its offsets")
    check(validLibraryPage([grid.pages["0"].items[2]]) and validLibraryPage([]), "a named film and an empty library are valid answers")
    check(gridCard(grid,0) = invalid and gridCard(grid,1) = invalid and gridCard(grid,2).id = "x", "missing names and IDs never reach letters or Play and later cards keep their positions")
    check(instr(1,path,"startIndex=4998&limit=21") > 0 and instr(1,path,"isFavorite=true&filters=IsUnplayed") > 0, "a page is sorted and filtered on the server")
    check(letterPlace(grid, 938, 12) = 938 and letterPlace(grid,5000,0) = 4999, "a letter jumps by count even when the letter is absent")
    grid.descending = true
    check(letterPlace(grid,938,12) = 4050 and instr(1,listPath(grid,"one",0,"nameLessThan=H"),"limit=1&enableImages=false&nameLessThan=H") > 0, "letters run backwards too without fetching earlier pages")
end sub

sub searchChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    keys = {row:5,col:3,pad:false}
    moveSearchKey(keys,"down")
    check(keys.row = 6 and keys.col = 1, "Down from 2 reaches the middle of Space")
    moveSearchKey(keys,"up")
    check(keys.row = 5 and keys.col = 2, "Up from Space reaches 7 in a tie")
    keys.pad = true
    keys.row = 1
    keys.col = 1
    check(searchKeyValue(keys) = "5" and dialLetters("5") = "jkl", "the pad begins in the middle")
    check(dialReading("The Dark Knight","3275","dddd") = "dark", "telephone keys find a name past the article")
    check(dialReading("8 Mile","86453","ddddd") = "8 mile", "a digit itself also counts")
    check(dialReading("Dárk","d275","lddd") = "dark", "mixed keys ignore accents")
    check(dialReading("Dark","3275","llll") = "", "numbers among the letters are literal")
    titles = [{name:"A trip west"},{name:"Willow"},{name:"White"},{name:"Wild",userData:{playbackPositionTicks:12}},{name:"The Wig"},{name:"Wi"}]
    for each title in titles
        title.id = title.name
        title.type = "Movie"
    end for
    bad = [{name:"Will",id:"a"},{name:"White",id:"b",type:"BoxSet"},{id:"",name:"Wind",type:"Movie"},{name:"Wing",type:"Series"}]
    check(dialPage({items:bad},{term:"94",mask:"dd"}).items.count() = 0,"only named films and series with an ID can suggest a word")
    check(resultRows([{kind:"numbers",items:bad}],"wi",words,0).count() = 0,"an untyped number match never becomes a selectable card")
    for each start in [0,150]
        path = searchPath("numbers",{id:"library",series:false},"one",start)
        grouped = [{id:"set",type:"BoxSet",name:"Animation"}]
        if instr(1,path,"collapseBoxSetItems=false") > 0 then grouped = [{id:"film",type:"Movie",name:"Wing It!"}]
        check(dialPage({items:grouped},{term:"94",mask:"dd"}).items.count() = 1,"a grouped film is found by its own digits on every page")
    end for
    matches = dialPage({items:titles},{term:"94",mask:"dd"})
    ranked = rankedNumbers(matches.items)
    check(ranked[0].name = "Wi" and ranked[1].name = "Wild" and ranked[2].name = "Willow", "exact names lead, then unfinished titles, then how often they played")
    check(dialWords(ranked).join(",") = "wi,wild,willow,white,wig", "choose another complete word when the same two keys fit several")
    hints = nextLetters([{kind:"best",items:ranked}],"wi")
    check(instr(1,hints,"i") > 0 and instr(1,hints,"l") > 0, "next letters follow both wh and wi on the same two keys")
    check(dialWords([ranked[0],ranked[0]]).count() = 0, "one reading needs no choices")
    check(searchHistory(["one","two"]," two ").join("|") = "two|one", "a recent search moves to the front only once")
    history = []
    for i = 1 to 12
        history = searchHistory(history,i.toStr())
    end for
    check(history.count() = 10 and history[9] = "3", "only the ten most recent searches stay with the person")
    check(searchKinds({series:false},true).count() = 1 and instr(1,searchPath("suggestions",{id:"films",series:false},"one"),"Movie,Series") = 0, "a films library asks for film suggestions alone")
    film = {Name:"Wing It!",Id:"w",Type:"Movie"}
    other = {Name:"Spring",Id:"s",Type:"Movie"}
    f = {focus:"history",recent:2,history:["one","two"],reading:"",parts:[{kind:"suggestions",items:[film]}]}
    collectSearch(f,words,0)
    check(f.recent = 2 and f.focus = "history","a late suggestion leaves Forget these selected")
    for each focus in ["bar","tabs","tools","letters","cards"]
        check(retryGridPage({focus:focus},{failed:true}) = (focus = "cards"),"a broken page leaves OK with the focused control in "+focus)
    end for
    row = {kind:"Movie",items:[other,film]}
    rows = resultRows([row,{kind:"Series",items:[]}],"wi",words,0)
    check(rows.count() = 2 and rows[0].title = words.best_matches and rows[0].items[0].id = "w" and rows[1].items.count() = 1, "best matches lead, and occur just once")
    rows = resultRows([{kind:"suggestions",items:[film,other]}],"",words,0)
    check(rows.count() = 1 and rows[0].title = words.suggestions, "suggestions keep the server order before the first letter")
    entries = [{id:"late",type:"Program",name:"News",startDate:"2026-01-02T12:00:00Z",endDate:"2026-01-02T12:30:00Z"},{id:"now",type:"Program",name:"News",startDate:"2026-01-02T11:00:00Z",endDate:"2026-01-02T11:30:00Z"},{id:"bad",type:"Program",name:"Fun"}]
    entries.push({id:"missing",type:"Program",name:"Other",startDate:1,endDate:2})
    rows = resultRows([{kind:"Program",items:entries}],"news",words,1767351900)
    check(rows.count() = 1 and rows[0].items.count() = 1 and rows[0].items[0].id = "now", "programmes keep just the next showing, even out of order")
    check(resultRows([{kind:"Program",items:entries}],"news",words,1800000000).count() = 0, "past programmes disappear from results")
    check(not canHint({policy:{enableAllFolders:false}}) and not canHint({policy:{enableAllFolders:true,blockedTags:["restricted"]}}) and not canHint({}), "unknown or restricted accounts never hint about names")
    song = {id:"a",type:"Audio",name:"Song",albumId:"album",albumPrimaryImageTag:"cover"}
    rows = resultRows([{kind:"Audio",items:[song]}],"song",words,0)
    check(rows.count() = 1 and rows[0].shape = "square" and rows[0].title = words.songs, "songs have a row with square covers")
    check(pictureOf(song,false) = "/Items/album/Images/Primary?tag=cover&", "a song uses the cover of its own album")
    stream = songStream("https://test","a","device")
    check(instr(1,stream,"/Audio/a/stream.mp3?") > 0 and instr(1,stream,"api_key") = 0, "a song asks for an MP3 stream with credentials kept in the header")
    check(searchKinds({series:true},false).join(",") = "Series,Episode", "a series library keeps other places out until Everywhere")
end sub

sub guideChecks()
    list = []
    for each number in ["1","10","10.1","10.2","7","70"]
        list.push({number:number,id:number,name:"TV"})
    end for
    check(numberMatches(list,"001").more, "one waits for a possible ten")
    parts = numberMatches(list,"10.")
    check(parts.rows.count() = 2 and parts.rows[0] = 2, "a point offers every subchannel")
    check(numberMatches(list,"010.2").exact = 3, "a padded subchannel tunes directly")
    check(numberMatches(list,"777").rows.count() = 0, "an unknown number does not visit seven")
    check(numberMatches(list,"70").more = false, "a complete channel goes at once")
    check(guideBlock(1800123456) = 1800115200, "the guide shares one four-hour block across rows")
    cells = [{first:0,last:3600},{first:3600,last:3610},{first:3610,last:5000}]
    check(atTime(cells,3600).last = 3610, "a ten-second programme gets its own stop")
    check(guideStep(cells,3599,1) = 3600 and guideStep(cells,3610,-1) = 3609, "left and right reach the shortest bulletin")
    check(atTime(cells,5000) = invalid, "an empty channel can be chosen after the last show")
    check(guideWindow(299) = 290 and guideWindow(3) = 0, "the guide has room for the last of 300 channels")
    first = guideTime("2026-12-30T20:00:00Z")
    batch = {ids:["a","b"],start:first}
    request = guideRequest("user",batch)
    check(guideTime(request.minEndDate) = first+1 and guideTime(request.maxStartDate) = first+14399 and not request.enableImages and not request.enableTotalRecordCount,"a block includes programmes already on without covers or a count")
    concert = {id:"c",name:"Concert",channelId:"a",startDate:guideIso(first-60),endDate:guideIso(first+900)}
    rows = guideRows([concert,{id:"broken",channelId:"a",name:"No time"}, {id:"other",channelId:"z"}],batch)
    check(rows.a.count() = 1 and rows.b.count() = 0 and rows.z = invalid,"listings from another channel and missing times do not upset the guide")
    tv = {channels:[{id:"a"},{id:"b"}],blocks:{},now:first,words:{record:"start",recording_cancel:"cancel",recording_stop:"stop"}}
    tv.blocks[scheduleKey(0,first)] = {rows:rows}
    tv.blocks[scheduleKey(0,first-1)] = {rows:rows}
    check(showsBetween(tv,0,first-30,120).count() = 1 and showsBetween(tv,1,first-30,120).count() = 0,"a programme across two blocks appears only once")
    cell = rows.a[0]
    check(recordChoice(tv,cell) = invalid,"a viewer without permission cannot record")
    tv.canRecord = true
    check(recordChoice(tv,cell).label = "start","a programme can be recorded while it is on")
    cell.timer = "running"
    check(recordChoice(tv,cell).label = "stop","a running recording offers Stop")
    tv.now = cell.first-1
    check(recordChoice(tv,cell).label = "cancel","a future recording offers Cancel")
    tv.now = cell.last
    check(recordChoice(tv,cell) = invalid,"a programme that ended has no recording button")
    check(guideWindow(127) = 120, "only ten nearby rows share a batch")
    check(liveTarget(25,2,30,-40) = 2 and liveTarget(20,2,30,40) = 27, "the seek stays inside the available list")
    check(liveTarget(29,2,30,40) = 29, "returning to live never skips backwards")
    check(tuneReady(399) = false and tuneReady(400), "a held key opens only the final channel after 400 milliseconds")
end sub

sub tunerChecks()
    lease = {server:"base",index:3}
    check(tunerRelease(lease) = invalid, "Back while a channel opens does not guess at its stream number")
    lease.stream = openedStream({MediaSources:[{liveStreamId:"late"}]}).liveStreamId
    returned = tunerRelease(lease)
    check(returned.url = "base/LiveStreams/Close?liveStreamId=" and returned.tag = "late", "a late opening goes back by number")
    check(tunerRelease(lease) = invalid, "a second Back cannot close another viewer's tuner")
    lease = {server:"base",stream:"our",busy:true,report:{LiveStreamId:"our",PlaySessionId:"session"}}
    check(tunerRelease(lease) = invalid, "stop waits for the start report")
    lease.busy = false
    returned = tunerRelease(lease)
    check(returned.url = "base/Sessions/Playing/Stopped" and returned.body.liveStreamId = "our" and returned.body.playSessionId = "session", "watching gives back the tuner and the conversion together")
    check(tunerRelease(lease) = invalid, "an answered stop cannot be sent twice")
    path = liveAddress("/master.m3u8?api_key=secret&AllowAudioStreamCopy=true&LiveStreamId=test",true)
    check(path = "/master.m3u8?LiveStreamId=test&AllowAudioStreamCopy=false&AllowVideoStreamCopy=false","a retry keeps the stream number, drops credentials and converts both tracks")
    lf = chr(10)
    base = "https://server/videos/id/master.m3u8?VideoCodec=h264"
    master = "#EXTM3U"+lf+"#EXT-X-STREAM-INF:BANDWIDTH=2000"+lf
    check(liveList(master+"main.m3u8",base).child = "https://server/videos/id/main.m3u8","the player asks for the existing live conversion")
    check(liveList(master+"/main.m3u8",base).child = "https://server/main.m3u8","a rooted list stays on the same server")
    check(liveList(master+"https://other/main.m3u8",base).child = invalid,"a list cannot send the session to a different server")
    playlist = "#EXTM3U"+lf+"#EXTINF:2.5,"+lf+"0.ts"+lf+"#EXTINF:2,"+lf+"1.ts"
    check(liveList(playlist,base).length = 4.5, "only the time in listed pieces can be played")
    check(liveList("Not ready",base).length = 0, "an empty channel can be tried again before handing it to the player")
    places = videoLibraries([{id:"f",name:"Films",collectionType:"movies"},{id:"live",name:"TV",collectionType:"livetv"},{id:"s",name:"Series",collectionType:"tvshows"}])
    check(places[1].live and places[2].series,"Live TV keeps its place between the person's libraries")
end sub

sub answerChecks()
    for each kind in ["title","signIn","code","views","home","stream","liveOpen","stations","library","schedule","find","numbers","timeline","cut","version","programmeInfo","probe","pinIdentity","poll","hints","tvEnd","tvClock","liveList","synopsis","timerRefresh","tvAccess","saveMissing","choices","sections","configuration"]
        check(not acceptAnswer(kind,{}) and not acceptAnswer(kind,invalid),"a missing answer or required field is a failure for "+kind)
    end for
    check(not acceptAnswer("numbers",dialPage({}, {term:"2",mask:"d"})),"a failed number lookup does not become an empty success")
    check(not acceptAnswer("signIn",{user:{id:"a"},accessToken:"token"}),"a sign-in without a name cannot leave a broken face")
    check(not acceptAnswer("title",{id:"a",type:"Season",name:"One"}),"a season without a series cannot build an episode address")
    check(not acceptAnswer("library",{items:[{name:"Missing"}],totalRecordCount:1}),"a broken card cannot shift a library page")
    title = {id:"a",name:"Test",type:"Movie",mediaSources:[invalid,{id:"source",mediaStreams:[invalid,{type:"Video"}]}],people:[invalid,{}],taglines:[invalid],chapters:[invalid]}
    check(acceptAnswer("title",title) and title.people.count() = 0 and title.chapters.count() = 0 and title.taglines.count() = 0,"a missing credit or chapter leaves the film available")
    check(title.mediaSources.count() = 1 and title.mediaSources[0].mediaStreams.count() = 1,"broken entries cannot hide the other tracks")
    check(not acceptAnswer("stream",{mediaSources:[invalid,{}]}),"a stream without an ID is not opened")
    check(not acceptAnswer("code",{code:"",secret:"secret"}),"an empty confirmation code cannot be shown")
end sub

sub settingsChecks()
    who = {}
    check(setting(who,"clock_shown") = "on" and setting(who,"resume_step_back") = "0","a new viewer sees the clock and resumes at the exact position")
    setChoice(who,"backdrops","off",1700000000000&)
    setChoice(who,"clock","hours12",150&)
    data = {Id:"a",CustomPrefs:{other:"safe",settings:formatJson({backdrops:["on",1600000000000&],clock:["hours24",200],music:["off",123]})}}
    check(exchangeChoices(who,data),"a newer local change has to reach the server")
    kept = parseJson(data.customPrefs.settings)
    check(setting(who,"clock") = "hours24" and kept.backdrops[0] = "off","two TVs can change different settings at once")
    check(kept.music[1] = 123 and data.customPrefs.other = "safe","settings only other apps know survive a save")
    setChoice(who,"backdrops","on",5&)
    check(who.settings.backdrops[0] = invalid and who.settings.backdrops[1] > 1700000000000&,"resetting a setting travels even if the clock went back")
    check(not exchangeChoices(who,{customPrefs:{settings:"broken"}}),"a damaged server record is left alone")
    check(not acceptAnswer("configuration",{id:"a"}) and not acceptAnswer("sections",{}),"a missing configuration is never used to replace another TV's choices")
    data = {CustomPrefs:{homesection0:"resume",homesection1:"nextup"}}
    swapSection(data,1,"resume")
    check(sectionAt(data,0) = "nextup" and sectionAt(data,1) = "resume" and sectionAt(data,2) = "resumeaudio","moving a row swaps two places and leaves the other rows alone")
    host = parseJson("{""LatestItemsExcludes"":[""other""]}")
    toggleLibrary(host,"films")
    check(host.count() = 1 and host.latestItemsExcludes.count() = 2 and libraryHidden(host,"films"),"hiding this library leaves other hidden libraries alone")
    toggleLibrary(host,"films")
    check(not libraryHidden(host,"films") and libraryHidden(host,"other"),"the library can return to Home")
    one = {id:"a",seriesId:"show"}
    other = {id:"b",seriesId:"show"}
    movie = {id:"f"}
    rows = [{kind:"next_up",items:[other,movie]},{kind:"on_now"},{kind:"continue_watching",items:[one]}]
    combined = watchingRows(rows,"Keep")
    check(combined.count() = 2 and combined[0].items.count() = 2 and combined[0].items[0].id = "a" and combined[1].kind = "on_now","the episode in progress wins in the first watching row")
    check(right(songStream("test","t","d","192000"),6) = "192000","music uses the selected rate")
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    o = {page:"home",failed:false,plugin:false}
    rows = settingsRows(o,who,[{id:"a",name:"A"}],words)
    check(rows.count() = 1 and rows[0].key = "merged_next_up","a server without the Home plugin offers only a choice it can show")
    o.plugin = true
    o.configuration = {hidePlayedInLatest:true}
    rows = settingsRows(o,who,[{id:"a",name:"A"}],words)
    check(rows.count() = 4 and rows[3].detail = words.on,"a plugin server can change all four Home options")
    check(resumeTicks(25000000&,"10") = 0 and resumeTicks(500000000&,"10") = 400000000&,"resuming earlier never seeks before the beginning")
end sub
