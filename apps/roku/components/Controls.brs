sub drawControls()
    s = m.s
    root = m.page.createChild("Group")
    length = 0
    if m.playItem.runTimeTicks <> invalid then length = m.playItem.runTimeTicks / 10000000#
    chapters = invalid
    if hasOwnTimeline(m.playItem, m.plan.source) then chapters = m.playItem.chapters
    line = seekLine(length, m.plan.method = "DirectPlay", chapters)
    line.back = skipLength(m.memory.kept, "skipBackLength", 10)
    line.ahead = skipLength(m.memory.kept, "skipForwardLength", 30)
    bar = {root:root, line:line, index:-1, watch:CreateObject("roTimespan"), buttons:[], paused:false, offers:newOffers(), watchedFrom:m.position}
    if m.offers <> invalid then bar.offers = m.offers
    if m.resumePaused = true then bar.wanted = true
    m.controls = bar
    bar.following = whatFollows()
    nameVideo(chapters, m.playItem.id)
    bar.sheet = previewLayout(m.playItem, m.plan.source, s.playerPreview * m.scale)
    bar.y = s.canvas.h - s.playerBottom - s.playerButtons
    height = s.playerHead + s.playerLine + s.playerGap + s.playerButtons + s.playerBottom
    height += s.playerTitleGap + m.t.title.height * m.t.title.fontSize
    if m.playItem.seriesName <> invalid then height += m.t.body.height * m.t.body.fontSize
    picture(root, 0, s.canvas.h - height, s.canvas.w, height, "player-" + m.density)
    y = bar.y - s.playerGap - s.playerLine / 2
    bar.middle = y
    bar.x = s.gutter + s.playerBefore
    bar.width = s.canvas.w - 2 * s.gutter - s.playerBefore - s.playerAfter
    heading = place(root, "Group", s.gutter, y - s.playerLine / 2)
    bar.heading = heading
    name = m.playItem.name
    above = s.playerTitleGap + (m.t.title.height * m.t.title.fontSize)
    if m.playItem.seriesName <> invalid
        name = m.playItem.seriesName
        h = m.t.body.height * m.t.body.fontSize
        label(heading, captionOf(m.playItem), 0, -s.playerTitleGap - h, s.titleWidth, m.t.body)
        above += h
    end if
    label(heading, name, 0, -above, s.titleWidth, m.t.title)
    bar.top = y - s.playerLine / 2 - above
    bar.clock = label(heading, "", s.canvas.w - 2 * s.gutter - s.side, -s.playerGap - s.factHeight, s.side, m.t.label)
    bar.clock.horizAlign = "right"
    bar.unnoted = unnotedSign(heading, 0, -s.playerGap - s.factHeight + (m.t.label.height * m.t.label.fontSize - s.icon) / 2)
    bar.sign = label(root, "", s.gutter, y - s.playerIcon / 2, s.playerIcon, m.t.playerIcon)
    bar.before = label(root, "", s.gutter + s.buttonHeight, y - s.factHeight / 2, s.playerBefore - s.buttonHeight, m.t.label)
    bar.after = label(root, "", bar.x + bar.width, y - s.factHeight / 2, s.playerAfter, m.t.label)
    bar.after.horizAlign = "right"
    bar.layers = []
    for each shade in ["track","trackRange","target","accent"]
        layer = panel(root, bar.x, y, bar.width, s.playerThickness)
        layer.color = m.c[shade]
        bar.layers.push(layer)
    end for
    bar.dot = picture(root, 0, y - s.playerDot, s.playerDot * 2, s.playerDot * 2, "dot-" + m.density)
    bar.row = root.createChild("Group")
    bar.tick = root.createChild("Timer")
    bar.tick.duration = .05
    bar.tick.repeat = true
    bar.tick.observeField("fire","tickMark")
    bar.timeout = root.createChild("Timer")
    bar.timeout.duration = m.look.durations.controlsTimeout / 1000
    bar.timeout.observeField("fire","hideBar")
    m.video.observeField("availableAudioTracks","refreshTracks")
    refreshTracks()
    showBar()
