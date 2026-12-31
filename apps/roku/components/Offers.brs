' What could be passed over in a video, or comes next, at the right above its foot: offer_view.dart. It has the remote while
' the controls are hidden.
sub followVideo()
    bar = m.controls
    video = {length:bar.line.length, episode:m.playItem.type = "Episode", following:m.film = invalid and bar.following <> invalid and setting(m.current,"offer_next") = "on"}
    ' Once more the same is not what comes next.
    if m.loop = "one" or (video.following and bar.following.id = m.playItem.id) then video.following = false
    if sleepWarns()
        ' Until that is answered, it is all there is.
        found = {offer:{kind:"sleep"}}
    else
        found = followOffers(bar.offers, placeNow(), video, m.current)
    end if
    if found.skipped <> invalid
        passPart(found.skipped)
        return
    end if
    if found.offer <> invalid and found.offer.kind = "next" then found.offer.id = bar.following.id
    if not sameOffer(found.offer, bar.offer)
        bar.offer = found.offer
        bar.offeredAt = bar.watch.totalMilliseconds()
        bar.onOffer = false
        drawOffer()
    end if
    if bar.card <> invalid then paintOffer()
end sub

sub drawOffer()
    bar = barOver()
    if bar.card <> invalid then m.page.removeChild(bar.card.root)
    bar.card = invalid
    if bar.offer = invalid then return
    s = m.s
    root = place(m.page, "Group", 0, 0)
    card = {root:root, buttons:[], index:0, height:s.buttonHeight}
    if bar.offer.kind = "skip"
        card.buttons.push(actionButton(root, {key:"skip", icon:"next", label:skipWords(bar.offer.part.kind, m.words)}, 0, 0))
        card.width = card.buttons[0].width
    else if bar.offer.kind = "sleep"
        drawSleep(card)
    else
        card.width = s.offerWidth
        card.height = s.offerPicture.h + 2 * s.offerInset
        raisedBox(root, 0, 0, card.width, card.height, "surface")
        framedPicture(root, s.offerInset, s.offerInset, "offerPicture", pictureOf(bar.following, "wide"))
        x = s.offerInset + s.offerPicture.w + s.offerSpace
        width = card.width - x - s.offerInset
        lines = [m.t.small.height * m.t.small.fontSize, m.t.label.height * m.t.label.fontSize]
        y = (card.height - lines[0] - lines[1] - 3 * s.offerGap - s.offerFoot - s.buttonHeight) / 2
        card.line = label(root, "", x, y, width, m.t.small)
        y += lines[0] + s.offerGap
        label(root, bar.following.name, x, y, width, m.t.label)
        y += lines[1] + 2 * s.offerGap + s.offerFoot
        for each action in [{key:"now", icon:"play", label:m.words.play_now}, {key:"hide", label:m.words.hide}]
            b = actionButton(root, action, x, y)
            card.buttons.push(b)
            x += b.width + s.actionSpace
        end for
    end if
    bar.card = card
end sub

' The picture of a title with its corners cut, or a sign where it has none.
function framedPicture(parent as object, x as float, y as float, shape as string, path as string, sign = "movie" as string) as object
    size = m.s[shape]
    frame = cutOut(parent, x, y, size.w, size.h, shape)
    fill = panel(frame, 0, 0, size.w, size.h)
    fill.color = m.c.surfaceRaised
    style = m.t.missing
    if size.w >= 300 then style = m.t.cover
    if m.t[shape] <> invalid then style = m.t[shape]
    glyph = label(frame, chr(m.icons[sign]), 0, (size.h - style.fontSize) / 2, size.w, style)
    glyph.horizAlign = "center"
    if path <> "" then loadPicture(picture(frame, 0, 0, size.w, size.h), path)
    return frame
end function

