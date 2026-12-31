' The fins of the logo, one lit after the other, for as long as something loads, as Spinner in the client. They come only after
' a moment, as most things are there by then. The size is a name.
sub drawFins(parent as object, x as float, y as float, size as string)
    endFins()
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
        light.keyValue = m.look.fins.colours[i]
        light.fieldToInterp = fin.id + ".blendColor"
    end for
    delay = root.createChild("Timer")
    delay.duration = m.look.durations.finsDelay / 1000
    delay.observeField("fire","lightFins")
    delay.control = "start"
    m.fins = {parent:parent, root:root, animation:animation}
end sub

sub lightFins()
    if m.fins = invalid then return
    m.fins.root.visible = true
    m.fins.animation.control = "start"
end sub

sub endFins()
    if m.fins = invalid then return
    m.fins.animation.control = "stop"
    m.fins.parent.removeChild(m.fins.root)
    m.fins = invalid
end sub

' In the middle of the page, below this height.
sub finsBelow(top as float)
    drawFins(m.page,(m.s.canvas.w - m.s.fins) / 2,top + (m.s.canvas.h - top - m.s.fins) / 2,"fins")
end sub
