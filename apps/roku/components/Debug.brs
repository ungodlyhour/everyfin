' Debug information goes to the server of the person on this screen, only while an administrator asks for it.
' plugin/Everyfin/Debug/README.md has the rules.
sub beginJournal()
    stopSharing()
    m.journal = newJournal()
    m.debug = {watch:CreateObject("roTimespan"), askedAt:-1, cursor:0}
end sub

sub endJournal()
    stopSharing()
    m.journal = invalid
    m.debug = invalid
end sub

sub jot(text as string)
    if m.journal = invalid or m.unnoted then return
    now = CreateObject("roDateTime")
    now.toLocalTime()
    writeLine(m.journal, left(now.toISOString(), 19), withoutSecrets(text, m.server))
end sub

sub jotFault(text as string)
    jot("ERROR " + text)
    sendDebug()
end sub

' Nobody hears of a page without an answer from what is not there on every server.
sub jotReply(kind as string, status as integer)
    if status = 404 or kind = "about" or kind = "debug" then return
    if status >= 200 and status < 300
        jotFault("The answer to " + kind + " cannot be read")
    else
        jotFault("No answer to " + kind + ": " + status.toStr())
    end if
end sub

' After the first page of somebody who signed in. There is no line on which the server could say so later.
sub askAboutOnce()
    if m.debug <> invalid and m.debug.askedAt < 0 then askAbout()
end sub

sub askAbout()
    m.debug.askedAt = m.debug.watch.totalMilliseconds()
    ask("about", "/everyfin/api/about", invalid, m.sync.serial)
end sub

sub aboutReply(reply as object, ok as boolean)
    if m.debug = invalid or m.sync = invalid or reply.index <> m.sync.serial then return
    if ok
        m.features = reply.data.features
        checkUnnoted()
    end if
    if not ok
        if refuses(reply.status) then stopSharing()
        return
    end if
    offer = debugOffer(reply.data)
    if offer = invalid or offer.period = m.debug.refused
        stopSharing()
        return
    end if
    deadline = m.debug.askedAt + offer.remaining
    share = sharing()
    if share <> invalid and share.period = offer.period
        ' It can end sooner, never later.
        if deadline < share.deadline then share.deadline = deadline
        return
    end if
    share = {period:offer.period, deadline:deadline, until:offer.until, server:offer.server, number:0, beats:0, received:0&}
    share.stream = CreateObject("roDeviceInfo").getRandomUUID()
    m.debug.share = share
    share.declined = isMap(m.boot.declined) and m.boot.declined[m.user] = share.period
    if not share.declined then notify(m.words.debug_sharing)
    m.beat.control = "start"
    showSharing()
    sendDebug()
end sub

function refuses(status as integer) as boolean
    return status = 401 or status = 403 or status = 404
end function

function sharing() as dynamic
    if m.debug = invalid or m.debug.share = invalid then return invalid
    if m.debug.watch.totalMilliseconds() < m.debug.share.deadline then return m.debug.share
    m.debug.refused = m.debug.share.period
    stopSharing()
    return invalid
end function

sub stopSharing()
    if m.debug = invalid or m.debug.share = invalid then return
    m.debug.share = invalid
    m.beat.control = "stop"
    showSharing()
end sub

sub showSharing()
    if m.pageName = "settings" and m.menu = invalid and m.options <> invalid and m.options.page = "about" then drawSettings()
end sub

' Until when, for the page about the app. Empty while nothing is shared from here.
function sharingWords() as string
    share = sharing()
    if share = invalid or share.declined then return ""
    ending = CreateObject("roDateTime")
    ending.fromISO8601String(left(share.until, 19))
    ending.toLocalTime()
    time = m.words.date_time.replace("{date}", releaseDate(ending.toISOString(), m.words)).replace("{time}", clockTime(left(share.until, 19)))
    return m.words.debug_until.replace("{time}", time)
end function

' A report by hand has everything there is, and goes into the log of the server.
sub sendReport(server as string)
    ask("report", "/ClientLog/Document", deviceReport(server) + m.journal.lines.join(chr(10)))
end sub

function offersReport() as boolean
    if m.pageName = "settings" or m.pageName = "error" then return true
    if m.menu <> invalid then return m.menu.said <> invalid
    page = topPage()
    if page = invalid and stationOn() then return m.tv.player.failure <> invalid
    if page = invalid then page = m.details
    return page <> invalid and page.said <> invalid
end function

sub reportReply(reply as object, ok as boolean)
    if not offersReport() then return
    if reply.kind = "software"
        if ok then sendReport(reply.data.version) else sayRefused(reply.status)
    else if ok
        tellInPanel(m.words.report_sent, [m.words.report_sent_detail.replace("{file}", reply.data.fileName)])
    else if reply.status = 403
        tellInPanel(m.words.report_refused, [m.words.report_refused_detail])
    else
        sayRefused(reply.status)
    end if
end sub