' One to skip only comes up for a while. After that it shows together with the controls.
function offerShown() as boolean
    bar = barOver()
    if bar.card = invalid or m.menu <> invalid then return false
    if stationOn() then return stationAlone()
    if bar.line.place <> invalid then return false
    if bar.root.visible or bar.offer.kind <> "skip" then return true
    return bar.watch.totalMilliseconds() - bar.offeredAt < m.look.durations.offerTimeout
end function

function offerHasKeys() as boolean
    return offerShown() and (barOver().onOffer = true or not barOver().root.visible)
end function

sub paintOffer()
    bar = barOver()
    if bar = invalid then return
    card = bar.card
    if card = invalid then return
    s = m.s
    seen = card.root.visible
    card.root.visible = offerShown()
    if seen <> card.root.visible then moveCaptions()
    foot = s.gutter
    if bar.root.visible then foot = s.controlsHeight
    if bar.root.visible and stationOn() and m.tv.player.recording = invalid then foot = s.liveControlsHeight
    card.root.translation = [int((s.canvas.w - s.gutter - card.width) * m.scale + .5), int((s.canvas.h - foot - card.height) * m.scale + .5)]
    lit = offerHasKeys()
    for i = 0 to card.buttons.count() - 1
        focusAction(card.buttons[i], lit and i = card.index)
    end for
    if bar.offer.kind = "sleep"
        paintSleep(card)
        return
    end if
    if card.line = invalid then return
    text = m.words.next_episode
    if goesOnAlone()
        remaining = -int(-(bar.line.length - m.position))
        if remaining < 0 then remaining = 0
        text = m.words.up_next.replace("{time}", clockLabel(remaining))
    end if
    if card.line.text <> text then card.line.text = text
end sub

' Whether it used the key.
function offerKey(key as string) as boolean
    bar = barOver()
    if not offerHasKeys() then return false
    card = bar.card
    if key = "OK"
        chosen = card.buttons[card.index].key
        if chosen = "skip"
            passPart(bar.offer.part)
        else if chosen = "now"
            endReached(true)
        else if chosen = "longer"
            sleepLater()
        else
            hideOffer()
        end if
    else if key = "back" and not bar.root.visible
        hideOffer()
    else if (key = "left" or key = "right") and card.buttons.count() > 1
        if key = "left" then card.index = 0 else card.index = 1
        paintOffer()
    else if key = "down" and bar.root.visible
        bar.onOffer = false
        if stationOn() then updateStrip() else focusLine(-1)
    else
        return false
    end if
    return true
end function

sub hideOffer()
    bar = barOver()
    if bar.offer.kind = "sleep" then m.sleep.hidden = true else dismissOffer(bar.offers, bar.offer)
    bar.offer = invalid
    bar.onOffer = false
    drawOffer()
end sub

' Credits with nothing after them are the end of the video, and it counts as watched.
sub passPart(part as object)
    bar = m.controls
    if isLastPart(bar.offers, part, bar.line.length)
        endReached()
    else
        seekVideo(part.last)
        if m.menu = invalid then paintOffer()
    end if
end sub

function goesOnAlone() as boolean
    return m.wishes.goesOn and not isSilentFor() and not sleepsAfterThis()
end function

' Whether nobody has touched the remote for as long as they said.
function isSilentFor() as boolean
    limit = silentMinutes()[setting(m.current,"still_watching")]
    return limit <> invalid and m.touched <> invalid and m.touched.totalSeconds() >= limit * 60
end function

sub touch()
    m.touched = CreateObject("roTimespan")
end sub

' What comes next starts by itself after it was offered. Otherwise an episode is announced. What was chosen starts at once.
sub endReached(chosen = false as boolean)
    if m.film <> invalid
        closeFilm(true)
        nextIntro()
        return
    end if
    if sleepsAfterThis() and not chosen
        m.sleep = invalid
        stopFilm(true)
        return
    end if
    if m.loop = "one" and not chosen
        stopFilm(true, m.playItem, m.queue)
        return
    end if
    offered = m.controls.offer <> invalid and m.controls.offer.kind = "next"
    following = takeNext()
    if following = invalid
        stopFilm(true)
        return
    end if
    if chosen or following.type <> "Episode" or following.id = m.playItem.id or (offered and goesOnAlone())
        if chosen then touch()
        stopFilm(true, following, m.queue)
        return
    end if
    closeFilm(true)
    announce(following)