end sub

' After what the server plays before a film comes the film.
function whatFollows() as dynamic
    following = comingAfter(m.queue, m.earlier, m.playItem, m.loop)
    if m.film <> invalid and (following = invalid or itemsOf(m.queue).count() = 0) then return m.film.item
    return following
end function

' To the entry before this one. When it all goes round, the last one is before the first.
function stepsBack() as integer
    if m.earlier.count() > 0 then return -1
    if m.loop = "all" then return itemsOf(m.queue).count()
    return 0
end function

sub closeControls()
    for each timer in [m.controls.tick, m.controls.timeout]
        timer.control = "stop"
        timer.unobserveField("fire")
    end for
    m.video.unobserveField("availableAudioTracks")
    m.controls = invalid
end sub

sub listTracks()
    file = m.plan.file
    m.controls.subs = subtitleChoices(file, m.words, menuLanguages(m.wishes, file, m.plan.shown), m.decoders)
    m.controls.audio = soundChoices(file, m.words, menuLanguages(m.wishes, file, m.plan.heard), m.decoders)
end sub

sub refreshTracks()
    bar = m.controls
    if bar = invalid then return
    listTracks()
    selected = ""
    if bar.index >= 0 then selected = bar.buttons[bar.index].key
    if bar.row.getChildCount() > 0 then bar.row.removeChildrenIndex(bar.row.getChildCount(), 0)
    bar.buttons = []
    x = m.s.gutter
    way = {chapters:itemsOf(bar.chapters).count(), before:stepsBack() <> 0 and m.film = invalid, following:bar.following, searches:searchesHere()}
    for each action in playerActions(m.playItem, bar.subs, bar.audio, m.words, way)
        b = actionButton(bar.row, action, x, bar.y, true)
        b.x = x
        if b.key = selected then bar.index = bar.buttons.count()
        bar.buttons.push(b)
        x += b.width + m.s.quietGap
    end for
    focusLine(bar.index)
end sub

sub focusLine(index as integer)
    bar = m.controls
    if index >= bar.buttons.count() then index = bar.buttons.count() - 1
    bar.index = index
    for i = 0 to bar.buttons.count() - 1
        focusAction(bar.buttons[i], i = index)
    end for
    if bar.row <> invalid then bringAlong(bar.row, bar.buttons[intAtLeast(index, 0)])
    thick = m.s.playerThin
    if index < 0 and bar.onOffer <> true then thick = m.s.playerThickness
    for each layer in bar.layers
        layer.height = thick * m.scale
        layer.translation = [bar.x * m.scale, (bar.middle - thick / 2) * m.scale]
    end for
    bar.dot.visible = index < 0 and bar.onOffer <> true
end sub

sub hideBar()
    bar = m.controls
    if bar = invalid or bar.paused or bar.line.place <> invalid or m.menu <> invalid then return
    putBarAway()
end sub

sub putBarAway()
    m.controls.root.visible = false
    m.controls.onOffer = false
    paintOffer()
    moveCaptions()
end sub

sub showBar()
    bar = m.controls
    if not bar.root.visible
        bar.onOffer = false
        focusLine(-1)
    end if
    bar.root.visible = true
    paintOffer()
    bar.timeout.control = "stop"
    bar.timeout.control = "start"
    paintLine()
    moveCaptions()
end sub

