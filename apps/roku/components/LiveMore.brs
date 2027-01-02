' What stands under More over a channel or a running recording, and the sleep timer there. player_menu.dart in the client.
function stationOn() as boolean
    return m.tv <> invalid and m.tv.player <> invalid
end function

' Whether nothing else is over the picture: neither the guide nor a page.
function stationAlone() as boolean
    return stationOn() and m.tv.list = invalid and m.tv.side = invalid and m.tv.dial = invalid and itemsOf(m.tv.pages).count() = 0
end function

' What plays, with its video, its plan and its position. A film has them in m.
function onScreen() as object
    if stationOn() then return m.tv.player
    return m
end function

function shownItem() as object
    if not stationOn() then return m.playItem
    if m.tv.player.recording <> invalid then return m.tv.player.recording
    return {}
end function

function barOver() as dynamic
    if stationOn() then return m.tv.player.bar
    return m.controls
end function

function liveWays() as object
    ways = {live:true, count:1, person:m.current.name, about:canTell(shownItem()), converts:m.converts <> false, insight:insightWanted(), unnoted:unnotedChoices(), sleep:sleepText()}
    if ways.converts then ways.quality = qualityName(hereSetting(m.here, qualityKey(m.away)), m.words)
    ways.delivery = m.tv.player.way
    if ways.delivery = invalid then ways.delivery = ""
    return ways
end function

' Whether the picture has to be made anew, after three tries or because somebody asked for it.
function isRemade(p as object) as boolean
    return p.attempt >= 3 or p.way = "converted"
end function

' The same channel once more. A recording goes on where it was.
sub retuneStation()
    p = m.tv.player
    if p.recording <> invalid and p.played then keepPoint()
    p.tuned = invalid
    tuneAgain()
end sub

sub keepPoint()
    p = m.tv.player
    p.resumeAt = recordingPoint(p)
    p.resumePaused = p.paused
end sub

sub tuneAgain()
    p = m.tv.player
    settleStation()
    p.refusedAsSent = false
    p.sleeping = false
    p.attempt = 0
    p.changed = m.tv.watch.totalMilliseconds()
    tuneStation()
end sub

' How far it is behind the newest there is on the server, in seconds.
function behindLive() as dynamic
    if not stationOn() then return invalid
    p = m.tv.player
    if p.edge <= 0 or p.edgeAt = invalid or (p.recording <> invalid and p.complete) then return invalid
    ' The newest there is came a while ago. When nothing has come for longer, the channel itself is late.
    since = (m.tv.watch.totalMilliseconds() - p.edgeAt) / 1000
    if since > 12 then since = 0
    if p.position > p.edge + since then return 0#
    return p.edge + since - p.position
end function

' The last minute before the sleep timer stops it.
sub followSleep()
    bar = m.tv.player.bar
    if sleepWarns() <> (bar.offer <> invalid)
        bar.offer = invalid
        bar.onOffer = false
        if sleepWarns() then bar.offer = {kind:"sleep"}
        drawOffer()
        updateStrip()
    end if
    paintOffer()
end sub

' What there is to hear and to read on it, once the server has looked.
sub keepTracks(source as object)
    p = m.tv.player
    p.picked.source = source.id
    p.plan.heard = channelTrack(source, p.picked.audio, source.defaultAudioStreamIndex, "Audio")
    p.plan.shown = channelTrack(source, p.picked.subtitle, source.defaultSubtitleStreamIndex, "Subtitle")
    p.sounds = channelSounds(source, m.words, menuLanguages(m.wishes, source, p.plan.heard), m.tv.codecs)
    p.subtitles = channelSubtitles(source, m.words, menuLanguages(m.wishes, source, p.plan.shown), m.tv.codecs)
end sub

' One stream has one sound and one picture here, so another one opens the channel again.
sub playTrack(option as object)
    p = m.tv.player
    if p.plan = invalid then return
    if option.pick = "channelSound"
        if option.value = p.plan.heard then return
        p.picked.audio = option.value
    else
        if option.value = p.plan.shown then return
        p.picked.subtitle = option.value
    end if
    retuneStation()
end sub
