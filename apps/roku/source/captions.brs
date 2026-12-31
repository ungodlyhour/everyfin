' Timed texts from the server, made ready beside the picture: packages/core/lib/src/playback/subtitles.dart. A film has more than a
' thousand of them. So what is asked about them again and again has a plain list each, by the order in which they come up. "reach"
' says when the last of all up to there is gone.
function timedTexts(answer as dynamic) as dynamic
    if not isMap(answer) then return invalid
    lines = []
    ordered = true
    latest = 0#
    placed = CreateObject("roRegex", "\{[^}]*\\(?:an[789]|a[567](?!\d)|pos|move)", "")
    for each event in itemsOf(answer.trackEvents)
        if not isMap(event) or not usableText(event.text) then continue for
        line = {from:secondsOf(event.startPositionTicks), until:secondsOf(event.endPositionTicks), text:event.text, top:false}
        if instr(1, line.text, "{") > 0 then line.top = placed.isMatch(line.text)
        if line.from < latest then ordered = false
        latest = line.from
        lines.push(line)
    end for
    if not ordered then lines.sortBy("from")
    cues = {from:[], until:[], text:[], top:[], reach:[]}
    reach = 0#
    for i = 0 to lines.count() - 1
        line = lines[i]
        cutTail(lines, i)
        if line.until > reach then reach = line.until
        cues.from.push(line.from)
        cues.until.push(line.until)
        cues.text.push(line.text)
        cues.top.push(line.top)
        cues.reach.push(reach)
    end for
    return cues
end function

function secondsOf(ticks as dynamic) as double
    if getInterface(ticks, "ifInt") = invalid and getInterface(ticks, "ifLongInt") = invalid and getInterface(ticks, "ifDouble") = invalid and getInterface(ticks, "ifFloat") = invalid then return 0
    return ticks / 10000000#
end function

' A line that is still there for a moment when the next one comes would jump up and be gone. People who talk at the same time
' overlap for longer.
sub cutTail(lines as object, index as integer)
    line = lines[index]
    for i = index + 1 to lines.count() - 1
        after = lines[i]
        if after.from >= line.until then return
        tail = line.until - after.from
        if tail < 1 and tail < after.from - line.from and after.until > line.until and after.top = line.top
            line.until = after.from
            return
        end if
    end for
end sub