sub paintLine()
    bar = m.controls
    if not bar.root.visible then return
    glyph = m.icons.pause
    if bar.paused then glyph = m.icons.play
    bar.sign.text = chr(glyph)
    length = bar.line.length
    if length <= 0 then return
    target = bar.line.place
    bar.heading.visible = target = invalid
    if target = invalid then target = m.position
    seconds = int(target)
    if seconds > length then seconds = int(length)
    leftOver = int(length - target)
    if leftOver < 0 then leftOver = 0
    bar.before.text = clockLabel(seconds)
    bar.after.text = "-" + clockLabel(leftOver)
    if bar.second <> seconds or bar.lastPause <> bar.paused
        bar.second = seconds
        bar.lastPause = bar.paused
        writeClock(bar, clockTime() + "   " + m.words.ends_at.replace("{time}", clockTime(invalid, leftOver)))
    end if
    x = bar.width * target / length
    played = bar.width * m.position / length
    if x > bar.width then x = bar.width
    if played > bar.width then played = bar.width
    bar.dot.translation = [(bar.x + x - m.s.playerDot) * m.scale, (bar.middle - m.s.playerDot) * m.scale]
    bar.layers[2].width = ((played + x + abs(played - x)) / 2) * m.scale
    bar.layers[3].width = ((played + x - abs(played - x)) / 2) * m.scale
    if bar.line.place <> invalid then showPreviews(bar.x + x)
end sub

sub stateChanged(state as string)
    bar = m.controls
    if state <> "playing" and state <> "paused" then return
    bar.paused = state = "paused"
    if not bar.paused
        bar.rest = invalid
    else if bar.rest = invalid
        bar.rest = CreateObject("roTimespan")
    end if
    if bar.wanted <> invalid
        if bar.paused = bar.wanted
            bar.wanted = invalid
        else if bar.wanted
            m.video.control = "pause"
        else
            m.video.control = "resume"
        end if
    end if
    if bar.paused or not m.playing or bar.root.visible then showBar()
    paintLine()
    moveCaptions()
end sub

sub videoAdvanced()
    bar = m.controls
    if m.video.duration > 0 then bar.line.length = m.video.duration
    if bar.wanted <> invalid and m.video.state = "playing" and bar.wanted then m.video.control = "pause"
    if bar.jump <> invalid and (hasLanded(m.position, bar.jump, bar.jumpFrom) or bar.watch.totalMilliseconds() - bar.seekTime > 10000) then bar.jump = invalid
    if bar.jump = invalid and bar.went <> invalid and m.position >= bar.went then bar.went = invalid
    paintLine()
    followVideo()
    if m.controls <> invalid and m.controls.jump = invalid then followCaptions(m.position)
end sub

' What the chapters say about the parts of this video, next to what the server knows.
sub nameVideo(chapters as dynamic, id = "" as string)
    bar = m.controls
    if chapters <> invalid
        bar.chapters = chapters
        bar.chaptersOf = id
    end if
    nameParts(bar.offers, bar.chapters, bar.line.length, m.playItem.type = "Episode")
end sub

sub tickMark()
    bar = m.controls
    if bar = invalid or bar.line.place = invalid then return
    if jumpReady(bar.line, bar.watch.totalMilliseconds())
        settleMark(true)
    else
        paintLine()
    end if
end sub

sub settleMark(commit as boolean)
    bar = m.controls
    line = bar.line
    bar.tick.control = "stop"
    if line.down <> 0
        bar.ignore = line.down
        bar.ignoreSince = bar.watch.totalMilliseconds()
    end if
    if commit then seekVideo(line.place)
    line.down = 0
    line.rung = -1
    line.since = invalid
    line.pace = 0
    line.place = invalid
    clearPreviews(bar)
    showBar()
end sub

sub clearPreviews(bar as object)
    if bar.bubbles <> invalid
        bar.root.removeChild(bar.bubbles)
        bar.bubbles = invalid
        bar.previews = invalid
    end if
end sub

sub seekVideo(target as double)
    bar = m.controls
    jumpInOffers(bar.offers, m.position, target, m.current)
    bar.watchedFrom = target
    bar.jump = target
    bar.jumpFrom = m.position
    bar.went = target
    bar.seekTime = bar.watch.totalMilliseconds()
    m.video.seek = target
    beginPieces()
    if m.captions <> invalid then showCaptions(target)
