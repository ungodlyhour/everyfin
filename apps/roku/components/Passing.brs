' A name that is too long goes past once while the remote rests on it: running_text.dart in the client. The labels are named after
' their styles. Players on which pictures change without a fade have no room for it, so the name keeps its dots there.
function lightLines(labels as object, held = 0 as integer) as integer
    if not m.smooth then return 0
    words = ""
    for each style in labels
        words += labels[style].text + chr(10)
    end for
    if m.passing = invalid
        m.passing = {serial:0,lines:[],timer:m.top.createChild("Timer")}
        m.passing.timer.duration = m.look.durations.runDelay / 1000
        m.passing.timer.observeField("fire","passLines")
    end if
    if held = m.passing.serial and words = m.passing.words then return held
    stopLines()
    m.passing.serial++
    m.passing.words = words
    m.passing.labels = labels
    m.passing.timer.control = "start"
    return m.passing.serial
end function

sub dimLines(held as integer)
    if m.passing <> invalid and held = m.passing.serial then stopLines()
end sub

sub stopLines()
    if m.passing = invalid then return
    m.passing.timer.control = "stop"
    m.passing.words = invalid
    lines = m.passing.lines
    m.passing.lines = []
    for each line in lines
        line.animation.unobserveField("state")
        line.animation.control = "stop"
        endLine(line)
    end for
end sub

sub passLines()
    ' With a screen reader nothing moves.
    if m.info.isAudioGuideEnabled() then return
    for each style in m.passing.labels
        passLine(m.passing.labels[style],m.t[style])
    end for
end sub

sub passLine(shown as object, style as object)
    if not shown.visible or shown.text = "" then return
    parent = shown.getParent()
    ' Its page may be gone.
    if parent = invalid then return
    clip = parent.createChild("Group")
    whole = clip.createChild("Label")
    for each field in ["height","vertAlign","color","font","text"]
        whole[field] = shown[field]
    end for
    ' Roku may not know yet how wide it is.
    wide = whole.boundingRect().width
    if wide = 0 then wide = textWidth(shown.text,style) * m.scale
    if wide <= shown.width
        parent.removeChild(clip)
        return
    end if
    clip.translation = shown.translation
    clip.clippingRect = [0,0,shown.width,shown.height]
    whole.id = "whole" + m.passing.serial.toStr() + "-" + m.passing.lines.count().toStr()
    path = passingPath(wide - shown.width,m.look.limits.runSpeed * m.scale,m.look.durations)
    animation = clip.createChild("Animation")
    animation.duration = path.duration
    animation.easeFunction = "linear"
    slide = animation.createChild("Vector2DFieldInterpolator")
    slide.key = path.key
    slide.keyValue = path.places
    slide.fieldToInterp = whole.id + ".translation"
    shown.opacity = 0
    animation.observeField("state","linePassed")
    animation.control = "start"
    m.passing.lines.push({shown:shown,parent:parent,clip:clip,animation:animation})
end sub

sub linePassed()
    going = []
    for each line in m.passing.lines
        if line.animation.state = "stopped" then endLine(line) else going.push(line)
    end for
    m.passing.lines = going
end sub

sub endLine(line as object)
    line.shown.opacity = 1
    line.parent.removeChild(line.clip)
end sub
