' The fins of the logo, one lit after the other, for as long as something loads, as Spinner in the client. They come only after
' a moment, as most things are there by then. The size is a name.
sub drawFins(parent as object, x as float, y as float, size as string)
    endFins()
    m.fins = newFins(parent,x,y,size,"colours")
end sub

' Those of the page of a song are its own, because another page is below it.
function newFins(parent as object, x as float, y as float, size as string, tones as string) as object
    root = place(parent,"Group",x,y)
    root.visible = false
    animation = root.createChild("Animation")
    animation.duration = m.look.durations.finsRound / 1000
    animation.repeat = true
    animation.easeFunction = "linear"
    for i = 0 to 2
        fin = picture(root,0,0,m.s[size],m.s[size],size + i.toStr() + "-" + m.density)
        fin.id = "fin" + i.toStr()
        light = animation.createChild("ColorFieldInterpolator")
        light.key = m.look.fins.moments
        light.keyValue = m.look.fins[tones][i]
        light.fieldToInterp = fin.id + ".blendColor"
    end for
    delay = root.createChild("Timer")
    delay.duration = m.look.durations.finsDelay / 1000
    delay.observeField("fire","lightFins")
    delay.control = "start"
    return {parent:parent, root:root, animation:animation, tones:tones}
end function

sub lightFins()
    if m.fins <> invalid then turnFins(m.fins)
    if m.menu <> invalid and m.menu.fins <> invalid then turnFins(m.menu.fins)
    v = m.nowPlaying
    if v = invalid or v.fins = invalid then return
    turnFins(v.fins)
    v.buttons[4].icon.visible = false
end sub

sub turnFins(those as object)
    those.root.visible = true
    those.animation.control = "start"
end sub

sub endFins()
    if m.fins = invalid then return
    stopFins(m.fins)
    m.fins = invalid
end sub

sub stopFins(those as object)
    those.animation.control = "stop"
    those.parent.removeChild(those.root)
end sub

sub waiting()
    ' What is asked for again by itself leaves the page as it is.
    if m.quietly = true then return
    newPage("loading")
    finsBelow(0)
end sub

' Nothing is pressed twice until there is an answer: holdWhile in the client. With words it can take long.
sub holdPage(text as string)
    closeMenu()
    s = m.s
    root = panel(m.page,0,0,s.canvas.w,s.canvas.h)
    root.color = m.c.clear
    if text <> "" then root.color = m.c.scrim
    lines = storyLines(text,s.canvas.w - 2 * s.gutter,3,m.t.heading)
    height = s.fins
    if text <> "" then height += s.holdGap + lines.count() * m.t.heading.fontSize * m.t.heading.height
    y = (s.canvas.h - height) / 2
    centredLines(root,lines,y + s.fins + s.holdGap,m.t.heading)
    drawFins(root,(s.canvas.w - s.fins) / 2,y,"fins")
    m.menu = {root:root}
    paintLit()
end sub

sub endHold()
    endFins()
    closeMenu()
end sub

' In the middle of the page, below this height.
sub finsBelow(top as float)
    drawFins(m.page,(m.s.canvas.w - m.s.fins) / 2,top + (m.s.canvas.h - top - m.s.fins) / 2,"fins")
end sub
