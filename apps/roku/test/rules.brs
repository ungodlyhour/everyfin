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
    identitySettingsChecks()
    settingsChecks()
    musicChecks()
    answerChecks()
    guideChecks()
    tunerChecks()
    unnotedRules()
    queueRules()
    twoServerRules()
    fileRules()
    quietChannelChecks()
    growingChecks()
    planChecks()
    broadcastMenuChecks()
    agendaChecks()
    dateChecks()
    playlistChecks()
    entryChecks()
    qrChecks()
    journalChecks()
    memoryRuleChecks()
    typingRuleChecks()
    letterChecks()
    suggestionChecks()
    neighbourChecks()
    m.words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    keptChecks(m.words)
    subtitleChecks()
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
    check(checks[0].value = "3840" and checks[3].value = "SDR|DOVIWithSDR|HDR10|HDR10Plus|DOVIWithHDR10|DOVIWithHDR10Plus|DOVIWithEL|DOVIWithELHDR10Plus", "4K with HDR10, also what carries Dolby Vision on top of it")
    check(profile.directPlayProfiles[0].audioCodec.instr("ac3") >= 0, "surround sound available")
    facts.uhd = false
    profile = playbackRequest(facts, "one", 56000000000&).deviceProfile
    checks = profile.codecProfiles.peek().conditions
    check(checks[0].value = "1920" and checks[3].value = "SDR|DOVIWithSDR", "the screen limits the decoder")
    facts.audio = {aac: 0}
    check(deviceProfile(facts).directPlayProfiles[0].container = "none", "no audio answer never means all files")
    source = {id: "s", container: "mkv", supportsDirectPlay: true}
    source.mediaStreams = [{type: "Subtitle", index: 1, isTextSubtitleStream: true}, {type: "Subtitle", index: 2}]
    answer = {mediaSources: [source], playSessionId: "session"}
    plan = streamPlan(answer, "https://example.org/base", "f")
    check(plan.method = "DirectPlay" and plan.format = "mkv", "original file")
    source.defaultSubtitleStreamIndex = 1
    check(streamPlan(answer,"base","f").shown = 1,"Jellyfin's preferred track is the one that is shown")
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
    converted = playbackRequest(facts, "one", 0, {sourceId:"cut"}, "original", true)
    check(converted.maxStreamingBitrate = 10000000 and converted.deviceProfile.maxStreamingBitrate = 10000000 and converted.mediaSourceId = "cut", "an AVC conversion on a 4K player keeps its own lower limit and cut")
    for each limit in deviceProfile(facts).codecProfiles
        if limit.type = "Video"
            rate = limit.conditions.peek()
            expected = "10000000"
            if limit.codec = "hevc" then expected = "40000000"
            check(rate.property = "VideoBitrate" and rate.value = expected, "codec ceiling for " + limit.codec)
        end if
    end for
    deliveryChecks()
    qualityChecks()
    speedChecks()
    offerMendChecks()
    moreChecks()
    shiftChecks()
    insightChecks()
    film.userData.lastPlayedDate = "2026-01-01"
    another = {id:"other", runTimeTicks:98000000000&, userData:{lastPlayedDate:"2026-01-02", playbackPositionTicks:42000000000&}}
    chooseVersion(film, another)
    check(resumeAt(film) = 42000000000& and film.runTimeTicks = 98000000000&, "the latest cut has its own position and length")
    check(playbackRequest(facts, "one", resumeAt(film), film).mediaSourceId = "other", "ask for the cut that owns the position")
    check(streamPlan(answer, "", "f", {sourceId:"other"}) = invalid, "never seek in the wrong cut")
    check(canForget("signed", invalid, []) and not canForget("", invalid, []), "leave an empty or unreachable saved Home")
    check(keepPaused("Transcode", "paused") and not keepPaused("DirectPlay", "paused") and not keepPaused("Transcode", "stopped"), "only paused conversions need the timer")
    check(not acceptsTrialReply("done") and not acceptsTrialReply("sent") and acceptsTrialReply("film"), "the deadline closes pending playback requests")
    q = []
    for each path in ["", "/Progress", "/Progress", "/Stopped"]
        queueReport(q, {path:path})
    end for
    check(q.count() = 2 and q[0].path = "" and q[1].path = "/Stopped", "only start and the final stop survive a slow connection")
    check(streamPath("/m?api-key=s&&A=b&X-MediaBrowser-Token=t") = "/m?A=b", "alternate header names are not part of the address")
    check(streamPlan(answer, "", "f", {sourceId:"S"}) <> invalid, "a media source remains the same across differently written IDs")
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
    wishChecks()
    offerChecks()
    chapterChecks()
    libraryChecks()
    orderChecks()
    filterChecks()
    listToolChecks()
    libraryRowChecks()
    searchChecks()
    recordRules()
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
    check(textsOf(fileBadges(item, words)).join("|") = "720p|H.264|AAC Stereo|MP4 · 485 kbps", "badges describe the cut that will play")
    badgeRules(words)
    trackRules(words)
    choiceRules(words)
    pinnedRules(words)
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
    english = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    m.look = clientLook()
    m.t = m.look.styles
    check(storyLines("one two three",1000,2).join("|") = "one two three","a short story stays whole")
    width = textWidth("one two",m.t.body) + 2
    check(storyLines("one two three four",width,3).join("|") = "one two|three|four","a line ends before the word that does not fit")
    check(storyLines(english.unnoted_on,362,5,m.t.small)[0].endsWith(" hear or"),"and takes every word that does")
    cut = storyLines("one two three four",width,2)
    check(cut.count() = 2 and cut[1].instr("three") = 0 and right(cut[1],1) = "…" and textWidth(cut[1],m.t.body) <= width,"what does not fit ends with a sign for that")
    kana = string(30,"か")
    parted = storyLines("One "+kana+" end",m.t.body.fontSize*20,4)
    check(parted.count() = 2 and left(parted[0],5) = "One か" and parted.join("").replace(" ","") = "One"+kana+"end","a script without spaces goes on in the next line at any letter")
    check(storyLines(kana,m.t.body.fontSize*20,1)[0].instr("…") > 0,"or ends with the sign on the last one")
    for each own in ["Ångström ½ – “É” … 5 €","Dvořák ŵ Ș ½","100%C3 & <b>","A → B"]
        check(not isForeign(own),"our font has "+own)
    end for
    for each other in ["Сталкер","Ωmega","千と千尋","기생충","עברית","♪ la","Tiếng Việt","😀"]
        check(isForeign(other),"the Roku has "+other)
    end for
    check(lifeLines({premiereDate:"1971-03-05T00:00:00Z",productionLocations:["Bergen"]},"2026-03-04T12:00:00Z",english).join("|") = "Born 5 March 1971, 54 years old|From Bergen","somebody is a year older on their birthday")
    check(lifeLines({premiereDate:"1971-03-05T00:00:00Z",endDate:"2001-03-05T00:00:00Z"},"2026-03-04T12:00:00Z",english).join("|") = "Born 5 March 1971|Died 5 March 2001, aged 30","or how old they became")
    check(lifeLines({},"2026-03-04T12:00:00Z",english).count() = 0,"or nothing is known")
    check(titleActions(dto, words).peek().key = "more", "a title without further information can still join a list")
    item.tags = ["Art & craft"]
    groups = sharedQueries(item)
    check(groups.peek().tag = "Art & craft", "the complete tag reaches the URL encoder")
    check(castCards([{id:"a", name:"A", type:"Director"}, {id:"b", name:"B", role:"Bear"}], words)[1].caption = "Bear", "an actor has the name of the part")
    cast = castCards([{id:"g",name:"G",type:"GuestStar",role:"Thief"},{id:"a",name:"A",type:"Actor",role:"Bear"},{id:"m",name:"M",type:"Artist"},{id:"a",name:"A",type:"Director"},{id:"a",name:"A",type:"Actor",role:"Owl"},{id:"c",name:"C",type:"Composer"},{id:"x",name:"X",type:"Actor"}],english)
    check(cast.count() = 4 and cast[0].caption = "Bear / Owl / Director" and cast[1].caption = "Composer" and cast[2].caption = "" and cast[3].id = "g","everybody is there once, with all they did, and the guests come last")
    rows = creditRows([{id:"a",name:"A",type:"Actor",role:"Bear",primaryImageTag:"t"},{id:"b",name:"B",type:"Actor"}],english)
    check(rows[0].detail = "Bear" and instr(1,rows[0].picture,"/Items/a/Images/Primary?tag=t") = 1 and rows[1].detail = invalid and rows[1].picture = "","in the panel each has a picture and a line about it, where there are any")
    check(canTell({overview:"A bear."}) and canTell({people:[{id:"a",name:"A"}]}) and not canTell({overview:"",people:[]}) and not canTell({name:"Film"}),"there is something to tell with a story or with people")
    paces = {aboutStep:200,aboutRow:80}
    view = {index:-1,offset:0,room:600,ends:900,rows:[{},{},{}]}
    moveInStory(view,"down",paces)
    check(view.index = -1 and view.offset = 200,"a long text is read first")
    moveInStory(view,"down",paces)
    check(view.index = -1 and view.offset = 400,"to its end")
    moveInStory(view,"down",paces)
    check(view.index = 0 and view.offset = 540,"then come the people, no further than there are any")
    moveInStory(view,"down",paces)
    moveInStory(view,"down",paces)
    moveInStory(view,"down",paces)
    check(view.index = 2 and view.offset = 540,"down to the last")
    for i = 1 to 3
        moveInStory(view,"up",paces)
    end for
    check(view.index = -1 and view.offset = 300,"and back to the end of the text")
    moveInStory(view,"up",paces)
    moveInStory(view,"up",paces)
    check(view.offset = 0,"and its beginning")
    view = {index:-1,offset:0,room:600,ends:200,rows:[{},{}]}
    moveInStory(view,"down",paces)
    check(view.index = 0 and view.offset = 0,"a short one leads to the people at once")
    icons = clientLook().icons
    for each action in titleActions(item, words)
        check(icons[action.icon] <> invalid, "a picture for the " + action.key + " action")
    end for
    for each group in groups
        check(icons[group.kind] <> invalid, "a picture for " + group.kind)
    end for
    check(sharedQueries({type:"Episode", genres:["Animals"]}).count() = 0, "episodes have no Find more row")
    factRules(words)
    check(sectionOffset([276,327,255], 2, 500, 80) = 696, "More like this leaves the last caption in sight")
    collectionRules(words)
end sub

function titleLine(item as object, words as object, badges = false as boolean) as string
    return textsOf(titleFacts(item, words, {ending:"11:23", badges:badges})).join(" | ")
end function

' In the order of packages/core/test/title_words_test.dart.
sub factRules(words as object)
    video = {type:"Video", width:3840, height:1600, videoRangeType:"DOVIWithHDR10"}
    film = {type:"Movie", productionYear:2019, runTimeTicks:67200000000&, officialRating:"PG-13", communityRating:7.849, criticRating:88.6, video3DFormat:"HalfSideBySide", mediaSources:[{mediaStreams:[{type:"Audio"},video]}]}
    check(titleLine(film,words) = "2019 | 1h 52m | PG-13 | 7.8 | 89% of critics | 4K | Dolby Vision | 3D | Ends at 11:23","a film says everything that is known")
    check(titleLine(film,words,true) = "2019 | 1h 52m | PG-13 | 7.8 | 89% of critics | Ends at 11:23","the badges say what the file is like")
    stars = []
    for each fact in titleFacts(film,words,{ending:""})
        if fact.isRating then stars.push(fact.text)
    end for
    check(stars.join(",") = "7.8","one of them has the star")
    check(titleLine({type:"Movie",communityRating:0,criticRating:0},words) = "","nobody has rated it")
    check(ratingText(8,words) = "8.0" and ratingText(9.96,words) = "10.0","a rating always has one digit behind the point")
    episode = {type:"Episode",name:"A",id:"a",parentIndexNumber:1,indexNumber:2,indexNumberEnd:3,premiereDate:"2019-03-09T00:00:00.0000000Z",productionYear:2019,runTimeTicks:24000000000&}
    check(titleLine(episode,words) = "S1 E2–3 | 9 March 2019 | 40m | Ends at 11:23","an episode has the day on which it came out")
    episode.locationType = "Virtual"
    check(titleLine(episode,words) = "S1 E2–3 | 9 March 2019 | Not on your server","one that is not there takes no time")
    episode.premiereDate = "2999-03-09T00:00:00.0000000Z"
    check(titleLine(episode,words) = "S1 E2–3 | 9 March 2999 | Not aired yet","one that is still to come")
    for each kind in [["Continuing","2024-01-01T00:00:00Z","2013–"],["Ended","2019-05-19T00:00:00Z","2013–2019"],["Ended","2013-05-19T00:00:00Z","2013"],["Ended",invalid,"2013"]]
        check(yearsOf({type:"Series",productionYear:2013,status:kind[0],endDate:kind[1]}) = kind[2],"the years of a series are "+kind[2])
    end for
    check(titleLine({type:"Playlist",childCount:1,runTimeTicks:480000000},words) = "1 item","a playlist says how much is in it")
    check(episodeCode({type:"Episode",indexNumber:4}) = "E4" and episodeCode({type:"Movie",indexNumber:4}) = "" and episodeCode({type:"Program",parentIndexNumber:2,indexNumber:4}) = "S2 E4","only what is an episode has a number")
    colours = []
    for each kind in ["HDR10","HDR10Plus","HLG","DOVI","DOVIWithEL","DOVIInvalid","SDR"]
        colours.push(coloursOf({videoRangeType:kind}))
    end for
    check(colours.join(",") = "HDR10,HDR10+,HLG,Dolby Vision,Dolby Vision,,","the colours have the names that everyone knows")
    check(coloursOf({videoRange:"HDR"}) = "HDR","an older server only says that it is HDR")
    card = {id:"a",name:"A",type:"Episode",parentIndexNumber:1,indexNumber:2,productionYear:2019,runTimeTicks:24000000000&,communityRating:8.1,criticRating:80,mediaStreams:[video]}
    check(textsOf(cardFacts(card,words)).join(" | ") = "S1 E2 | 2019 | 40m | 8.1 | 4K | Dolby Vision","a card has the year and no critics")
    check(textsOf(cardFacts({id:"s",name:"S",type:"Series",productionYear:2013,runTimeTicks:24000000000&},words)).join(" | ") = "2013","how long an episode takes says nothing of a series")
    check(textsOf(cardFacts({id:"f",name:"F",type:"Movie",productionYear:2019,width:1280,height:720},words)).join(" | ") = "2019 | 720p","the plugin only says how large a picture is")
    check(textsOf(cardFacts({id:"f",name:"F",type:"Movie",width:3840,height:1600,videoRangeType:"HDR10"},words)).join(" | ") = "4K | HDR10","its colours stand behind, once Jellyfin has said them")
    rows = [{items:[{id:"a",width:3840},{id:"b",width:1920},{id:"live"}]},{items:[{id:"c",width:1920},{id:"d",width:1920,mediaStreams:[video]}]},{items:[{id:"e",width:1920}]}]
    check(unknownColours(rows,0,{}).join(",") = "a,b,c","the colours of this row and the next are asked for, where nobody has said them")
    check(unknownColours(rows,1,{c:{}}).join(",") = "e" and unknownColours(rows,2,{e:{}}).count() = 0,"each of them once")
    colours = coloursIn({items:[{id:"a",mediaStreams:[{type:"Audio"},{type:"Video",videoRange:"HDR",videoRangeType:"HLG"},{type:"Video",videoRangeType:"SDR"}]},{id:"b"},{name:"C"},7]})
    check(colours.count() = 2 and colours.a.videoRangeType = "HLG" and colours.b.count() = 0,"of an answer only the colours of the first picture are kept")
    check(coloursIn(invalid).count() = 0 and coloursIn({items:7}).count() = 0,"and none of an answer that is no list")
end sub

sub badgeRules(words as object)
    video = {type:"Video",codec:"hevc",width:3840,height:1600,videoRangeType:"DOVIWithHDR10"}
    sound = {type:"Audio",index:2,codec:"truehd",channels:8,channelLayout:"7.1",audioSpatialFormat:"DolbyAtmos"}
    other = {type:"Audio",index:1,codec:"ac3",channels:6}
    item = {type:"Movie",video3DFormat:"FullSideBySide",mediaSources:[{container:"mkv",bitrate:58200000,defaultAudioStreamIndex:2,mediaStreams:[video,other,sound,{type:"Subtitle"},{type:"Subtitle"}]}]}
    badges = fileBadges(item,words)
    check(textsOf(badges).join("|") = "4K|HEVC|Dolby Vision|Dolby Atmos 7.1|2 subtitles|MKV · 58.2 Mbps|3D","a file says what it is in the order of the other apps")
    tones = []
    for each badge in badges
        tones.push(badge.tone)
    end for
    check(tones.join("|") = "surface|surface|behindHdr|behindCinemaSound|surface|surface|surface","colours and the sound of cinemas stand out")
    widths = [40,50,100,130,90,140,30]
    stays = []
    for each room in [640,616,615,380,40,39]
        texts = []
        for each index in fittingBadges(badges,widths,room,6)
            texts.push(badges[index].text)
        end for
        stays.push(texts.join("|"))
    end for
    check(stays[0] = stays[1] and stays[2] = "4K|HEVC|Dolby Vision|Dolby Atmos 7.1|2 subtitles|3D","where the file and its speed leave no room they go first")
    check(stays[3] = "4K|HEVC|Dolby Vision|Dolby Atmos 7.1|3D" and stays[4] = "4K" and stays[5] = "","the size of the picture goes last")
    source = item.mediaSources[0]
    source.defaultAudioStreamIndex = invalid
    source.mediaStreams = [other,sound,{type:"Subtitle",localizedLanguage:"English"}]
    check(textsOf(fileBadges(item,words)).join("|") = "English subtitles|MKV · 58.2 Mbps|3D","of several sounds nobody knows which one plays")
    source.mediaStreams = [other,{type:"Subtitle"}]
    check(textsOf(fileBadges(item,words))[0] = "Dolby Digital 6 channels" and textsOf(fileBadges(item,words))[1] = "1 subtitle","six channels can be arranged in two ways")
    check(soundLayout({channels:1},words) = "Mono" and soundLayout({channelLayout:"stereo"},words) = "Stereo" and soundLayout({},words) = "","the layout begins with a large letter")
    check(codecName("mpeg2video") = "MPEG-2" and codecName("av1") = "AV1","a codec is called what people call it")
end sub

sub fileRules()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    for each kind in ["Movie","Episode"]
        check(searchesSubtitles({type:kind}),"the server looks for films and episodes")
    end for
    for each item in [{type:"MusicVideo"},{type:"Series"},{type:"Episode",locationType:"Virtual"},{type:"Movie",growing:true}]
        check(not searchesSubtitles(item),"for nothing else")
    end for

    found = foundChoices([
        {id:"r1",name:"plain",format:"srt",isHashMatch:false,forced:false}
        {id:"r2",name:"signs",forced:true,machineTranslated:true,providerName:"Subs",downloadCount:1}
        {id:"r3",name:"sounds",isHashMatch:true,hearingImpaired:true,downloadCount:1234567}
        {id:"r4",aiTranslated:true,machineTranslated:true,downloadCount:0}
        {name:"nobody can fetch this"}
        7
    ],words)
    details = []
    for each choice in found
        details.push(choice.value + ": " + choice.name + ": " + choice.detail)
    end for
    check(details[0] = "r3: sounds: Made for this file  ·  For the hard of hearing  ·  1,234,567 downloads","those for exactly this file come first")
    check(details[1] = "r1: plain: SRT" and details[2] = "r2: signs: Translated by a machine  ·  Forced  ·  Subs  ·  1 download","each says what kind it is")
    check(details[3] = "r4: : Translated by AI  ·  0 downloads" and found.count() = 4,"some call one translation both")
    check(foundChoices(invalid,words).count() = 0,"nothing is no list")
    for each pair in [[0,"0"],[999,"999"],[1000,"1,000"],[45678,"45,678"]]
        check(grouped(pair[0],words) = pair[1],"thousands stand apart")
    end for

    english = {language:"eng",displayTitle:"English"}
    danish = newTrack("Subtitle",{language:"dan",displayTitle:"Danish",isExternal:true,path:"/films/one.da.srt"},0)
    inside = newTrack("Subtitle",english,3)
    before = {id:"file",mediaStreams:[danish,{type:"Video",index:1},newTrack("Audio",english,2),inside]}
    choices = fileChoices(before,words)
    check(choices.count() = 1 and choices[0].index = 0 and choices[0].name = "Danish" and choices[0].detail = "one.da.srt","what is in the film itself cannot be deleted")
    danish.path = "\\nas\films\one.da.srt"
    check(fileChoices(before,words)[0].detail = "one.da.srt","a server on Windows writes paths another way")
    danish.path = invalid
    check(fileChoices(before,words)[0].detail = invalid,"and some keep them to themselves")
    danish.path = "/films/one.da.srt"

    ' Files beside the video come first, and number the others anew.
    dutch = newTrack("Subtitle",{language:"dut",displayTitle:"Dutch",isExternal:true,path:"/films/one.nl.srt"},1)
    after = {id:"file",mediaStreams:[danish,dutch,{type:"Video",index:2},newTrack("Audio",english,3),newTrack("Subtitle",english,4)]}
    check(newFile(before,after).index = 1 and newFile(after,after) = invalid,"the new one is found by its path")
    check(renumbered(0,before,after) = 0 and renumbered(2,before,after) = 3 and renumbered(3,before,after) = 4,"each track is still the same one")
    check(renumbered(1,after,before) = -1 and renumbered(4,after,before) = 3,"also when one is gone")
    check(renumbered(-1,before,after) = -1 and renumbered(invalid,before,after) = -1 and renumbered(9,before,after) = -1,"none stays none")
    check(versionOf({mediaSources:[{id:"a"},{id:"file"}]},"file").id = "file" and versionOf({},"file") = invalid,"each version has files of its own")
end sub

function newTrack(kind as string, facts as object, index = 1 as integer) as object
    track = {type:kind, index:index, codec:"subrip"}
    if kind = "Audio" then track.append({codec:"ac3", channelLayout:"5.1", channels:6})
    track.append(facts)
    return track
end function

function trackNamesOf(tracks as object, words as object) as string
    names = []
    for each entry in namedTracks({mediaStreams:tracks}, tracks[0].type, words)
        names.push(entry.name)
    end for
    return names.join(" | ")
end function

' The cases of packages/core/test/track_names_test.dart.
sub trackRules(words as object)
    check(shortLanguage("ger") = "de" and shortLanguage("de-AT") = "de" and shortLanguage("und") = "" and shortLanguage("xyz") = "xyz","one code for a language")
    english = {language:"eng", localizedLanguage:"English"}
    for each kind in [["","English"],["English","English"],["ENG","English"],["English (SDH)","English, for the hard of hearing"],["SDH","English, for the hard of hearing"],["English [Forced]","English, forced"],["English subtitles (SRT)","English"],["Track 2","English"],["For the hard of hearing","English, for the hard of hearing"],["2nd version","English, 2nd version"],["English Commentary","English Commentary"],["Forced (signs only)","English, Forced (signs only)"],["  ","English"]]
        facts = {title:kind[0]}
        facts.append(english)
        said = trackNamesOf([newTrack("Subtitle",facts)],words)
        check(said = kind[1],"the title '" + kind[0] + "' makes it " + kind[1] + ", not " + said)
    end for
    for each title in ["DTS-HD MA 5.1","Dolby Atmos","AC-3 5.1 @ 640 kbps","5.1ch 24bit","E-AC-3","Surround","DD+ 5.1","Stereo"]
        facts = {title:title}
        facts.append(english)
        check(trackNamesOf([newTrack("Audio",facts)],words) = "English, 5.1","the title '" + title + "' says nothing more")
    end for
    for each kind in [["Subtitle",{},"Unknown language"],["Subtitle",{title:"Signs and songs"},"Signs and songs"],["Audio",{},"5.1"],["Subtitle",{language:"ger",localizedLanguage:"German",title:"Deutsch"},"German"],["Subtitle",{language:"jpn",localizedLanguage:"Japanese",title:"日本語"},"Japanese"],["Subtitle",{language:"eng",displayTitle:"English - SUBRIP - External"},"English"],["Subtitle",{language:"spa",displayTitle:"Spanish; Castilian - SUBRIP"},"Spanish"],["Subtitle",{language:"ger",title:"Deutsch",displayTitle:"Deutsch - German - SUBRIP"},"German"],["Subtitle",{language:"eng",title:"English SDH",displayTitle:"English SDH - SUBRIP"},"English, for the hard of hearing"],["Audio",{language:"fre",title:"Commentary",displayTitle:"Commentary - French - DTS - 5.1"},"French, Commentary, 5.1"],["Audio",{language:"fre"},"Français, 5.1"],["Audio",{language:"xyz"},"Xyz, 5.1"]]
        said = trackNamesOf([newTrack(kind[0],kind[1])],words)
        check(said = kind[2],"a track is called " + kind[2] + ", not " + said)
    end for
    subtitles = [newTrack("Subtitle",english,5),newTrack("Subtitle",{language:"ger",localizedLanguage:"German"},4),newTrack("Subtitle",english,3)]
    for each more in [{isForced:true,index:2},{isExternal:true,index:0}]
        track = newTrack("Subtitle",english)
        track.append(more)
        subtitles.push(track)
    end for
    check(trackNamesOf(subtitles,words) = "English, forced | English | German | English (2) | English (3)","those that would be called the same are counted in the order of the list")
    sounds = [newTrack("Audio",english),newTrack("Audio",{language:"eng",localizedLanguage:"English",channelLayout:"stereo"},2),newTrack("Audio",{},3)]
    check(trackNamesOf(sounds,words) = "English, 5.1 | English, stereo | Unknown language, 5.1","sounds are told apart by where they come from")
end sub

function labelsOf(choices as object) as string
    labels = []
    for each choice in choices
        labels.push(choice.label)
    end for
    return labels.join(" | ")
end function

sub choiceRules(words as object)
    english = {language:"eng",localizedLanguage:"English"}
    sound = newTrack("Audio",english,1)
    comment = newTrack("Audio",{language:"eng",localizedLanguage:"English",title:"Commentary",channelLayout:"stereo",channels:2},2)
    said = newTrack("Subtitle",english,3)
    said.isTextSubtitleStream = true
    drawn = newTrack("Subtitle",{language:"ger",localizedLanguage:"German",codec:"PGSSUB"},4)
    long = {id:"long",name:"Long",runTimeTicks:900,defaultAudioStreamIndex:1,mediaStreams:[sound,comment,said,drawn]}
    short = {id:"short",name:"Short",runTimeTicks:600,mediaStreams:[sound]}
    film = {id:"film",name:"A",type:"Movie",mediaSources:[long,short]}
    check(labelsOf(titleChoices(film,words)) = "Version: Long | Audio: English, 5.1 | Subtitles: Off","a title says what it plays with")
    check(labelsOf(titleChoices({id:"a",name:"A",type:"Movie",mediaSources:[short]},words)) = "" and titleChoices({id:"a",name:"A",type:"Series"},words).count() = 0,"without a choice there is no line")
    choices = titleChoices(film,words)
    check(choices[1].options[1].name = "English, Commentary, stereo" and choices[2].options.count() = 3 and choices[2].index = 0,"the menu has all of them and the one that plays")
    pickOption(film,choices[1].options[1])
    pickOption(film,choices[2].options[2])
    check(labelsOf(titleChoices(film,words)) = "Version: Long | Audio: English, Commentary, stereo | Subtitles: German","what was chosen stands on the page")
    check(textsOf(fileBadges(film,words))[0] = "Dolby Digital Stereo","the badges go by the sound that will play")
    facts = {video:{h264:true,hevc:false},audio:{aac:2}}
    request = playbackRequest(facts,"one",0,film)
    check(request.mediaSourceId = "long" and request.audioStreamIndex = 2 and request.subtitleStreamIndex = 4,"the server hears what was chosen, and for which file")
    pickOption(film,titleChoices(film,words)[2].options[0])
    check(playbackRequest(facts,"one",0,film).subtitleStreamIndex = -1 and playbackRequest(facts,"one",0,film).audioStreamIndex = 2,"no subtitles is a choice too")
    check(playbackRequest(facts,"one",0,{id:"b"}).audioStreamIndex = invalid,"without a choice the server decides")
    plan = streamPlan({mediaSources:[{id:"long",container:"mkv",supportsDirectPlay:true,defaultAudioStreamIndex:1,defaultSubtitleStreamIndex:3,mediaStreams:long.mediaStreams}]},"","film",film)
    check(plan.heard = 2 and plan.shown = -1,"what was chosen goes before what the file starts with")
    check(playerSound(plan,[{track:"a"},{track:"b"}],2) = "b" and playerSound(plan,[{track:"a"}],2) = "","the player's own name for a sound goes by its place")
    plan.method = "Transcode"
    check(playerSound(plan,[{track:"a"},{track:"b"}],2) = "","in a stream of the server is one sound only")
    check(isDrawn(long,4) and not isDrawn(long,3) and not isDrawn(long,-1),"pictures of words are drawn by the server")
    check(isDrawn(long,3,"all") and not isDrawn(long,3,"styled") and not isDrawn(long,-1,"all"),"and all others where somebody wants that")
    styled = {mediaStreams:[{type:"Subtitle",index:5,codec:"ASS",isTextSubtitleStream:true}]}
    check(isDrawn(styled,5,"styled") and not isDrawn(styled,5,"pictures"),"or only those with a look of their own")
    pickOption(film,titleChoices(film,words)[0].options[1])
    check(film.sourceId = "short" and film.picked = invalid and film.runTimeTicks = 600 and labelsOf(titleChoices(film,words)) = "Version: Short","another version has tracks of its own")
    twins = subtitleChoices({mediaStreams:[newTrack("Subtitle",english,1),newTrack("Subtitle",{language:"eng",localizedLanguage:"English",codec:"ass"},2)]},words)
    check(twins[1].detail = "SRT" and twins[2].name = "English (2)" and twins[2].detail = "ASS","only those that are called the same say how they are made")
    convertedRules(words)
end sub