end sub

' Where somebody is who has passed over an intro. The picture may begin a little before the place they went to, and they have been
' there all the same.
function placeNow() as double
    return placeAhead(m.position, m.controls.went, m.look.durations.picturesApart / 1000)
end function

sub togglePause()
    bar = m.controls
    if bar.wanted = invalid then bar.wanted = bar.paused
    bar.wanted = not bar.wanted
    if bar.wanted
        m.video.control = "pause"
    else
        stepBack()
        m.video.control = "resume"
    end if
end sub

sub stepBack()
    bar = m.controls
    if bar.rest = invalid or bar.jump <> invalid or setting(m.current,"pause_step_back") <> "on" then return
    from = bar.watchedFrom
    target = placeAfterPause(bar.rest.totalSeconds(), m.position, from)
    if target = m.position then return
    seekVideo(target)
    bar.watchedFrom = from
end sub

function videoKey(key as string, press as boolean) as boolean
    bar = m.controls
    if m.timing <> invalid and key <> "play" then return timingKey(key, press)
    if m.menu <> invalid and (m.menu.base <> invalid or m.menu.steps <> invalid) and key <> "play"
        used = queuedKey(key, press)
        ' Another entry opens the video again.
        if press and m.controls <> invalid then showBar()
        return used
    end if
    way = 0
    if key = "left" or key = "rewind" or key = "replay" then way = -1
    if key = "right" or key = "fastforward" then way = 1
    now = bar.watch.totalMilliseconds()
    if way <> 0 and bar.ignore = way
        if press and now - bar.ignoreSince < 500
            bar.ignoreSince = now
            return true
        end if
        bar.ignore = invalid
        if not press then return true
    end if
    if not press
        if way = 0 then return false
        releaseMark(bar.line, way, now)
        return true
    end if
    if key = "play"
        togglePause()
    else if m.menu <> invalid
        if not menuKey(key) then return false
        ' Some choices open the video again.
        if m.controls = invalid then return true
    else if key = "back"
        if bar.line.place <> invalid
            settleMark(false)
        else if bar.root.visible
            putBarAway()
        else if offerKey(key)
            return true
        else
            m.turn++
            stopFilm(false)
        end if
        return true
    else if offerKey(key)
        return true
    else if way <> 0 and (bar.index < 0 or not bar.root.visible or (key <> "left" and key <> "right"))
        if bar.index >= 0 then focusLine(-1)
        from = m.position
        if way > 0 then from = placeNow()
        if bar.jump <> invalid then from = bar.jump
        moveMark(bar.line, from, way, now)
        if bar.line.place <> invalid and bar.tick.control <> "start" then bar.tick.control = "start"
    else if bar.line.place <> invalid
        if key = "OK" then settleMark(true)
    else if key = "up" or key = "down" or way <> 0
        seen = bar.root.visible
        if not seen then showBar()
        if key = "up"
            if seen and bar.index < 0 and offerShown() then bar.onOffer = true
            focusLine(-1)
        else if key = "down" and bar.index < 0
            focusLine(0)
        else if way <> 0 and bar.index + way >= 0
            focusLine(bar.index + way)
        end if
    else if key = "OK"
        if bar.index < 0 or not bar.root.visible
            togglePause()
        else
            playerAction(bar.buttons[bar.index].key)
            if m.controls = invalid then return true
        end if
    else
        return false
    end if
    showBar()
    return true
end function

