' What stands under More in the player, and what comes of it: player_menu.dart and playing_choices.dart in the client.
function moreWays() as object
    file = fileOf(m.playItem)
    ways = {about:aboutLines(m.playItem, m.words).count() > 0, number:m.earlier.count() + 1, count:1, loop:m.loop, person:m.current.name}
    if m.film = invalid then ways.count = m.earlier.count() + 1 + itemsOf(m.queue).count()
    if itemsOf(m.playItem.mediaSources).count() > 1
        ways.version = file.name
        if not usableText(ways.version) then ways.version = m.words.version
    end if
    ways.converts = m.converts <> false
    if ways.converts then ways.quality = qualityName(hereSetting(m.here, qualityKey(m.away)), m.words)
    ways.delivery = m.way
    if m.way = invalid then ways.delivery = ""
    ways.insight = insightWanted()
    ways.unnoted = unnotedChoices()
    ways.sleep = sleepText()
    if canMoveWords() and wordsMoved() <> 0 then ways.moved = shiftText(wordsMoved(), m.words)
    return ways
end function

' The tracks of a video. Below the subtitles is what else there is for them.
sub openTracks(choice as object)
    options = []
    options.append(choice.options)
    if choice.key = "subtitles"
        rows = secondChoices(m.plan.file, m.plan.shown, m.decoders.drawn, m.words, m.wishes.subtitles.languages)
        lit = placeIn(rows, m.plan.second)
        if lit < 0 then lit = 0
        if rows.count() > 1 then options.push({pick:"more", value:"second", icon:"language", name:m.words.second_subtitles, detail:rows[lit].name})
    end if
    openMenu(choice.name, options, choice.index)
end sub

' Whether it was one of ours.
function chosenInMore(option as object) as boolean
    if option.pick = "more"
        openMore(option.value)
    else if option.pick = "entry"
        goToEntry(option.value)
    else if option.pick = "playVersion"
        playVersion(option.value)
    else if option.pick = "channelSound" or option.pick = "channelSubtitle"
        playTrack(option)
    else if option.pick = "bits"
        playQuality(option.value)
    else if option.pick = "loop"
        m.loop = option.value
        m.controls.following = whatFollows()
        refreshTracks()
        reportProgress("/Progress")
    else if option.pick = "sleep"
        planSleep(option.value)
    else if option.pick = "delivery"
        playWay(option.value)
    else if option.pick = "insight"
        switchInsight()
    else if option.pick = "unnoted"
        switchUnnoted()
    else if option.pick = "timing"
        openTiming()
    else if option.pick = "look"
        openLookOf(option.row)
    else if option.pick = "looks"
        saveChoice(option.key, option.value)
        openLooks(option.back)
    else
        return false
    end if
    return true
end function

sub openMore(key as string)
    if key = "about"
        tellInPanel(m.words.about_title, aboutLines(shownItem(), m.words))
    else if key = "queue"
        showQueue()
    else if key = "version"
        rows = versionRows(m.playItem, m.words)
        openMenu(m.words.version, rows, placeIn(rows, fileOf(m.playItem).id))
    else if key = "quality"
        chosen = hereSetting(m.here, qualityKey(m.away))
        ' Of a channel that is not there yet, nobody knows it.
        bits = invalid
        if onScreen().plan <> invalid then bits = onScreen().plan.file.bitrate
        rows = qualityChoices(m.words, m.look.limits.qualitySteps, chosen, bits)
        for each row in rows
            row.pick = "bits"
        end for
        openMenu(m.words.quality, rows, placeIn(rows, chosen))
    else if key = "second"
        rows = secondChoices(m.plan.file, m.plan.shown, m.decoders.drawn, m.words, m.wishes.subtitles.languages)
        lit = placeIn(rows, m.plan.second)
        if lit < 0 then lit = 0
        openMenu(m.words.second_subtitles, rows, lit)
    else if key = "look"
        openLooks(0)
    else if key = "repeat"
        rows = loopChoices(m.words)
        openMenu(m.words.repeat, rows, placeIn(rows, m.loop))
    else if key = "sleep"
        lit = -1
        if m.sleep = invalid then lit = 0
        item = itemOn()
        rows = sleepChoices(item, m.words)
        if sleepsAfterThis() then lit = rows.count() - 1
        openMenu(m.words.sleep_timer, rows, lit)
    else if key = "delivery"
        rows = deliveryChoices({live:stationOn()}, m.words)
        lit = 0
        if onScreen().way <> invalid then lit = placeIn(rows, onScreen().way)
        openMenu(m.words.how_played, rows, lit)
    else if key = "person"
        m.turn++
        if stationOn()
            disposeLive()
        else
            closeFilm(false)
            forgetQueue()
        end if
        ' Nobody comes back to the page it was opened from.
        m.item = invalid
        m.details = invalid
        m.trail = []
        m.grid = invalid
        m.find = invalid
        showPeople()
    end if