end sub

' Between two episodes: what comes next, and whether anybody is still there to see it. As UpNext in cover.dart.
sub announce(following as object)
    asks = m.wishes.goesOn and isSilentFor()
    m.turn++
    newPage("next")
    s = m.s
    m.announced = {item:following, index:0, buttons:[], asks:asks}
    if goesOnAlone()
        m.announced.watch = CreateObject("roTimespan")
        timer = m.page.createChild("Timer")
        timer.duration = .25
        timer.repeat = true
        timer.observeField("fire", "countDown")
        timer.control = "start"
    end if
    heading = m.t.heading.height * m.t.heading.fontSize
    title = m.t.display.height * m.t.display.fontSize
    small = m.t.small.height * m.t.small.fontSize
    width = s.canvas.w - 2 * s.gutter
    named = storyLines(following.name, width, 2, m.t.display)
    height = heading + s.announced.h + named.count() * title + small + s.announcedFoot + s.buttonHeight + 5 * s.announcedGap
    y = (s.canvas.h - height) / 2
    m.announced.line = centred("", y, m.t.heading)
    if not asks then m.announced.line.color = m.c.textMuted
    y += heading + s.announcedGap
    framedPicture(m.page, (s.canvas.w - s.announced.w) / 2, y, "announced", pictureOf(following, "wide"))
    y += s.announced.h + s.announcedGap
    for each line in named
        centred(line, y, m.t.display)
        y += title
    end for
    y += s.announcedGap
    facts = textsOf(cardFacts(following, m.words)).join("     ")
    centred(facts, y, m.t.small)
    y += small + 2 * s.announcedGap + s.announcedFoot
    words = m.words.play
    if asks then words = m.words.keep_watching
    row = place(m.page, "Group", 0, y)
    x = 0
    for each action in [{key:"play", icon:"play", label:words}, {key:"back", label:m.words.back}]
        b = actionButton(row, action, x, 0)
        m.announced.buttons.push(b)
        x += b.width + s.actionSpace
    end for
    row.translation = [int((s.canvas.w - x + s.actionSpace) / 2 * m.scale + .5), int(y * m.scale + .5)]
    paintAnnounced()
end sub

sub paintAnnounced()
    view = m.announced
    text = m.words.next_episode
    if view.asks then text = m.words.still_watching
    if view.watch <> invalid
        remaining = -int(-(m.look.durations.upNextCountdown - view.watch.totalMilliseconds()) / 1000)
        if remaining < 0 then remaining = 0
        text = m.words.up_next.replace("{time}", clockLabel(remaining))
    end if
    if view.line.text <> text then view.line.text = text
    for i = 0 to view.buttons.count() - 1
        focusAction(view.buttons[i], i = view.index)
    end for
end sub

sub countDown()
    if m.pageName <> "next" or m.announced.watch = invalid then return
    if m.announced.watch.totalMilliseconds() >= m.look.durations.upNextCountdown
        playAnnounced()
    else
        paintAnnounced()
    end if
end sub

sub playAnnounced()
    m.stepping = true
    m.versionBefore = m.plan.file.name
    startFilm(true, m.announced.item, m.queue)
end sub

function nextKey(key as string) as boolean
    view = m.announced
    if key = "back" or (key = "OK" and view.index = 1)
        m.turn++
        returnToTitle()
    else if key = "OK" or key = "play"
        touch()
        playAnnounced()
    else if key = "left" or key = "right"
        view.index = 0
        if key = "right" then view.index = 1
        paintAnnounced()
    end if
    return true
end function