' Here it stops at once. The server is told as soon as it can be reached.
sub declineDebug()
    share = sharing()
    if share = invalid or share.declined then return
    share.declined = true
    share.pending = invalid
    m.debug.cursor = m.journal.added
    if not isMap(m.boot.declined) then m.boot.declined = {}
    m.boot.declined[m.user] = share.period
    m.top.request = {kind:"declined", turn:m.turn, declined:m.boot.declined}
    showSharing()
    sendDebug()
end sub

sub debugBeat()
    share = sharing()
    if share = invalid then return
    share.beats++
    if share.beats mod 2 = 0 and not share.declined then lookAtVideo(share)
    if share.beats mod 3 = 0 then sendDebug()
end sub

' While a video opens, nothing else asks for the line.
function openingVideo() as boolean
    if m.tv <> invalid and m.tv.player <> invalid then return m.tv.player.ticket <> invalid and not m.tv.player.played
    if m.video <> invalid then return m.playing <> true
    return m.pageName = "loading" and m.playItem <> invalid
end function

sub sendDebug()
    share = sharing()
    if share = invalid or share.sending <> invalid or openingVideo() or (m.unnoted and not share.declined) then return
    body = {period:share.period}
    if share.declined
        body.off = true
        share.sending = "off"
    else
        if share.pending = invalid
            head = ""
            if share.number = 0 then head = deviceReport(share.server)
            part = journalPart(m.journal, m.debug.cursor, head)
            if part.text = "" then return
            share.pending = part.text
            share.number++
            m.debug.cursor = part.cursor
        end if
        body.append({stream:share.stream, number:share.number, text:share.pending})
        share.sending = "text"
    end if
    ask("debug", "/everyfin/api/debug/1/batch", body, m.sync.serial)
end sub

sub debugReply(reply as object, ok as boolean)
    share = sharing()
    if share = invalid or m.sync = invalid or reply.index <> m.sync.serial or share.sending = invalid then return
    was = share.sending
    share.sending = invalid
    if ok and reply.data.state = "ok"
        if was = "off"
            m.debug.refused = share.period
            stopSharing()
            askAbout()
            return
        end if
        share.pending = invalid
        if share.declined or m.debug.cursor < m.journal.added then sendDebug()
    else if refuses(reply.status)
        m.debug.refused = share.period
        stopSharing()
        if reply.status = 404 then askAbout()
    end if
end sub

' The lines above the journal, as writeReport in the client has them.
function deviceReport(server as string) as string
    system = m.info.getOSVersion()
    now = CreateObject("roDateTime")
    utc = left(now.toISOString(), 19)
    now.toLocalTime()
    lines = [
        "Everyfin " + m.boot.version + " on " + m.info.getModelDisplayName() + " (" + m.info.getModel() + "), Roku OS " + system.major + "." + system.minor + "." + system.revision
        "with Jellyfin " + server
        "Written at " + left(now.toISOString(), 19) + ", which is " + utc + " UTC"
        "Shows " + m.info.getVideoMode() + ", draws " + m.density + ", connected by " + m.info.getConnectionType()
        "Plays, as the device says itself: " + formatJson(capabilities(m.info))
        "", ""
    ]
    return lines.join(chr(10))
end function

' Asks a video to count, from when it is made.
sub countVideo(video as object)
    share = sharing()
    if share = invalid or share.declined then return
    share.before = invalid
    if video.hasField("enableDecoderStats") then video.enableDecoderStats = true
    video.observeField("downloadedSegment", "segmentCame")
end sub

sub jotVideo(video as object, position as double)
    text = "Video " + video.state + " at " + int(position).toStr() + " s"
    if video.state <> "error"
        jot(text)
    else
        code = ""
        if video.errorCode <> invalid then code = video.errorCode.toStr()
        jotFault(spaced([text + ":", code, video.errorMsg, video.errorStr]))
    end if
end sub

sub segmentCame(event as object)
    share = sharing()
    if share = invalid then return
    segment = event.getData()
    if isMap(segment) and segment.segSize <> invalid then share.received += segment.segSize * 8&
end sub

sub lookAtVideo(share as object)
    video = m.video
    if m.tv <> invalid and m.tv.player <> invalid then video = m.tv.player.video
    if video = invalid or video.state <> "playing" or openingVideo()
        share.before = invalid
        return
    end if
    method = "Transcode"
    if m.video <> invalid then method = m.plan.method
    now = {at:m.debug.watch.totalMilliseconds(), position:video.position}
    segment = video.downloadedSegment
    ' A file that plays as it is says nothing about what came in.
    if isMap(segment) and segment.segSize <> invalid
        now.received = share.received
        if segment.segStart <> invalid and segment.segDuration <> invalid
            now.buffer = segment.segStart + val(segment.segDuration.toStr()) / 1000 - video.position
            if now.buffer < 0 then now.buffer = invalid
        end if
    end if
    ' Roku names the field for these, but not what is in it.
    if isMap(video.decoderStats)
        for each key in video.decoderStats
            if instr(1, lcase(key), "drop") > 0 then now.dropped = video.decoderStats[key]
        end for
    end if
    jot(describePlayback(method, share.before, now))
    share.before = now
end sub