sub convertedRules(words as object)
    words.info_external = "In a file of its own"
    words.music_converted = "Converted"
    words.info_picture_converted = "Picture converted"
    tv = {audio:{aac:2,ac3:6,mp3:0},drawn:"pictures",choices:{}}
    check(playsSound({codec:"AC3",channels:6},tv) and playsSound({codec:"aac"},tv),"what the TV knows stays as it is")
    check(not playsSound({codec:"aac",channels:6},tv) and not playsSound({codec:"dts",channels:2},tv) and not playsSound({codec:"mp3",channels:2},tv) and not playsSound({},tv),"too many channels and unknown sounds do not")
    tv.choices = {channels:2,channelsForAll:false}
    check(playsSound({codec:"ac3",channels:6},tv),"a limit for what is converted leaves the rest alone")
    tv.choices.channelsForAll = true
    check(not playsSound({codec:"ac3",channels:6},tv) and not playsSound({codec:"mp3",channels:2},tv),"a limit for all of them does not")
    tv.choices = {}
    file = {defaultAudioStreamIndex:2,mediaStreams:[
        {type:"Audio",index:1,language:"dan",localizedLanguage:"Danish",codec:"aac",channels:2}
        {type:"Audio",index:2,language:"jpn",localizedLanguage:"Japanese",codec:"dts",profile:"DTS-HD MA",channels:6,channelLayout:"5.1"}
        {type:"Audio",index:3,language:"eng",localizedLanguage:"English",codec:"aac",profile:"LC",channels:2}
        {type:"Subtitle",index:4,language:"ger",localizedLanguage:"German",codec:"PGSSUB",isTextSubtitleStream:false}
        {type:"Subtitle",index:5,language:"fre",localizedLanguage:"French",codec:"subrip",isTextSubtitleStream:true}
        {type:"Subtitle",index:6,language:"fre",localizedLanguage:"French",codec:"subrip",isTextSubtitleStream:true,isExternal:true}
        {type:"Subtitle",index:7,language:"fre",localizedLanguage:"French",codec:"ass",isTextSubtitleStream:true}
    ]}
    check(detailsOf(soundChoices(file,words,[],tv)) = "|Converted|","below a sound stands that the server converts it")
    check(detailsOf(soundChoices(file,words)) = "||","without the TV's word nobody knows")
    check(detailsOf(subtitleChoices(file,words,[],tv)) = "|Picture converted|SRT|ASS|SRT · In a file of its own","and below subtitles that it draws them, or what tells those apart that are called the same")
    tv.drawn = "styled"
    check(detailsOf(subtitleChoices(file,words,[],tv)) = "|Picture converted|SRT|ASS · Picture converted|SRT · In a file of its own","both at once where both are true")
    twins = soundChoices({mediaStreams:[newTrack("Audio",{language:"jpn",localizedLanguage:"Japanese",codec:"dts",profile:"DTS-HD MA",channels:6},1),newTrack("Audio",{language:"jpn",localizedLanguage:"Japanese",codec:"aac",profile:"LC",channels:6},2)]},words,[],tv)
    check(detailsOf(twins) = "DTS-HD MA · Converted|AAC · Converted","a sound goes by its profile first")

    wishes = {audio:{languages:["de"]},subtitles:{languages:["fr"]}}
    check(menuLanguages(wishes,file,2).join(",") = "de,fr,en,ja","first come the languages somebody knows, the one of the app and the one that is on")
    check(menuLanguages(wishes,file,-1).count() = 3 and menuLanguages(wishes,file,invalid).count() = 3,"with nothing on it is only the others")
    check(soundChoices(file,words,menuLanguages(wishes,file,2))[2].value = 1,"so that what nobody asked for is last")
end sub

function detailsOf(rows as object) as string
    said = []
    for each row in rows
        if row.detail = invalid then said.push("") else said.push(row.detail)
    end for
    return said.join("|")
end function

function orderOf(rows as object) as string
    names = []
    for each entry in wholeOrder(rows)
        if entry.pin <> invalid then names.push(entry.pin.name) else names.push(entry.slot.toStr())
    end for
    return names.join(" ")
end function

function shownOrder(rows as object) as string
    names = []
    for each row in rows
        names.push(row.title)
    end for
    return names.join(" ")
end function

' The cases of packages/core/test/home_rows_test.dart.
sub pinnedRules(words as object)
    who = {settings:{pinned_rows:[formatJson([{id:"a",type:"BoxSet",name:"A",above:1},{id:"b",type:"Genre",name:"B",above:99},{id:"",type:"Genre",name:"C",above:1},3]),1]}}
    rows = pinnedRows(who)
    check(orderOf(rows) = "0 A 1 2 3 4 5 6 7 8 9 B","what was pinned stands between the rows of the official apps, and broken ones are left out")
    check(pinnedRows({}).count() = 0 and pinnedRows({settings:{pinned_rows:[formatJson({a:1}),1]}}).count() = 0,"nobody has anything there at first")
    more = pinned(rows,{id:"p",name:"P",type:"Playlist"})
    check(orderOf(more) = "0 A 1 2 3 4 5 6 7 8 9 B P" and orderOf(pinned(more,{id:"a",name:"A",type:"BoxSet"})) = "0 1 2 3 4 5 6 7 8 9 B P A","a new one goes to the bottom, once only")
    check(orderOf(movedPin(more,"p",-1)) = "P 0 A 1 2 3 4 5 6 7 8 9 B" and orderOf(movedPin(more,"p",0)) = "0 P A 1 2 3 4 5 6 7 8 9 B" and orderOf(movedPin(more,"a",10)) = "0 1 2 3 4 5 6 7 8 9 B A P","one can go to the top or under any other")
    check(orderOf(unpinned(more,"b")) = "0 A 1 2 3 4 5 6 7 8 9 P" and pinAt(more,"b") = 1 and pinAt(more,"x") = -1,"or away")
    check(canPin({type:"BoxSet"}) and canPin({type:"MusicGenre"}) and not canPin({type:"Movie"}) and not canPin({type:"Series"}),"only what holds others can be pinned")
    home = [{title:"W",kind:"continue_watching"},{title:"N",kind:"next_up"},{title:"F",kind:"latest_in"},{title:"S",kind:"latest_in"}]
    film = {id:"1",name:"1",type:"Movie"}
    song = {id:"2",name:"2",type:"Audio"}
    pins = [{id:"a",type:"BoxSet",name:"A",above:0},{id:"b",type:"Playlist",name:"B",above:3},{id:"c",type:"Genre",name:"C",above:10},{id:"d",type:"Genre",name:"D",above:10}]
    shown = withPinned(home,pins,{a:[film],b:[song,{id:"3",name:"3",type:"Photo"}],c:[film]},invalid)
    check(shownOrder(shown) = "A W B N F S C","each has its place, and one that has not answered or is empty has none")
    check(shown[0].shape = "poster" and shown[2].shape = "square" and shown[2].items.count() = 1,"its shape goes by what is in it, and what cannot be opened stays out")
    check(shownOrder(withPinned(shown,pins,{a:[film]},invalid)) = "A W N F S","done again there are no two of them")
    swapped = {customPrefs:{homesection1:"nextup",homesection5:"resume"}}
    check(shownOrder(withPinned([home[1],home[0],home[2]],[{id:"a",type:"BoxSet",name:"A",above:2}],{a:[film]},swapped)) = "N A W F","the places are those of the arrangement of the official apps")
    check(pinnedPath(pins[1],"u").startsWith("/Playlists/b/Items?userId=u") and has(pinnedPath(pins[0],"u"),"parentId=a") and has(pinnedPath(pins[2],"u"),"genreIds=c&sortBy=Random&limit=12") and has(pinnedPath({id:"m",type:"MusicGenre"},"u"),"includeItemTypes=MusicAlbum"),"each kind has a question of its own")
    row = pinnedRow({id:"a",type:"BoxSet",name:"A"},who,{customPrefs:{}},[{value:"none",name:"Nothing"},{value:"resume",name:"Continue watching"},{value:"nextup",name:"Next up"}],words)
    names = []
    for each choice in row.choices
        names.push(choice.name)
    end for
    check(names.join("|") = "At the top|Under Continue watching|Under Next up|Under B|Remove from the home screen" and row.chosen = "Collection","the settings say where it can go")
    check(row.choices[2].value = 5 and orderOf(movedPin(rows,"a",row.choices[2].value)) = "0 1 2 3 4 5 A 6 7 8 9 B","and it goes there")
end sub

sub collectionRules(words as object)
    set = {id:"set",name:"Set",type:"BoxSet",productionYear:2008,childCount:23,runTimeTicks:480000000}
    check(titleLine(set,words) = "2008 | 23 items","a collection says how much is in it instead of how long it takes")
    check(titleActions(set,words).count() = 2 and titleActions(set,words,set).count() = 5,"an empty one can only be a favourite or go on Home")
    check(contentsPath("a","u",0,500).endsWith("startIndex=0&limit=500") and not has(contentsPath("a","u",0,500),"sortBy"),"the order is that of its maker")
    items = [{id:"1",type:"BoxSet"},{id:"2",type:"Trailer"},{id:"3",type:"Video"},{id:"4",type:"Movie"},{id:"5",type:"Playlist"},{id:"6",type:"MusicAlbum"}]
    rows = contentRows(items,words)
    names = []
    for each row in rows
        names.push(row.title+" "+row.shape+" "+row.items.count().toStr())
    end for
    check(names.join(", ") = "Films poster 1, Videos wide 1, Albums square 1, Collections poster 1, Other poster 2","every kind has its place and the rest comes last")
    check(rows[2].kind = "music" and rows[0].kind = "library","only what can be watched has a tick")
    row = posterRow(rows[4],rows[4].items,2,7)
    check(row.book.pages["0"].items.count() = 2 and gridCard({size:2,pages:row.book.pages},2) = invalid,"nothing stands after the last one")
    row.book.index = 1
    again = posterRow(rows[0],rows[0].items,1,7)
    again.title = row.title
    keepPlaces([again],[row])
    check(again.book.index = 0,"the highlight stays within what is left")
    check(holdsOthers({type:"Series"},false) and not holdsOthers({type:"Series"},true) and holdsOthers({type:"MusicAlbum"},true) and holdsOthers({type:"Playlist",mediaType:"Video"},false) and not holdsOthers({type:"Movie"},false),"what holds others is opened to play it")
    special = {id:"s",name:"S",type:"Episode",parentIndexNumber:0}
    check(insideCards([special],false).count() = 1 and insideCards([special,{id:"e",name:"E",type:"Episode",parentIndexNumber:1}],false)[0].id = "e","specials only play when there is nothing else")
    pictureChecks()
end sub

' The same rules as ItemArtwork in packages/core/lib/src/library/artwork.dart.
sub pictureChecks()
    path = function(id,kind,tag) : return "/Items/" + id + "/Images/" + kind + "?tag=" + tag + "&" : end function
    part = {id:"e",type:"Episode",imageTags:{primary:"own"},seriesId:"s",seriesPrimaryImageTag:"poster",parentThumbItemId:"s",parentThumbImageTag:"thumb",parentBackdropItemId:"s",parentBackdropImageTags:["wall"]}
    check(pictureOf(part) = path("s","Primary","poster"),"an episode among posters has that of its series")
    check(pictureOf(part,"wide") = path("e","Primary","own"),"on a wide card it has its own")
    check(pictureOf({id:"x"},"wide") = "","what does not say what it is has no picture")
    check(pictureOf(part,"series") = path("s","Thumb","thumb"),"where that could give something away it has a picture of the series")
    check(pictureOf(part,"wall") = path("s","Backdrop","wall"),"behind the page stands that of the series")
    part.delete("parentthumbimagetag")
    check(pictureOf(part,"series") = path("s","Backdrop","wall"),"without a wide picture of the series its background will do")
    part.parentBackdropImageTags = []
    check(pictureOf(part,"series") = path("e","Primary","own") and pictureOf(part,"wall") = path("e","Primary","own"),"and with neither its own after all")
    check(backdropOf(part) = "" and backdropOf({id:"m",imageTags:{primary:"a"}}) = "","a poster is no background")
    card = {id:"e",type:"Episode",primary:"own",seriesId:"s",seriesPrimary:"poster",parentThumbItemId:"s",parentThumbImageTag:"thumb",backdrop:"wall",parentBackdropItemId:"s"}
    check(pictureOf(card) = path("s","Primary","poster") and pictureOf(card,"series") = path("s","Thumb","thumb") and pictureOf(card,"wall") = path("s","Backdrop","wall"),"the cards of the plugin follow the same rules")
    film = {id:"m",type:"Movie",imageTags:{primary:"poster",thumb:"thumb"},backdropImageTags:["wall"]}
    check(pictureOf(film) = path("m","Primary","poster") and pictureOf(film,"wide") = path("m","Thumb","thumb") and pictureOf(film,"series") = path("m","Thumb","thumb") and pictureOf(film,"wall") = path("m","Backdrop","wall"),"a film has a picture for every shape")
    check(pictureOf({id:"m",type:"Movie",imageTags:{},backdropImageTags:["wall"]}) = "","a background never stands in for a poster")
    season = {id:"n",type:"Season",imageTags:{},seriesId:"s",seriesPrimaryImageTag:"poster"}
    check(pictureOf(season) = path("s","Primary","poster"),"a season without one has the poster of its series")
    check(pictureOf({id:"x",type:"Movie"}) = "" and pictureOf({id:"x",type:"Movie"},"wide") = "" and pictureOf({id:"x",type:"Movie"},"wall") = "","without any there is none to ask for")
    check(showsEpisodes({useEpisodeImagesInNextUpAndResume:"true"}) and not showsEpisodes({useEpisodeImagesInNextUpAndResume:"false"}) and not showsEpisodes({}) and not showsEpisodes(invalid),"only somebody who asked for them sees pictures of episodes on Home")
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
    check(titleLine(show,words) = "2013 | 1 season", "series facts have a season count instead of an end time")
    check(titleActions(show,words)[0].key = "watched", "a series without episodes offers no play button")
    page = {episodes:titleRow("episodes_in_season","Episodes","wide",[first,second])}
    advanceSeries(page, first, true)
    check(page.target.id = "b" and page.episodes.column = 1, "finishing moves the button and highlight together")
    advanceSeries(page, first, false)
    check(page.target.id = "a" and page.episodes.column = 0, "leaving halfway offers the same episode")
    page = {target:first,episodes:titleRow("episodes_in_season","Episodes","wide",[first,second])}
    advanceSeries(page, second, false)
    advanceSeries(page, second, true)
    takeSeriesBack(page, first)
    check(page.target.id = "b" and page.episodes.column = 1, "another episode has nothing to do with it")
    takeSeriesBack(page, second)
    check(page.target.id = "a" and page.episodes.column = 0, "what is taken back leaves Play as it was before")
    takeSeriesBack(page, second)
    check(page.target.id = "a", "once is enough")
    check(shufflePath("one","person").endsWith("sortBy=Random&limit=100"), "Shuffle asks for a random series order")
    check(shufflePath("one","person","two").endsWith("seasonId=two&sortBy=Random&limit=300"), "a shuffled season stays in that season")
    check(releaseDate("2016-01-30T00:00:00Z",words) = "30 January 2016" and releaseDate("2016",words) = "2016", "the date is readable even with only a year")
    check(episodesOf({items:[first,{id:"m",name:"Later",type:"Episode",locationType:"Virtual"},show]}, "one").count() = 1, "a missing episode cannot start playback")
    gone = {id:"m",name:"Later",type:"Episode",locationType:"Virtual",parentIndexNumber:1,indexNumber:3,userData:{}}
    all = episodesOf({items:[gone,first,second]},"one",true)
    check(all.count() = 3 and episodeIndex(all,invalid,true) > 0 and firstPlayable(all).id = first.id,"it stands in its season, and what to watch is another one")
    check(episodeWords(gone,words).name = "3. Later" and episodeWords(gone,words).detail = "Not on your server","its row says that it is not there")
    check(episodeCaption(gone,words) = "S1 E3 · Not on your server","as its card does")
    gone.premiereDate = "2999-05-04T00:00:00Z"
    check(episodeWords(gone,words).detail = "Comes out 4 May 2999","one that is to come has its day")
    here = {id:"h",name:"Here",type:"Episode",indexNumber:2,runTimeTicks:27000000000&,premiereDate:"2019-05-04T00:00:00Z",communityRating:8.14,overview:"What happens."}
    check(episodeWords(here,words).detail = "45m · 4 May 2019 · 8.1 out of 10" and episodeWords(here,words).story = "What happens.","one that is here says how long and how good it is")
    page = {target:first,episodes:{items:[first,gone,second],column:0}}
    advanceSeries(page,first,true)
    check(page.target.id = second.id and page.episodes.column = 2,"what follows is one that is there")
    check(keysOf(titleActions(gone,words)) = "favorite more" and hasCardMenu(gone) and startChoices(gone,{},words).count() = 0,"it can only be looked at")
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