sub playerAction(key as string)
    bar = m.controls
    if key = "subtitles" or key = "audio"
        ' The language that is on now is among the first.
        listTracks()
        if key = "audio"
            choice = newChoice(key, key, m.words.audio, bar.audio, m.plan.heard)
        else
            choice = newChoice(key, key, m.words.subtitles, bar.subs, m.plan.shown)
        end if
        openTracks(choice)
    else if key = "favorite" and bar.mark = invalid
        bar.mark = markRequest(m.playItem,"favorite")
        body = invalid
        if bar.mark.method = "POST" then body = {}
        ask("videoMark", bar.mark.path + "?userId=" + m.user, body, 0, bar.mark)
    else if key = "more"
        openMenu(m.words.more, moreChoices(moreWays(), m.words))
    else if key = "next"
        if m.film <> invalid
            closeFilm(false)
            nextIntro()
            return
        end if
        following = takeNext()
        stopFilm(false, following, m.queue)
    else if key = "previous"
        ' As on every music player, first to the beginning.
        if m.position > 5
            seekVideo(0)
            return
        end if
        goToEntry(stepsBack())
    else if key = "chapters"
        choices = chapterChoices(bar.chapters, bar.chaptersOf)
        openMenu(m.words.chapters, choices, chapterAt(choices, placeNow()))
    end if
end sub

' What was chosen on the page of the title goes before what the Roku starts with.
sub startTracks()
    picked = pickedOf(m.playItem)
    if picked.audio <> invalid
        id = playerSound(m.plan, m.video.availableAudioTracks, picked.audio)
        if id <> "" then m.video.audioTrack = id
    end if
end sub

' The player changes what is in the file itself. For anything else the server has to begin again.
sub switchTrack(option as object)
    if option.pick = "chapter"
        seekVideo(option.start)
        return
    end if
    if chosenInMore(option) then return
    pickOption(m.playItem, option)
    rememberTrack(m.playItem, option)
    if option.pick = "second"
        m.plan.second = option.value
        fetchWords(m.captions.other, option.value)
        if m.captions.wanted = invalid and m.captions.other.wanted = invalid then m.captions.long = false
        paintWait()
        moveCaptions()
        return
    end if
    if option.pick = "audio"
        m.plan.heard = option.value
        id = playerSound(m.plan, m.video.availableAudioTracks, option.value)
        if id <> "" then m.video.audioTrack = id
        if id = "" then reopenVideo()
        return
    end if
    drawn = isDrawn(m.plan.file, m.plan.shown, m.decoders.drawn) or isDrawn(m.plan.file, option.value, m.decoders.drawn)
    m.plan.shown = option.value
    if placeIn(secondChoices(m.plan.file, m.plan.shown, m.decoders.drawn, m.words), m.plan.second) < 0
        m.plan.second = -1
        pickOption(m.playItem, {pick:"second", value:-1})
    end if
    ' The panel for moving them is about those that are on.
    if m.timing <> invalid
        m.timing.moved = wordsMoved()
        moveWords(0)
    end if
    if drawn then reopenVideo() else loadCaptions()
end sub

sub playerReply(kind as string, reply as object, ok as boolean)
    data = reply.data
    bar = m.controls
    if kind = "segments"
        if ok
            useParts(bar.offers, data)
            addEdges(bar.line, bar.offers.found)
            nameVideo(invalid)
        end if
    else if kind = "following"
        if ok then m.queue = episodesAfter(data, m.playItem)
        bar.following = whatFollows()
        refreshTracks()
    else if kind = "earlier"
        before = invalid
        if ok
            before = episodeBefore(data, m.playItem)
            m.earliest = invalid
        end if
        if before <> invalid and m.earlier.count() = 0
            m.earlier.push(before)
            m.earliest = before.id
        end if
        refreshTracks()
    else if kind = "timeline"
        if ok and sameSource(data.id, m.playItem.id) then learnStory(m.playItem, data)
        if ok and isMap(data) and data.id <> invalid and sameSource(data.id, m.plan.source)
            addChapters(bar.line, data.chapters)
            nameVideo(data.chapters, data.id)
            refreshTracks()
            bar.sheet = previewLayout(data, m.plan.source, m.s.playerPreview * m.scale)
            clearPreviews(bar)
        end if
    else if kind = "videoMark"
        if ok
            applyMark(m.playItem, bar.mark)
            syncCard(m.playItem, false)
            if m.details <> invalid then updateCards(m.details.rows, m.playItem)
            refreshTracks()
        else
            sayRefused(reply.status)
        end if
        bar.mark = invalid
    end if
