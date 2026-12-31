' Nothing is noted of what this person watches here until they switch it off, another one watches or the app starts again.
' unnoted.dart in the client.
function mayUnnote() as boolean
    return mayGoUnnoted(m.policy, m.features)
end function

function unnotedChoices() as object
    if not mayUnnote() then return []
    return [{pick:"unnoted", name:m.words.unnoted, icon:"visibilityOff", detail:unnotedState()}]
end function

function unnotedState() as string
    if m.unnoted then return m.words.on
    return m.words.off
end function

sub switchUnnoted()
    setUnnoted(not m.unnoted)
    if m.unnoted
        notify(m.words.unnoted_on, m.words.unnoted, "visibilityOff")
    else
        notify(m.words.unnoted_off, "", "visibility")
    end if
end sub

' It counts for all of what is on now, also when that opens once more just then. What is over stays as it is.
sub setUnnoted(wanted as boolean)
    if wanted = m.unnoted then return
    m.unnoted = wanted
    for each sign in m.signs
        sign.visible = wanted
    end for
    placeSign()
    if m.debug <> invalid and m.debug.share <> invalid then m.debug.share.before = invalid
    if stationOn()
        noteStation()
    else if m.video <> invalid
        if wanted and m.told = true
            m.told = false
            takeBack(filmWay(), m.playItem.id, m.marks, m.plan)
            putMarksBack(m.playItem, m.marks)
            syncCard(m.playItem, false)
            for each page in pagesBehind()
                takeSeriesBack(page, m.playItem)
            end for
        else if not wanted and m.playing = true
            reportProgress("")
        end if
    else if m.song <> invalid
        if wanted and m.song.told = true
            m.song.told = false
            takeBack(songWay(), m.song.item.id, m.song.marks, m.song.plan)
            putMarksBack(m.song.item, m.song.marks)
        else if not wanted and m.song.started = true
            reportSong("")
        end if
    end if
end sub

sub takeBack(way as object, id as string, marks as dynamic, plan as object)
    going = namelessReport(way, plan, "/Progress")
    request = {kind:"takeBack", steps:takingBack(way, id, marks)}
    if going <> invalid then request.last = going.last
    m.top.request = request
end sub

' Whoever may not have it any more does not keep it.
sub checkUnnoted()
    if m.unnoted and not mayUnnote() then setUnnoted(false)
end sub

function filmWay() as object
    return {server:m.server, user:m.user, auth:authorization(), device:m.boot.device}
end function

function songWay() as object
    return {server:m.song.server, user:m.user, auth:m.song.auth, device:m.boot.device}
end function

' Of titles, below the one that is open or the video.
function pagesBehind() as object
    pages = []
    if m.details <> invalid then pages.push(m.details)
    for each previous in m.trail
        if previous.details <> invalid then pages.push(previous.details)
    end for
    return pages
end function

' An eye with a line through it.
function unnotedSign(parent as object, x as float, y as float) as object
    sign = label(parent, chr(m.icons.visibilityOff), x, y, m.s.icon, m.t.icon)
    sign.color = m.c.textMuted
    sign.visible = m.unnoted
    m.signs.push(sign)
    return sign
end function

' The time stands at the right of what plays, with the sign before it.
sub writeClock(bar as object, text as string)
    bar.clock.text = text
    signBeside(bar.unnoted, bar.clock, m.t.label, m.s.signSpace)
end sub

' Beside a line that ends at the right and changes its length.
sub signBeside(sign as object, line as object, style as object, gap as float)
    x = (line.translation[0] + line.width) / m.scale - gap - m.s.icon
    if line.visible then x -= textWidth(line.text, style)
    sign.translation = [x * m.scale, sign.translation[1]]
end sub