function offersOf(parts as object) as object
    offers = newOffers()
    items = []
    for each part in parts
        items.push({type:part[0],startTicks:part[1]*10000000#,endTicks:part[2]*10000000#})
    end for
    useParts(offers,items)
    nameParts(offers,invalid,2700,true)
    return offers
end function

' What is offered or passed over at a place in an episode of 45 minutes, or in another video.
function offered(offers as object,at as double,who = {} as object,video = invalid as dynamic) as string
    if video = invalid then video = {length:2700#,episode:true,following:false}
    found = followOffers(offers,at,video,who)
    if found.skipped <> invalid then return "passes "+found.skipped.kind
    if found.offer = invalid then return ""
    if found.offer.kind = "next" then return "next"
    return "skip "+found.offer.part.kind
end function

sub offerChecks()
    usual = [["Outro",2580,2700],["Intro",30,60]]
    offers = offersOf(usual)
    check(offered(offers,29) = "" and offered(offers,30) = "skip Intro" and offered(offers,50) = "skip Intro","an intro can be skipped for as long as it runs")
    check(offered(offers,58) = "" and offered(offers,60) = "","not when too little of it is left")
    offers = offersOf(usual)
    offered(offers,31)
    dismissOffer(offers,{kind:"skip"})
    check(offered(offers,32) = "","nobody is asked twice")
    offered(offers,0)
    check(offered(offers,31) = "skip Intro","until the intro comes round again")
    who = {settings:{segment_intro:["none",1&]}}
    check(offered(offersOf(usual),31,who) = "","nothing about parts that nobody cares about")
    check(offered(offersOf([["Recap",0,30]]),1) = "" and offered(offersOf([["Recap",0,30]]),1,{settings:{segment_recap:["ask",1&]}}) = "skip Recap","a recap is only offered to those who want it")

    who = {settings:{segment_intro:["skip",1&]}}
    offers = offersOf(usual)
    offered(offers,29,who)
    check(offered(offers,31,who) = "passes Intro" and offered(offers,32,who) = "skip Intro","it is passed over once on the way in")
    check(offered(offersOf(usual),45,who) = "passes Intro","also when starting inside it")
    offers = offersOf(usual)
    offered(offers,120,who)
    check(offered(offers,40,who) = "skip Intro","whoever goes back into it can see it, and has a way out")
    for each target in [30,40]
        offers = offersOf(usual)
        offered(offers,120,who)
        jumpInOffers(offers,120,target,who)
        offered(offers,target,who)
        seen = true
        for second = 25 to 59
            if left(offered(offers,second,who),6) = "passes" then seen = false
        end for
        check(seen,"going back to it with a player that begins a little before shows it all")
        jumpInOffers(offers,25,15,who)
        offered(offers,15,who)
        check(offered(offers,30,who) = "passes Intro","it is passed over again after going back further")
    end for
    offers = offersOf(usual)
    offered(offers,120,who)
    jumpInOffers(offers,120,30,who)
    offered(offers,25,who)
    jumpInOffers(offers,25,35,who)
    check(offered(offers,35,who) = "skip Intro","and stays for whoever goes a little ahead in it")
    offers = offersOf(usual)
    offered(offers,10,who)
    jumpInOffers(offers,10,40,who)
    check(offered(offers,40,who) = "passes Intro","whoever jumps ahead into it passes over it")
    check(left(offered(offersOf([["Intro",0,.7]]),0,who),6) <> "passes","what is too short is not worth the jump")

    offers = offersOf([["Intro",30,60],["Intro",31,63]])
    offered(offers,30)
    dismissOffer(offers,{kind:"skip"})
    check(offered(offers,32) = "" and offered(offers,61) = "","two detectors that disagree ask once")
    offers = offersOf([["Intro",30,60],["Intro",58,63]])
    check(followOffers(offers,45,{length:2700#,episode:true},{}).offer.part.last = 63,"the button leads past all of what both found")

    going = {length:2700#,episode:true,following:true}
    offers = offersOf(usual)
    check(offered(offers,2579,{},going) = "" and offered(offers,2580,{},going) = "next","the next episode is offered when the credits start")
    dismissOffer(offers,{kind:"next"})
    check(offered(offers,2581,{},going) = "" and offered(offers,2690,{},going) = "","once hidden it stays away, and so does the question about the credits")
    check(offered(offersOf([["Outro",2400,2460]]),2401,{},going) = "skip Outro","credits with something after them are only skipped")
    check(offered(offersOf(usual),2580,{},{length:0#,episode:true,following:true}) = "skip Outro","nobody knows whether credits end a video of unknown length")
    for each rule in [[720,30],[2700,35],[3600,40]]
        video = {length:rule[0]*1#,episode:true,following:true}
        offers = newOffers()
        check(offered(offers,rule[0]-rule[1]-1,{},video) = "" and offered(offers,rule[0]-rule[1],{},video) = "next" and offered(offers,rule[0]-5,{},video) = "next","the next one is offered "+rule[1].toStr()+" seconds before the end")
    end for
    check(offered(newOffers(),2681,{},going) = "" and offered(newOffers(),525,{},{length:540#,episode:true,following:true}) = "","not with hardly any time left, nor in a short one")
    check(offered(newOffers(),2675,{},{length:2700#,episode:false,following:true}) = "","nor in a film")
    check(not sameOffer({kind:"next",id:"e2"},{kind:"next",id:"e3"}),"another episode is another offer")
    check(sameOffer({kind:"next"},{kind:"next"}) and not sameOffer(invalid,{kind:"next"}) and not sameOffer({kind:"skip",part:{kind:"Intro",first:1}},{kind:"skip",part:{kind:"Outro",first:1}}),"an offer is known again")
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    check(skipWords("Intro",words) = "Skip intro" and skipWords("Outro",words) = "Skip credits" and skipWords("Commercial",words) = "Skip adverts","each kind has its own words")
end sub

' Chapters by their minute in a video of 20 minutes, as the parts found.
function partsNamed(chapters as object,episode = true as boolean) as string
    all = []
    for each entry in chapters
        all.push({startPositionTicks:entry[0]*600000000#,name:entry[1]})
    end for
    found = []
    for each part in namedParts(all,1200,episode)
        found.push(part.kind+" "+int(part.first+.5).toStr()+"-"+int(part.last+.5).toStr())
    end for
    return found.join(", ")
end function

sub chapterChecks()
    check(partsNamed([[0,"Prologue"],[1,"OP"],[2.5,"Part A"],[18,"ED"],[19.5,"Preview"]]) = "Intro 60-150, Outro 1080-1170, Preview 1170-1200","the chapters of an anime")
    check(partsNamed([[0," Recap: "],[1,"opening 2"],[2,"Story"]]) = "Recap 0-60, Intro 60-120","numbers and other signs in the names of chapters")
    check(partsNamed([[0,"Story"],[14,"End Credits"]]) = "Outro 840-1200" and partsNamed([[0,"Story"],[14,"End Credits"],[19.9,"Logos"]]) = "Outro 840-1194","long credits at the end")
    for each story in [[[0,"Story"],[10,"Credits"],[15,"Later"]],[[0,"Intro"],[4,"Story"]],[[0,"The Opening Night"],[1,"Ed"],[2,"Where is Ed?"]],[[0,"Chapter 1"],[19,"Chapter 2"]]]
        check(partsNamed(story) = "","a chapter that is a part of the story is none: "+story[0][1])
    end for
    for each pair in [["Introduction","Ending Theme"],["Opening Theme","Ending Song"],["Main Title & Credits","Closing Theme"],["Part 1 - Opening","Part 4 - Ending"],["OP 1: First Light","ED – Last Light"],["OP1","ED2"],["Vorspann","Abspann"],["Générique de début","Générique de fin"],["Introducción","Créditos"],["Заставка","Титры"],["オープニング","エンディング"],["片頭","片尾"]]
        chapters = [[0,pair[0]],[1.5,"Story"],[19,pair[1]]]
        check(partsNamed(chapters) = "Intro 0-90, Outro 1140-1200" and partsNamed(chapters,false) = "","in an episode only: "+pair[0])
    end for
    for each entry in [["Intro Start","Intro End","Intro"],["Chapter 2: INTRO","End of intro","Intro"],["OP: First Light","OP End","Intro"],["Previously on the show","Recap End","Recap"],["次回予告","Preview End","Preview"]]
        check(partsNamed([[0,entry[0]],[1,entry[1]],[2,"Story"]]) = entry[2]+" 0-60","only the part between "+entry[0]+" and "+entry[1])
    end for
    check(partsNamed([[0,"Opening"],[1,"Main Titles"],[2,"Story"],[17,"Ending"],[19,"Credits"]],false) = "Intro 60-120, Outro 1140-1200","only unambiguous names count in a film")
    offers = offersOf([["Intro",30,60]])
    nameParts(offers,[{name:"Intro",startPositionTicks:0},{name:"Story",startPositionTicks:600000000},{name:"Credits",startPositionTicks:26400000000#}],2700,true)
    check(offers.parts.count() = 2 and offers.parts[0].first = 30 and offers.parts[1].guessed,"chapters only fill in what the server did not find")
    check(offered(offers,2640,{settings:{segment_outro:["skip",1&]}}) = "skip Outro","what only a name says is never passed over unasked")
end sub

' Tracks written as "ger", "ger forced", "ger default external" and so on. Sounds have numbers from 0, subtitles from 10.
function spokenVersion(audio as object, subtitles as object, shown = invalid as dynamic) as object
    streams = []
    for each kind in ["Audio","Subtitle"]
        all = audio
        if kind = "Subtitle" then all = subtitles
        for i = 0 to all.count()-1
            entry = all[i]
            track = {type:kind,index:i,language:entry.split(" ")[0],isDefault:instr(1,entry,"default") > 0,isForced:instr(1,entry,"forced") > 0,isExternal:instr(1,entry,"external") > 0}
            if kind = "Subtitle" then track.index += 10
            if instr(1,entry,"commentary") > 0 then track.title = "Commentary"
            streams.push(track)
        end for
    end for
    return {mediaStreams:streams,defaultAudioStreamIndex:0,defaultSubtitleStreamIndex:shown}
end function

function numberText(value as dynamic) as string
    if value = invalid then return "server"
    return value.toStr()
end function

sub wishChecks()
    check(languageWishes("ger",["eng","","fre"]).join(" ") = "de en fr" and languageWishes("deu",["ger","eng"]).join(" ") = "de en","each language once, however it is written")
    check(languageWishes(invalid,["eng"]).count() = 0 and languageWishes("",["eng"]).count() = 0 and languageWishes("OriginalLanguage",["eng"]).count() = 0,"no others without a first one")
    for each rule in [[["jpn","eng","ger"],"server"],[["jpn","fre","eng"],"2"],[["jpn","fre"],"1"],[["eng","eng default"],"1"],[["jpn","eng commentary","fre"],"2"],[["jpn","eng commentary"],"1"],[["jpn","ita"],"server"]]
        check(numberText(wishedSound(spokenVersion(rule[0],[]),["de","en","fr"])) = rule[1],"the sound of "+rule[0].join(", "))
    end for
    check(wishedSound(spokenVersion(["jpn","eng"],[]),[]) = invalid,"nothing better is known without a wish")
    rules = [
        ["Always","jpn",["ita","fre","eng"],"12"],["Always","jpn",["eng forced","fre"],"11"],["Always","jpn",["ita","fre forced"],"11"]
        ["Always","jpn",["eng default","eng external"],"11"],["Always","jpn",["ita"],"-1"],["Smart","jpn",["fre","eng"],"11"]
        ["Smart","eng",["eng"],"-1"],["Smart","eng",["fre"],"-1"],["Smart","fre",["eng"],"10"],["Smart","ger",["eng","eng forced"],"11"]
        ["Smart","eng",["und","und forced"],"11"],["Smart","jpn",["ita forced"],"-1"],["OnlyForced","jpn",["eng","fre forced"],"11"]
        ["OnlyForced","jpn",["und forced","eng forced"],"11"],["Default","jpn",["eng","fre default","eng default"],"12"]
        ["Default","jpn",["eng default","fre external"],"11"],["Default","jpn",["eng","eng forced"],"11"],["Default","jpn",["eng","fre"],"server"]
        ["Default","jpn",["ita default","eng"],"server"],["None","jpn",["eng default"],"-1"]
    ]
    for each rule in rules
        found = wishedSubtitle(spokenVersion([rule[1]],rule[2]),["de","en","fr"],rule[0],0)
        check(numberText(found) = rule[3],rule[0]+" with "+rule[2].join(", ")+" in "+rule[1])
    end for
    check(wishedSubtitle(spokenVersion(["jpn"],["ger","ger"],11),["de","en"],"Always",0) = invalid,"the server's choice stands in the first language")
    version = spokenVersion(["jpn","eng"],["eng"],10)
    check(wishedSubtitle(version,["en"],"Smart",0) = invalid and wishedSubtitle(version,["en"],"Smart",1) = -1,"it goes by what is heard")

    who = {settings:{audio_language_2:["eng",1&]}}
    wishes = trackWishes({audioLanguagePreference:"ger",subtitleLanguagePreference:"ger",subtitleMode:"Smart"},who)
    picked = {}
    wishTracks(picked,{id:"a"},spokenVersion(["jpn","eng"],["ger"]),wishes)
    check(picked.audio = 1 and picked.subtitle = 10,"what nobody chose follows the languages")
    picked = {audio:0}
    wishTracks(picked,{id:"a"},spokenVersion(["jpn","eng"],[]),wishes)
    check(picked.audio = 0,"what somebody chose stays")
    picked = {}
    wishTracks(picked,{id:"a",userData:{lastPlayedDate:"2026"}},spokenVersion(["jpn","eng"],["ger"]),wishes)
    check(picked.count() = 0,"what was seen before is as the server remembers it")

    languages = languageList([{threeLetterISOLanguageName:"ger",displayName:"German"},{displayName:"None"},{threeLetterISOLanguageName:"eng",displayName:"English"},{threeLetterISOLanguageName:"cat",displayName:"Catalan"}])
    fixed = [{value:"",name:"No preference"}]
    names = []
    for each choice in languageChoices(fixed,languages,["deu",invalid])
        names.push(choice.name)
    end for
    check(names.join(" ") = "No preference German Catalan English","the likely languages come first, the others by name")
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    row = otherLanguageRows("ger","audio",who,languages,words)[0]
    check(row.chosen = "English" and row.leadsOn and row.text.instr("without audio in German") > 0,"the others say what they are for")
    check(otherLanguageRows(invalid,"audio",who,languages,words).count() = 0,"without a first language there are none")
    check(otherLanguagePage("audio",who,invalid,words)[0].chosen = "eng","a language keeps its code until its name is known")
end sub

sub choicesChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    a = {type:"Episode",id:"a",userData:{}}
    b = {type:"Episode",id:"b",userData:{}}
    check(playNext([a]).id = "a" and playNext([]) = invalid and playNext(invalid) = invalid, "the last one has no next button")
    a.seriesId = "show"
    check(followingPath(a,"me") = "/Shows/show/Episodes?startItemId=a&isMissing=false&limit=101&fields=Overview&userId=me","an episode asks for those after it")
    check(followingPath(b,"me") = invalid and followingPath({type:"Movie",id:"f"},"me") = invalid,"a film or an episode without its series asks for nothing")
    after = episodesAfter({items:[a,b,invalid,{name:"no id"}]},a)
    check(after.count() = 1 and after[0].id = "b","the first of them is the episode itself")
    choices = playerActions(a, [{},{}], [{},{}], words, {chapters:3,before:true,following:b})
    keys = []
    for each choice in choices
        keys.push(choice.key)
    end for
    check(keys.join(" ") = "audio subtitles chapters previous next favorite more","the buttons stand in the order of the client")
    check(playerActions(b,[{}],[{}],words,{chapters:0,before:false,following:{type:"Movie"}})[0].label = "Next","what is no episode is just the next one")
    check(episodeBefore({items:[b,a]},a).id = "b" and episodeBefore({items:[a,b]},a) = invalid and episodeBefore({items:[invalid,b]},a) = invalid,"the one before an episode")
    chapters = [{name:"Opening",startPositionTicks:0,imageTag:"x"},{startPositionTicks:6000000000#}]
    rows = chapterChoices(chapters,"film")
    check(rows.count() = 2 and rows[0].picture = "/Items/film/Images/Chapter/0?tag=x&" and rows[1].name = "2" and rows[1].detail = "10:00","chapters have a name, a time and a picture")
    check(chapterAt(rows,599) = 0 and chapterAt(rows,600) = 1,"the one that plays has the tick")
    chapters[0].delete("imageTag")
    check(chapterChoices(chapters,"film")[0].picture = invalid,"without any picture the rows are low")
    many = {id:"film",chapters:[],mediaSources:[{id:"film"},{id:"cut"}]}
    check(hasOwnTimeline(many,"film") and not hasOwnTimeline(many,"cut") and not hasOwnTimeline({id:"e"},"e"),"another version has chapters of its own")
    choices = playerActions(b, [{}], [{}], words, {chapters:1,before:false,following:invalid})
    check(choices.count() = 2 and choices[0].key = "favorite" and choices[1].key = "more", "one sound track and no text need no panels")
    line = seekLine(1000, true, [])
    offers = newOffers()
    useParts(offers, {Items:[{Type:"Intro", StartTicks:10000000, EndTicks:90000000},{Type:"Intro"},invalid,{Type:"Unknown", StartTicks:0, EndTicks:90000000}]})
    addEdges(line, offers.found)
    check(line.edges.count() = 2 and offers.found.count() = 1 and offers.found[0].last = 9, "Skip intro and the mark share the boundaries")
end sub

' A library as it opens, with this many cards beside each other.
function openedList(view as object, columns as integer, tab = 0 as integer) as object
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    grid = libraryList(view,librarySections(view,words),{})
    useSection(grid,tab)
    grid.columns = columns
    grid.size = 3*columns
    return grid
end function

function keysOf(list as object) as string
    keys = []
    for each entry in list
        if isMap(entry) then keys.push(entry.key) else keys.push(entry)
    end for
    return keys.join(" ")
end function

' What the groups on a page of settings are called. One without a name is "-".
function headingsOf(rows as object) as string
    headings = []
    for each row in rows
        if row.begins = "" then headings.push("-") else if row.begins <> invalid then headings.push(row.begins)
    end for
    return headings.join("|")
end function

function has(path as string, part as string) as boolean
    return instr(1,path,part) > 0
end function

sub libraryChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    places = rokuLibraries({Items:[{id:"c",name:"Other",collectionType:"music"},{id:"b",name:"Shows",collectionType:"TvShows"},{id:"a",name:"Films",collectionType:"movies"}]})
    check(places.count() = 3 and places[0].collection = "music" and places[1].collection = "tvshows" and places[2].id = "a", "music, series and films stay in the person's order")
    sets = rokuLibraries([{id:"x",name:"Sets",collectionType:"BoxSets"},{id:"p",name:"Lists",collectionType:"playlists"}])
    check(sets.count() = 2 and sets[0].collection = "boxsets" and sets[1].collection = "playlists","collections and playlists have places in the order of this person")
    check(keysOf(librarySections(places[2],words)) = "films suggestions favorites collections genres studios playlists","a library of films has seven tabs")
    check(keysOf(librarySections(places[1],words)) = "series suggestions upcoming favorites episodes genres studios collections playlists","a library of series has nine")
    check(keysOf(librarySections(places[0],words)) = "suggestions albums albumartists artists playlists songs genres","music has seven of its own")
    check(keysOf(librarySections(sets[0],words)) = "collections favorites genres" and keysOf(librarySections(sets[1],words)) = "playlists favorites","collections and playlists have few")
    path = sectionPath(openedList(sets[0],7),"one",words)
    check(has(path,"includeItemTypes=BoxSet") and has(path,"parentId=x"),"only the requested kind goes on the shelf")
    liked = favoriteQueries("one")
    check(liked[0].kind = "Movie" and liked[1].kind = "Series" and liked.peek().kind = "TvChannel","the heart uses the order of the app")
    for each request in liked
        check(has(request.path,"userId=one") and has(request.path,"isFavorite=true") and has(request.path,"limit=20"),"favourites are limited and belong to the person who asked")
    end for
    mixed = rokuLibraries([{id:"r",name:"Kept",type:"CollectionFolder"},{id:"m",name:"Videos",collectionType:""},{id:"x",name:"Incomplete"}])
    check(mixed.count() = 2,"a recordings folder keeps its own name without guessing the kind of an incomplete view")
    recorded = {type:"Recording",id:"k",name:"Kept"}
    check(playable(recorded) and validLibraryPage([recorded]),"a saved programme opens like a film")
    page = listPage(invalid,{name:"Recorded"},{key:"contents",contents:"Recordings",shape:"wide"},{})
    path = sectionPath(page,"one",words)+orderQuery(page,words)+pagingQuery(21,21)
    check(instr(1,path,"/LiveTv/Recordings?userId=one&isInProgress=false") = 1 and has(path,"startIndex=21"),"the next page asks for completed recordings")
    check(listShape(page) = "wide" and listTools(page,words).count() = 0,"recordings have nothing to choose above them")
    grid = openedList(places[1],7)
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
    grid.pages["0"] = {items:[{id:"bad",type:"Movie"},{name:"Missing ID",type:"Movie"},{id:"x",name:"Good",type:"Movie"}]}
    check(not validLibraryPage(grid.pages["0"].items) and not validLibraryPage([{id:" ",name:"Title",type:"Movie"}]), "a malformed library page offers a retry without compacting its offsets")
    check(validLibraryPage([grid.pages["0"].items[2]]) and validLibraryPage([]), "a named film and an empty library are valid answers")
    check(gridCard(grid,0) = invalid and gridCard(grid,1) = invalid and gridCard(grid,2).id = "x", "missing names and IDs never reach letters or Play and later cards keep their positions")
    check(letterPlace(grid, 938, 12) = 938 and letterPlace(grid,5000,0) = 4999, "a letter jumps by count even when the letter is absent")
    grid.left.descending = true
    check(letterPlace(grid,938,12) = 4050, "letters run backwards too without fetching earlier pages")
end sub

sub orderChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    films = openedList({id:"f",collection:"movies"},7)
    check(orderQuery(films,words) = "&sortBy=SortName&sortOrder=Ascending" and inNameOrder(films),"films begin in the order of their names")
    chooseOrder(films,"name",words)
    check(isTurned(films,words) and orderQuery(films,words) = "&sortBy=SortName&sortOrder=Descending","the same order once more turns it around")
    chooseOrder(films,"added",words)
    check(orderQuery(films,words) = "&sortBy=DateCreated,SortName&sortOrder=Descending" and not inNameOrder(films),"what was added last comes first")
    chooseOrder(films,"added",words)
    check(not isTurned(films,words),"and turns to the oldest")
    chooseOrder(films,"random",words)
    chooseOrder(films,"random",words)
    check(films.left.descending = invalid and instr(1,mixedPath(films,"one",words),"/Items?userId=one&parentId=f") = 1 and has(mixedPath(films,"one",words),"sortBy=Random"),"random has no direction and asks for its order once")
    memory = films.memory
    useSection(films,2)
    check(films.left.order = "name","each tab has its own order")
    useSection(films,0)
    check(films.left.order = "random","and finds it as it was left")
    again = libraryList({id:"f",collection:"movies"},films.sections,memory)
    check(again.left.order = "random","also when someone comes back to the library")
    episodes = openedList({id:"s",collection:"tvshows"},7,4)
    check(orderQuery(episodes,words) = "&sortBy=SeriesSortName,SortName&sortOrder=Ascending" and has(sectionPath(episodes,"one",words),"isMissing=false"),"episodes stay with their series, and what is not there is left out")
    check(listShape(episodes) = "wide" and not hasLetters(episodes,0),"episodes are wide and have no letters")
    songs = openedList({id:"m",collection:"music"},1,5)
    check(orderQuery(songs,words) = "&sortBy=Album,SortName&sortOrder=Ascending" and listShape(songs) = "songRows","songs begin with their albums")
    folders = listPage(films,{id:"d",name:"Folder"},folderSection("Folder"),{})
    check(has(orderQuery(folders,words),"sortBy=IsFolder,SortName&sortOrder=Ascending,Ascending") and not has(sectionPath(folders,"one",words),"recursive"),"folders stand before the rest, one level at a time")
    check(folders.parent.view.id = "f" and folders.heading = "Folder","a page knows the list it came from")
    ordered = inOrder(["a","b","c","d"],1,3,[{id:"d"},{id:"b"}])
    check(ordered.count() = 3 and ordered[0].id = "b" and ordered[1] = invalid and ordered[2].id = "d","a random page has its own order, with a gap for what is gone")
    films.starts = "B"
    check(isNarrowed(films) and hasLetters(films,40),"letters stay while one is chosen")
    films.starts = invalid
    films.total = 39
    check(not hasLetters(films,40),"a short list has none")
end sub

sub filterChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    choices = toggleChoice({},"status","IsPlayed","IsUnplayed")
    choices = toggleChoice(choices,"status","IsFavorite",invalid)
    check(choices.status.join(" ") = "IsPlayed IsFavorite","a group can have several choices")
    choices = toggleChoice(choices,"status","IsUnplayed","IsPlayed")
    check(choices.status.join(" ") = "IsFavorite IsUnplayed","nothing is watched and unwatched at once")
    check(chosenWords(choices,"status",{},words) = words.filter_is_favorite+", "+words.filter_is_unplayed and chosenWords(choices,"years",{},words) = words.any,"a group says what was chosen in it")
    check(toggleChoice({years:["1999"]},"years","1999",invalid).count() = 0,"a group without choices is gone")
    check(chosenWords({audio:["ger"]},"audio",{ger:"German"},words) = "German","a language has its name")
    films = openedList({id:"f",collection:"movies"},7,2)
    films.left.choices = choices
    path = sectionPath(films,"one",words)
    check(has(path,"filters=IsFavorite,IsUnplayed") and not has(path,"IsFavorite,IsFavorite"),"the tab and the choices ask once for each")
    films.left.choices = {genres:["Drama","War, Peace"],years:["1999","2001"],video:["uhd","BluRay"],audio:["ger","eng"],features:["trailers"]}
    path = sectionPath(films,"one",words)
    check(has(path,"genres=Drama%7CWar%2C%20Peace") and has(path,"years=1999,2001") and has(path,"audioLanguages=ger,eng"),"names with a comma stay whole")
    check(has(path,"is4K=true") and has(path,"videoTypes=BluRay") and has(path,"hasTrailer=true"),"each choice asks in its own way")
    check(missingQuery({}) = "&isMissing=false" and missingQuery({episodes:["missing"]}) = "&isMissing=true&isUnaired=false" and missingQuery({episodes:["unaired"]}) = "&isUnaired=true" and missingQuery({episodes:["missing","unaired"]}) = "&isMissing=true","episodes that are not there come only when asked for")
    check(keysOf(filterGroups(films.sections[0])) = "status features video genres studios years ratings tags audio subtitles" and filterGroups(films.sections[5]).count() = 0,"films have all groups and studios none")
    check(offeredChoices("years",{Years:[1999,2020]})[0].value = "2020" and offeredChoices("studios",{Items:[{name:"A"},{}]}).count() = 1,"the newest years come first, and what has no name is left out")
    check(offeredChoices("audio",{AudioLanguages:[{name:"German",value:"ger"}]})[0].name = "German" and offeredChoices("genres",invalid).count() = 0,"languages come with their names")
    check(instr(1,choicesPath(films,"audio","one"),"/Items/Filters2?") = 1 and instr(1,choicesPath(films,"studios","one"),"/Studios?") = 1 and instr(1,choicesPath(films,"tags","one"),"/Items/Filters?") = 1,"each group knows where its choices are")
end sub

sub listToolChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    films = openedList({id:"f",collection:"movies"},7)
    check(keysOf(listTools(films,words)) = "order filter look search","nothing can be played before the list is here")
    films.total = 2
    check(keysOf(listTools(films,words)) = "order filter look play shuffle surprise search","films have all tools")
    check(has(playablePath(films,"one",words,true),"sortBy=Random") and has(playablePath(films,"one",words,false),"limit=300"),"what plays has an end")
    series = openedList({id:"s",collection:"tvshows"},7)
    series.total = 1
    check(keysOf(listTools(series,words)) = "order filter look play shuffle search" and has(playablePath(series,"one",words,false),"includeItemTypes=Episode"),"one series is no surprise, and its episodes play")
    series.left.choices = {genres:["Drama"]}
    check(playablePath(series,"one",words,false) = "" and listTools(series,words)[1].label = words.filter_count.replace("{count}","1"),"part of a list of series has no episodes of its own")
    albums = openedList({id:"m",collection:"music"},7,1)
    albums.total = 3
    check(keysOf(listTools(albums,words)) = "shuffle order filter","all albums can be mixed")
    genre = listPage(albums,{name:"Baroque"},albumSection(words),{})
    genre.whole = {id:"g",type:"MusicGenre"}
    genre.about = "genreIds=g"
    genre.total = 1
    check(keysOf(listTools(genre,words)) = "play shuffle mix order filter" and has(sectionPath(genre,"one",words),"genreIds=g"),"a genre plays as a whole")
    path = surprisePath(films,"one",words,false)
    check(has(path,"filters=IsUnplayed") and has(path,"limit=2") and films.left.choices.count() = 0,"a surprise is something new and leaves the filters alone")
    check(has(surprisePath(films,"one",words,true),"filters=IsPlayed"),"or something seen, once there is nothing new")
    films.left.choices = {status:["IsPlayed"]}
    check(surprisePath(films,"one",words,true) = "" and has(surprisePath(films,"one",words,false),"filters=IsPlayed"),"unless someone chose which")
end sub

sub libraryRowChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    films = {id:"f",name:"Films",collection:"movies"}
    parts = rowParts("suggestions",films,"one",words)
    check(parts.count() = 3 and parts[0].kind = "continue_watching" and has(parts[0].path,"parentId=f") and parts[2].kind = "advice","films suggest what was begun, what is new and what is alike")
    parts = rowParts("suggestions",{id:"s",name:"Series",collection:"tvshows"},"one",words)
    check(parts.count() = 4 and parts[1].kind = "next_up" and parts[3].kind = "watched","series have the next episodes as well")
    check(rowParts("suggestions",{id:"m",name:"Music",collection:"music"},"one",words).count() = 6,"music has six rows")
    advice = adviceRows([{baselineItemName:"Hero",recommendationType:"SimilarToRecentlyPlayed",items:[{id:"a",name:"A"},{id:"b"}]},{baselineItemName:"Jo",recommendationType:"HasDirectorFromRecentlyPlayed",items:[]},7],words)
    check(advice.count() = 2 and advice[0].title = words.because_watched.replace("{name}","Hero") and advice[0].items.count() = 1 and advice[1].title = words.directed_by.replace("{names}","Jo"),"each row says why it is there")
    found = lastSeries({items:[{seriesId:"1",seriesName:"One"},{seriesId:"1"},{seriesId:"2"},{},{seriesId:"3"},{seriesId:"4"}]})
    check(found.last.count() = 3 and found.last[0].name = "One" and found.known.count() = 4,"the three series watched last lead to others")
    rows = [titleRow("like","One","poster",[{id:"1"},{id:"5"},{id:"6"},{id:"7"},{id:"8",userData:{played:true}}]),titleRow("like","Two","poster",[{id:"5"},{id:"6"},{id:"9"}])]
    rows = siftRows(rows,found.known)
    check(rows.count() = 1 and rows[0].items.count() = 3,"what someone knows is no suggestion, and a short row is no help")
    genres = genreRows([{id:"g",name:"Drama"},{id:"h"}],films,"one",words)
    check(genres.count() = 1 and genres[0].items[0].type = "All" and has(genres[0].path,"genreIds=g") and has(genres[0].path,"limit=12"),"a genre begins with the way to all of it")
    days = dayRows([{id:"a",name:"A",premiereDate:"2026-12-30T00:00:00Z"},{id:"b",name:"B",premiereDate:"2026-12-30T21:00:00Z"},{id:"c",name:"C",premiereDate:"2026-12-31T00:00:00Z"},{id:"d",name:"D"}])
    check(days.count() = 2 and days[0].items.count() = 2 and days[1].day = "2026-12-31","each day has a row")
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
        path = searchPath("numbers",{id:"library",collection:"movies"},"one",start)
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
    check(searchKinds({collection:"movies"},true).count() = 1 and instr(1,searchPath("suggestions",{id:"films",collection:"movies"},"one"),"Movie,Series") = 0, "a films library asks for film suggestions alone")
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
    check(pictureOf(song) = "/Items/album/Images/Primary?tag=cover&", "a song uses the cover of its own album")
    stream = songStream("https://test","a","device")
    check(instr(1,stream,"/Audio/a/stream.mp3?") > 0 and instr(1,stream,"api_key") = 0, "a song asks for an MP3 stream with credentials kept in the header")
    check(searchKinds({collection:"tvshows"},false).join(",") = "Series,Episode", "a series library keeps other places out until Everywhere")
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
    longer = [{number:"101"},{number:"102"}]
    match = numberMatches(longer,"10")
    check(match.rows.count() = 0 and match.more,"even after OK, ten cannot choose 101")
    parts = [{number:"010-01"},{number:"10.02"}]
    check(numberMatches(parts,"10").rows.count() = 2 and numberMatches(parts,"102").rows[0] = 1,"ten offers its subchannels and 102 reaches ten point two")
    check(numberMatches(parts,"10-2").exact = 1,"a dash and a point both separate padded digits")
    parts.push({number:"102"})
    parts.push({number:"10"})
    check(numberMatches(parts,"10").rows.count() = 1 and numberMatches(parts,"10.").rows.count() = 2,"ten wins unless a separator asks for subchannels")
    check(numberMatches(parts,"102").rows[0] = 2 and numberMatches(parts,"102").rows[1] = 1,"the whole number comes before the joined digits")
    check(numberMatches(longer,"0").more,"a leading zero waits for digits")
    guideCalendarChecks()
    gap = [{id:"news",first:1800,last:2100}]
    tiles = guideTiles(gap,0,4000)
    check(tiles[0].cell = invalid and tiles[0].last = 1800 and tiles[1].first = 1800,"a half-hour gap ends where the first programme starts")
    check(tiles.count() = 4 and tiles[2].first = 2100 and tiles[2].last = 3600,"gaps after a short bulletin end on the half hour")
    check(guideStep(gap,2150,1) = 3600 and guideStep(gap,3700,-1) = 3599,"moving through gaps follows the painted edges")
    tv = {channels:[{id:"a"}],blocks:{}}
    tv.blocks[scheduleKey(0,0)] = {rows:{a:guideShows([{id:"new",first:600,last:800},{id:"old",first:100,last:1200}])}}
    shows = showsBetween(tv,0,0,1500)
    check(atTime(shows,599).last = 600 and atTime(shows,600).id = "new" and atTime(shows,850) = invalid,"the later programme cuts off the earlier one even for OK and the band")
    check(atTime(showsBetween(tv,0,850,1),850) = invalid,"the old show does not return after a shorter overlap")
    tv.blocks[scheduleKey(0,0)] = {rows:{a:[{id:"long",first:14300,last:15000}]}}
    tv.blocks[scheduleKey(0,14400)] = {rows:{a:guideShows([{id:"long",first:14300,last:15000},{id:"short",first:14500,last:14700}])}}
    tiles = guideTiles(showsBetween(tv,0,14300,700),14300,15000)
    check(tiles.count() = 3 and tiles[0].last = 14500 and tiles[1].cell.id = "short" and tiles[2].cell = invalid,"the later block shortens a programme that crosses the boundary before a short bulletin")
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
    tunerOrderChecks()
    leaseChecks()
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
    places = rokuLibraries([{id:"f",name:"Films",collectionType:"movies"},{id:"live",name:"TV",collectionType:"livetv"},{id:"s",name:"Series",collectionType:"tvshows"}])
    check(places[1].live and places[2].collection = "tvshows","Live TV keeps its place between the person's libraries")
    names = {guide:"Guide",programmes:"Shows",channels:"Channels",recordings:"Saved",schedule:"Planned",series:"Series"}
    watcher = {words:names,place:2,tab:"guide",filled:{}}
    check(liveTabs(watcher).count() = 3,"whoever may not record finds no empty places")
    watcher.filled.schedule = true
    check(liveTabs(watcher).peek().key = "schedule" and liveTabs(watcher).count() = 4,"a place with something in it is there for everybody")
    watcher.canRecord = true
    check(liveTabs(watcher).peek().label = "Series" and liveTabs(watcher).count() = 6,"whoever may record finds all places")
    watcher.player = {}
    check(liveTabs(watcher).peek().key = "channels","recordings never cover a picture that plays")
end sub

' What a menu says, in one line.
function choicesNamed(choices as object) as string
    names = []
    for each choice in choices
        names.push(choice.name)
    end for
    return names.join(", ")
end function

sub broadcastMenuChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    first = guideTime("2026-12-30T20:00:00Z")
    item = {id:"p",type:"Program",name:"Boats",channelId:"c",startDate:guideIso(first),endDate:guideIso(first+3600),isSeries:true}
    facts = {page:"",now:first+60,records:true}
    for each example in [
        {now:first+60,said:"Watch, Record, Record the series, Details, More on this channel"}
        {now:first-60,said:"Record, Record the series, Details, More on this channel"}
        {now:first+3600,said:"Details, More on this channel"}
        {now:first+60,records:false,said:"Watch, Details, More on this channel"}
        {now:first+60,timer:"t",rule:"r",said:"Live, From the start, Stop recording, Series recording options, Don't record the series, Details, More on this channel"}
        {now:first-60,timer:"t",said:"Don't record, Recording options, Record the series, Details, More on this channel"}
    ]
        facts.now = example.now
        facts.records = example.records <> false
        item.timerId = example.timer
        item.seriesTimerId = example.rule
        said = choicesNamed(cardChoices(item,facts,words))
        check(said = example.said,"the menu of a programme: " + example.said + " but it says " + said)
    end for
    facts.now = first+60
    item.timerId = invalid
    item.brief = true
    check(choicesNamed(cardChoices(item,facts,words)) = "Watch, Details, More on this channel","a card that does not say what is planned offers nothing about it yet")
    item.brief = invalid
    item.channelId = invalid
    check(cardChoices(item,facts,words).peek().key = "details","without a channel its page comes last")
    item.channelId = "c"
    check(hasCardMenu(item) and not hasCardMenu({id:"p",type:"Program",name:"News"}),"a programme without times has no menu")
    back = programmeCell(showingCard(programmeCell(item)))
    check(back.id = "p" and back.first = first and back.last = first+3600 and back.channel = "c" and back.series and not back.recording,"what the guide keeps can be a card again")
    running = plannedCell({id:"t",programId:"p",name:"Boats",channelId:"c",startDate:item.startDate,endDate:item.endDate,status:"InProgress"})
    check(programmeCell(showingCard(running)).recording,"also when it is being recorded before it begins")
    channel = {id:"c",type:"TvChannel",name:"One",userData:{isFavorite:true}}
    check(hasCardMenu(channel) and choicesNamed(cardChoices(channel,facts,words)) = "Watch, Remove from favourites, What's coming up","a channel has a menu")
    check(choicesNamed(cardChoices({id:"r",type:"SeriesTimer",name:"Boats"},facts,words)) = "Series recording options, Don't record the series","so has what is recorded of a series")
    check(mayRecord({enableLiveTvManagement:true}) and mayRecord({isAdministrator:true}) and not mayRecord({}) and not mayRecord(invalid),"who may record")
end sub

sub planChecks()
    words = {watch:"Watch",watch_live:"Live",watch_from_start:"Start",record:"Record",recording_stop:"Stop",recording_cancel:"Cancel",recording_options:"Options",
        record_series:"Series",series_recording_options:"Rule",series_recording_cancel:"No rule",channel_open:"More",recording_now:"Now",recording_will:"Will",recording_skipped:"Not",
        recording_on_time:"On time",minutes_one:"{count} minute",minutes_other:"{count} minutes",recording_start_early:"Early",recording_stop_late:"Late",
        rule_new_only:"New",rule_all_episodes:"Every",rule_any_channel:"Any",rule_any_time:"Whenever",rule_about_time:"About {time}",rule_episodes:"Record",rule_skip_library:"Skip",
        channel:"Channel",rule_time:"Time",rule_keep:"Keep",rule_keep_all:"All",episode_count_one:"{count} episode",episode_count_other:"{count} episodes",on:"On",off:"Off"}
    ' What each showing offers: when it is, what is planned, and the actions in their order.
    for each example in [
        {first:10,last:20,may:"watch channel",does:"watch record channel"}
        {first:10,last:20,timer:"t",may:"watch fromStart channel",does:"watch fromStart stop channel"}
        {first:10,last:20,timer:"t",rule:"r",series:true,may:"watch fromStart channel",does:"watch fromStart stop rule cancelRule channel"}
        {first:20,last:30,may:"channel",does:"record channel"}
        {first:20,last:30,series:true,may:"channel",does:"record recordSeries channel"}
        {first:20,last:30,timer:"t",may:"channel",does:"cancel options channel"}
        {first:20,last:30,timer:"t",series:true,may:"channel",does:"cancel options recordSeries channel"}
        {first:20,last:30,rule:"r",series:true,may:"channel",does:"record rule cancelRule channel"}
        {first:20,last:30,timer:"t",recording:true,may:"channel",does:"stop channel"}
        {first:1,last:9,series:true,may:"channel",does:"channel"}
        {first:1,last:9,rule:"r",series:true,may:"channel",does:"rule cancelRule channel"}
    ]
        cell = {channel:"c",live:false,fresh:false,series:example.series = true,recording:example.recording = true,first:example.first,last:example.last,timer:example.timer,rule:example.rule}
        for each allowed in [false,true]
            offered = []
            for each action in showingActions(cell,15,allowed,words)
                offered.push(action.key)
            end for
            expected = example.may
            if allowed then expected = example.does
            check(offered.join(" ") = expected,"a showing from "+example.first.toStr()+" offers "+expected+" and not "+offered.join(" "))
        end for
    end for
    check(planWord({first:20,last:30,timer:"t",rule:"r"},15,words) = "Will" and planWord({first:20,last:30,rule:"r"},15,words) = "Not","a rule can leave one showing out")
    check(planWord({first:20,last:30},15,words) = "" and planWord({first:10,last:30,timer:"t"},15,words) = "Now","what is planned counts as running once it is on")
    check(namesThatFit([100,100,100],40,10,320) = 3 and namesThatFit([100,100,100],40,10,319) = 2 and namesThatFit([100,100,100],40,10,20) = 0,"names give way from the last one on")
    timer = parseJson("{""Id"":""t"",""Name"":""Boats"",""ChannelId"":""c"",""ChannelName"":""One"",""StartDate"":""2026-12-30T20:00:00Z"",""EndDate"":""2026-12-30T21:00:00Z"",""ProgramId"":""p"",""SeriesTimerId"":""r"",""ProgramInfo"":{""Id"":""old"",""Name"":""Old"",""IsSeries"":true,""IsRepeat"":false,""ParentIndexNumber"":2,""IndexNumber"":5}}")
    cell = plannedCell(timer)
    check(cell.id = "p" and cell.name = "Boats" and cell.timer = "t" and cell.rule = "r" and cell.channelName = "One" and cell.fresh and cell.detail = "S2 E5","a timer is shown as its programme with the timer's own times")
    byHand = plannedCell({id:"t2",name:"By hand",channelId:"c",startDate:"2026-12-30T18:00:00Z",endDate:"2026-12-30T19:00:00Z"})
    check(byHand.id = byHand.timer,"a timer without a programme keeps its own number")
    check(plannedCell({id:"t3"}) = invalid and plannedCell("no") = invalid,"a timer without times has no place in a list of them")
    both = plannedCells([{items:[timer]},{items:[{id:"t2",name:"By hand",channelId:"c",startDate:"2026-12-30T18:00:00Z",endDate:"2026-12-30T19:00:00Z"},timer]}])
    check(both.count() = 2 and both[0].id = "t2" and both[1].id = "p","the soonest is first, and what runs is there only once")
    check(planNumbers([0,1,5],5).count() = 3 and planNumbers([0,1,5],3)[2] = 3 and planNumbers([0,1,5],9)[3] = 9,"a number of somebody else's choice stands among the usual ones")
    rule = parseJson("{""Id"":""r"",""Name"":""Boats"",""ChannelName"":""One"",""RecordNewOnly"":true,""RecordAnyTime"":false,""RecordAnyChannel"":false,""SkipEpisodesInLibrary"":true,""KeepUpTo"":4,""PrePaddingSeconds"":60,""PostPaddingSeconds"":0}")
    check(ruleLine(rule,"20:15",words) = "New   One   About 20:15" and ruleLine({recordAnyTime:true,recordAnyChannel:true},"20:15",words) = "Every   Any   Whenever","a rule says in a line what it records")
    said = []
    for each row in ruleRows(rule,"20:15",words)
        line = row.name
        if row.detail <> invalid then line += "="+row.detail
        said.push(line)
    end for
    check(said.join(",") = "Record=New,Skip=On,Channel=One,Time=About 20:15,Keep=4 episodes,Early=1 minute,Late=On time,No rule","every option of a rule shows what is in force")
end sub

' Plays the server: names an entry after its title and takes the first with that name, also for the one it goes behind.
function afterChange(order as string, hidden as string, edit as object) as string
    ids = order.split(" ")
    job = {document:"playlist",user:"a",edit:edit}
    edit.list = "l"
    result = invalid
    asked = []
    while result = invalid
        request = playlistRequest(job)
        asked.push(request.path)
        if asked.count() > 12 then return "endless"
        if request.method = "DELETE"
            kept = []
            for each id in ids
                if id <> edit.item then kept.push(id)
            end for
            ids = kept
            result = playlistAnswer(job,204,invalid)
        else if request.body <> invalid
            if request.body["Ids"] <> invalid
                ids = request.body["Ids"]
            else
                target = val(request.path.split("/Move/")[1])
                moveOnServer(ids,hidden,edit.item,target)
            end if
            result = playlistAnswer(job,204,invalid)
        else if asked.count() = 1
            answer = {}
            answer["ItemIds"] = []
            answer["ItemIds"].append(ids)
            result = playlistAnswer(job,200,answer)
        else
            seen = []
            for each id in ids
                if instr(1,hidden,id) = 0 then seen.push({id:id})
            end for
            result = playlistAnswer(job,200,{items:seen,totalRecordCount:seen.count()})
        end if
    end while
    if result <> 200 then return result.toStr()
    return ids.join(" ")
end function

sub moveOnServer(ids as object, hidden as string, item as string, target as integer)
    seen = []
    here = -1
    for i = 0 to ids.count()-1
        if instr(1,hidden,ids[i]) = 0 then seen.push(ids[i])
        if here < 0 and ids[i] = item then here = i
    end for
    behind = seen[intAtLeast(target-1,0)]
    ids.delete(here)
    place = 0
    if target > 0
        for i = 0 to ids.count()-1
            if ids[i] = behind
                place = i+1
                exit for
            end if
        end for
        if behind = item then place = here+1
    end if
    kept = []
    kept.append(ids)
    ids.clear()
    for i = 0 to kept.count()
        if i = place then ids.push(item)
        if i < kept.count() then ids.push(kept[i])
    end for
end sub

sub playlistChecks()
    check(afterChange("a b c d","",{item:"d",first:3,last:0}) = "d a b c","an entry goes to the top")
    check(afterChange("a b c d","",{item:"b",first:1,last:0}) = "b a c d","and up by one")
    check(afterChange("a b c a","",{item:"a",first:3,last:0}) = "a a b c","of two alike, the chosen one moves")
    check(afterChange("a b c a","",{item:"a",first:0,last:2}) = "b c a a","also down")
    check(afterChange("a b c a","",{item:"a",first:3}) = "a b c","taking one of two out leaves the other")
    check(afterChange("a b c","",{item:"b",first:1}) = "a c","what is there once is taken out by its name")
    check(afterChange("a b c","",{item:"x",first:1,last:0}) = "a b c","what someone else took out is left alone")
    check(afterChange("a b c","",{item:"b",first:1,last:1}) = "a b c","staying in place asks for nothing")
    check(afterChange("a h b h a","h",{item:"a",first:2}) = "409","two alike in a list with hidden titles are not touched, or those would be gone for everyone")
    steps = playlistSteps({list:"l",item:"a",first:0,last:1},["a","h","i","b"],[0,3],false)
    check(steps.count() = 3 and steps[2].path = "/Playlists/l/Items/a/Move/1","on its way down each request passes one hidden title")
    left = {unplayedItemCount:3}
    check(unwatchedIn({type:"BoxSet",userData:left}) = 3 and unwatchedIn({type:"Playlist",mediaType:"Video",userData:left}) = 3,"collections and playlists say how much is left")
    check(unwatchedIn({type:"Playlist",mediaType:"Audio",userData:left}) = invalid and unwatchedIn({type:"Movie",userData:left}) = invalid and unwatchedIn({type:"Series"}) = invalid,"music does not")
    check(listShape(openedList({id:"p",collection:"playlists"},6)) = "square" and listShape(openedList({id:"b",collection:"boxsets"},7)) = "poster","playlists have square covers")
    check(afterChange("a h b c","h",{item:"b",first:1}) = "a h c","a hidden title stays when another is taken out")
    job = {document:"playlist",user:"a",edit:{list:"l",item:"b",first:1}}
    for each pair in [["Hello","Hello"],["<h1>Hi</h1> you<br/>there","Hi you"+chr(10)+"there"],["## Rules"+chr(10)+"> be *kind* and **calm**","Rules"+chr(10)+"be kind and calm"],["![logo](x.png) [here](y)","logo here"],["snake_case_name","snake_case_name"],[invalid,""],["  ",""]]
        check(unformatted(pair[0]) = pair[1],"plain words are left of "+formatJson(pair[0])+": "+unformatted(pair[0]))
    end for
    small = {fontSize:14,height:1.2,fontWeight:400}
    check(noticeLines("One"+chr(10)+"Two"+chr(10)+"Three"+chr(10)+"Four",400,3,small).join("|") = "One|Two|Three…","a notice has three lines at most, and says when there is more")
    check(noticeLines("One"+chr(10)+chr(10)+"Two",400,3,small).join("|") = "One|Two","paragraphs begin lines of their own")
    for each status in [-7,0,502,503,504]
        check(isAway(status) and not isOdd(status) and loadWords(status,{error_server_unreachable:"away"}) = "away" and failureWords(status,{error_server_unreachable:"away"}) = "away","with "+status.toStr()+" the server is away")
    end for
    for each status in [200,403,404,500,501]
        check(not isAway(status),"with "+status.toStr()+" it is there")
    end for
    check(isStillAway(0,503) and not isStillAway(500,503) and not isStillAway(503,500) and not isStillAway(invalid,0),"only a second outage is no news")
    book = {size:10,index:12,total:40,pages:{"0":{items:[]},"1":{failed:true,status:0},"2":{failed:true,status:500},"3":{failed:true,status:0}}}
    check(formatJson(lostPages(book)) = "[10]" and lostPages(book).count() = 0,"the pages in sight that an outage took are asked for once")
    check(playlistAnswer(job,503,invalid) = 503,"without the order nothing is changed")
    job = {document:"playlist",user:"a",edit:{list:"l",item:"b",first:1}}
    check(playlistAnswer(job,200,{itemIds:["a",7]}) = 500,"nor with a broken one")
    d = {documents:[{kind:"document",document:"playlist",turn:3,index:0,server:"s",user:"a",auth:"x",edit:{list:"l",item:"b",first:0}}]}
    request = nextDocument(d)
    check(request.url = "s/Playlists/l" and request.kind = "document" and nextDocument(d) = invalid,"a change to a playlist waits its turn with the other documents")
    check(documentAnswer(d,200,{itemIds:["b"]}) = invalid and nextDocument(d).url = "s/Playlists/l/Items?limit=0&userId=a","it goes on until it is done")
    check(documentAnswer(d,200,{items:[],totalRecordCount:1}) = invalid,"everything is in sight")
    request = nextDocument(d)
    check(request.method = "DELETE" and request.url = "s/Playlists/l/Items?entryIds=b","the entry is named")
    reply = documentAnswer(d,204,invalid)
    check(reply.kind = "entryChange" and reply.status = 200 and reply.turn = 3 and d.documents.count() = 0,"then the page hears of it")
end sub

sub entryChecks()
    words = {items_one:"{count} item",items_other:"{count} items",runtime_minutes:"{minutes}m",runtime_hours:"{hours}h {minutes}m",runtime_whole_hours:"{hours}h"}
    check(entryFacts(1,{},words) = "1 item" and entryFacts(3,{runTimeTicks:3600000000#},words) = "3 items · 6m","one item is not several")
    line = entryWords({type:"Audio",name:"Aria",artists:["Bach","Gould","Third"],album:"Variations",runTimeTicks:350000000#},true,words)
    check(line.name = "Aria" and line.detail = "Bach · Gould · Variations" and line.length = "0:35","a song names two artists, its album and the exact length")
    line = entryWords({type:"Episode",name:"Boats",seriesName:"Harbour",parentIndexNumber:1,indexNumber:2,runTimeTicks:1200000000#},false,words)
    check(line.name = "Harbour" and line.detail = "S1 E2 · Boats" and line.length = "2m","an episode names its series first")
    check(entryWords({type:"Movie",name:"Spring",productionYear:2019},false,words).detail = "2019","a film names its year")
    order = ""
    for i = 0 to 4
        order += carriedFrom(i,{first:1,last:3}).toStr()+carriedFrom(i,{first:3,last:1}).toStr()+" "
    end for
    check(order = "00 23 31 12 44 ","the others make room up and down")
    book = entryBook(60)
    book.total = 200
    for each part in ["0","1","3"]
        items = []
        for i = 0 to 49
            kind = "Audio"
            if i = 10 then kind = "Movie"
            items.push({id:part+"-"+i.toStr(),name:"n",type:kind})
        end for
        book.pages[part] = {items:items}
    end for
    songs = loadedSongs(book,60)
    check(songs.items.count() = 98 and songs.next = 100 and songs.items[songs.index].id = "1-11","the queue begins with what stands around the chosen song and leaves out what is no song")
end sub

' As language.dart and format.dart in packages/core.
sub dateChecks()
    check(dateOrder("yearFirst","en_US") = "yearFirst","what somebody chose counts everywhere")
    check(dateOrder("automatic","en_US") = "monthFirst" and dateOrder("automatic","en_CA") = "monthFirst" and dateOrder("automatic","en_GB") = "dayFirst","otherwise the country decides")
    check(dateOrder("automatic","fr_CA") = "dayFirst" and dateOrder("automatic","") = "dayFirst" and dateOrder("automatic",invalid) = "dayFirst","as long as it speaks English")
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    words["dateOrder"] = "monthFirst"
    check(releaseDate("2016-01-30T00:00:00Z",words) = "January 30, 2016" and dayText(5,1,1,words) = "Friday, January 1","both ways to write a day follow it")
    check(releaseDate("2016-01-30T00:00:00Z",words,"yearFirst") = words.date_year_first.replace("{year}","2016").replace("{month}","January").replace("{day}","30"),"a choice shows its own order")
    check(isOrdinary("Sh" + chr(333) + "gun") and not isOrdinary("Am" + chr(233) + "lie") and not isOrdinary("Alien"),"the few letters the other typeface lacks come from the usual one")
    m.look = clientLook()
    style = {fontWeight:400,fontSize:20}
    usual = textWidth("Wide words",style)
    m.readable = true
    check(textWidth("Wide words",style) <> usual,"each typeface has widths of its own")
    check(letterFile("Sh" + chr(333) + "gun","pkg:/fonts/atkinson-400.ttf",400) = "pkg:/fonts/figtree-400.ttf" and letterFile("Alien","pkg:/fonts/atkinson-400.ttf",400) = "pkg:/fonts/atkinson-400.ttf","so do those within a line of many looks")
    m.readable = invalid
    check(dateOrder("yearFirst","en_US") = "yearFirst" and dateOrder("something new","en_US") = "monthFirst","what another version has chosen is no order here")
    check(not acceptAnswer("ownApprove",{}) and acceptAnswer("ownApproval",false),"an answer of yes or no is one of the two")

    o = {page:"display",here:{},bounds:m.look.limits,kept:{},mayChange:true,configuration:{displayMissingEpisodes:false},today:"2026-12-31T08:00:00Z"}
    who = {settings:{}}
    rows = settingsRows(o,who,words)
    names = []
    for each row in rows
        names.push(row.name)
    end for
    check(names.join("|") = [words.display_size,words.typeface,words.clock_format,words.date_format,words.clock_shown,words.backdrops,words.file_badges,words.missing_episodes,words.episode_pictures].join("|"),"the page has what the client has there")
    check(rows[3].choices[2].name = "December 31, 2026" and rows[2].chosen = words.as_on_device.replace("{device}",words.device_on_tv),"the orders are shown with today")
    check(not rows[7].isOn and not rows[8].isOn and rows[8].turns,"neither missing episodes nor their pictures are there unasked")
    o.kept = {useEpisodeImagesInNextUpAndResume:"true"}
    o.failed = true
    o.configuration = invalid
    rows = settingsRows(o,who,words)
    check(rows.count() = 9 and rows[7].isOn and rows[8].key = "retry","without an answer of the server it can be asked again")
    o.kept = invalid
    o.failed = false
    check(settingsRows(o,who,words).count() = 7,"what is unknown cannot be changed")
    who = {settings:{display_size:["largest",1&]}}
    rows = settingsRows(o,who,words)
    check(rows[0].chosen = "125%" and rows[0].choices.count() = 5 and rows[0].choices[2].name = "100%","how large everything is comes first")
end sub

sub agendaChecks()
    check(agendaOffset(0,20,84,8,571) = 0 and agendaOffset(19,20,84,8,571) = 8+20*84-571,"a list starts at its top and stops at its end")
    check(agendaOffset(10,20,84,8,571) = 10.5*84-571/2,"the highlighted row is in the middle in between")
    check(agendaOffset(2,3,84,8,571) = 0,"a short list stays where it is")
    check(firstOption(0,20,10) = 0 and firstOption(9,20,10) = 4 and firstOption(19,20,10) = 10 and firstOption(2,3,3) = 0,"a menu moves by whole rows")
    words = {day_day_first:"{weekday} {day} {month}",weekday_7:"Sunday",weekday_5:"Friday",month_1:"January",month_12:"December"}
    check(dayText(5,1,1,words) = "Friday 1 January" and dayText(0,27,12,words) = "Sunday 27 December","a day further away is written out")
    path = passingPath(90,45,{runPause:1200,runReturn:500})
    check(abs(path.duration - 3.7) < .001 and path.key.count() = path.places.count(),"a name goes past at reading speed, rests at its end and comes back")
    check(abs(path.key[1] - 2 / 3.7) < .001 and abs(path.key[2] - 3.2 / 3.7) < .001 and path.places[1][0] = -90 and path.places[2][0] = -90,"the rest is as long as it should be")
    check(abs(path.key[6] - 3.45 / 3.7) < .001 and path.places[6][0] = -45 and abs(path.key[10] - 1) < .001 and path.places[10][0] = 0,"on its way back it is in the middle after half the time")
end sub

sub answerChecks()
    for each kind in ["title","signIn","code","views","home","stream","liveOpen","stations","library","schedule","find","numbers","timeline","cut","version","programmeInfo","probe","pinIdentity","poll","hints","tvEnd","tvClock","liveList","synopsis","timerRefresh","tvAccess","saveMissing","choices","sections","configuration"]
        check(not acceptAnswer(kind,{}) and not acceptAnswer(kind,invalid),"a missing answer or required field is a failure for "+kind)
    end for
    check(not acceptAnswer("numbers",dialPage({}, {term:"2",mask:"d"})),"a failed number lookup does not become an empty success")
    check(not acceptAnswer("signIn",{user:{id:"a"},accessToken:"token"}),"a sign-in without a name cannot leave a broken face")
    check(not acceptAnswer("title",{id:"a",type:"Season",name:"One"}),"a season without a series cannot build an episode address")
    for each views in [[],[{id:"a",name:"Films",collectionType:"movies"}]]
        check(not completePlaces({libraries:views}) and completePlaces({libraries:views,allLibraries:true}),"an older plugin always needs UserViews")
    end for
    parent = {heart:true,pages:{}}
    libraryChanging(parent,"favorite","songMark",7)
    child = openedList({id:"one",collection:"movies"},7)
    child.parent = parent
    check(not librarySettled(child,"songMark",7) and parent.changes.count() = 0,"a song reply releases the retained heart without refreshing its child")
    entries = [{id:"one",name:"One",type:"Audio"},{id:"other",name:"Other",type:"UnknownKind"},{id:"three",name:"Three",type:"Movie"}]
    child.pages["0"] = {items:entries}
    check(acceptAnswer("library",{totalRecordCount:3,items:entries}) and gridCard(child,1) <> invalid and gridCard(child,2).id = "three","an unsupported entry has its own place and preserves later offsets")
    check(not acceptAnswer("library",{items:[{name:"Missing"}],totalRecordCount:1}),"a broken card cannot shift a library page")
    title = {id:"a",name:"Test",type:"Movie",mediaSources:[invalid,{id:"source",mediaStreams:[invalid,{type:"Video"}]}],people:[invalid,{}],taglines:[invalid],chapters:[invalid]}
    check(acceptAnswer("title",title) and title.people.count() = 0 and title.chapters.count() = 0 and title.taglines.count() = 0,"a missing credit or chapter leaves the film available")
    check(title.mediaSources.count() = 1 and title.mediaSources[0].mediaStreams.count() = 1,"broken entries cannot hide the other tracks")
    broken = {playSessionId:"p",mediaSources:[{liveStreamId:"mine"},{id:"later",liveStreamId:"other",transcodingUrl:"/other"}]}
    check(not acceptAnswer("liveOpen",broken),"a later source cannot replace the one with the acquired tuner")
    check(not acceptAnswer("stream",{mediaSources:[invalid,{}]}),"a stream without an ID is not opened")
    for each value in [7,"",[],{},true]
        server = {id:"a",version:"12.4.0",serverName:value,startupWizardCompleted:"yes"}
        check(acceptAnswer("probe",server) and server.serverName = invalid and server.startupWizardCompleted = false,"what a stranger says about itself has the right type or is left out")
        user = {user:{id:"a",name:"A",primaryImageTag:value},accessToken:"token"}
        check(acceptAnswer("guest",user) and user.user.primaryImageTag = invalid,"so has a person")
    end for
    check(not acceptAnswer("poll",{authenticated:"yes"}) and acceptAnswer("poll",{authenticated:false}),"whether a number is approved is yes or no")
    check(not acceptAnswer("code",{code:"",secret:"secret"}),"an empty confirmation code cannot be shown")
end sub

sub identitySettingsChecks()
    check(personTone("s1","u2",6) = 0 and personTone("s1","u3",6) = 1 and personTone(invalid,"u",6) = 2,"people without a photo have the colours of the other apps")
    check(initialOf(" anna") = "A" and initialOf(invalid) = "","their initial stands on it")
    for each newerFirst in [true,false]
        early = {server:"old",userId:"me",serverId:"same",settings:{clock:["hours12",4],backdrops:["off",7],file_badges:["off",6]}}
        later = {server:"new",userId:"me",serverId:"same",settings:{clock:["hours24",5],backdrops:[invalid,9],merged_next_up:["on",11]}}
        faces = [early,later]
        if newerFirst then faces = [later,early]
        joined = savedFaces(faces)
        who = joined[0]
        check(joined.count() = 1 and setting(who,"clock") = "hours24","a newer clock survives either alias order")
        check(setting(who,"backdrops") = "on" and who.settings.backdrops[1] = 9,"a timestamped reset survives joining two faces")
        check(setting(who,"merged_next_up") = "on" and setting(who,"file_badges") = "off","the joined face keeps settings from both addresses")
        check(early.settings.backdrops[0] = "off" and later.settings.file_badges = invalid,"preparing a merge leaves the saved maps alone")
    end for
end sub

sub settingsChecks()
    aboutChecks()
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
    tie = {settings:{clock:["hours12",500]}}
    sameTime = {customPrefs:{settings:formatJson({clock:[invalid,500]})}}
    check(not exchangeChoices(tie,sameTime) and setting(tie,"clock") = "automatic","the server wins a tie even for a reset")
    check(not exchangeChoices(who,{customPrefs:{settings:"broken"}}),"a damaged server record is left alone")
    check(not acceptAnswer("configuration",{id:"a"}) and not acceptAnswer("sections",{}),"a missing configuration is never used to replace another TV's choices")
    check(not acceptAnswer("configuration",{id:"a",configuration:{subtitleMode:"Always"}}),"one subtitle choice cannot replace the whole user configuration")
    check(not acceptAnswer("sections",{customPrefs:{}}) and not acceptAnswer("choices",{customPrefs:{}}),"a fragment of display preferences cannot be written back")
    data = {CustomPrefs:{homesection0:"resume",homesection1:"nextup"}}
    swapSection(data,1,"resume")
    check(sectionAt(data,0) = "nextup" and sectionAt(data,1) = "resume" and sectionAt(data,2) = "resumeaudio","moving a row swaps two places and leaves the other rows alone")
    host = parseJson("{""LatestItemsExcludes"":[""other""]}")
    toggleListed(host,"LatestItemsExcludes","films")
    check(host.count() = 1 and host.latestItemsExcludes.count() = 2 and listedIn(host,"LatestItemsExcludes","films"),"leaving out this library leaves the others alone")
    toggleListed(host,"LatestItemsExcludes","films")
    check(not listedIn(host,"LatestItemsExcludes","films") and listedIn(host,"LatestItemsExcludes","other"),"the library can return to Home")
    one = {id:"a",seriesId:"show"}
    other = {id:"b",seriesId:"show"}
    movie = {id:"f"}
    rows = [{kind:"next_up",items:[other,movie]},{kind:"on_now"},{kind:"continue_watching",items:[one]}]
    combined = watchingRows(rows,"Keep")
    check(combined.count() = 2 and combined[0].items.count() = 2 and combined[0].items[0].id = "a" and combined[1].kind = "on_now","the episode in progress wins in the first watching row")
    check(right(songStream("test","t","d","192000"),6) = "192000","music uses the selected rate")
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    o = {page:"home",failed:false,plugin:false}
    rows = settingsRows(o,who,words)
    check(keysOf(rows) = "home_suggestions merged_next_up next_up_days rewatching libraries" and rows[2].chosen = "Watched in the last 365 days","without the plugin the rows of Home are fixed")
    o.plugin = true
    o.configuration = {hidePlayedInLatest:true}
    o.mayChange = true
    rows = settingsRows(o,who,words)
    check(keysOf(rows) = "rows home_suggestions field merged_next_up next_up_days rewatching libraries combine" and rows[2].isOn and not rows[1].isOn,"Home has the choices of the client in its order")
    check(headingsOf(rows) = [words.home_screen,words.home_going_on,words.libraries].join("|"),"they stand in groups that say what they are about")
    o.failed = true
    for each row in settingsRows(o,who,words)
        check(row.key <> "combine" and row.key <> "field","a failed read cannot expose what it was before")
    end for
    check(settingsRows(o,who,words).peek().key = "retry","a failed read offers another try")
    o.page = "libraries"
    check(settingsRows(o,who,words)[0].key = "retry","Libraries itself can recover from a failed read")
    arrangementChecks(words)
    restChecks(words)
    check(resumeTicks(25000000&,"10") = 10000000& and resumeTicks(500000000&,"10") = 400000000& and resumeTicks(0&,"10") = 0,"resuming earlier never leads to the very beginning, where trailers come first")
end sub

' Run the production message-port scheduler against a counted, one-seat server.
' The London clock changes at 01:00 UTC on 29 March and 25 October 2026.
function london(stamp as integer) as integer
    if stamp >= 1774746000 and stamp < 1792890000 then return stamp+3600
    return stamp
end function

sub musicChecks()
    paths = musicQueries("room","person")
    check(paths.count() = 6 and instr(1,paths[0],"/Items/Latest") = 1 and instr(1,paths[1],"DatePlayed") > 0,"music suggestions start with the new albums and recently played songs")
    check(instr(1,paths[3],"/Artists?") = 1 and instr(1,paths[4],"isFavorite=true") > 0,"the last three shelves are favourites")
    for each path in paths
        check(has(path,"userId=person") and has(path,"parentId=room") and has(path,"limit=20"),"each belongs to this person and this library")
    end for
    a = {id:"a",name:"A",type:"Audio",artists:[invalid,"Artist"]}
    b = {id:"b",name:"B",type:"Audio"}
    c = {id:"c",name:"C",type:"Audio"}
    album = {id:"album",name:"Album",type:"MusicAlbum"}
    tracks = musicCards([a,b,c,album,{name:"no id"},invalid],true)
    check(tracks.count() = 3 and a.artists.count() = 1,"a queue contains only named songs")
    song = {server:"server",rate:"192000",plan:{session:"same"},item:b,offset:28,node:{position:5}}
    check(instr(1,songAddress(song,"device"),"playSessionId=same&startTimeTicks=280000000") > 0,"a jump continues the same song at the requested time")
    check(songPoint(song) = 33,"the reported position includes the part before the jump")
    q = songQueue(tracks,1)
    shuffleSongs(q)
    check(q.items[0].id = "b" and q.index = 0 and q.items.count() = 3,"Shuffle keeps the current song")
    q.index = 1
    playing = q.items[1].id
    shuffleSongs(q)
    check(q.items[q.index].id = playing and q.items[0].id = "a","turning Shuffle off keeps the song and restores the order")
    q.index = 2
    check(nextSongIndex(q,1,true) = -1 and nextSongIndex(q,1) = -1,"the queue ends with its last song, also for whoever wants another one")
    q.loop = 1
    check(nextSongIndex(q,1,true) = 0 and nextSongIndex(q,1) = 0,"repeat all starts over")
    q.loop = 2
    q.index = 1
    check(nextSongIndex(q,1) = 2,"a broken song is skipped even with repeat one")
    q.index = 2
    check(nextSongIndex(q,1,true) = 2 and nextSongIndex(q,-1) = 1 and nextSongIndex(q,1) = -1,"repeat one still lets the listener go back, and goes round no more than without it")
    lines = songLines({lyrics:[invalid,{text:"first",start:0},{text:"next",start:20000000}]})
    line = roundLine(100,8,0)
    check(line.cap = 4 and line.over = 0 and line.ahead = 92 and line.first = "ahead" and line.last = "ahead","a song that begins has the whole line to come, between two round ends")
    line = roundLine(100,8,.5)
    check(line.over = 46 and line.ahead = 46 and line.first = "accent" and line.last = "ahead","half of it is over from its round beginning on")
    line = roundLine(100,5,1)
    check(line.cap = 3 and line.over = 94 and line.ahead = 0 and line.last = "accent","at the end the round one is over as well")
    line = roundLine(100,8,.03)
    check(line.over = 0 and line.first = "accent" and roundLine(100,8,.01).first = "ahead","no end shows more than is over")
    check(lines.count() = 2 and sungLine(lines,1) = 0 and sungLine(lines,2) = 1,"lyrics move on the beat supplied by Jellyfin")
end sub

sub guideCalendarChecks()
    first = guideTime("2026-10-24T23:30:00Z")
    days = guideDays(first,first,first+180000,london)
    check(days.count() = 3 and days[1]-first = 90000,"the repeated hour gives one Today and a 25-hour step to Tomorrow")
    first = guideTime("2026-03-28T23:30:00Z")
    days = guideDays(first,first,first+94000,london)
    check(days.count() = 3 and days[1]-first = 82800,"the short night skips no day and the last partial day is listed")
    check(days.peek() < first+94000 and localDate(london(days.peek()))-localDate(london(first)) = 172800,"the last choice lands inside the remaining guide")
    days = guideDays(first,first-3600,first+94000,london)
    check(days[1]-first = 79200,"changing day keeps the time shown at the left")
end sub

' A second open before the release answer fails even if a stop is on the wire.
function tunerFixture() as object
    return {time:10#,count:0,opens:0,returns:0,trace:[]}
end function

sub queueChannel(d as object, index as integer)
    tunerMessage(d,{kind:"liveOpen",index:index,turn:1,device:"tv",server:"base",auth:"original",url:"base/PlaybackInfo"})
end sub

function outgoing(d as object, expected as string) as object
    r = nextTuner(d,d.time)
    check(r <> invalid and r.kind = expected,"next is "+expected+" after "+d.trace.join(" "))
    if r = invalid then return {}
    d.trace.push(r.kind+r.index.toStr())
    if r.kind = "liveOpen"
        check(d.count = 0,"the last tuner has been returned before another opens")
        d.opens++
        d.count++
    end if
    r.sentAt = d.time
    r.sent = true
    return r
end function

sub settled(d as object,r as object,status = 204 as integer,data = invalid as dynamic)
    if r.kind = "released" and r.sent and status = 204
        check(r.auth = "original" and d.count = 1,"a single return uses the original account")
        d.count--
        d.returns++
    end if
    if r.kind = "liveOpen" and data = invalid
        data = {playSessionId:"play",mediaSources:[{id:"a",liveStreamId:"ours",path:d.path,transcodingUrl:"/index"}]}
    end if
    tunerAnswer(d,r,status,data,d.time)
end sub

sub noRequest(d as object,why as string)
    check(nextTuner(d,d.time) = invalid,why)
end sub

sub leftChannel(d as object)
    tunerMessage(d,{kind:"liveLeave",index:1})
end sub

sub checkedReturns(d as object, label as string)
    noRequest(d,label+" leaves no work")
    check(d.opens = d.returns and d.count = 0 and d.tuner = invalid,label+" returns exactly what it opened")
    print label;"  ";d.trace.join(" -> ")
end sub

function preparedChannel(shared = false as boolean) as object
    d = tunerFixture()
    if shared then d.path = "host/LiveTv/LiveStreamFiles/stream"
    queueChannel(d,1)
    settled(d,outgoing(d,"liveOpen"),200)
    r = outgoing(d,"claim")
    check(r.body.count() = 3 and r.body.isPaused and r.body.liveStreamId = "ours" and r.body.playSessionId = "play","claim without starting playback")
    settled(d,r)
    r = outgoing(d,"handover")
    check(r.body.count() = 1 and r.body.isPaused,"the session drops both numbers before conversion")
    settled(d,r)
    tunerMessage(d,{kind:"liveStart",index:1,body:{playSessionId:"play",itemId:"channel"}})
    start = outgoing(d,"liveStart")
    check(start.body.liveStreamId = invalid,"a converted start has no tuner number")
    settled(d,start)
    tunerMessage(d,{kind:"liveList",index:1})
    return d
end function

sub tunerOrderChecks()
    d = tunerFixture()
    queueChannel(d,1)
    later = {id:"next",liveStreamId:"next",transcodingUrl:"/next"}
    broken = {playSessionId:"play",mediaSources:[{liveStreamId:"ours"},later]}
    opening = outgoing(d,"liveOpen")
    settled(d,opening,200,broken)
    check(opening.failed = true and not acceptAnswer("liveOpen",broken),"a malformed acquisition fails before either source can play")
    unused = outgoing(d,"released")
    check(unused.tag = "ours" and unused.url = "base/LiveStreams/Close?liveStreamId=","only the acquired stream is returned after a malformed answer")
    settled(d,unused)
    checkedReturns(d,"broken first source")
    valid = {playSessionId:"play",mediaSources:[invalid,{id:"unclaimed"},{id:"first",liveStreamId:"ours",transcodingUrl:"/first"},later]}
    check(acceptAnswer("liveOpen",valid) and valid.mediaSources.count() = 1 and valid.mediaSources[0].id = "first","the scene only receives the source chosen by the network thread")
    for each why in ["Back","Home","change","error","app close","late list","busy report"]
        d = preparedChannel(why <> "error")
        list = outgoing(d,"liveList")
        if why <> "late list" then settled(d,list,200)
        if why = "busy report"
            tunerMessage(d,{kind:"livePulse",index:1,body:{playSessionId:"play"}})
            pulse = outgoing(d,"livePulse")
            check(pulse.body.liveStreamId = invalid,"progress never reclaims a conversion")
        end if
        if why = "app close" or why = "Home"
            closeTuner(d)
        else
            leftChannel(d)
        end if
        if why = "change" or why = "busy report"
            queueChannel(d,2)
            queueChannel(d,3)
        end if
        if why = "busy report"
            noRequest(d,"no second tuner during an outstanding report")
            settled(d,pulse)
        end if
        if why <> "Home" and why <> "app close" and why <> "error"
            ending = outgoing(d,"endConversion")
            check(ending.method = "DELETE" and ending.tag = "play","end just the current conversion first")
            settled(d,outgoing(d,"lend"))
            noRequest(d,"no stop while the encoder owns the input")
            d.time += 2
            settled(d,outgoing(d,"withdraw"))
            settled(d,ending)
        end if
        release = outgoing(d,"released")
        check(release.body.liveStreamId = "ours" and release.body.itemId = invalid,"a stop names the stream without marking a title")
        check((release.body.playSessionId = "play") = (why = "Home" or why = "app close" or why = "error"),"only goodbye and an unshared source end both together")
        leftChannel(d)
        noRequest(d,"the return must finish before the next channel opens")
        settled(d,release)
        if why = "late list"
            noRequest(d,"the first list is still observed after the return")
            settled(d,list,200)
            late = outgoing(d,"lateEnd")
            check(late.tag = "play" and late.method = "DELETE" and late.body.liveStreamId = invalid,"the late list ends the encoder alone")
            settled(d,late)
        end if
        if why = "change" or why = "busy report"
            opening = outgoing(d,"liveOpen")
            check(opening.index = 3,"only the latest channel is opened")
            closeTuner(d)
            settled(d,opening,200)
            settled(d,outgoing(d,"released"))
        end if
        checkedReturns(d,why)
    end for
    for each why in ["late open","failed claim","unanswered claim","during handover"]
        d = tunerFixture()
        queueChannel(d,1)
        opening = outgoing(d,"liveOpen")
        if why = "late open"
            queueChannel(d,2)
            noRequest(d,"an unanswered opening may already hold the tuner")
            closeTuner(d)
        end if
        settled(d,opening,200)
        if why <> "late open"
            claim = outgoing(d,"claim")
            if why = "failed claim" then claim.sent = false
            if why = "during handover"
                settled(d,claim)
                claim = outgoing(d,"handover")
            end if
            leftChannel(d)
            noRequest(d,"leaving does not overtake a claim")
            settled(d,claim,0)
        end if
        r = outgoing(d,"released")
        if why = "late open" or why = "failed claim"
            check(r.tag = "ours" and r.url = "base/LiveStreams/Close?liveStreamId=","only a definitely unclaimed opening closes by number")
        else
            check(r.body.liveStreamId = "ours" and r.tag = invalid,"an uncertain claim never gets a second counted close")
        end if
        settled(d,r)
        checkedReturns(d,why)
    end for
    d = preparedChannel()
    list = outgoing(d,"liveList")
    closeTuner(d)
    release = outgoing(d,"released")
    settled(d,list,200)
    noRequest(d,"a late list on exit cannot overtake the counted stop")
    settled(d,release)
    endOnly = outgoing(d,"lateEnd")
    check(endOnly.body.playSessionId = "play" and endOnly.body.liveStreamId = invalid,"a private receiver ends its late player without naming a stream again")
    settled(d,endOnly)
    checkedReturns(d,"closing with late private list")

    d = preparedChannel(true)
    list = outgoing(d,"liveList")
    queueChannel(d,2)
    ending = outgoing(d,"endConversion")
    settled(d,outgoing(d,"lend"))
    settled(d,ending,0)
    release = outgoing(d,"released")
    check(release.body.playSessionId = "play","if ending the encoder failed, stop ends it and gives back the tuner together")
    settled(d,release)
    settled(d,list,500)
    ending = outgoing(d,"lateEnd")
    noRequest(d,"the next opening waits for late encoder cleanup even after a failed list")
    settled(d,ending)
    second = outgoing(d,"liveOpen")
    settled(d,second,200)
    closeTuner(d)
    unsent = outgoing(d,"released")
    d.trace.pop()
    d.trace.push("not sent")
    unsent.sent = false
    settled(d,unsent,0)
    settled(d,outgoing(d,"released"))
    checkedReturns(d,"unsent return")

    d = preparedChannel()
    list = outgoing(d,"liveList")
    d.time += 10
    ping = outgoing(d,"ping")
    check(ping.tag = "play" and ping.body.liveStreamId = invalid,"the pending first list is kept alive by play session only")
    settled(d,ping)
    settled(d,list)
    d.time += 49
    settled(d,outgoing(d,"ping"),0)
    d.time += 1
    leftChannel(d)
    noRequest(d,"after fifty seconds of silence only Jellyfin may return the conversion")
    check(d.tuner = invalid and d.waitUntil = d.time+130,"no attempt to take a recording's seat while the converter expires")
end sub

' State at departure       Answers still due              One counted return
' opening                  PlaybackInfo                   Close if acquired
' claim                    connect failure / uncertain   Close / Stopped
' handover, start          success / failure              Stopped
' playing, ping, progress  success / failure              end then Stopped
' list                     before, during, after return   as playing, then end late encoder alone
' returning                unsent / uncertain / success   retry / leave to server / done
' abandoned                any late answer                server only, wait 130 s
sub leaseChecks()
    stages = ["liveOpen","claim","handover","liveStart","liveList","ping","livePulse"]
    for each stage in stages
        for each status in [204,-7,-28,503]
            for each leave in ["Back","replacement","exit"]
                d = tunerFixture()
                queueChannel(d,1)
                for each kind in stages
                    if kind = "liveList" or kind = "liveStart" or kind = "livePulse" then tunerMessage(d,{kind:kind,index:1})
                    if kind = "ping" then d.time += 10
                    task = outgoing(d,kind)
                    if kind = stage then exit for
                    settled(d,task)
                end for
                if leave = "exit" then closeTuner(d) else leftChannel(d)
                if leave = "replacement" then queueChannel(d,2)
                if stage <> "liveList" then noRequest(d,"wait for the outstanding "+stage)
                settled(d,task,status)
                release = outgoing(d,"released")
                byNumber = stage = "liveOpen" or (stage = "claim" and status = -7)
                check((release.tag = "ours") = byNumber,stage+" "+status.toStr()+" on "+leave+" returns by the right route")
                settled(d,release)
                if leave = "replacement" then tunerMessage(d,{kind:"liveLeave",index:2})
                noRequest(d,"one counted return at "+stage)
                check(d.tuner = invalid and d.returns = 1,"no retained tuner after "+stage)
            end for
        end for
    end for

    for each status in [-7,-28,204,503]
        d = preparedChannel()
        settled(d,outgoing(d,"liveList"),200)
        queueChannel(d,2)
        r = outgoing(d,"released")
        settled(d,r,status)
        if status = -7
            r = outgoing(d,"released")
            check(r.body.liveStreamId = "ours","retry just the undelivered stop")
            settled(d,r)
        else if status <> 204
            d.time += 129
            noRequest(d,"never repeat a possibly delivered stop or replace it early")
            d.time++
            d.count = 0
        end if
        check(outgoing(d,"liveOpen").index = 2,"an acknowledged stop or full recovery releases the next tuning")
    end for
    for each status in [204,-28]
        d = preparedChannel(true)
        list = outgoing(d,"liveList")
        d.time += 10
        ping = outgoing(d,"ping")
        d.time += 50
        queueChannel(d,2)
        noRequest(d,"abandon ownership after sleep with requests outstanding")
        settled(d,ping,status)
        settled(d,list,status)
        d.time += 129
        noRequest(d,"no late report or conversion end can reclaim an abandoned input")
        d.time++
        d.count = 0
        check(outgoing(d,"liveOpen").index = 2,"the full recovery runs from abandonment, including time asleep")
    end for

    ' The list can finish in any slot in each row. DELETE and the temporary
    ' session claim run concurrently. A slow DELETE also overlaps withdrawal.
    orders = [
        ["released"]
        ["endConversion","released"]
        ["endConversion","lend","released"]
        ["lend","endConversion","released"]
        ["lend","endConversion","withdraw","released"]
        ["lend","withdraw","endConversion","released"]
    ]
    for each order in orders
        for slot = 0 to order.count()
            for each status in [200,0]
                for each leave in ["Back","replacement","exit"]
                    d = preparedChannel(order.count() > 1)
                    list = outgoing(d,"liveList")
                    if slot = 0 then settled(d,list,status)
                    leftChannel(d)
                    if leave = "replacement" then queueChannel(d,2)
                    if leave = "exit" and order.count() = 1 then closeTuner(d)
                    awaiting = {}
                    if order.count() > 1 then awaiting.endConversion = outgoing(d,"endConversion")
                    if order.count() > 2 then awaiting.lend = outgoing(d,"lend")
                    if leave = "exit" then closeTuner(d)
                    for i = 0 to order.count()-1
                        kind = order[i]
                        if kind = "released" then awaiting.released = outgoing(d,"released")
                        if slot = i+1 then settled(d,list,status)
                        settled(d,awaiting.lookupCI(kind))
                        if kind = "lend" and order.count() = 4
                            d.time += 2
                            awaiting.withdraw = outgoing(d,"withdraw")
                        end if
                    end for
                    if slot > 0 then settled(d,outgoing(d,"lateEnd"))
                    if leave = "replacement" then tunerMessage(d,{kind:"liveLeave",index:2})
                    noRequest(d,"no double return after "+order.join(" "))
                    check(d.tuner = invalid and d.returns = 1,"one counted stop in every order")
                end for
            end for
        end for
    end for
end sub

sub growingChecks()
    cell = {timer:"new",first:12100,last:14500}
    check(onRecorder(cell,12100) and not onRecorder(cell,14500),"a planned recording offers both choices only while on air")
    check(not isOff(cell,12100) and isOff(cell,14500) and not isOff(invalid,12100),"what is on or on the recorder is not off, and neither is what has no times")
    options = recordingVersions([{id:"main",mediaSources:[invalid,{id:"main"},{id:"old",runTimeTicks:300},{id:"file"}]}])
    check(options.join("/") = "file","only another version without a length needs checking")
    file = recordingItem({id:"file",name:"duplicate",timerId:"new"},{name:"Film",channelId:"one",startDate:guideIso(12100),endDate:guideIso(14500)})
    check(activeRecording([file],"new").name = "Film" and activeRecording([file],"old") = invalid,"the timer identifies and names the new recording")
    check(isGrowing({type:"Recording",status:"InProgress"}) and isGrowing({type:"Recording",growing:true}) and not isGrowing({type:"Recording",status:"Completed"}) and not isGrowing({type:"Movie"}),"what is being recorded is told from what is finished")
    span = recordingSpan(file,12700,30,false)
    check(span.total = 2400 and abs(span.available-.0125)<.0001,"the whole programme is visible even before all the segments arrive")
    check(recordingSpan(file,12700,600,true).total = 600,"an interrupted recording keeps its actual length")
    check(recordingPoint({seek:12,landing:24,requested:42,position:6}) = 12,"the last skip wins even when still paused")
    playlist = "#EXTM3U"+chr(10)+"#EXTINF:10,"+chr(10)+"seg"+chr(10)
    check(liveList(playlist,"host/a").finished <> true and liveList(playlist+"#EXT-X-ENDLIST","host/a").finished,"only the last playlist ends the recording")
    answer = {playSessionId:"conversion",mediaSources:[{id:"file",transcodingUrl:"/list"}]}
    check(acceptAnswer("recordOpen",answer) and not acceptAnswer("liveOpen",answer),"opening a file does not require a stream")
    for each stage in ["opening","ready","starting","playing","listing"]
        d = tunerFixture()
        queueChannel(d,1)
        d.wanted.recording = "file"
        d.wanted.user = "viewer"
        d.wanted.wasPlayed = stage = "starting"
        task = nextTuner(d,0)
        if stage = "opening" then leftChannel(d)
        settled(d,task,200,answer)
        if stage = "ready" then leftChannel(d)
        if stage <> "opening" and stage <> "ready"
            tunerMessage(d,{kind:"liveStart",index:1,body:{itemId:"file",playSessionId:"conversion"}})
            start = outgoing(d,"liveStart")
            if stage = "starting" then closeTuner(d)
            settled(d,start)
            if stage = "listing"
                tunerMessage(d,{kind:"liveList",index:1})
                list = outgoing(d,"liveList")
            end if
            tunerMessage(d,{kind:"liveLeave",index:1,atEnd:stage = "playing",finalReport:{itemId:"file",playSessionId:"conversion"}})
            release = outgoing(d,"released")
            check(release.body.liveStreamId = invalid and release.body.itemId = "file" and release.url = "base/Sessions/Playing/Stopped","only the playback session ends while "+stage)
            tunerAnswer(d,release,204,invalid,d.time)
            if stage = "listing"
                settled(d,list,200)
                settled(d,outgoing(d,"lateEnd"))
            end if
            if stage <> "starting"
                read = outgoing(d,"readPlayed")
                check(read.url = "base/Items/file?userId=viewer","only check watched after the stop")
                settled(d,read,200,{id:"file",userData:{played:stage <> "playing"}})
                mark = outgoing(d,"setPlayed")
                check((mark.method = "DELETE") = (stage <> "playing"),"restore an unwatched recording when left early and mark at the end")
                settled(d,mark)
            end if
        end if
        checkedReturns(d,"no recording tuner during "+stage)
    end for
end sub

' A server that is away holds up nothing that another one has to hear.
sub twoServerRules()
    marks = {PlaybackPositionTicks:0,PlayCount:0,Played:false}
    away = takingBack({server:"http://away",user:"a",auth:"A"},"one",marks)
    here = takingBack({server:"http://here",user:"b",auth:"B"},"two",marks)
    delivery = {reports:[],sending:false,clock:CreateObject("roTimespan")}
    takeBackPlayback(delivery,{steps:away})
    request = nextReport(delivery,100000)
    check(request.url.startsWith("http://away"),"the first one goes first")
    reportSettled(delivery,0,100000)
    takeBackPlayback(delivery,{steps:here})
    request = nextReport(delivery,100001)
    check(request <> invalid and request.url.startsWith("http://here"),"while it waits the other server hears its steps")
    reportSettled(delivery,204,100002)
    request = nextReport(delivery,100003)
    check(request = invalid or request.url.startsWith("http://here"),"one after the other")

    d = {steps:[]}
    d.steps.append(takingBack({server:"http://away",user:"a",auth:"A"},"one",invalid))
    d.steps.append(takingBack({server:"http://here",user:"b",auth:"B"},"two",marks))
    one = nextStep(d,0)
    tunerAnswer(d,one,0,invalid,8)
    one = nextStep(d,8)
    check(one <> invalid and one.url.startsWith("http://here"),"also for channels")
end sub

sub queueRules()
    ' What plays stands far behind the loaded part, which can end among what makes room.
    long = songQueue([],0,{path:"/x",next:45,total:999})
    for i = 1 to 345
        long.items.push({id:i.toStr()})
    end for
    long.index = 160
    extendQueue(long,entriesNamed("f g"),2)
    check(long.items[long.index].id = "161" and long.source.at = 0,"what plays keeps its place, and the next part goes in at the start")
    extendQueue(long,entriesNamed("h"),1)
    check(long.items[0].id = "h" and long.items[long.index].id = "161","as nothing is left of the last one")

    queue = songQueue(entriesNamed("a b c d e"),2,{path:"/x",next:5,total:9})
    moveSong(queue,0,4)
    check(idsOf(queue) = "b c d e a @1" and queue.source.at = 5,"one is moved to the end, and what plays goes on")
    moveSong(queue,1,3)
    check(idsOf(queue) = "b d e c a @3","what plays can be moved as well")
    dropSong(queue,3)
    check(idsOf(queue) = "b d e c a @3","and not taken out")
    dropSong(queue,0)
    check(idsOf(queue) = "d e c a @2" and queue.source.at = 4,"any other can")
    extendQueue(queue,entriesNamed("f g"),2)
    check(idsOf(queue) = "d e c a f g @2","the next part comes after the ones before")
    joinQueue(queue,entriesNamed("z"),false)
    moveSong(queue,6,0)
    extendQueue(queue,entriesNamed("h i"),2)
    check(idsOf(queue) = "z d e c a f g h i @3","also when one that joined at the end was moved to the front")

    queue = songQueue(entriesNamed("a b c d"),1)
    queue.original = queue.items
    queue.items = entriesNamed("b d a c")
    queue.order = [1,3,0,2]
    queue.index = 0
    moveSong(queue,3,1)
    check(idsOf(queue) = "b c d a @0" and formatJson(queue.order) = "[1,2,3,0]","mixed songs can be moved")
    dropSong(queue,3)
    check(idsOf(queue) = "b c d @0" and formatJson(queue.order) = "[0,1,2]","and taken out")
    shuffleSongs(queue)
    check(idsOf(queue) = "b c d @0" and queue.original = invalid,"without a change to the order of their own")
end sub

function entriesNamed(names as string) as object
    songs = []
    for each name in names.split(" ")
        songs.push({id:name,name:name,type:"Audio"})
    end for
    return songs
end function

function idsOf(queue as object) as string
    ids = []
    for each song in queue.items
        ids.push(song.id)
    end for
    return ids.join(" ")+" @"+queue.index.toStr()
end function

sub unnotedRules()
    check(mayGoUnnoted({},invalid) and mayGoUnnoted({blockUnratedItems:[],blockedTags:["x"]},{}),"most people may watch without a note")
    check(not mayGoUnnoted(invalid,{}),"nobody may before it is known who they are")
    check(not mayGoUnnoted({maxParentalRating:12},{}) and not mayGoUnnoted({blockUnratedItems:["Movie"]},{}),"a child with an age limit may not")
    limited = parseJson(readAsciiFile("pkg:/plugin/examples/about/with-a-limit.json"))
    check(not mayGoUnnoted({},limited.features),"nor anybody whose time is counted")

    way = {server:"base",user:"me",auth:"mine",device:"a tv"}
    check(serverMarks({id:"f"}) = invalid and serverMarks({userData:{},mediaSources:[{id:"a"},{id:"b"}]}) = invalid,"of several versions the marks are not all known")
    marks = serverMarks({userData:{playbackPositionTicks:50000000000&,playCount:2,played:true,lastPlayedDate:"2026-12-01T00:00:00Z"},mediaSources:[{id:"f"}]})
    steps = takingBack(way,"f",marks)
    check(steps.count() = 2 and steps[0].url = "base/Sessions/Playing/Stopped" and steps[0].body.itemId = "f" and steps[0].body.failed,"it stops as if it had failed, which notes nothing")
    check(steps[1].url = "base/UserItems/f/UserData?userId=me" and steps[1].body.playbackPositionTicks = 50000000000& and steps[1].body.playCount = 2 and steps[1].body.played and steps[1].body.lastPlayedDate = "2026-12-01T00:00:00Z","and everything is as it was before")
    steps = takingBack(way,"f",serverMarks({userData:{}}))
    check(steps.count() = 3 and steps[1].method = "DELETE" and steps[1].url = "base/UserPlayedItems/f?userId=me" and steps[2].body.lastPlayedDate = invalid and not steps[2].body.played,"the day of what nobody had watched is forgotten")
    check(takingBack(way,"f",invalid).count() = 1,"what is not known is left alone")

    item = {userData:{}}
    marks = serverMarks(item)
    stampWatched(item,"2026-12-31T00:00:00Z")
    check(item.userData.playCount = 1 and serverMarks(item).lastPlayedDate = "2026-12-31T00:00:00Z","the next time knows of this one")
    item.userData.playbackPositionTicks = 7
    putMarksBack(item,marks)
    check(item.userData.playCount = 0 and item.userData.playbackPositionTicks = 0 and item.userData.lastPlayedDate = invalid,"and does not when it was taken back")

    check(namelessReport(way,{method:"DirectPlay",session:"s"},"/Progress") = invalid,"nothing at all is said of a file that plays as it is")
    report = namelessReport(way,{method:"Transcode",session:"s"},"/Progress")
    check(report.url = "base/Sessions/Playing/Ping?playSessionId=s" and report.body.count() = 0 and report.last.method = "DELETE","a conversion is kept going")
    ending = namelessReport(way,{method:"Transcode",session:"s"},"/Stopped")
    check(ending.url = "base/Videos/ActiveEncodings?deviceId=a%20tv&playSessionId=s" and ending.method = "DELETE" and ending.last = invalid,"and ended")

    ' While it is on.
    delivery = {reports:[],sending:false}
    rememberPlayback(delivery,{kind:"progress",path:"",url:"base/Sessions/Playing",body:{itemId:"f"}})
    rememberPlayback(delivery,{kind:"progress",path:"/Progress",url:"base/Sessions/Playing/Progress",body:{itemId:"f"}})
    takeBackPlayback(delivery,{steps:takingBack(way,"f",marks),last:ending})
    check(delivery.reports.count() = 4 and delivery.reports[0].path = "" and delivery.reports[1].body.failed,"what was not sent yet is not sent any more")
    nextReport(delivery,0)
    reportSettled(delivery,204,0)
    nextReport(delivery,0)
    check(not reportSettled(delivery,503,0) and nextReport(delivery,500).body.failed,"it is tried again")
    reportSettled(delivery,204,500)
    ' An outage of a while.
    away = {reports:[],sending:false}
    takeBackPlayback(away,{steps:takingBack(way,"f",marks)})
    now = 0
    tries = 0
    for i = 1 to 40
        if nextReport(away,now) <> invalid
            tries++
            reportSettled(away,0,now)
        end if
        now += 1000
    end for
    check(away.reports.count() = 3 and tries > 6 and tries < 12,"the server is told once it is back")
    rememberPlayback(away,{kind:"progress",path:"/Progress",url:"base/Sessions/Playing/Ping",body:{}})
    check(nextReport(away,now).url = "base/Sessions/Playing/Ping","what plays is kept going meanwhile")
    reportSettled(away,0,now)
    check(nextReport(away,now+10000).body.failed,"in the order they stand")
    reportSettled(away,204,now)
    nextReport(away,now)
    reportSettled(away,503,now)
    rememberPlayback(away,{kind:"progress",path:"",url:"base/Sessions/Playing",body:{itemId:"other"}})
    check(away.reports.count() = 3,"another title changes nothing about it")
    rememberPlayback(away,{kind:"progress",path:"",url:"base/Sessions/Playing",body:{itemId:"f"}})
    check(away.reports.count() = 2 and away.reports[0].body.itemId = "other","what was tried in vain is left alone once the title is noted again")
    ' Noted again while the first step hangs.
    away = {reports:[],sending:false}
    takeBackPlayback(away,{steps:takingBack(way,"f",marks)})
    nextReport(away,0)
    rememberPlayback(away,{kind:"progress",path:"",url:"base/Sessions/Playing",body:{itemId:"f"}})
    reportSettled(away,0,8000)
    said = []
    while nextReport(away,8000) <> invalid
        said.push(away.active.path = "/Marks")
        reportSettled(away,204,8000)
    end while
    check(formatJson(said) = "[true,true,false]","what failed is not said after the new start")
    ' Noted again once the server has forgotten the title, which is when it goes away.
    for each moment in ["while it fails","after it failed"]
        away = {reports:[],sending:false}
        takeBackPlayback(away,{steps:takingBack(way,"f",marks)})
        for i = 1 to 2
            nextReport(away,0)
            reportSettled(away,204,0)
        end for
        nextReport(away,0)
        if moment = "after it failed" then reportSettled(away,503,0)
        rememberPlayback(away,{kind:"progress",path:"",url:"base/Sessions/Playing",body:{itemId:"f"}})
        if moment = "while it fails" then reportSettled(away,503,0)
        said = []
        while nextReport(away,8000) <> invalid
            said.push(away.active.url)
            reportSettled(away,204,8000)
        end while
        check(said.count() = 2 and said[0].startsWith("base/UserItems/f/UserData"),"it hears what it knew before, " + moment)
    end for
    ' It comes back a moment before the next try, and somebody leaves the title just then.
    away = {reports:[],sending:false}
    takeBackPlayback(away,{steps:takingBack(way,"f",marks)})
    for each status in [204,204,503]
        nextReport(away,0)
        reportSettled(away,status,0)
    end for
    rememberPlayback(away,{kind:"progress",path:"",url:"base/Sessions/Playing",body:{itemId:"f"}})
    rememberPlayback(away,{kind:"progress",path:"/Stopped",url:"base/Sessions/Playing/Stopped",body:{itemId:"f"}})
    rememberPlayback(away,{kind:"progress",path:"",url:"base/Sessions/Playing",body:{itemId:"other"}})
    said = []
    for now = 0 to 1000 step 100
        one = nextReport(away,now)
        if one <> invalid
            title = one.body.itemId
            if title = invalid then title = ""
            said.push(one.path + " " + title)
            reportSettled(away,204,now)
        end if
    end for
    check(said.join(",") = " other,/Marks , f,/Stopped f","what is noted anew comes after what it is to put back, and another title goes on")
    d = {steps:takingBack(way,"f",marks)}
    for i = 1 to 2
        tunerAnswer(d,nextStep(d,0),204,invalid,0)
    end for
    tunerAnswer(d,nextStep(d,0),503,invalid,0)
    tunerMessage(d,{kind:"liveStart",index:1,body:{itemId:"f"}})
    check(d.steps.count() = 1 and nextStep(d,10).url.startsWith("base/UserItems/f/UserData"),"a running recording as well")
    for each word in ["livePulse","liveLeave"]
        d = {steps:takingBack(way,"f",marks).slice(2)}
        d.steps[0].dueAt = 10
        d.tuner = {index:1,item:"f",recording:"f",server:"base",stage:"ready",left:false,returned:false,busy:false}
        tunerMessage(d,{kind:word,index:1,body:{itemId:"f"}})
        check(nextTuner(d,0).url.startsWith("base/UserItems/f/UserData"),"and before anything names it, " + word)
    end for
    ' Noted again, and then not, before the server has heard of it.
    for each hears in [false,true]
        d = {steps:takingBack(way,"f",serverMarks({userData:{playCount:2,lastPlayedDate:"then"}}))}
        d.tuner = {index:1,item:"f",start:{},left:false}
        tunerAnswer(d,nextStep(d,0),204,invalid,0)
        step_ = nextStep(d,0)
        tunerMessage(d,{kind:"livePulse",index:1,body:{itemId:"f"}})
        tunerAnswer(d,step_,503,invalid,0)
        check(d.steps.count() = 0,"what failed is not said to a server that is to know it")
        if hears then tunerAnswer(d,{kind:"livePulse",index:1,sentAt:1},204,invalid,1)
        tunerMessage(d,{kind:"liveQuiet",item:"f",told:false,steps:takingBack(way,"f",invalid)})
        check((d.steps.count() = 1) = not hears,"but it was not forgotten")
    end for
    ' An outage of five minutes.
    away = {reports:[],sending:false}
    takeBackPlayback(away,{steps:takingBack(way,"f",marks)})
    heard = []
    for now = 0 to 330000 step 1000
        one = nextReport(away,now)
        if one <> invalid
            status = 0
            if now > 300000 then status = 204
            if status = 204 then heard.push(isMap(one.body) and one.body.failed = true)
            reportSettled(away,status,now)
        end if
    end for
    check(formatJson(heard) = "[true,false,false]","all of it is heard, in its order")
    away = {reports:[],sending:false,closing:true}
    takeBackPlayback(away,{steps:takingBack(way,"f",marks),last:namelessReport(way,{method:"Transcode",session:"s"},"/Stopped")})
    closePlayback(away)
    now = 0
    ending = ""
    while nextReport(away,now) <> invalid
        now += 500
        ending = away.active.url
        reportSettled(away,0,now)
    end while
    check(now = 2000 and instr(1,ending,"ActiveEncodings") > 0,"when the app ends each is said once, within the time there is")
    closePlayback(delivery)
    check(delivery.reports.count() = 3 and delivery.reports.peek().method = "DELETE" and delivery.reports.peek().body.count() = 0,"leaving the app ends the conversion without a name")
    delivery = {reports:[],sending:false}
    takeBackPlayback(delivery,{steps:takingBack(way,"f",marks)})
    before = delivery.reports.count()
    closePlayback(delivery)
    check(delivery.reports.count() = before,"and says nothing of a file")
end sub

function quietSteps() as object
    return takingBack({server:"base",user:"me",auth:"mine",device:"tv"},"channel",serverMarks({userData:{playCount:3,lastPlayedDate:"then"}}))
end function

sub quietChannelChecks()
    ' Switched on while it plays.
    d = preparedChannel()
    settled(d,outgoing(d,"liveList"),200)
    tunerMessage(d,{kind:"livePulse",index:1,body:{playSessionId:"play",itemId:"channel"}})
    quiet(d)
    first = outgoing(d,"liveStep")
    check(first.body.failed and first.body.itemId = "channel","the server takes back that it is on, without another report")
    noRequest(d,"one step after the other")
    settled(d,first)
    marks = outgoing(d,"liveStep")
    check(marks.body.playCount = 3,"and has its marks again")
    settled(d,marks)
    d.time += 11
    ping = outgoing(d,"ping")
    check(ping.tag = "play" and ping.body.count() = 0,"the conversion goes on")
    settled(d,ping)
    ' Switched off again.
    tunerMessage(d,{kind:"livePulse",index:1,url:"base/Sessions/Playing",body:{itemId:"channel"}})
    pulse = outgoing(d,"livePulse")
    check(pulse.body.itemId = "channel","it is noted again from there")
    settled(d,pulse)
    quiet(d)
    leftChannel(d)
    settled(d,outgoing(d,"liveStep"))
    settled(d,outgoing(d,"liveStep"))
    release = outgoing(d,"released")
    check(release.body.itemId = invalid and release.body.liveStreamId = "ours","a channel that is left in between is still taken back, then it is returned")
    settled(d,release)
    checkedReturns(d,"a quiet channel")

    ' Before it plays.
    for each moment in ["before","waiting","sending"]
        d = tunerFixture()
        queueChannel(d,1)
        settled(d,outgoing(d,"liveOpen"),200)
        settled(d,outgoing(d,"claim"))
        settled(d,outgoing(d,"handover"))
        tunerMessage(d,{kind:"liveStart",index:1,quiet:moment = "before",body:{itemId:"channel"}})
        if moment = "sending"
            start = outgoing(d,"liveStart")
            quiet(d)
            settled(d,start)
            settled(d,outgoing(d,"liveStep"))
            settled(d,outgoing(d,"liveStep"))
        else
            if moment = "waiting" then quiet(d)
            noRequest(d,"the server does not hear of it "+moment)
            check(d.said.kind = "liveStart" and d.said.status = 204 and d.said.index = 1,"the picture comes all the same")
        end if
        tunerMessage(d,{kind:"liveList",index:1})
        settled(d,outgoing(d,"liveList"),200)
        leftChannel(d)
        settled(d,outgoing(d,"released"))
        checkedReturns(d,"quiet "+moment)
    end for

    ' A recording that goes on.
    answer = {playSessionId:"conversion",mediaSources:[{id:"file",transcodingUrl:"/list"}]}
    d = tunerFixture()
    queueChannel(d,1)
    d.wanted.recording = "file"
    d.wanted.user = "viewer"
    d.wanted.wasPlayed = false
    settled(d,nextTuner(d,0),200,answer)
    tunerMessage(d,{kind:"liveStart",index:1,body:{itemId:"file",playSessionId:"conversion"}})
    settled(d,outgoing(d,"liveStart"))
    quiet(d)
    settled(d,outgoing(d,"liveStep"))
    settled(d,outgoing(d,"liveStep"))
    leftChannel(d)
    release = outgoing(d,"released")
    check(release.body.itemId = invalid and release.body.playSessionId = "conversion" and release.body.failed,"the end of a recording does not name it")
    tunerAnswer(d,release,204,invalid,d.time)
    checkedReturns(d,"a quiet recording is not looked at afterwards")

    ' A server that is away for a while.
    d = preparedChannel()
    settled(d,outgoing(d,"liveList"),200)
    quiet(d)
    for each status in [503,0,-7,429]
        settled(d,outgoing(d,"liveStep"),status)
        check(nextStep(d,d.time) = invalid,"it is not asked again at once")
        d.time += 2
    end for
    first = outgoing(d,"liveStep")
    check(first.body.failed and first.body.itemId = "channel","the first step is tried until the server has heard it")
    settled(d,first)
    settled(d,outgoing(d,"liveStep"),404)
    noRequest(d,"what it refuses is over")
    quiet(d,true)
    settled(d,outgoing(d,"liveStep"),503)
    tunerMessage(d,{kind:"livePulse",index:1,url:"base/Sessions/Playing",body:{itemId:"channel"}})
    settled(d,outgoing(d,"livePulse"))
    noRequest(d,"whoever wants it noted again after all takes nothing back")
    quiet(d)
    settled(d,outgoing(d,"liveStep"),503)
    d.tuner.lastPing -= 20
    settled(d,outgoing(d,"ping"))
    leftChannel(d)
    d.time++
    settled(d,outgoing(d,"liveStep"))
    settled(d,outgoing(d,"liveStep"))
    settled(d,outgoing(d,"released"))
    checkedReturns(d,"a channel with a server that comes and goes")

    ' Noted again while the first step hangs.
    d = preparedChannel()
    settled(d,outgoing(d,"liveList"),200)
    d.tuner.item = "channel"
    tunerMessage(d,{kind:"liveQuiet",item:"channel",told:true,steps:quietSteps()})
    first = outgoing(d,"liveStep")
    tunerMessage(d,{kind:"livePulse",index:1,url:"base/Sessions/Playing",body:{itemId:"channel"}})
    settled(d,first,0)
    settled(d,outgoing(d,"liveStep"))
    settled(d,outgoing(d,"livePulse"))
    d.time += 5
    noRequest(d,"what had failed does not come after the new start")
    leftAll(d)

    ' A recording whose marks are being looked at.
    d = tunerFixture()
    queueChannel(d,1)
    d.wanted.recording = "file"
    d.wanted.item = "file"
    d.wanted.user = "viewer"
    settled(d,nextTuner(d,0),200,answer)
    tunerMessage(d,{kind:"liveStart",index:1,body:{itemId:"file",playSessionId:"conversion"}})
    settled(d,outgoing(d,"liveStart"))
    tunerMessage(d,{kind:"liveLeave",index:1,finalReport:{itemId:"file",playSessionId:"conversion"}})
    tunerAnswer(d,outgoing(d,"released"),204,invalid,d.time)
    read = outgoing(d,"readPlayed")
    tunerMessage(d,{kind:"liveQuiet",item:"file",told:true,steps:quietSteps()})
    settled(d,read,200,{id:"file",userData:{played:true}})
    settled(d,outgoing(d,"liveStep"))
    settled(d,outgoing(d,"liveStep"))
    noRequest(d,"what is put back is not marked once more")

    ' While the title opens again nothing of it is open.
    d = preparedChannel()
    settled(d,outgoing(d,"liveList"),200)
    leftChannel(d)
    release = outgoing(d,"released")
    quiet(d,true)
    noRequest(d,"what is on its way comes first")
    settled(d,release)
    settled(d,outgoing(d,"liveStep"))
    queueChannel(d,2)
    settled(d,outgoing(d,"liveStep"))
    settled(d,outgoing(d,"liveOpen"),200)
    leftAll(d)
    check(tunerIdle(d) = false,"the channel after that is still to be returned")
    quiet(d,true)
    check(d.steps.count() = 2 and d.tuner.quiet = true,"and what it had noted before is taken back from there as well")

    ' A recording opened again: its end must not bring the place back.
    d = tunerFixture()
    queueChannel(d,1)
    d.wanted.recording = "file"
    d.wanted.item = "file"
    settled(d,nextTuner(d,0),200,answer)
    tunerMessage(d,{kind:"liveStart",index:1,body:{itemId:"file",playSessionId:"conversion"}})
    settled(d,outgoing(d,"liveStart"))
    tunerMessage(d,{kind:"liveLeave",index:1,finalReport:{itemId:"file",playSessionId:"conversion"}})
    tunerMessage(d,{kind:"liveQuiet",item:"file",told:true,steps:quietSteps()})
    settled(d,outgoing(d,"liveStep"))
    settled(d,outgoing(d,"liveStep"))
    release = outgoing(d,"released")
    check(release.body.itemId = invalid,"the end of a recording that opens again does not name it either")
    tunerAnswer(d,release,204,invalid,d.time)

    ' The app ends.
    d = preparedChannel()
    quiet(d)
    closeTuner(d)
    settled(d,outgoing(d,"liveStep"),0)
    settled(d,outgoing(d,"liveStep"),0)
    settled(d,outgoing(d,"released"))
    checkedReturns(d,"what was cut off when the app ended is not said twice")
    check(tunerIdle(d),"and nothing holds it up")
end sub

sub quiet(d as object,told = false as boolean)
    tunerMessage(d,{kind:"liveQuiet",told:told,steps:quietSteps()})
end sub

sub leftAll(d as object)
    d.wanted = invalid
end sub

function albumSong(name as string, disc as integer, artist = "a" as string) as object
    return {id:name,name:name,type:"Audio",parentIndexNumber:disc,runTimeTicks:600000000#,artists:["Ann"],artistItems:[{id:artist,name:"Ann"}],
        mediaStreams:[{type:"Audio",codec:"flac",channels:2,bitDepth:24,sampleRate:44100,bitRate:900500}]}
end function

sub recordRules()
    words = {info_channel_count:"{count} channels",track_mono:"mono",track_stereo:"stereo",more_like_this:"like",albums:"albums",appears_on:"on",more_from:"from {artist}",music_videos:"clips",song_count_one:"{count} song",song_count_other:"{count} songs",
        runtime_minutes:"{minutes}m",runtime_hours:"{hours}h {minutes}m",runtime_whole_hours:"{hours}h",disc:"Disc {number}",play:"Play",shuffle:"Shuffle",instant_mix:"Mix",
        play_after_this:"next",queue_add:"queue",favorite_add:"like",favorite_remove:"unlike",go_to_album:"album",go_to_artist:"to {name}"}
    album = {id:"x",name:"X",type:"MusicAlbum",productionYear:1999,albumArtists:[{id:"a",name:"Ann"}],genres:["Folk","Pop"]}
    artist = {id:"a",name:"Ann",type:"MusicArtist"}
    parts = recordPaths(album,"me",words)
    check(parts.count() = 4 and parts[1].title = "from Ann" and instr(1,parts[1].path,"albumArtistIds=a&excludeItemIds=x") > 0,"an album is followed by the others of its artist")
    check(instr(1,parts[0].path,"parentId=x&sortBy=ParentIndexNumber,IndexNumber,SortName&fields=MediaStreams") > 0 and instr(1,parts[0].path,"&limit=") = 0,"all songs of an album come in its order")
    check(recordPaths({id:"y",name:"Y",type:"MusicAlbum"},"me",words).count() = 3,"an album of nobody has no such row")
    parts = recordPaths(artist,"me",words)
    check(parts.count() = 5 and parts[1].kind = "albums" and parts[4].shape = "round","an artist has albums, and artists like them in round pictures")
    check(instr(1,holderPath(artist,"me",true),"artistIds=a&sortBy=Random&limit=300") > 0 and instr(1,holderPath(artist,"me"),"sortBy=Album,Parent") > 0,"the server mixes the songs of an artist")
    check(instr(1,holderPath({id:"p",name:"P",type:"Playlist"},"me"),"/Playlists/p/Items") = 1 and instr(1,mixPath(album,"me"),"/Items/x/InstantMix?limit=200") = 1,"a playlist keeps its order")
    songs = [albumSong("1",1),albumSong("2",1),albumSong("3",2),albumSong("4",2)]
    check(recordFacts(album,songs,words) = "1999   4 songs   4m   Folk","an album says how long it is")
    check(artistLine(album) = "Ann" and artistLine({type:"MusicAlbum",albumArtist:"Bo"}) = "Bo" and artistLine({type:"Audio",artists:["Ann","Cy"],albumArtists:[{name:"Bo"}]}) = "Ann, Cy","a song names its own artists")
    check(not hasGuests(album,songs),"songs by the artist of the album need no name")
    songs[3].artistItems.push({id:"b",name:"Bo"})
    check(hasGuests(album,songs) and hasGuests({id:"y"},songs),"one with a guest does")
    s = clientLook().sizes
    discs = discHeadings(songs,words)
    check(discs.count() = 2 and discs[1].index = 2 and discs[1].name = "Disc 2","each disc has a heading")
    check(discHeadings([songs[0],songs[1]],words).count() = 0 and discHeadings([songs[2]],words).count() = 1,"a single disc has none, unless it is a later one")
    check(songPlace(1,discs,s) = 58+46 and songPlace(2,discs,s) = 2*58+2*46,"rows make room for the headings")
    list = {top:80,index:0,height:640,songs:{headings:[],below:30}}
    check(songsOffset(list,20,s) = 0,"a list begins at its top")
    list.index = 10
    offset = songsOffset(list,20,s)
    check(offset mod 58 = 0 and offset > 0,"without headings it moves by whole rows")
    check(firstSong(offset,20,list,s) = int((offset-80)/58),"only rows in sight are bound")
    list.index = 19
    check(songsOffset(list,20,s) = 80+20*58+30-640,"it ends with its last row")
    list.songs.headings = discs
    list.index = 3
    check(songsOffset(list,4,s) = 0 and firstSong(300,4,list,s) = 2,"headings count in where the first row stands")
    badges = songBadges(songs,words)
    check(badges.count() = 3 and badges[0].text = "FLAC" and badges[1].text = "24-bit / 44.1 kHz" and badges[2].text = "900 kbps","an album says how all of it sounds")
    songs[1].mediaStreams[0].sampleRate = 48000
    songs[2].mediaStreams[0].bitRate = 1200000
    check(songBadges(songs,words).count() = 2 and songBadges(songs,words)[1].text = "24-bit","what differs is left out")
    songs[3].mediaStreams = invalid
    check(songBadges(songs,words).count() = 0 and songBadges([],words).count() = 0,"a song without facts shares none")
    atmos = {type:"Audio",codec:"eac3",audioSpatialFormat:"DolbyAtmos",channels:6,bitRate:1540000}
    check(songBadges([{mediaStreams:[atmos]}],words)[0].tone = "behindCinemaSound" and songBadges([{mediaStreams:[atmos]}],words)[1].text = "1.5 Mbps","sound of cinemas has a colour")
    check(songSound({codec:"pcm_s16le",channels:2},words) = "PCM" and songSound({codec:"dts",profile:"DTS-HD MA",channels:8,channelLayout:"7.1"},words) = "DTS-HD MA 7.1" and songSound({},words) = "","kinds of sound are called what people call them")
    check(recordActions(album,true,words).count() = 4 and recordActions(album,true,words)[1].label = "" and recordActions(artist,true,words)[1].label = "Shuffle" and recordActions(artist,true,words)[3].key = "songs" and recordActions(artist,false,words).count() = 1,"without songs only the heart is left")
    song = songs[0]
    song.albumId = "x"
    song.userData = {isFavorite:true}
    facts = {page:"x",playing:false,pinned:false,keepsPlaces:true,isWatching:false,collects:true,administers:false}
    check(cardChoices(song,facts,words).count() = 5,"the menu of a song leads anywhere but to its own page")
    facts.page = "a"
    facts.playing = true
    choices = cardChoices(song,facts,words)
    check(choices.count() = 7 and choices[4].name = "unlike" and choices[6].id = "x","on the page of its artist only the album is left")
    check(artistChoices({albumArtists:[artist,{id:"b",name:"B"}],artistItems:[artist,{id:"c",name:"C"},{id:"d",name:"D"}]},"",words).count() = 3,"no menu has more than three artists")
    q = songQueue([1,2,3],1,{path:"/x",next:3,total:9})
    joinQueue(q,[8,9],true)
    joinQueue(q,[7],false)
    check(formatJson(q.items) = "[1,2,8,9,3,7]","songs go after this one or to the end")
    extendQueue(q,[4,5],2)
    check(formatJson(q.items) = "[1,2,8,9,3,4,5,7]","the rest of a long list stands before what was added")
    q = songQueue([1,2,3],0)
    shuffleSongs(q)
    before = q.items[1]
    joinQueue(q,[8],true)
    check(q.items[0] = 1 and q.items[1] = 8 and q.items[2] = before,"in a mixed queue it is next as well")
    shuffleSongs(q)
    check(formatJson(q.items) = "[1,2,3,8]" and q.index = 0,"turned off, it stands at the end")
end sub

' The first two are from the app in Dart, for texts where it takes the same mask. A phone has read the third.
sub qrChecks()
    check(squaresOf("tv 100239") = "fe0bf8 82e208 ba32e8 ba62e8 baaae8 824a08 feabf8 001800 aa3090 192488 1f6c98 e5c5d0 3f4c98 0096c8 fe16b8 827d40 bab2c0 ba22d0 baa8e8 824350 feaad8","a short text looks as in the other apps")
    check(squaresOf("https://github.com/ungodlyhour/every100009") = "fe61f3f8 82fdba08 ba2092e8 ba50b2e8 ba9932e8 82357208 feaaabf8 007c4800 aa6e5890 d9be8a48 ab1a06b8 a035d990 0776c658 b976ae48 d65aa2d8 902cee50 4a6e5b58 60c68668 bfca2598 640ddfd0 8766df80 00aa98b8 fe425ad8 8236e8d8 ba8bcf80 ba6069b8 babc91c8 82107c90 fecc5d98","an address looks as in the other apps")
    way = deviceRequest("http://nas.example.org:8096/a/rather/long/way/to/a/server/behind/another/one", ["123456"], "0123456789")
    check(way = "https://everyfin.org/in#http://nas.example.org:8096/a/rather/long/way/to/a/server/behind/another/one?code=123456&at=01234567&on=Roku","the code for a phone says where, the number and what asks")
    check(instr(1,deviceRequest("http://a", ["123456","111111","222222"], "0123456789"),"?code=123456&more=111111222222&at=") > 0,"several numbers let in several people")
    check(instr(1,readAsciiFile("pkg:/packages/core/lib/src/constants.dart"),"doorstepAddress = 'https://everyfin.org/in'") > 0,"it leads to the page of the other apps")
    digest = CreateObject("roEVPDigest")
    digest.setup("md5")
    bytes = CreateObject("roByteArray")
    bytes.fromAsciiString(squaresOf(way))
    check(qrCode(way).size = 49 and digest.process(bytes) = "3a90ea25065f0747f0eba5ff9f95b258","a long one has its version beside the marks and blocks of two lengths")
    check(qrCode(string(181,"x")) = invalid,"there is an end to what fits")
end sub

function squaresOf(text as string) as string
    grid = qrCode(text)
    rows = []
    for y = 0 to grid.size - 1
        row = ""
        for x = 0 to grid.size - 1 step 4
            digit = 0
            for i = x to x + 3
                digit *= 2
                if i < grid.size then if grid.dark[y * grid.size + i] then digit++
            end for
            row += lcase(stri(digit,16).trim())
        end for
        rows.push(row)
    end for
    return rows.join(" ")
end function

sub aboutChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    addresses = readAsciiFile("pkg:/apps/client/lib/constants.dart")
    plain = {hdr10:false,hlg:false,dolbyVision:false}
    about = aboutWords("about",words,"1.2.3",plain)
    check(about.details[0] = "Version 1.2.3, on Roku" and about.details[1] = "This TV doesn't show HDR","About says what runs where")
    check(aboutWords("about",words,"1",{hdr10:true,hlg:true,dolbyVision:true}).details[1] = "HDR on this TV: Dolby Vision, HDR10, HLG","and which HDR shows")
    check(instr(1,addresses,"sourceAddress = '" + about.address + "'") > 0 and instr(1,about.text,about.address) > 0,"the code leads where it does in the other apps")
    privacy = aboutWords("privacy",words,"1",plain)
    check(instr(1,addresses,"privacyAddress = '" + privacy.address + "'") > 0 and instr(1,privacy.text,"{") = 0 and privacy.notice = invalid,"so does that for privacy")
    check(aboutWords("home",words,"1",plain) = invalid,"other pages have no text above their rows")
    for each licence in licences()
        check(readAsciiFile("pkg:/tool/fonts/" + licence.file + ".txt") <> "","there is a licence for " + licence.name)
    end for
    rows = settingsRows({page:"about"},{},words)
    check(rows.count() = 3 and rows[1].detail = privacy.address and rows[2].key = "licences","both are on the page")
end sub

sub journalChecks()
    q = chr(34)
    for each example in [
        ["GET http://nas:8096/Items?api_key=abc failed","GET … failed"]
        ["Token="+q+"a b"+q+", next","Token=…, next"]
        [q+"Pw"+q+":"+q+"secret words"+q+","+q+"id"+q+":1",q+"Pw"+q+":…,"+q+"id"+q+":1"]
        ["no answer from media.example.org:8096","no answer from …"]
        ["media.example.org is away","… is away"]
        ["Page home at 3 s","Page home at 3 s"]
    ]
        check(withoutSecrets(example[0],"https://media.example.org:8096/base") = example[1],"kept back: " + example[0])
    end for
    check(withoutSecrets("The nas is on","http://nas:8096") = "The nas is on","a short name can be a word")
    journal = newJournal()
    part = journalPart(journal,0)
    check(part.text = "" and part.cursor = 0,"an empty journal has nothing to send")
    for i = 1 to 400
        writeLine(journal,"now",string(200,"x"))
    end for
    check(journal.added = 400 and journal.lines.count() < 400 and journal.size <= 60000,"the oldest go when there are too many")
    part = journalPart(journal,0,"head"+chr(10))
    gone = 400 - journal.lines.count()
    check(instr(1,part.text,"head"+chr(10)+"["+gone.toStr()+" journal entries missing]"+chr(10)+"now x") = 1,"what was lost is counted")
    check(len(part.text) < 40100 and part.cursor < 400,"one part has an end")
    rest = journalPart(journal,part.cursor)
    check(rest.cursor = 400 and instr(1,rest.text,"missing") = 0,"the next goes on from there")
    writeLine(journal,"now",string(9000,"y"))
    check(len(journal.lines.peek()) = 2000,"one line has an end")
    good = {v:[1],on:true,period:"p",remainingMs:3600000,until:"2026-01-02T00:00:00+00:00",server:"12.4.0"}
    check(debugOffer({features:{debug:good}}).server = "12.4.0","an administrator can ask for reports")
    for each change in [{on:false},{v:[2]},{period:""},{period:string(65,"x")},{remainingMs:0},{remainingMs:604800001},{remainingMs:"soon"},{until:invalid}]
        offer = {}
        offer.append(good)
        offer.append(change)
        check(debugOffer({features:{debug:offer}}) = invalid,"no sharing with " + formatJson(change))
    end for
    check(debugOffer({}) = invalid and debugOffer(invalid) = invalid,"nor with a plugin that knows nothing of it")
    file = {container:"mkv",transcodingUrl:"/x?a=1&TranscodeReasons=AudioCodecNotSupported%2CSubtitle",mediaStreams:[
        {type:"Video",codec:"hevc",profile:"Main 10",width:3840,height:2160,videoRangeType:"HDR10"}
        {type:"Audio",index:1,codec:"dts",channelLayout:"5.1"}
        {type:"Audio",index:2,codec:"aac"}
        {type:"Subtitle",index:3,codec:"subrip"}
    ]}
    check(describeFile({file:file,heard:1,shown:3}) = "mkv, hevc Main 10 3840x2160 HDR10, sound dts 5.1, subtitles subrip, because of AudioCodecNotSupported,Subtitle","a file in one line")
    check(describeFile({file:{}}) = "","one without facts says nothing")
end sub

sub memoryRuleChecks()
    source = {mediaStreams:[
        {type:"Audio",index:1,language:"eng",displayTitle:"English - Stereo",codec:"aac"}
        {type:"Audio",index:2,language:"en",displayTitle:"Commentary",codec:"aac"}
        {type:"Audio",index:3,displayTitle:"Isolated score",codec:"aac"}
    ]}
    check(alikeTrack(traitsOf(source,"Audio",2),source,"Audio") = 2,"of two in one language the title tells which")
    check(alikeTrack(traitsOf(source,"Audio",3),source,"Audio") = 3,"without a language the title is enough")
    check(alikeTrack({l:"fre",t:titleMark("x"),p:0,c:"aac"},source,"Audio") = invalid,"another language is no counterpart, whatever else is the same")
    check(alikeTrack({l:"en",t:0,p:1},source,"Audio") = 2,"where the titles say nothing the place does")
    check(traitsOf(source,"Audio",9) = invalid and alikeTrack(invalid,source,"Audio") = invalid,"what is not there is not kept")
    other = {mediaStreams:[{type:"Audio",index:7,language:"ger",codec:"ac3"},{type:"Subtitle",index:8,language:"fre"},{type:"Subtitle",index:9,language:"eng"}]}
    before = {mediaStreams:[{type:"Audio",index:1,language:"eng"},{type:"Audio",index:2,language:"ger"},{type:"Subtitle",index:3,language:"eng"},{type:"Subtitle",index:4,language:"dut"}]}
    carried = carriedTracks({file:before,heard:2,shown:3,second:4},other)
    check(carried.audio = 7 and carried.subtitle = 9 and carried.second = invalid,"another version goes on with what was on, as far as it has that")
    carried = carriedTracks({file:before,heard:1,shown:-1},other)
    check(carried.audio = invalid and carried.subtitle = -1,"no subtitles stay none")
    check(carriedTracks({file:{mediaStreams:[]},heard:invalid,shown:-1},other).count() = 0,"unless there were none to choose from")
    versions = [{id:"a",name:"4K"},{id:"b",name:"1080p"},{id:"c"}]
    check(sameVersion("1080p",versions).id = "b","a version is known by its name")
    check(sameVersion("Director's cut",versions) = invalid and sameVersion(invalid,versions) = invalid,"and none is taken for another")
    check(sameVersion("4K",[versions[0]]) = invalid,"where there is only one there is nothing to choose")
    person = {}
    for i = 1 to 20
        keepSeriesTracks(person,"s"+i.toStr(),{audio:{p:i}})
    end for
    keepSeriesTracks(person,"s5",{audio:{p:50}})
    check(person.tracks.count() = 16 and seriesTracks(person,"s5").audio.p = 50 and seriesTracks(person,"s4").count() = 0,"the last sixteen series are kept, each once")
    tracks = ownFirst([{language:"eng",index:1},{language:"ger",index:2},{index:3},{language:"deu",index:4}],["de"])
    check(tracks[0].index = 2 and tracks[1].index = 4 and tracks[2].index = 1,"tracks in one's own language come first, in the order they had")
end sub

sub typingRuleChecks()
    words = {shift:"Shift",space:"Space",delete:"Delete",done:"Done"}
    typing = {shifted:false,symbols:false,shortcuts:[]}
    rows = typingRows(typing,words)
    check(rows.count() = 5 and rows[0].count() = 10 and rows[3].count() = 10 and rows[4].count() = 5,"the keys stand in five rows")
    typing.symbols = true
    rows = typingRows(typing,words)
    check(rows[1].count() = 10 and rows[2].count() = 10 and rows[3].count() = 10 and rows[3][8].text = "€","so do the signs")
    check(nearestKey(0,10,5) = 0 and nearestKey(9,10,5) = 4 and nearestKey(4,10,5) = 2 and nearestKey(1,5,10) = 2 and nearestKey(5,6,10) = 9,"up and down go to the nearest key")
end sub

function heldLetter(page as object) as object
    page.sent.push(page.word)
    return {asyncCancel:callOff}
end function

sub callOff()
end sub

' What a page on a phone hears that has brought an address.
sub pageLetterChecks(key as object)
    delivery = {}
    tellPage(delivery,"lost")
    tendPage(delivery,0)
    check(delivery.page = invalid,"without a page nobody is told")
    friend = newKey()
    delivery.post = {key:key,friend:friend,lines:{},clock:CreateObject("roTimespan"),pairedAt:-240000}
    bringLetter(invalid,delivery,{kind:"entry",data:{address:"typed"}})
    page = delivery.page
    check(keyText(page.key) = keyText(backKey(friend)),"it waits where only the two know")
    page.sent = []
    page.send = heldLetter
    tendPage(delivery,0)
    check(page.sent.count() = 0 and delivery.post = invalid,"at first there is nothing to say to it")
    tellPage(delivery,"link")
    tendPage(delivery,100)
    tendPage(delivery,200)
    check(page.sent.join(" ") = "link","it is told once at a time")
    pageHeard(delivery,404,1000)
    tendPage(delivery,2900)
    check(page.sent.count() = 1,"while nobody listens there is a pause")
    tendPage(delivery,3000)
    check(page.sent.join(" ") = "link link","before it is told again")
    tendPage(delivery,7000)
    tendPage(delivery,9000)
    check(page.sent.count() = 3,"an answer that never comes is waited for no longer than four seconds")
    pageHeard(delivery,204,9100)
    tendPage(delivery,20000)
    check(page.sent.count() = 3,"once it has heard there is silence")
    tellPage(delivery,"link")
    for i = 1 to 30
        tendPage(delivery,20000 + i * 5000)
        if page.transfer <> invalid then pageHeard(delivery,0,20000 + i * 5000)
    end for
    check(page.sent.count() = 13,"after ten times nobody is there")

    delivery.page.next = pageWord("key",keyText(key))
    page.sent = []
    bringLetter(invalid,delivery,{kind:"entryCode",data:{address:""}})
    tendPage(delivery,300000)
    check(page.sent.count() = 0,"another code that no phone can reach is none")
    bringLetter(invalid,delivery,{kind:"entryCode",data:{address:"https://everyfin.org/in#new"}})
    tendPage(delivery,300000)
    check(page.sent.count() = 1 and parseJson(page.sent[0]).key = keyText(key),"after a wrong address it hears of the next code")
    bringLetter(invalid,delivery,{kind:"entryOutdated"})
    waitForLetters(delivery,{index:2,device:"d",again:true},invalid)
    check(keyText(delivery.post.friend) = keyText(friend) and delivery.page.next = pageWord("place",letterName(delivery.post.key)),"and needs no other number")
    check(tendLetters(delivery.post,360001).kind = "entryAnew","until its number is ten minutes old")
    delivery.post.pairedAt = -500000
    bringLetter(invalid,delivery,{kind:"entry",data:{address:"typed"}})
    waitForLetters(delivery,{index:2,device:"d",again:true},invalid)
    check(delivery.post.friend <> invalid and tendLetters(delivery.post,100001).kind = "entryAnew","however often it has tried again")
    delivery.post.pairedAt = -600000
    bringLetter(invalid,delivery,{kind:"entry",data:{address:"typed"}})
    waitForLetters(delivery,{index:2,device:"d",again:true},invalid)
    check(delivery.post.friend = invalid and delivery.page.next <> invalid,"after that it still hears that the address was wrong")
    waitForLetters(delivery,{index:3,device:"d",again:false},invalid)
    check(delivery.post.friend = invalid and delivery.page = invalid,"but whoever comes after an address that was typed here does")
    delivery.post = {key:key,lines:{}}
    bringLetter(invalid,delivery,{kind:"entry",data:{serverId:"k",addresses:[],secrets:[]}})
    check(delivery.page = invalid,"the app on a phone says all at once, and needs no answer")
end sub

sub suggestionChecks()
    night = CreateObject("roDateTime")
    night.fromISO8601String("2026-12-31T03:30:00Z")
    basis = suggestionBasis(night.asSeconds(),[{id:"a"},{live:true},{id:"b"}],["c"])
    check(right(basis,8) = " a b - c","suggestions are for the libraries and what is left out")
    check(basis <> suggestionBasis(night.asSeconds() + 7200,[{id:"a"},{live:true},{id:"b"}],["c"]) or left(basis,10) <> "2026-12-30","and for a day that begins at four")
    check(takingTurns([["a","b","c"],[],["d"]]).join("") = "adbc","lists take turns")
    parts = suggestionParts({items:[{id:"mixed"},{id:"hidden"},{id:"tv",type:"Channel"},{id:"b",collectionType:"books"}]},["hidden"],"u")
    check(parts.count() = 3 and parts[0].kind = "advice" and parts[1].kind = "watched" and parts[2].kind = "others","a library without a kind can have both")
    check(leftOutOfHome({myMediaExcludes:["a-b"],latestItemsExcludes:["c"]}).join(" ") = "ab c" and leftOutOfHome({}).count() = 0,"hidden libraries have no part in them either")
end sub

' A phone writes with a key, and gets back what the TV does.
function posted(post as object, key as object, word as string, elapsed = 0 as integer) as object
    return readLetter(post,sealLetter(key,word),elapsed)
end function

function promiseWord(key as object, half as object) as string
    return pageWord("promise",promiseOf(key,half))
end function

function halfOf(post as object, heard as object) as object
    return entryWord(openLetter(backKey(post.key),heard.answer)).half
end function

function sameWord(isSame as string) as string
    return "{" + chr(34) + "isSame" + chr(34) + ":" + isSame + "}"
end function

' As EntryWait in packages/core with its tests.
sub pairChecks(example as object, key as object)
    ofPhone = entryWord(pageWord("half",example.pair.ofPhone)).half
    ofDevice = entryWord(pageWord("half",example.pair.ofDevice)).half
    pair = entryPair(key,ofPhone,ofDevice)
    check(pair.number = example.pair.number and keyText(pair.key) = example.pair.key,"both ends come to the same number and key")
    check(promiseOf(key,ofPhone) = example.pair.promise,"and the phone promises its half first")
    check(entryWord(pageWord("half","short")) = invalid and entryWord(pageWord("half",example.pair.ofPhone + "=")) = invalid,"half a half is none")

    delivery = {}
    waitForLetters(delivery,{index:1,device:"d"},invalid)
    post = delivery.post
    server = formatJson({serverId:"s",addresses:["http://a"],secrets:[]}).replace("serverid","serverId")
    for each word in [server,pageWord("address","typed")]
        heard = posted(post,post.key,word)
        check(heard.answer = invalid and heard.reply.kind = "entryOutdated","an older phone is told nothing, and the page says why")
    end for
    for each word in [sameWord("true"),pageWord("half",keyText(ofPhone)),"{}"]
        heard = posted(post,post.key,word)
        check(heard.answer = invalid and heard.reply = invalid,"nobody begins in the middle")
    end for
    heard = posted(post,post.key,promiseWord(post.key,ofPhone))
    ours = halfOf(post,heard)
    check(ours.count() = 16 and heard.reply = invalid and post.number = "","the TV shows its half to whoever has promised one")
    check(keyText(halfOf(post,posted(post,post.key,promiseWord(post.key,ofPhone)))) = keyText(ours) and post.greetings = 1,"the same one at each of its addresses")
    heard = posted(post,post.key,pageWord("half",keyText(ofDevice)))
    check(heard.answer = invalid and post.number = "","another half than the one that was promised is none")
    heard = posted(post,post.key,pageWord("half",keyText(ofPhone)),5000)
    pair = entryPair(post.key,ofPhone,ours)
    check(heard.answer.count() = 0 and heard.reply.kind = "entryCode" and heard.reply.data.number = pair.number and not heard.reply.data.isSure,"then the page has the number")
    check(posted(post,post.key,pageWord("half",keyText(ofPhone)),6000).reply = invalid,"once")
    check(posted(post,post.key,server).reply.kind = "entryOutdated","also now nobody is let in with the code alone")
    heard = posted(post,pair.key,sameWord("true"))
    check(heard.answer.count() = 0 and heard.reply.data.isSure and heard.reply.data.number = pair.number,"somebody has said that it is the same")
    check(posted(post,pair.key,"{}").answer = invalid,"other words are none")
    heard = posted(post,pair.key,server)
    check(heard.answer.count() = 0 and heard.reply.kind = "entry" and heard.reply.data.serverId = "s","and whoever has compared it brings the server")

    old = keyText(post.key)
    heard = posted(post,pair.key,sameWord("false"))
    check(heard.answer.count() = 0 and heard.reply.kind = "entryAnew","another number on the phone")
    bringLetter(invalid,delivery,heard.reply)
    post = delivery.post
    check(keyText(post.key) <> old and post.number = "" and post.friend = invalid and post.index = 1 and post.device = "d","begins with another code")
    check(posted(post,pair.key,server).answer = invalid,"which that phone has not read")
    for i = 1 to 5
        half = newKey()
        ours = halfOf(post,posted(post,post.key,promiseWord(post.key,half)))
        posted(post,post.key,pageWord("half",keyText(half)),1000)
    end for
    pair = entryPair(post.key,half,ours)
    check(post.number = pair.number and post.greetings = 5,"the phone that came last has the number")
    check(tendLetters(post,601001).kind = "entryAnew","for ten minutes")
    heard = posted(post,post.key,promiseWord(post.key,newKey()))
    check(heard.answer = invalid and heard.reply.kind = "entryAnew","nobody goes on until it is the one that somebody expects")

    ending = chr(13) + chr(10)
    check(lineAnswer(invalid).toAsciiString() = "HTTP/1.1 404 Not Found" + ending + "Content-Length: 0" + ending + "Connection: close" + ending + ending,"a phone at home hears when its letter could not be read")
    check(lineAnswer(textBytes("")).toAsciiString() = "HTTP/1.1 204 No Content" + ending + "Connection: close" + ending + ending,"or that it was")
    check(lineAnswer(textBytes("abc")).toAsciiString() = "HTTP/1.1 200 OK" + ending + "Content-Length: 3" + ending + "Connection: close" + ending + ending + "abc","or gets an answer")
    quote = chr(34)
    check(meetingAnswer("7",invalid) = "{'id':'7','isRead':false}".replace("'",quote) and meetingAnswer("7",textBytes("")) = "{'id':'7','isRead':true}".replace("'",quote) and meetingAnswer("7",textBytes("abc")) = "{'id':'7','isRead':true,'letter':'YWJj'}".replace("'",quote),"and so does one at the meeting point")
end sub

sub letterChecks()
    example = parseJson(readAsciiFile("pkg:/conformance/letter.json"))
    key = CreateObject("roByteArray")
    key.fromBase64String(example.key + "==")
    letter = CreateObject("roByteArray")
    letter.fromBase64String(example.letter)
    check(letterName(key) = example.name,"both sides meet at the same place")
    check(openLetter(key,letter) = example.text,"a letter of the other clients can be read")
    letter[40] = differing(letter[40],1)
    check(openLetter(key,letter) = "","one that was changed is none")
    letter[40] = differing(letter[40],1)
    check(openLetter(newKey(),letter) = "" and openLetter(key,bytesOf(letter,0,47)) = "","another key or half a letter opens nothing")
    check(letterName(backKey(key)) = example.back,"and the answer has a place of its own")
    for each text in ["a",pageWord("link","https://everyfin.org/in#http://a:8096?code=123456"),string(1500,"x")]
        answer = sealLetter(backKey(key),text)
        check(openLetter(backKey(key),answer) = text and answer.count() mod 1024 = 48 and openLetter(key,answer) = "","only whoever has the key for the answers reads one")
    end for
    check(parseJson(pageWord("link","a" + chr(34) + "b")).link = "a" + chr(34) + "b","a link is written as it is")
    pageLetterChecks(key)
    pairChecks(example,key)
    first = newKey()
    check(first.count() = 16 and first.toHexString() <> newKey().toHexString(),"each key is a new one")
    check(entryAddress(key,"device-1",["192.168.1.5:50000","10.0.0.5:50000"]) = "https://everyfin.org/in#new?key=" + example.key + "&id=device-1&by=192.168.1.5:50000,10.0.0.5:50000&on=Roku&v=2","the code says who the TV is and where")
    check(instr(1,entryAddress(key,"device-1",[]),"by=") = 0 and qrCode(entryAddress(key,"123e4567-e89b-12d3-a456-426655440000",["192.168.100.200:50000","172.16.100.200:50000"])) <> invalid,"the longest one is still a QR code")
    check(homeAddresses({a:"203.0.113.5",b:"10.0.0.5",c:"192.168.1.5",d:"172.32.0.1",e:"172.16.0.1"}).join(" ") = "192.168.1.5 10.0.0.5","only addresses at home are in it, two at most")
    check(homeAddresses({}).count() = 0,"without a network there is none")
    check(oldestLine({a:{since:5},b:{since:2},c:{since:9}}) = "b","the line that is open for the longest makes way for a new one")

    crlf = chr(13) + chr(10)
    head = "POST /" + example.name + " HTTP/1.1" + crlf + "Host: x" + crlf + "Content-Length: 5" + crlf + crlf
    whole = textBytes(head + "abcde")
    found = postedLetter(whole,whole.count(),example.name)
    check(found.status = 200 and bytesOf(whole,found.start,found.count).toAsciiString() = "abcde","a posted letter is found")
    check(postedLetter(whole,whole.count()-1,example.name).status = 100 and postedLetter(whole,20,example.name).status = 100,"half of it waits for the rest")
    for each wrong in [head.replace("POST","GET"),head.replace(example.name,"0"),head.replace("Content-Length: 5","Content-Length: 99999"),head.replace("Content-Length: 5","X: 5"),head.replace("Host",chr(200))]
        bytes = textBytes(wrong)
        check(postedLetter(bytes,bytes.count(),example.name).status = 404,"nothing else is taken")
    end for

    word = entryWord(formatJson({serverId:"s",addresses:["http://a:8096/","javascript:x",7],secrets:["one","",invalid]}).replace("serverid","serverId"))
    check(word.serverId = "s" and word.addresses.join(" ") = "http://a:8096" and word.secrets.join(" ") = "one","what a phone says is looked through")
    check(entryWord("{" + chr(34) + "address" + chr(34) + ":" + chr(34) + "typed" + chr(34) + "}").address = "typed","it may be an address only")
    check(entryWord("") = invalid and entryWord("{}") = invalid and entryWord("[]") = invalid,"or nothing that this TV knows")
end sub

sub keptChecks(words as object)
    films = {key:"films",name:"Films",kinds:"Movie",shape:"poster"}
    view = {id:"l",collection:"movies"}
    check(keptName(view,films) = "l-movies" and keptName(view,{key:"collections"}) = "l-moviecollections" and keptName({id:"t",collection:"tvshows"},{key:"collections"}) = "t-collections","the names of the official apps")
    check(keptName({},films) = "" and keptName(view,{key:"songs",music:true}) = "" and keptName(view,{key:"about"}) = "","other lists have none")
    grid = libraryList(view,[films],{})
    check(parseJson(keptOrder(grid,words)).sortBy = "SortName" and parseJson(keptOrder(grid,words)).sortOrder = "Ascending","an order is written as they do")
    for each broken in ["","x","{}","{""SortBy"":7,""SortOrder"":""Ascending""}","{""SortBy"":""Unknown"",""SortOrder"":""Ascending""}","[1]"]
        kept = {}
        kept["l-movies"] = broken
        check(listMemory(films,words,kept,"l-movies").order = "name","what makes no sense counts as nothing: "+broken)
    end for
    ' What only this TV keeps.
    check(leftHere(grid,words).count() = 0 and ownName(grid) = "l-movies","a list as usual is nothing to keep")
    grid.left.choices = toggleChoice(toggleChoice({},"status","IsPlayed"),"series_status","Ended")
    grid.left.names = false
    grid.left.order = "added"
    here = parseJson(formatJson(leftHere(grid,words)))
    check(here.count() = 2 and here.bare,"what it was narrowed down by and that it has no names")
    again = listMemory(films,words,invalid,"l-movies",here)
    check(again.choices.count() = 1 and again.choices["status"][0] = "IsPlayed" and not again.names and again.order = "name","it comes back, without what nobody can choose in this list")
    for each broken in [{choices:7},{choices:{status:"IsPlayed"}},{choices:{status:[7,""]}},{choices:{status:[]}}]
        check(listMemory(films,words,invalid,"",broken).choices.count() = 0,"what makes no sense is not a filter")
    end for
    music = libraryList({id:"m",collection:"music"},[songSection(words),albumSection(words)],{lists:[{id:"m-songs",chosen:{order:"added",turned:true}}]})
    check(music.left.order = "added" and music.left.descending = false and ownName(music) = "m-songs","the order of music is kept here as well, also the other way round")
    check(leftHere(music,words).order = "added" and leftHere(music,words).turned = true,"and stays as it was")
    chooseOrder(music,"album",words)
    check(leftHere(music,words).count() = 0,"the usual one is nothing to keep")
    useSection(music,1)
    check(music.left.order = "name" and music.left.descending = invalid,"every tab has its own")
    songs = listPage(invalid,{name:"Ann"},songSection(words),{})
    songs.left.choices = toggleChoice({},"years","1999")
    songs.left.order = "title"
    check(ownName(songs) = "songs" and leftHere(songs,words).choices = invalid and leftHere(songs,words).order = "title","those of an artist have an order for all of them, and no filters")
    check(ownName(listPage(invalid,{id:"f",name:"Folder"},folderSection("Folders"),{})) = "" and ownName(listPage(invalid,{id:"l",name:"Drama"},{key:"about",name:"Drama",kinds:"Movie",shape:"poster"},{})) = "","the page of a folder or a genre keeps nothing")
    lists = withKept(withKept([],"a",{bare:true}),"b",{bare:true})
    check(keptUnder(withKept(lists,"a",{}),"a").count() = 0 and withKept(lists,"a",{}).count() = 1,"a list that is as usual again takes no room")
    job = {document:"sections",edit:{key:"custom",name:"l-movies",value:"new"}}
    data = {customPrefs:{}}
    check(needsEdit(job,data) and applyEdit(job,data) and data.customPrefs["l-movies"] = "new" and not needsEdit(job,data),"only that one choice is written")
end sub

sub neighbourChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    q = chr(34)
    found = neighbourOf("{"+q+"Address"+q+":"+q+"http://192.168.1.10:8096"+q+","+q+"Id"+q+":"+q+"a"+q+","+q+"Name"+q+":"+q+"Home"+q+",\"+q+"EndpointAddress\"+q+":null}")
    check(found = invalid,"a broken answer is none")
    found = neighbourOf("{"+q+"Address"+q+":"+q+"http://192.168.1.10:8096"+q+","+q+"Id"+q+":"+q+"a"+q+","+q+"Name"+q+":"+q+"Home"+q+","+q+"EndpointAddress"+q+":null}")
    check(found.id = "a" and found.name = "Home" and found.address = "http://192.168.1.10:8096","a server at home says who and where it is")
    for each text in ["","[]","{}","{"+q+"Address"+q+":"+q+"javascript:x"+q+","+q+"Id"+q+":"+q+"a"+q+","+q+"Name"+q+":"+q+"b"+q+"}"]
        check(neighbourOf(text) = invalid,"no server: " + text)
    end for
    look = {index:4,asked:3,seen:{},port:invalid}
    check(askNeighbours(look,5999) = invalid and askNeighbours(look,6000).kind = "looked","a search ends after three questions")
    check(serverProblem(200,{version:"10.10.7",startupWizardCompleted:true},words) = words.connect_error_too_old and serverProblem(200,{version:"9.9",startupWizardCompleted:true},words) = words.connect_error_too_old,"an old server says so")
    check(serverProblem(200,{version:"10.11.0",startupWizardCompleted:true},words) = "" and serverProblem(200,{version:"12.4.0",startupWizardCompleted:true},words) = "","newer ones are fine")
    check(serverProblem(200,{version:"12.4.0"},words) = words.connect_error_not_set_up and serverProblem(503,invalid,words) = words.connect_error_not_ready and serverProblem(-6,invalid,words) = words.connect_error_unreachable,"the rest has its own words")
end sub

function describedRuns(runs as object) as string
    names = []
    for each piece in runs
        text = piece.text
        if piece.italic then text += " italic"
        if piece.bold then text += " bold"
        if piece.color <> invalid then text += " "+piece.color
        names.push(text)
    end for
    return names.join("|")
end function

' The same examples as for the client: conformance/subtitles.json.
sub subtitleChecks()
    examples = parseJson(readAsciiFile("pkg:/conformance/subtitles.json"))
    cues = timedTexts({TrackEvents:examples.timing.events})
    for each example in examples.timing.shown
        said = wordsAt(cues,linesAt(cues,example.at))
        check(plainWords(said.main) = example.main and plainWords(said.top) = example.top,"the right lines after "+example.at.toStr()+" s")
        after = changeAfter(cues,example.at)
        if example.next = invalid then check(after = invalid,"nothing follows") else check(after = example.next,"what comes next after "+example.at.toStr()+" s")
    end for
    for each example in examples.tails
        cues = timedTexts({TrackEvents:[example.newer,example.older]})
        check(oneIsShown(cues,example.until-.001) and not oneIsShown(cues,example.until),"a line is there until "+example.until.toStr()+" s: "+example.why)
    end for
    for each example in examples.texts
        check(plainWords(readWords(example.written)) = example.plain,example.written+" reads "+example.plain)
    end for
    for each example in examples.voices
        check(describedRuns(readWords(example.written)) = example.runs.join("|"),example.written+" keeps its voices")
    end for
    check(timedTexts(invalid) = invalid and timedTexts({}).from.count() = 0 and timedTexts({TrackEvents:[{Text:4},7,{Text:"A"}]}).text.join("") = "A","an answer with nothing usable has no lines")
    check(linesAt(timedTexts({}),5).count() = 0 and changeAfter(timedTexts({}),5) = invalid,"and shows none")
    lines = wordLines(readWords("One <i>and"+chr(10)+"two</i>"+chr(10)+chr(10)+"three"))
    check(lines.count() = 4 and describedRuns(lines[0]) = "One |and italic" and describedRuns(lines[1]) = "two italic" and lines[2].count() = 0,"every line of the file is one on the screen")
    look = subtitleLook({},clientLook())
    check(look.style.fontSize = 32 and look.style.fontWeight = 600 and look.style.color = "#FFFFFF" and look.colored and look.higher = 0,"they look as in the client from the start")
    who = {settings:{subtitle_size:["140",1&],subtitle_bold:["off",1&],subtitle_color:["yellow",1&],subtitle_height:["20",1&],subtitle_edge:["none",1&]}}
    look = subtitleLook(who,clientLook())
    check(int(look.style.fontSize*10+.5) = 448 and look.style.fontWeight = 400 and look.style.color = "#FFE45C" and not look.colored and look.higher = .2,"or as somebody wants them")
    check(subtitleEdges("none").count() = 0 and subtitleEdges("outline").count() = 8 and subtitleEdges("raised").count() = 3 and subtitleEdges("shadow").count() = 17,"their edges are copies behind them")
    check(readableColor("ffff00") = "#ffff00" and readableColor("0000ff") = "#8080ff" and readableColor("000000") = "#808080","dark colours are made lighter")
    profiles = subtitleProfiles("pictures")
    check(profiles[0].Format = "vtt" and profiles[1].Method = "External" and profiles[3].Method = "Encode","the server draws pictures of words")
    check(subtitleProfiles("styled")[0].Method = "External" and subtitleProfiles("styled")[1].Method = "Encode" and subtitleProfiles("all")[0].Method = "Encode","and whatever else somebody leaves to it")
    check(hereSetting({},"drawn_in_subtitles") = "pictures" and hereSetting({drawn_in_subtitles:"all"},"drawn_in_subtitles") = "all" and hereSetting(invalid,"drawn_in_subtitles") = "pictures","what goes for the TV has a usual value as well")
end sub

function oneIsShown(cues as object, at as double) as boolean
    said = wordsAt(cues,linesAt(cues,at))
    return instr(1,plainWords(said.main)+plainWords(said.top),"One") > 0
end function

' How far the server goes: planner.dart.
sub deliveryChecks()
    facts = {video:{h264:true,hevc:true},audio:{aac:2,ac3:6,eac3:6},main10:true,uhd:true,hdr10:true,hlg:false,dolbyVision:false}
    pieces = deviceProfile(facts).transcodingProfiles[0]
    check(pieces.container = "mp4" and pieces.videoCodec = "h264,hevc" and pieces.audioCodec = "ac3,eac3,aac" and pieces.maxAudioChannels = "6","a picture in HEVC and sound for a receiver may stay as they are in pieces")
    facts.isStereo = true
    pieces = deviceProfile(facts,true).transcodingProfiles[0]
    check(pieces.container = "ts" and pieces.videoCodec = "h264" and pieces.audioCodec = "aac" and pieces.maxAudioChannels = "2","a new picture comes in what every Roku plays, with stereo as it was")
    facts.isStereo = false
    ' A server goes by the lowest of the limits it is told, whichever picture they are about.
    facts.own = "hevc"
    profile = deviceProfile(facts)
    check(profile.transcodingProfiles[0].container = "mp4" and profile.transcodingProfiles[0].videoCodec = "hevc" and boundOf(profile,"Width") = "3840" and boundOf(profile,"VideoLevel") = "","of a film in HEVC it only hears what goes for that")
    check(profile.directPlayProfiles[0].videoCodec = "h264,hevc","what the TV plays is all there")
    facts.own = "h264"
    profile = deviceProfile(facts)
    check(profile.transcodingProfiles[0].container = "ts" and profile.transcodingProfiles[0].videoCodec = "h264" and boundOf(profile,"Width","h264") = "1920" and boundOf(profile,"VideoLevel","h264") = "41" and boundOf(profile,"Width","hevc") = "","and of one in H.264 what goes for that")
    check(boundOf(deviceProfile(facts,true),"Width","h264") = "1920" and not playbackRequest(facts,"one",0,{},"original",true).enableDirectPlay,"a new picture is not in the file")
    facts.choices = {video:"hevc"}
    profile = deviceProfile(facts,true)
    check(boundOf(profile,"Width") = "3840" and profile.maxStreamingBitrate = 40000000,"one in HEVC may be as large as that plays")
    check(channelRequest(facts,"one",true).deviceProfile.transcodingProfiles[0].container = "ts" and channelRequest(facts,"one",true).deviceProfile.transcodingProfiles[0].videoCodec = "h264","but not that of a channel, which only comes in TS")
    facts.delete("choices")
    facts.delete("own")
    old = {video:{h264:true,hevc:false},audio:{aac:2},main10:false,uhd:false}
    check(deviceProfile(old).transcodingProfiles[0].container = "ts","an older player gets nothing else")
    request = playbackRequest(facts,"one",0,{},"repackaged")
    check(not request.enableDirectPlay and request.allowVideoStreamCopy and request.deviceProfile.transcodingProfiles[0].container = "mp4","repackaged leaves the picture")
    request = playbackRequest(facts,"one",0,{},"converted")
    check(not request.allowVideoStreamCopy and not request.allowAudioStreamCopy and request.maxStreamingBitrate = 10000000 and request.deviceProfile.transcodingProfiles[0].container = "ts","converted leaves nothing")
    facts.most = 4000000
    check(playbackRequest(facts,"one",0).maxStreamingBitrate = 4000000 and deviceProfile(facts).codecProfiles.peek().conditions.peek().value = "40000000","a wish for less is one for the whole stream")
    facts.delete("most")

    picture = {type:"Video",codec:"hevc",bitRate:25000000,width:3840,height:1608,bitDepth:10,videoRangeType:"HDR10"}
    file = {mediaStreams:[{type:"Audio",index:1,codec:"dts",channels:6},picture]}
    address = "/videos/a/master.m3u8?VideoCodec=h264,hevc&VideoBitrate=39000000&AudioCodec=ac3"
    check(keepsPicture(address,file,facts),"only the sound of this one is converted")
    check(not keepsPicture(address+"&SubtitleStreamIndex=2&SubtitleMethod=Encode",file,facts),"with words drawn into it the picture is a new one")
    check(keepsPicture(address+"&SubtitleMethod=Encode",file,facts),"which a server also writes when there are none")
    check(not keepsPicture(address.replace("39000000","8000000"),file,facts),"with fewer bits as well")
    check(not keepsPicture(address,file,old),"and where HEVC does not play")
    check(not keepsPicture(address+"&MaxWidth=1920",file,facts) and not keepsPicture(address+"&MaxHeight=1080",file,facts) and keepsPicture(address+"&MaxWidth=3840&MaxHeight=2160",file,facts),"and where it may not be as large")
    check(not keepsPicture(address.replace("h264,hevc","h264"),file,facts),"or has to be in another codec")
    older = {type:"Video",codec:"h264",bitRate:8000000,width:1920,height:1080,bitDepth:8,videoRangeType:"SDR",level:41}
    check(keepsPicture(address,{mediaStreams:[older]},facts),"H.264 is taken over")
    older.level = 51
    check(not keepsPicture(address,{mediaStreams:[older]},facts),"up to a level")
    older = {type:"Video",codec:"h264",width:1920,height:1080}
    check(keepsPicture(address,{liveStreamId:"l",mediaStreams:[older]},facts) and not keepsPicture(address,{mediaStreams:[older]},facts),"of a channel nobody has to know its bitrate")
    picture.videoRangeType = "DOVI"
    check(not keepsPicture(address,file,facts),"Dolby Vision alone needs a TV for it")
    facts.dolbyVision = true
    check(keepsPicture(address,file,facts),"which takes it as it is")
    picture.videoRangeType = "HDR10"
    facts.uhd = false
    check(not keepsPicture(address,file,facts),"4K does not go to a screen without it")
    facts.uhd = true
    picture.delete("bitRate")
    check(not keepsPicture(address,file,facts) and keepsPicture(address,{mediaStreams:[]},facts),"the server makes a new one of what it knows too little about")

    check(nextDelivery({method:"DirectPlay"},"original") = "repackaged" and nextDelivery({method:"DirectStream",kept:true},"repackaged") = "converted" and nextDelivery({method:"Transcode",kept:false},"original") = invalid and nextDelivery({method:"Transcode",kept:true},"converted") = invalid,"each failure leads one step further, and then no more")
    source = {id:"s",container:"mkv",supportsDirectPlay:false,transcodingUrl:"/Videos/f/master.m3u8"}
    check(streamPlan({mediaSources:[source]},"","f",{},true).method = "DirectPlay","somebody can insist on the file")
    check(streamOf(file,"Audio",1).codec = "dts" and streamOf(file,"Audio",7) = invalid and streamOf({},"Video") = invalid,"a track by its number")
    channel = channelRequest(facts,"one",false,{source:"s"})
    check(channel.lookupCI("mediaSourceId") = invalid and channel.lookupCI("audioStreamIndex") = invalid,"a channel comes with its usual tracks")
    channel = channelRequest(facts,"one",false,{source:"s",audio:2,subtitle:-1})
    check(channel.lookupCI("mediaSourceId") = "s" and channel.lookupCI("audioStreamIndex") = 2 and channel.lookupCI("subtitleStreamIndex") = -1,"or with those that somebody chose")
    tracks = {mediaStreams:[{type:"Audio",index:1,language:"eng"},{type:"Audio",index:2,language:"dan"},{type:"Subtitle",index:3,language:"dan",isTextSubtitleStream:false,codec:"DVBSUB"},{type:"Subtitle",index:4,language:"eng",isTextSubtitleStream:true,codec:"eia_608"}]}
    named = {off:"Off"}
    rows = channelSounds(tracks,named,[])
    check(rows.count() = 2 and rows[1].value = 2 and rows[1].pick = "channelSound","a channel in two languages has a choice")
    rows = channelSubtitles(tracks,named,[])
    check(rows.count() = 2 and rows[0].value = -1 and rows[1].value = 3,"and of its subtitles those that the server can draw")
    check(channelTrack(tracks,invalid,invalid,"Audio") = 1 and channelTrack(tracks,2,1,"Audio") = 2 and channelTrack(tracks,invalid,invalid,"Subtitle") = -1 and channelTrack({},invalid,invalid,"Audio") = -1,"what is on is known without being told")
    check(channelProblem(invalid) = "unplayable" and channelProblem(502) = "unplayable" and channelProblem(200) = "unplayable","a channel that does not come has something wrong with it")
    check(channelProblem(403) = "refused" and channelProblem(0) = "away" and channelProblem(-7) = "away","unless the server refuses it, or cannot be reached")
    check(channelProblem(500,true) = "silent" and channelProblem(invalid,true) = "unplayable" and channelProblem(403,true) = "refused","or gets nothing from it once it is open")
    check(openingStatus(200,{errorCode:"NotAllowed",mediaSources:[]}) = 403 and openingStatus(200,{errorCode:"NoCompatibleStream"}) = 502 and openingStatus(200,invalid) = 502,"an answer without a stream may say why")
    check(openingStatus(403,invalid) = 403 and openingStatus(-7,invalid) = -7,"and any other goes on as it is")
    channel = channelRequest(facts,"one",false)
    check(channel.deviceProfile.transcodingProfiles[0].container = "ts" and channel.deviceProfile.transcodingProfiles[0].audioCodec = "aac" and facts.isStereo = false,"channels come as before")
end sub

function codesOf(choices as object) as string
    codes = []
    for each entry in choices
        codes.push(entry.value)
    end for
    return codes.join(" ")
end function

sub qualityChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    look = clientLook()
    steps = look.limits.qualitySteps
    levels = look.limits.displayLevels
    check(levels.count() = 5 and levels[0][1] = 80 and levels[4][0] = "largest" and levels[4][1] = 125,"a TV has the sizes of the client that fit on it")
    check(displayPercent("larger",levels) = 110 and displayPercent("90",levels) = 90 and displayPercent("100",levels) = 100,"by the names under which the devices tell each other")
    check(displayPercent("300",levels) = 125 and displayPercent("60",levels) = 80 and displayPercent("huge",levels) = 100 and displayPercent("",levels) = 100,"and the nearest one for what is unknown here")
    large = sizesAt(look.sizes,125)
    small = sizesAt(look.sizes,80)
    check(large.canvas.w = 1024 and large.canvas.h = 576 and large.backdrop.w = 960 and large.albumCover = 228 and large.albumHeight = 576 and small.albumHeight = 640,"larger, the big pictures give way")
    check(large.rowsTop = 249 and large.rowsTop + large.poster.h + large.rowExtra = large.canvas.h,"and the first row of Home still fits")
    check(small.canvas.w = 1600 and small.backdrop.w = 1200 and small.backdrop.h = 675 and small.rowsTop = 340 and small.keyHeight = 52,"smaller, only what fills the screen grows")
    check(large.songCover = 286 and large.songSide = 206 and large.songBeside = 350 and large.songTimeline = 912,"the cover of a song leaves room for its words")
    check(small.songCover = 610 and small.songSide = 530 and small.songBeside = 530 and small.songTimeline = 1040,"or takes what there is")
    check(abs(small.subtitleWidth - 1100.8) < .1 and small.subtitleMargin = 57.5 and abs(large.subtitleWidth - 704.512) < .1 and large.subtitleMargin = 46,"subtitles are as wide as before, and never smaller than usual")
    same = sizesAt(look.sizes,100)
    changed = ""
    for each key in look.sizes
        if formatJson(same[key]) <> formatJson(look.sizes[key]) then changed += " " + key
    end for
    check(changed = "","the usual size changes nothing:" + changed)
    check(large.songList.w = 522 and large.songList.x + large.songList.w = 968 and large.libraryList.x = 172 and small.songList.w = 1098 and small.scheduleList.w = 1280,"lists go to the right edge")
    check(large.queueList.x = 470 and large.queueList.w = 498 and small.queueList.x = 650 and small.queueList.w = 894,"the queue of songs stands beside their cover")
    check(look.sizes.canvas.w = 1280 and look.sizes.backdrop.w = 960,"the usual ones stay as they are")
    check(steps.count() = 14 and look.limits.musicQualitySteps.peek() = 64000,"the steps are those of the client")
    check(qualityName("none",words) = "Best for this TV" and qualityName("automatic",words) = words.quality_automatic and qualityName("4000000",words) = "Up to 4 Mbps","every quality has its name")
    check(qualityChoices(words,steps,"none").count() = 16,"without a file there are all of them")
    check(codesOf(qualityChoices(words,steps,"none",5000000)) = "none automatic 4000000 3000000 1500000 720000 420000","of a file only what is less than it")
    check(codesOf(qualityChoices(words,steps,"8000000",1600000)) = "none automatic 8000000 1500000 720000 420000","and the one in force")

    check(qualityKey(true) = "max_bitrate_away" and qualityKey(invalid) = "max_bitrate","a server that says nothing is at home")
    line = {bits:3000000,since:{ms:0,totalMilliseconds:timeOf}}
    check(bitsAllowed("automatic",true,line) = 3000000 and bitsAllowed("automatic",false,line) = invalid and bitsAllowed("automatic",true,invalid) = invalid,"what the line carries only counts away from home")
    check(bitsAllowed("8000000",true,line) = 8000000 and bitsAllowed("none",true,line) = invalid,"a choice of somebody goes before it")
    check(lineKnown(line,look.durations) and not lineKnown(invalid,look.durations),"a line is known once it was measured")
    line.since.ms = 3599999
    check(lineKnown(line,look.durations),"for an hour")
    line.tooMuch = true
    check(not lineKnown(line,look.durations),"and what was too much for it for a few minutes")
    line.since.ms = 299999
    check(lineKnown(line,look.durations),"but no less")

    check(lowerQuality(10000000,look.limits) = 6000000 and lowerQuality(6100000,look.limits) = 4000000 and lowerQuality(420000,look.limits) = 420000,"the next one down leaves room")
    late = {ms:0,totalMilliseconds:timeOf}
    old = {ms:300000,totalMilliseconds:timeOf}
    check(patienceOf([late],false,look) = 15000 and patienceOf([late,old],false,look) = 15000,"the picture may stand still now and then")
    check(patienceOf([late,late],false,look) = 3000 and patienceOf([late,late],true,look) = 15000,"not again and again, but after a jump it has to")

    facts = {video:{h264:true,hevc:true},audio:{aac:2,ac3:6,eac3:6,mp3:2},main10:true,uhd:true,hdr10:true,hlg:false,dolbyVision:false}
    kept = {max_converted_width:"1280",max_audio_channels:"2",converted_video_codec:"hevc",converted_audio_codec:"eac3"}
    facts.choices = conversionChoices(kept)
    check(facts.choices.width = 1280 and facts.choices.widthForAll = false and facts.choices.channels = 2,"numbers are written as words")
    pieces = deviceProfile(facts,true).transcodingProfiles[0]
    check(pieces.videoCodec = "hevc,h264" and pieces.container = "mp4" and pieces.audioCodec = "eac3,ac3,aac" and pieces.maxAudioChannels = "2","the server makes what somebody wants")
    check(boundOf(deviceProfile(facts),"Width") = "3840" and boundOf(deviceProfile(facts),"AudioChannels") = "6","what needs no conversion stays")
    kept.max_width_for_all = "on"
    kept.max_audio_channels_for_all = "on"
    kept.max_audio_channels = "1"
    facts.choices = conversionChoices(kept)
    check(boundOf(deviceProfile(facts),"Width") = "1280" and boundOf(deviceProfile(facts),"AudioChannels") = "1","unless the limit is for everything")
    file = {mediaStreams:[{type:"Video",codec:"h264",bitRate:5000000,width:1920,height:1080,bitDepth:8,videoRangeType:"SDR"}]}
    check(not keepsPicture("/a?VideoCodec=h264&VideoBitrate=9000000",file,facts),"then a larger picture is a new one")
    facts.choices = conversionChoices({})
    check(deviceProfile(facts,true).transcodingProfiles[0].videoCodec = "h264" and keepsPicture("/a?VideoCodec=h264&VideoBitrate=9000000",file,facts),"without a wish all is as before")

    check(withinWidth("/a?b=1&maxHeight=2160&MaxWidth=1000",file,{width:1280}) = "/a?b=1&MaxWidth=1000&MaxHeight=720","the smaller of two limits counts")
    check(withinWidth("/a?b=1",file,{width:invalid}) = "/a?b=1" and withinWidth("/a?b=1",file,invalid) = "/a?b=1","no limit changes nothing")
    file.mediaStreams[0].width = 1080
    file.mediaStreams[0].height = 1920
    check(withinWidth("/a",file,{width:1280}) = "/a?MaxWidth=720&MaxHeight=1280","a film from a phone stands upright")

    o = {page:"playback",here:{max_bitrate_away:"3000000"},bounds:look.limits,facts:facts,mayChange:false}
    rows = settingsRows(o,{},words)
    check(rows[0].name = "Quality at home" and rows[0].chosen = "Best for this TV" and rows[1].chosen = "Up to 3 Mbps" and keysOf(rows).startsWith("here here converting formats "),"the page for playback begins with the quality")
    o.converts = false
    check(settingsRows(o,{},words)[0].key = "formats","not where the server converts nothing")
    o.page = "converting"
    rows = settingsRows(o,{},words)
    names = []
    for each entry in rows[0].choices
        names.push(entry.name)
    end for
    check(names.join(" ") = "As in the file 4K 1080p 720p 480p 360p" and codesOf(rows[2].choices) = " h264 hevc" and codesOf(rows[5].choices) = " aac ac3 eac3","what the server makes can be chosen among what plays")
    o.page = "music"
    o.convertsSound = false
    check(settingsRows(o,{},words).count() = 1 and settingsRows(o,{},words)[0].isOn,"the lyrics can be left out")
    o.convertsSound = true
    check(codesOf(settingsRows(o,{},words)[0].choices) = "none automatic 256000 192000 128000 96000 64000" and songRate("none") = "320000" and songRate("96000") = "96000","a song has no more than its MP3")
    formats = deviceFormats(facts,words)
    check(formats.videos.count() = 2 and formats.videos[1].text = "Up to 3840 × 2160  ·  10 bits  ·  HDR" and formats.sounds = "AAC  ·  AC3  ·  EAC3  ·  MP3","what the TV can play stands in words")
end sub

function timeOf() as integer
    return m.ms
end function

function boundOf(profile as object, name as string, codec = "" as string) as string
    for each limit in profile.codecProfiles
        isMeant = limit.codec = codec or (codec = "" and limit.codec <> "h264" and limit.codec <> "aac")
        for each entry in limit.conditions
            if entry.property = name and isMeant then return entry.value
        end for
    end for
    return ""
end function

sub noteAddress(address as string)
    m.url = address
end sub

function noteFile(path as string) as boolean
    return m.refuses <> true
end function

sub noteCancel()
    m.cancelled = true
end sub

function partTook(test as object, took as integer) as dynamic
    test.part = {ms:took,totalMilliseconds:timeOf}
    return speedPart(test,200)
end function

function newSpeedTest() as object
    test = {request:{url:"/test?size=",turn:4,index:9},sizes:[262144,1048576,4194304],best:0,clock:{ms:0,totalMilliseconds:timeOf}}
    test.transfer = {setUrl:noteAddress,asyncGetToFile:noteFile,asyncCancel:noteCancel}
    nextSpeedPart(test)
    return test
end function

sub offerMendChecks()
    offers = newOffers()
    who = {settings:{segment_intro:["skip",1&]}}
    video = {length:2700#,episode:true,following:false}
    followOffers(offers,1,video,who)
    useParts(offers,{items:[{type:"Intro",startTicks:0&,endTicks:300000000}]})
    nameParts(offers,[],2700#,true)
    check(followOffers(offers,1.25,video,who).skipped <> invalid,"an intro at the very beginning is passed over when its times come late")
    useParts(offers,{items:[{type:"Intro",startTicks:0&,endTicks:300000000}]})
    check(offers.last <> invalid,"the same news again changes nothing")
    check(hasLanded(51,60,10) and hasLanded(61.5,60,10) and not hasLanded(10.25,60,10) and not hasLanded(100.25,90,100) and hasLanded(86,90,100),"a jump is over once the picture is nearer to its end")
    check(placeAhead(52,60,12) = 60 and placeAhead(40,60,12) = 40 and placeAhead(61,60,12) = 61 and placeAhead(5,invalid,12) = 5,"whoever went somewhere is there")
    check(letterFile("Да","own",600) = "font:BoldSystemFontFile" and letterFile("Да","own",400) = "font:SystemFontFile" and letterFile("Yes","own",600) = "own","letters that our font lacks come from the TV")
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    facts = {video:{h264:true,hevc:false},audio:{aac:2},main10:false,uhd:false}
    o = {page:"playback",failed:true,bounds:clientLook().limits,facts:facts,mayChange:false}
    check(settingsRows(o,{},words).peek().key = "retry","when the profile could not be read, Playback offers another try")
    o.failed = false
    check(settingsRows(o,{},words).peek().key = "resume_step_back","otherwise not")
end sub

sub speedChecks()
    test = newSpeedTest()
    check(test.transfer.url = "/test?size=262144","the first part is small")
    check(partTook(test,100) = invalid and test.transfer.url = "/test?size=1048576","one that is over at once is followed by a larger one")
    answer = partTook(test,1000)
    check(answer.status = 200 and answer.turn = 4 and answer.index = 9 and answer.data.bits > 20900000 and answer.data.bits < 21000000,"the fastest of them is what the line carries")
    test = newSpeedTest()
    partTook(test,1)
    partTook(test,1)
    check(partTook(test,1).status = 200,"after the last there is nothing to wait for")
    check(speedPart(newSpeedTest(),0).status = 0,"without a part there is no answer")
    test = newSpeedTest()
    partTook(test,100)
    check(speedPart(test,500).data.bits > 20900000,"what is known when a part fails stays")
    test = newSpeedTest()
    check(speedLate(test) = invalid,"a slow line gets time")
    test.clock.ms = 2500
    check(speedLate(test).status = 0 and test.transfer.cancelled = true,"but nobody waits for it for long")
    test = newSpeedTest()
    test.started = false
    check(speedLate(test).status = 0,"a test that never began is over")
    check(acceptAnswer("speed",{bits:1}) and not acceptAnswer("speed",{}) and acceptAnswer("place",{isInNetwork:true}),"both answers are let in")
end sub

sub moreChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    ways = {about:true,number:2,count:5,version:"Large",quality:"Best",loop:"all",person:"Zed",converts:true,delivery:"repackaged"}
    rows = moreChoices(ways,words)
    check(codesOf(rows) = "about queue version quality look repeat sleep person delivery info","More has the order of the client")
    check(rows[1].detail = "2 of 5" and rows[2].detail = "Large" and rows[5].detail = "Everything in the queue" and rows[6].detail = "Off" and rows[7].detail = "Zed" and rows[8].detail = "Repackaged by your server","and says what is on")
    rows = moreChoices({about:false,number:1,count:1,loop:"off",person:"Zed",converts:false,delivery:""},words)
    check(codesOf(rows) = "look repeat sleep person info","what there is nothing of is left out")
    rows = moreChoices({live:true,about:false,count:1,quality:"Best",person:"Zed",converts:true,delivery:"converted"},words)
    check(codesOf(rows) = "quality sleep person delivery info" and rows[3].detail = words.music_converted,"a channel has no queue and does not repeat")
    check(codesOf(deliveryChoices({live:true},words)) = " converted" and codesOf(sleepChoices(invalid,words)) = "off 30 60 90","nor is there an original of it, or an end")
    check(codesOf(sleepChoices({type:"Episode"},words)) = "off 30 60 90 after" and sleepChoices({type:"Movie"},words).peek().name = "At the end of this film" and sleepEnd({type:"Video"},words) = "When this is over","the sleep timer knows what plays")
    source = {id:"a",name:"Large",size:38200000000,mediaStreams:[{type:"Video",codec:"hevc",width:3840,height:2160,videoRangeType:"HDR10"}]}
    rows = versionRows({mediaSources:[source,{id:"b"},{}]},words)
    check(rows.count() = 2 and rows[0].detail = "4K  ·  HDR10  ·  HEVC  ·  38.2 GB" and rows[1].name = "Version" and rows[1].detail = "","each version says what it is")
    check(sizeText(1200000) = "2 MB" and sizeText(2000000000) = "2 GB","sizes are written as in the client")
    a = {id:"a"}
    b = {id:"b"}
    check(comingAfter([b],[],a,"off").id = "b" and comingAfter([],[b],a,"off") = invalid and comingAfter([],[b],a,"all").id = "b" and comingAfter(invalid,[],a,"all").id = "a","a queue that goes round has a first one after the last")
    body = progressBody({source:"s",session:"p",method:"DirectPlay",heard:1,shown:-1},"f",1,false)
    check(body.audioStreamIndex = 1 and body.subtitleStreamIndex = -1,"the server hears which tracks are on")
    check(progressBody({source:"s"},"f",1,false).audioStreamIndex = invalid,"where that is known")
end sub

sub shiftChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    check(shiftText(0,words) = "As in the file" and shiftText(300,words) = "0.3 s earlier" and shiftText(-1200,words) = "1.2 s later" and shiftText(1000,words) = "1.0 s earlier","how far the words were moved")
    source = {id:"f",mediaStreams:[
        {type:"Subtitle",index:3,codec:"subrip",isTextSubtitleStream:true,displayTitle:"Danish"}
        {type:"Subtitle",index:4,codec:"ass",isTextSubtitleStream:true,displayTitle:"German"}
        {type:"Subtitle",index:5,codec:"pgssub",isTextSubtitleStream:false,displayTitle:"Pictures"}
    ]}
    renamed = {id:"f",mediaStreams:[{type:"Subtitle",index:3,displayTitle:"French"}]}
    check(left(shiftKey(source,3),4) = "f 3 " and shiftKey(source,3) <> shiftKey(source,4) and shiftKey(source,-1) = "","each track of a file has its own")
    check(shiftKey(renamed,3) <> shiftKey(source,3),"also when another one gets its number")
    kept = {subtitle_shifts:shiftsWith(invalid,"f 3",300)}
    kept.subtitle_shifts = shiftsWith(kept,"g 1",-500)
    kept = parseJson(formatJson(kept))
    check(shiftOf(kept,"f 3") = 300 and shiftOf(kept,"g 1") = -500 and shiftOf(kept,"g 2") = 0 and shiftOf(invalid,"f 3") = 0,"and keeps it")
    kept.subtitle_shifts = shiftsWith(kept,"f 3",0)
    check(kept.subtitle_shifts.count() = 1 and shiftOf(kept,"f 3") = 0,"as in the file needs no room")
    for i = 1 to 25
        kept.subtitle_shifts = shiftsWith(kept,"h " + i.toStr(),100)
    end for
    check(kept.subtitle_shifts.count() = 20 and shiftOf(kept,"g 1") = 0 and shiftOf(kept,"h 25") = 100,"the oldest are forgotten")
    rows = secondChoices(source,3,"pictures",words)
    check(rows.count() = 2 and rows[1].value = 4 and rows[1].pick = "second","the others that the app can draw can be shown as well")
    check(secondChoices(source,3,"styled",words).count() = 1 and secondChoices(source,5,"pictures",words).count() = 1 and secondChoices(source,-1,"pictures",words).count() = 1,"not what the server draws, and not without a first one")
end sub

function factsText(facts as object) as string
    lines = []
    for each fact in facts
        lines.push(fact.name + ": " + fact.text)
    end for
    return lines.join("|")
end function

sub insightChecks()
    words = parseJson(readAsciiFile("pkg:/apps/client/assets/i18n/en.json"))
    file = {container:"mkv",bitrate:9000000,size:2100000000,mediaStreams:[
        {type:"Video",codec:"hevc",width:3840,height:1608,videoRangeType:"DOVIWithHDR10",realFrameRate:23.976024,bitRate:8800000}
        {type:"Audio",index:1,codec:"eac3",channelLayout:"5.1",sampleRate:44100,bitRate:640000}
        {type:"Subtitle",index:3,codec:"subrip",language:"dan",isExternal:true}
    ]}
    plan = {method:"DirectPlay",file:file,heard:1,shown:3}
    check(factsText(playbackFacts(plan,invalid,words)) = "Playing: The original file|File: MKV  ·  2.1 GB  ·  9 Mbps|Picture: HEVC  ·  3840 × 1608  ·  Dolby Vision (HDR10)  ·  23.976 fps  ·  8.8 Mbps|Audio: EAC3  ·  5.1  ·  44.1 kHz  ·  640 kbps|Subtitles: Dansk  ·  SRT  ·  In a file of its own","what plays is said as in the client")
    answer = [{id:"other"},{transcodingInfo:{isVideoDirect:true,isAudioDirect:false,videoCodec:"hevc",audioCodec:"ac3",width:3840,height:1608,bitrate:9100000,completionPercentage:41.6,transcodeReasons:["AudioCodecNotSupported","DirectPlayError"]}}]
    conversion = conversionOf(answer)
    plan.method = "DirectStream"
    plan.shown = -1
    text = factsText(playbackFacts(plan,conversion,words))
    check(left(text,41) = "Playing: Sound converted by your server|F" and text.endsWith("|Sent as: HEVC  ·  3840 × 1608  ·  AC3  ·  9.1 Mbps|Because: Audio codec not supported  ·  This app asked for it|Converted: 42 %"),"and what the server does to it")
    check(conversionOf([{}]) = invalid and conversionOf(invalid) = invalid and deliveryText(plan,invalid,words) = "","before it has said so, nobody guesses")
    conversion.isAudioDirect = true
    check(deliveryText(plan,conversion,words) = "Repackaged by your server","another packaging")
    conversion.isVideoDirect = false
    check(deliveryText(plan,conversion,words) = "Picture converted by your server","another picture")
    check(factsText(playbackFacts({method:"DirectPlay",file:{}},invalid,words)) = "Playing: The original file","what nobody knows is left out")
    check(shortDecimals(25,1000) = "25" and shortDecimals(59.94,1000) = "59.94" and shortDecimals(48,10) = "48" and shortDecimals(30.005,1000) = "30.005","no zeros that say nothing")

    conversion.isVideoDirect = true
    text = factsText(playbackFacts(plan,conversion,words,[],5250000))
    check(instr(1,text,"9 Mbps") = 0 and instr(1,text,"23.976 fps  ·  5.3 Mbps") > 0 and instr(1,text,"AC3  ·  5.3 Mbps") > 0,"what was measured counts more than what the server says")
    conversion.isVideoDirect = false
    check(instr(1,factsText(playbackFacts(plan,conversion,words,[],5250000)),"23.976 fps  ·  8.8 Mbps") > 0,"but not for a picture that was made anew")
    check(neededRate([{bytes:3000000,length:6},{bytes:500000},{bytes:2500000,length:6}]) = 4000000 and neededRate([{bytes:3}]) = invalid,"the pieces say what a video takes")
    pieces = [{at:0,bytes:9000000},{at:4000,bytes:2000000},{at:8000,bytes:2000000},{at:20000,bytes:3000000}]
    check(incomingRate(pieces,12000,21000) = 2000000 and incomingRate([pieces[0]],12000,500) = invalid and abs(incomingRate(pieces,60000,21000) - 2800000) < 1,"how fast it comes over the last seconds")
    check(incomingRate(pieces,12000,48000) = 600000 and incomingRate(pieces,12000,128000) = 200000,"and that it gets less while nothing comes")
    check(reasonsIn("/a.m3u8?a=b&TranscodeReasons=AudioCodecNotSupported%2CContainerNotSupported").join(" ") = "AudioCodecNotSupported ContainerNotSupported" and reasonsIn("/a.m3u8?TranscodeReasons=") = invalid and reasonsIn("/a.m3u8") = invalid,"the address says why it is not the file")
    check(bufferedAhead(66,60.5) = 5.5 and bufferedAhead(50,60) = 0 and bufferedAhead(invalid,60) = invalid,"what is there already")
    check(graphTop(17) = 20 and graphTop(23) = 30 and graphTop(.2) = 2 and graphTop(170) = 200 and graphTop(51) = 100,"a graph ends at a round number")
    check(graphTop(19,30) = 30 and graphTop(15,30) = 20 and graphTop(31,30) = 50,"and does not jump for a little")
    check(waitText(14.23) = "14.2 s" and waitText(125) = "2:05" and oneDecimal(3) = "3.0","the numbers keep their width")
end sub

sub restChecks(words as object)
    check(restLeft({},299000,false,300000) = 1000 and restLeft({},400000,false,300000) = 0,"the screensaver comes after five minutes without a press")
    check(restLeft({screensaver:"off"},9000000,false,300000) = -1,"unless somebody wants none")
    check(restLeft({screensaver:"off"},300000,true,300000) = 0 and restLeft({screensaver_minutes:"30"},1000,true,300000) = 299000 and restLeft({screensaver_minutes:"1"},1000,true,300000) = 59000,"a song that stands on the screen does not wait longer than that")
    check(restLeft({screensaver_minutes:"1"},60000,false,300000,600000) = 540000 and restLeft({screensaver_minutes:"30"},600000,false,300000,600000) = 1200000,"what takes a while to read stays longer, and never shorter")
    check(restLeft({screensaver:"off"},0,false,300000,600000) = -1 and restLeft({screensaver_minutes:"1"},0,true,300000,600000) = 300000,"but not than a song may stand there")
    check(has(showPath("u",true),"maxOfficialRating=PG-13") and not has(showPath("u",false),"maxOfficialRating"),"the server knows what is for all ages")
    wall = ["tag"]
    titles = [{id:"a",type:"Movie",officialRating:"PG",backdropImageTags:wall},{id:"b",type:"Movie",backdropImageTags:wall},{id:"c",type:"Series",officialRating:" NR ",backdropImageTags:wall},{id:"d",type:"MusicArtist",backdropImageTags:wall},{id:"e",type:"Movie",officialRating:"G"}]
    check(shownOrderOf(shownTitles(titles,true)) = "ad" and shownOrderOf(shownTitles(titles,false)) = "abcd","what has no rating is not for all ages, and what has no picture is of no use")
    check(captionCorner(1).right and not captionCorner(1).foot and not captionCorner(4).right and captionCorner(4).foot,"the caption goes from corner to corner")
    check(placeAnywhere(1280,280,0) = 75 and placeAnywhere(1280,280,.5) = 500 and placeAnywhere(1280,280,1) = 925,"the clock is never at the very edge")
    durations = clientLook().durations
    check(untilNextPicture({},0,durations) = 30000 and untilNextPicture({},2,durations) = 1500 and untilNextPicture({},3,durations) = 600000,"what cannot be shown is passed over quickly, but not without end")
    o = {page:"screensaver",here:{}}
    rows = settingsRows(o,{},words)
    check(rows.count() = 6 and headingsOf(rows) = "-|Pictures|-" and rows[1].chosen = "5 minutes" and rows[3].chosen = "30 seconds" and rows[4].isOn and rows.peek().key = "rest","its page has what the client has there")
    o.here = {screensaver:"clock",screensaver_minutes:"1"}
    rows = settingsRows(o,{},words)
    check(rows.count() = 4 and rows[1].chosen = "1 minute" and rows[2].chosen = "100 %","a clock needs no pictures")
    o.here = {screensaver:"black"}
    check(settingsRows(o,{},words).count() = 3,"a black screen has no brightness")
    o.here = {screensaver:"off"}
    check(settingsRows(o,{},words).count() = 1 and not has(settingsRows(o,{},words)[0].chosen,"{"),"and nothing has nothing to choose")
end sub

function shownOrderOf(items as object) as string
    ids = ""
    for each item in items
        ids += item.id
    end for
    return ids
end function

sub arrangementChecks(words as object)
    films = {id:"f",name:"Films",type:"CollectionFolder",collectionType:"movies"}
    tele = {id:"t",name:"Live TV",type:"UserView",collectionType:"livetv"}
    books = {id:"b",name:"Books",type:"CollectionFolder",collectionType:"books"}
    lists = {id:"p",name:"Playlists",type:"ManualPlaylistsFolder",collectionType:"playlists"}
    config = {MyMediaExcludes:["b"],LatestItemsExcludes:["f"],GroupedFolders:["one"]}
    o = {page:"library",view:films,views:[films,tele,books,lists],mayChange:true,configuration:config,kept:{}}
    rows = settingsRows(o,{},words)
    check(keysOf(rows) = "move listed listed shared" and not rows[1].isOn and rows[2].isOn and rows[3].chosen = words.films and rows[3].choices.count() = 7,"a library can be moved, hidden, left out and open elsewhere")
    o.view = tele
    rows = settingsRows(o,{},words)
    check(keysOf(rows) = "move listed shared" and rows[2].shared = "landing-livetv" and rows[2].chosen = words.guide and rows[2].choices[5].value = "seriestimers","live TV opens on one of its own places and has nothing that is new")
    o.view = books
    check(keysOf(settingsRows(o,{},words)) = "move listed listed","what has no page here has no tabs to choose from")
    o.view = lists
    check(keysOf(settingsRows(o,{},words)) = "move listed shared","nothing is new in playlists")
    o.mayChange = false
    check(keysOf(settingsRows(o,{},words)) = "shared","who may not change the profile chooses what is only kept for the apps")
    o.mayChange = true
    o.views = [films]
    o.view = films
    check(settingsRows(o,{},words)[0].key = "listed","a single library has nowhere to go")
    check(libraryDetail(books,config,{},words) = words.library_hidden and libraryDetail(films,config,{f:1},words) = words.library_left_out and libraryDetail(tele,config,{},words) = "","the list says what is unusual")
    kept = parseJson("{""landing-f"":""suggestions"",""landing-livetv"":""programs""}")
    check(libraryDetail(films,config,kept,words) = "Opens on Suggestions · "+words.library_left_out and libraryDetail(tele,config,kept,words) = "Opens on Programmes","also where it opens")
    check(libraryDetail(films,{},parseJson("{""landing-f"":""movies""}"),words) = "","its first tab is as usual")
    check(landingTab({kept:kept}) = "programmes" and landingTab({kept:{}}) = "guide" and landingTab(invalid) = "guide" and landingTab({kept:parseJson("{""landing-livetv"":""else""}")}) = "guide","live TV opens there")
    check(orderedIds(o.views,{first:0,last:0}).join("") = "f" and orderedIds([films,tele,books],{first:0,last:2}).join("") = "tbf" and orderedIds([films,tele,books],{first:2,last:0}).join("") = "bft","one is taken from its place and put into another")
    o.page = "combine"
    o.folders = [{id:"one",name:"One"},{id:"two",name:"Two"},{}]
    rows = settingsRows(o,{},words)
    check(rows.count() = 2 and rows[0].isOn and not rows[1].isOn and rows[1].field = "GroupedFolders","folders are combined one by one")
    check(viewIcon(films) = "movie" and viewIcon({}) = "folder" and viewIcon(tele) = "liveTv","each kind has its sign")
    who = {settings:{next_up_days:["30",1],rewatching:["on",1]}}
    check(homePath({}) = "/everyfin/api/home/1?nextUpDays=365&rewatching=false" and homePath(who) = "/everyfin/api/home/1?nextUpDays=30&rewatching=true","the plugin hears what somebody wants of Next up")
    check(nextUpWishes(who,1767139200) = "&nextUpDateCutoff=2025-12-01T00:00:00Z&enableRewatching=true" and nextUpWishes({settings:{next_up_days:["0",1]}},1) = "","and so does Jellyfin itself")
    check(isArranged({name:"OrderedViews"}) and isArranged({name:"MyMediaExcludes"}) and not isArranged({name:"SubtitleMode"}) and not isArranged(invalid),"the bar follows where libraries come, go or move")
end sub
