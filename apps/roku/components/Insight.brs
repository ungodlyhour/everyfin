' The playback information over a video, at the top left, until somebody turns it off again: playback_info.dart and
' live_graphs.dart in the client. Roku only says how a video comes in where it comes in pieces.
sub switchInsight()
    if insightWanted() then m.current.delete("playbackInfo") else m.current.playbackInfo = "on"
    cacheChoices()
    if insightWanted() then openInsight() else closeInsight()
end sub

function insightWanted() as boolean
    return isMap(m.current) and m.current.lookupCI("playbackInfo") = "on"
end function

sub openInsight()
    closeInsight()
    if onScreen().video = invalid or not insightWanted() then return
    view = {clock:CreateObject("roTimespan"), pieces:[], looks:[], tops:{}, key:"", timer:m.page.createChild("Timer")}
    m.insight = view
    view.timer.duration = 1
    view.timer.repeat = true
    view.timer.observeField("fire", "followInsight")
    view.timer.control = "start"
    onScreen().video.observeField("downloadedSegment", "pieceCame")
    followInsight()
end sub

sub closeInsight()
    view = m.insight
    if view = invalid then return
    view.timer.control = "stop"
    view.timer.unobserveField("fire")
    m.page.removeChild(view.timer)
    if onScreen().video <> invalid then onScreen().video.unobserveField("downloadedSegment")
    if view.root <> invalid then m.page.removeChild(view.root)
    m.insight = invalid
end sub

' After a jump nothing of what has come is ahead any more.
sub beginPieces()
    if m.insight = invalid then return
    m.insight.pieces = []
    m.insight.reach = invalid
end sub

sub pieceCame()
    view = m.insight
    if view = invalid or onScreen().video = invalid then return
    piece = onScreen().video.downloadedSegment
    if not isMap(piece) or piece.segSize = invalid or piece.status <> 0 then return
    come = {at:view.clock.totalMilliseconds(), bytes:piece.segSize}
    view.pieces.push(come)
    if view.pieces.count() > 40 then view.pieces.shift()
    if piece.segType = 0 or piece.segType = 2
        length = piece.segDuration
        if type(length) = "roString" or type(length) = "String" then length = val(length)
        come.length = length
        if length <> invalid and piece.segStart <> invalid then view.reach = piece.segStart + length
    end if
end sub

sub followInsight()
    view = m.insight
    now = view.clock.totalMilliseconds()
    if onScreen().plan.method <> "DirectPlay" and (view.asked = invalid or now - view.asked >= m.look.durations.infoRefresh)
        view.asked = now
        ask("conversion", "/Sessions?deviceId=" + m.boot.device.encodeUriComponent(), invalid, m.turn)
    end if
    view.looks.push({at:now, incoming:incomingRate(view.pieces, m.look.durations.incomingSpan, now), buffer:bufferedAhead(view.reach, onScreen().position), behind:behindLive()})
    while now - view.looks[0].at > m.look.durations.liveStatsWindow
        view.looks.shift()
    end while
    drawInsight()
end sub

sub conversionReply(ok as boolean, data as dynamic)
    if m.insight = invalid then return
    if ok then m.insight.conversion = conversionOf(data)
    drawInsight()
end sub

' Only what has changed is made anew.
sub drawInsight()
    view = m.insight
    needed = neededRate(view.pieces)
    if needed <> invalid then view.needed = needed
    facts = playbackFacts(onScreen().plan, view.conversion, m.words, m.wishes.subtitles.languages, view.needed)
    graphs = []
    for each graph in [{key:"incoming", name:m.words.info_incoming}, {key:"behind", name:m.words.info_behind_live}, {key:"buffer", name:m.words.info_buffer}]
        for each look in view.looks
            if look[graph.key] <> invalid
                graphs.push(graph)
                exit for
            end if
        end for
    end for
    key = graphs.count().toStr() + formatJson(facts)
    if key <> view.key
        view.key = key
        buildInsight(facts, graphs)
    end if
    for each graph in view.graphs
        paintGraph(graph)
    end for