end sub

' All of the queue, with the place of what plays beside its name.
sub showQueue()
    s = m.s
    rows = []
    for each entry in wholeQueue()
        code = episodeCode(entry)
        details = []
        if code <> "" then details.push(code)
        if usableText(entry.seriesName) then details.push(entry.seriesName)
        if details.count() = 0 then details = textsOf(cardFacts(entry, m.words))
        ' Counted from what plays, because one more can still come in front of it.
        rows.push({pick:"entry", value:rows.count() - m.earlier.count(), name:entry.name, detail:details.join(" · "), picture:pictureOf(entry, "wide")})
    end for
    rows[m.earlier.count()].playing = true
    openMenu(m.words.queue, rows)
    m.menu.index = m.earlier.count()
    paintMenu()
    x = s.canvas.w - s.channelPanel + s.panelInset + s.optionInset + textWidth(m.words.queue, m.t.title) + s.queueCount
    y = s.panelTop + (m.t.title.fontSize * m.t.title.height - m.t.small.fontSize * m.t.small.height) / 2
    label(m.menu.root, queuePlace(moreWays(), m.words), x, y, s.panelRow, m.t.small)
end sub

function wholeQueue() as object
    all = []
    all.append(m.earlier)
    all.push(m.playItem)
    all.append(itemsOf(m.queue))
    return all
end function

sub goToEntry(steps as integer)
    if steps = 0 then return
    index = m.earlier.count() + steps
    all = wholeQueue()
    following = all[index]
    m.earlier = []
    queue = []
    for i = 0 to all.count() - 1
        if i < index then m.earlier.push(all[i])
        if i > index then queue.push(all[i])
    end for
    stopFilm(false, following, queue)
end sub

' The next one, with the queue as it is from there on. When it goes round, the first comes after the last.
function takeNext() as dynamic
    if itemsOf(m.queue).count() > 0
        m.earlier.push(m.playItem)
        return m.queue.shift()
    end if
    if m.loop <> "all" then return invalid
    m.queue = wholeQueue()
    m.earlier = []
    return m.queue.shift()
end function

sub playVersion(id as string)
    if sameSource(id, fileOf(m.playItem).id) then return
    pickOption(m.playItem, {pick:"version", value:id})
    recallTracks(m.playItem)
    m.way = invalid
    m.delivery = "original"
    m.found = invalid
    m.learning = invalid
    reopenVideo()
    ' Its intro may be somewhere else.
    m.offers = invalid
end sub

sub playQuality(chosen as string)
    keepHere(qualityKey(m.away), chosen)
    m.found = invalid
    if stationOn()
        retuneStation()
        return
    end if
    leaveOriginal()
    reopenVideo()
end sub

sub playWay(way as string)
    if stationOn()
        m.tv.player.way = invalid
        if way <> "" then m.tv.player.way = way
        retuneStation()
        return
    end if
    chooseWay(way)
    reopenVideo()
end sub

sub chooseWay(way as dynamic)
    m.way = invalid
    m.delivery = "original"
    m.learning = invalid
    if usableText(way) then m.way = way
end sub

' How the words look, one row for each choice, with the video beside them.
sub openLooks(index as integer)
    flags = [{value:"on", name:m.words.on}, {value:"off", name:m.words.off}]
    rows = subtitleLookRows(m.current, m.words, flags)
    choices = []
    if canMoveWords() then choices.push({pick:"timing", name:m.words.subtitle_timing, chosen:shiftText(wordsMoved(), m.words), leadsOn:true})
    for i = 0 to rows.count() - 1
        choices.push({pick:"look", value:i, row:rows[i], name:rows[i].name, chosen:rows[i].chosen, isOn:rows[i].isOn, leadsOn:rows[i].leadsOn})
        rows[i].place = choices.count() - 1
    end for
    openMenu(m.words.subtitle_look, choices)
    m.menu.index = index
    paintMenu()
    if m.captions <> invalid
        m.captions.key = "new"
        moveCaptions()
    end if
