' Compiled into the unattended build only. No URL, account or title goes in the report.
function beginTrial() as boolean
    m.trial = parseJson(readAsciiFile("pkg:/trial.json"))
    m.persist = false
    m.clock = CreateObject("roTimespan")
    m.watch = CreateObject("roTimespan")
    m.report = {
        model: m.info.getModel(), software: m.info.getOSVersion()
        design: m.top.currentDesignResolution, ui: m.info.getUIResolution(), output: m.info.getVideoMode()
        errors: [], presses: [], playback: []
    }
    m.stage = "start"
    try
        m.monitor = CreateObject("roAppMemoryMonitor")
        if m.monitor <> invalid then m.report.limits = m.monitor.getChannelMemoryLimit()
    catch problem
        m.monitor = invalid
    end try
    m.report.memory = memorySample()
    m.report.decode = capabilities(m.info)
    m.tick = m.top.createChild("Timer")
    m.tick.duration = 0.05
    m.tick.repeat = true
    m.tick.observeField("fire", "trialTick")
    m.tick.control = "start"
    if m.trial.server = invalid then return false
    if m.trial.token <> invalid
        signedIn(m.trial)
    else
        waiting()
        m.server = m.trial.server
        ask("signIn", "/Users/AuthenticateByName", {Username: m.trial.username, Pw: m.trial.password})
        m.trial.delete("password")
    end if
    return true
end function

function memorySample() as dynamic
    if m.monitor = invalid then return {level: m.info.getGeneralMemoryLevel()}
    return {percent: m.monitor.getMemoryLimitPercent(), availableKiB: m.monitor.getChannelAvailableMemory()}
end function

function elapsed() as integer
    return m.boot.elapsed + m.clock.totalMilliseconds()
end function

sub recordError(where as string, code as integer)
    if m.stage <> "sent" then m.report.errors.push({stage: where, code: code, ms: elapsed()})
end sub

sub trialError(page as string)
    if m.stage = "sent" then return
    recordError(page, 0)
    m.stage = "done"
end sub

sub homeMeasured(loaded as integer, pending as integer)
    if m.stage <> "start" then return
    if m.report.firstPageMs = invalid then m.report.firstPageMs = elapsed()
    m.report.homeMs = elapsed()
    m.report.pictures = {loaded: loaded, pending: pending, total: m.posters.count()}
    if loaded < m.posters.count() then recordError("pictures", m.posters.count() - loaded)
    m.film = m.trial.itemId
    if m.film = invalid
        for each row in m.rows
            for each item in row.items
                if item.type = "Movie" and m.film = invalid then m.film = item.id
            end for
        end for
    end if
    m.stage = "move"
    m.forward = true
    m.press = invalid
end sub

function nextDirection() as string
    row = m.rows[m.row]
    if m.forward
        if row.column + 1 < row.items.count() then return "right"
        if m.row + 1 < m.rows.count() then return "down"
        m.forward = false
    end if
    if row.column > 0 then return "left"
    if m.row > 0 then return "up"
    m.forward = true
    if row.items.count() > 1 then return "right"
    if m.rows.count() > 1 then return "down"
    return ""
end function

sub trialMove()
    if m.press <> invalid then return
    key = nextDirection()
    if key = "" or m.report.presses.count() = 60
        if key = "" then recordError("too few titles", 0)
        if m.film = invalid
            trialError("no film")
        else
            m.stage = "film"
            openTitle(m.film, false)
        end if
        return
    end if
    m.press = {key: key, row: m.row, column: m.rows[m.row].column}
    m.watch.mark()
    onKeyEvent(key, true)
    ' Use a separate timer so the render thread yields before we check the highlight.
    m.after.control = "start"
end sub

sub afterMove()
    if m.stage <> "move" or m.press = invalid then return
    ms = m.watch.totalMilliseconds()
    column = m.rows[m.row].column
    moved = m.press.row <> m.row or m.press.column <> column
    row = m.rows[m.row]
    x = (m.s.gutter + column * (m.s[row.shape].w + m.s.cardGap) - row.offset) * m.scale
    if not moved or m.focus.translation[0] + m.shelves[0].content.translation[0] <> x then recordError("focus", m.report.presses.count())
    m.report.presses.push({key: m.press.key, ms: ms, memory: memorySample()})
    m.press = invalid
end sub

sub trialStarting()
    m.started = elapsed()
    m.lastTick = m.started
    m.played = 0
    m.stage = "playing"
end sub

sub trialState(state as string)
    m.report.playback.push({state: state, at: m.video.position, ms: elapsed()})
    if state = "error" then recordError("video", m.video.errorCode)
    if state = "playing" and m.report.startMs = invalid
        m.report.startMs = elapsed() - m.started
        m.report.method = m.plan.method
    end if
end sub

sub trialPlayback(now as integer)
    if m.video <> invalid
        if m.video.state = "playing" then m.played += now - m.lastTick
        if m.played >= 4000 and m.report.jumpFrom = invalid
            m.report.jumpFrom = m.video.position
            m.video.seek = m.video.position + 10
        else if m.report.jumpFrom <> invalid and m.video.position >= m.report.jumpFrom + 8 and m.report.jumpTo = invalid
            m.report.jumpTo = m.video.position
        else if m.played >= 9000 and m.report.pauseMs = invalid
            m.report.pauseMs = now
            m.video.control = "pause"
        else if m.report.pauseMs <> invalid and now - m.report.pauseMs >= 1000 and m.report.resumeMs = invalid
            if m.video.state <> "paused" then recordError("pause", 0)
            m.report.resumeMs = now
            m.video.control = "resume"
        else if m.played >= 15000
            stopFilm(false)
        end if
    end if
    m.lastTick = now
end sub

sub trialStopped()
    if m.stage = "sent" then return
    m.report.playingMs = m.played
    m.report.stoppedAt = m.position
    if m.played < 15000 then recordError("early stop", m.played)
    if m.report.jumpTo = invalid then recordError("seek", 0)
    m.stage = "done"
end sub

sub trialTick()
    now = elapsed()
    if m.report.firstPageMs = invalid and m.pageName <> "loading" then m.report.firstPageMs = now
    if m.after = invalid
        m.after = m.top.createChild("Timer")
        m.after.duration = 0.001
        m.after.observeField("fire", "afterMove")
    end if
    if now > 90000 and m.stage <> "done"
        m.turn++
        m.poll.control = "stop"
        m.after.control = "stop"
        recordError("timeout", 0)
        if m.video <> invalid then stopFilm(false)
        m.stage = "done"
    end if
    if m.stage = "move" and m.pageName = "home"
        trialMove()
    else if m.stage = "film" and m.pageName = "title"
        startFilm(true)
    else if m.stage = "playing"
        trialPlayback(now)
    else if m.stage = "done" and (not m.sending or now > 95000)
        m.stage = "sent"
        m.tick.control = "stop"
        m.top.request = {kind: "report", url: m.trial.post, body: m.report}
    end if
end sub

function acceptsTrialReply(stage as string) as boolean
    return stage <> "done" and stage <> "sent"
end function