end sub

sub buildInsight(facts as object, graphs as object)
    s = m.s
    view = m.insight
    if view.root <> invalid then m.page.removeChild(view.root)
    view.root = place(m.page, "Group", s.infoEdge, s.infoEdge)
    m.page.insertChild(view.root, 1)
    inner = view.root.createChild("Group")
    line = m.t.small.fontSize * m.t.small.height
    beside = s.infoWidth - 2 * s.infoInset - s.infoLabel
    y = s.infoTop
    for each fact in facts
        label(inner, fact.name, s.infoInset, y, s.infoLabel, m.t.small)
        ' Two spaces would be one after the lines are broken.
        for each text in storyLines(fact.text.replace("  ·  ", " " + chr(160) + "·" + chr(160) + " "), beside, 4, m.t.small)
            node = label(inner, text, s.infoInset + s.infoLabel, y, beside + s.gap, m.t.small)
            node.color = m.c.text
            y += line
        end for
        y += s.infoGap
    end for
    view.graphs = []
    for each graph in graphs
        y += s.graphGap
        label(inner, graph.name, s.infoInset, y + (s.graphHeight - line) / 2, s.infoLabel, m.t.small)
        graph.number = label(inner, "", s.infoInset + s.infoLabel, y + (s.graphHeight - m.t.heading.fontSize * m.t.heading.height) / 2, s.graphNumber, m.t.heading)
        x = s.infoInset + s.infoLabel + s.graphNumber
        graph.x = x
        graph.y = y
        graph.width = s.infoWidth - s.infoInset - x
        floor = panel(inner, x, y + s.graphHeight - 1, graph.width, 1)
        floor.color = m.c.textMuted
        floor.opacity = .35
        graph.areas = []
        graph.lines = []
        for i = 1 to 30
            area = panel(inner, x, y, 1, 1)
            area.color = m.c.accent
            area.opacity = .3
            graph.areas.push(area)
            stroke = panel(inner, x, y, 1, 2)
            stroke.color = m.c.accent
            graph.lines.push(stroke)
        end for
        view.graphs.push(graph)
        y += s.graphHeight
    end for
    if graphs.count() = 0 then y -= s.infoGap
    back = raisedBox(view.root, 0, 0, s.infoWidth, y + s.infoTop, "scrim")
    view.root.insertChild(back, 0)
end sub

' The last minute, the newest at the right edge. Two seconds share a column.
sub paintGraph(graph as object)
    view = m.insight
    now = view.looks.peek()
    text = "–"
    value = now[graph.key]
    if value <> invalid
        if graph.key = "incoming" then text = oneDecimal(value / 1000000) + " Mbps" else text = waitText(value)
    end if
    if graph.number.text <> text then graph.number.text = text
    columns = []
    highest = 0#
    for i = 0 to 29
        columns.push(invalid)
    end for
    for each look in view.looks
        value = look[graph.key]
        if value = invalid then continue for
        if graph.key = "incoming" then value /= 1000000
        i = 29 - int((now.at - look.at) / m.look.durations.liveStatsWindow * 30)
        if i >= 0 then columns[i] = value
        if value > highest then highest = value
    end for
    top = graphTop(highest, view.tops[graph.key])
    view.tops[graph.key] = top
    width = graph.width / 30
    room = m.s.graphHeight - 3
    for i = 0 to 29
        area = graph.areas[i]
        stroke = graph.lines[i]
        area.visible = columns[i] <> invalid
        stroke.visible = area.visible
        if not area.visible then continue for
        height = columns[i] / top * room
        left_ = int((graph.x + i * width) * m.scale + .5)
        across = int((graph.x + (i + 1) * width) * m.scale + .5) - left_
        upper = int((graph.y + 2 + room - height) * m.scale + .5)
        stroke.translation = [left_, upper - int(2 * m.scale + .5)]
        stroke.width = across
        area.translation = [left_, upper]
        area.width = across
        area.height = int((graph.y + m.s.graphHeight - 1) * m.scale + .5) - upper
    end for
end sub