end sub

sub showPreviews(x as float)
    bar = m.controls
    s = m.s
    line = bar.line
    if bar.bubbles = invalid
        bar.bubbles = bar.root.createChild("Group")
        bar.previews = []
        for i = 0 to 2
            width = s.playerPreview
            if i <> 0 then width = width / 2
            group = bar.bubbles.createChild("Group")
            text = label(group, "", 0, -s.factHeight, width, m.t.label)
            text.horizAlign = "center"
            bubble = {group:group, text:text, width:width}
            if bar.sheet <> invalid
                height = width * bar.sheet.height / bar.sheet.width
                clip = place(group,"Group",0,-height - s.factHeight - s.smallGap)
                clip.clippingRect = [0,0,width * m.scale,height * m.scale]
                sheet = picture(clip,0,0,width * bar.sheet.tileWidth,height * bar.sheet.tileHeight)
                sheet.loadWidth = int(s.playerPreview * m.scale * bar.sheet.tileWidth)
                sheet.loadHeight = int(sheet.loadWidth * bar.sheet.height * bar.sheet.tileHeight / (bar.sheet.width * bar.sheet.tileWidth))
                limit = 2048
                if not m.smooth then limit = 1024
                while sheet.loadWidth > limit or sheet.loadHeight > limit
                    sheet.loadWidth = int(sheet.loadWidth / 2)
                    sheet.loadHeight = int(sheet.loadHeight / 2)
                end while
                bubble.sheet = sheet
                if i <> 0 then sheet.opacity = .55
            end if
            bar.previews.push(bubble)
        end for
    end if
    bar.bubbles.visible = true
    side = line.rung >= 0 and line.since = invalid
    inset = s.playerPreview / 2 + s.gutter
    if side then inset += s.playerPreview / 2 + s.gap
    if x < inset then x = inset
    if x > s.canvas.w - inset then x = s.canvas.w - inset
    for i = 0 to 2
        bubble = bar.previews[i]
        bubble.group.visible = i = 0 or side
        if not bubble.group.visible then continue for
        at = line.place
        centre = x
        if i <> 0
            way = i * 2 - 3
            rung = line.rung
            if line.way <> way and rung < line.steps.count() - 1 then rung++
            at = clampMark(line, at + way * line.steps[rung])
            centre += way * (s.playerPreview / 2 + bubble.width / 2 + s.gap)
        end if
        bubble.group.translation = [(centre - bubble.width / 2) * m.scale, (bar.middle - s.playerLine / 2 - s.gap) * m.scale]
        sign = ""
        for count = 1 to line.pace
            if line.way > 0 then sign += ">" else sign += "<"
        end for
        bubble.text.text = clockLabel(int(at)) + " " + sign
        if bubble.sheet = invalid then continue for
        tile = previewTile(bar.sheet,at)
        if i = 0 then bar.mainTile = tile
        bubble.sheet.visible = i = 0 or (tile.sheet = bar.mainTile.sheet and (tile.x <> bar.mainTile.x or tile.y <> bar.mainTile.y))
        if not bubble.sheet.visible then continue for
        if bubble.number <> tile.sheet
            bubble.number = tile.sheet
            bubble.sheet.uri = m.server + "/Videos/" + m.plan.source + "/Trickplay/" + bar.sheet.width.toStr() + "/" + tile.sheet.toStr() + ".jpg?mediaSourceId=" + m.plan.source
        end if
        bubble.sheet.translation = [-tile.x * bubble.sheet.width / bar.sheet.tileWidth, -tile.y * bubble.sheet.height / bar.sheet.tileHeight]
    end for
end sub