end sub

sub openLookOf(row as object)
    if row.turns
        saveChoice(row.key, row.choices[1 - row.index].value)
        openLooks(row.place)
        return
    end if
    for each entry in row.choices
        entry.append({pick:"looks", key:row.key, back:row.place})
    end for
    openMenu(row.name, row.choices, row.index)
end sub

function canMoveWords() as boolean
    return m.plan.shown >= 0 and not isDrawn(m.plan.file, m.plan.shown, m.decoders.drawn)
end function

function wordsMoved() as integer
    return shiftOf(m.here, shiftKey(m.plan.file, m.plan.shown))
end function

' Moves the subtitles in time while the video plays on, so that one can hear when they are right: subtitle_timing.dart.
sub openTiming()
    s = m.s
    lines = [m.words.subtitle_timing, "", m.words.subtitle_timing_help_on_tv]
    styles = [m.t.small, m.t.heading, m.t.small]
    width = textWidth(lines[2], m.t.small) + 2 * s.timingInset
    height = 2 * s.timingTop + 2 * s.timingGap
    for each style in styles
        height += style.fontSize * style.height
    end for
    root = place(m.page, "Group", (s.canvas.w - width) / 2, (s.canvas.h - height) / 4)
    raisedBox(root, 0, 0, width, height, "surface")
    y = s.timingTop
    nodes = []
    for i = 0 to 2
        node = label(root, lines[i], 0, y, width, styles[i])
        node.horizAlign = "center"
        nodes.push(node)
        y += styles[i].fontSize * styles[i].height + s.timingGap
    end for
    m.timing = {root:root, text:nodes[1], moved:wordsMoved(), hold:root.createChild("Timer"), way:0}
    m.timing.hold.repeat = true
    m.timing.hold.observeField("fire", "holdTiming")
    paintLit()
    moveWords(0)
end sub

' To the left the words come earlier.
sub moveWords(amount as integer)
    m.timing.moved += amount
    m.timing.text.text = shiftText(m.timing.moved, m.words)
    m.captions.moved = m.timing.moved / 1000
    moveCaptions()
end sub

sub holdTiming()
    if m.timing = invalid then return
    m.timing.hold.duration = .15
    moveWords(m.timing.way * 500)
end sub

function timingKey(key as string, press as boolean) as boolean
    timing = m.timing
    timing.hold.control = "stop"
    if not press then return true
    if key = "left" or key = "right"
        timing.way = 1
        if key = "right" then timing.way = -1
        moveWords(timing.way * 100)
        timing.hold.duration = .4
        timing.hold.control = "start"
    else if key = "OK" or key = "back"
        closeTiming()
    end if
    return true
end function

sub closeTiming()
    timing = m.timing
    if timing = invalid then return
    timing.hold.control = "stop"
    timing.hold.unobserveField("fire")
    m.page.removeChild(timing.root)
    m.timing = invalid
    paintLit()
    if timing.moved = wordsMoved() then return
    m.here.subtitle_shifts = shiftsWith(m.here, shiftKey(m.plan.file, m.plan.shown), timing.moved)
    m.top.request = {kind:"here", settings:m.here}
end sub

' What can end by itself.
function itemOn() as dynamic
    if stationOn() then return invalid
    if m.song <> invalid then return m.song.item
    return m.playItem
end function

' For people who fall asleep over it: sleep_timer.dart. It ends at a time, or once what plays now is over.
sub planSleep(chosen as string)
    if m.sleepTimer <> invalid then m.sleepTimer.control = "stop"
    m.sleep = invalid
    if chosen = "after" then m.sleep = {after:true}
    minutes = val(chosen, 10)
    if minutes > 0 then sleepIn(minutes * 60000)
    showSleep()
end sub

' Its card comes and goes also while the picture stands still.
sub showSleep()
    if stationOn()
        followSleep()
    else if m.video <> invalid and m.playing
        followVideo()
    end if
end sub

sub sleepIn(length as integer)
    m.sleep = {watch:CreateObject("roTimespan"), length:length, hidden:false}
    if m.sleepTimer = invalid
        m.sleepTimer = m.top.createChild("Timer")
        m.sleepTimer.duration = .5
        m.sleepTimer.repeat = true
        m.sleepTimer.observeField("fire", "sleepTick")
    end if
    m.sleepTimer.control = "start"
end sub

function sleepsAfterThis() as boolean
    return m.sleep <> invalid and m.sleep.after = true
end function

' Until it stops, in milliseconds. Below zero when nobody looked in time, such as while the TV was off.
function sleepLeft() as integer
    return m.sleep.length - m.sleep.watch.totalMilliseconds()
end function

function sleepWarns() as boolean
    if m.sleep = invalid or sleepsAfterThis() or m.sleep.hidden then return false
    return sleepLeft() <= m.look.durations.sleepWarning
end function

function sleepText() as dynamic
    if m.sleep = invalid then return invalid
    if sleepsAfterThis() then return sleepEnd(itemOn(), m.words)
    return m.words.sleep_ends.replace("{time}", durationText((sleepLeft() + 30000) * 10000&, m.words))
end function

sub sleepLater()
    left = sleepLeft()
    if left < 0 then left = 0
    sleepIn(left + m.look.durations.sleepExtension)
    showSleep()
end sub

' "This" was what is not on any more, and when the time came while nothing played, whoever is there now is awake.
sub forgetPast()
    if m.sleep = invalid then return
    if sleepsAfterThis() then m.sleep = invalid else if sleepLeft() <= 0 then m.sleep = invalid
end sub

sub sleepTick()
    if m.sleep = invalid or sleepsAfterThis()
        m.sleepTimer.control = "stop"
        return
    end if
    if sleepLeft() > 0
        showSleep()
        return
    end if
    isRecent = sleepLeft() > -m.look.durations.sleepGrace
    m.sleep = invalid
    m.sleepTimer.control = "stop"
    if not isRecent
        showSleep()
        return
    end if
    if m.video <> invalid
        m.turn++
        stopFilm(false)
    else if m.pageName = "next" or (m.pageName = "loading" and m.playItem <> invalid)
        m.turn++
        returnToTitle()
    else if stationOn()
        stopStation()
    else if m.song <> invalid
        stopSong()
    end if
end sub

' The last minute is a card like that of the next episode.
sub drawSleep(card as object)
    s = m.s
    card.width = s.offerWidth
    card.height = s.offerPicture.h + 2 * s.offerInset
    raisedBox(card.root, 0, 0, card.width, card.height, "surface")
    raisedBox(card.root, s.offerInset, s.offerInset, s.offerPicture.h, s.offerPicture.h, "surfaceRaised", s.radius / 2)
    sign = label(card.root, chr(m.icons.sleep), s.offerInset, s.offerInset + (s.offerPicture.h - s.sleepIcon) / 2, s.offerPicture.h, m.t.sleep)
    sign.horizAlign = "center"
    x = s.offerInset + s.offerPicture.h + s.offerSpace
    lines = [m.t.small.height * m.t.small.fontSize, m.t.label.height * m.t.label.fontSize]
    y = (card.height - lines[0] - lines[1] - 3 * s.offerGap - s.offerFoot - s.buttonHeight) / 2
    label(card.root, m.words.sleep_timer, x, y, card.width - x - s.offerInset, m.t.small)
    y += lines[0] + s.offerGap
    card.time = label(card.root, "", x, y, card.width - x - s.offerInset, m.t.label)
    y += lines[1] + 2 * s.offerGap + s.offerFoot
    longer = m.words.sleep_more.replace("{count}", int(m.look.durations.sleepExtension / 60000).toStr())
    for each action in [{key:"longer", label:longer}, {key:"hide", label:m.words.hide}]
        b = actionButton(card.root, action, x, y)
        card.buttons.push(b)
        x += b.width + s.actionSpace
    end for
end sub

sub paintSleep(card as object)
    if m.sleep = invalid or sleepsAfterThis() then return
    text = m.words.sleep_ends.replace("{time}", clockLabel(-int(-sleepLeft() / 1000)))
    if card.time.text <> text then card.time.text = text
end sub
