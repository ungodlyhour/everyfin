' The keys that a number is typed with, below what shows its digits: DigitInput in the client.
function newPad(top as float) as object
    s = m.s
    pad = {keys:[], cursor:0, digits:""}
    part = (s.pinWidth - s.keyGap) / 3
    width = (s.pinWidth + s.keyGap) / 3 - s.keyGap
    x = (s.canvas.w - s.pinWidth) / 2
    for i = 0 to 10
        shape = "digit"
        wide = width
        along_ = (i mod 3) * (width + s.keyGap)
        value = mid("1234567890",i+1,1)
        if i = 9
            shape = "digitZero"
            wide = part
        else if i = 10
            shape = "digitErase"
            wide = 2 * part
            along_ = part + s.keyGap
            value = m.words.delete
        end if
        pad.keys.push(newCap(m.page,x + along_,top + int(i / 3) * (s.keyHeight + s.keyGap),wide,shape,value))
    end for
    paintPad(pad)
    return pad
end function

function padHigh() as float
    return 4 * m.s.keyHeight + 3 * m.s.keyGap
end function

sub paintPad(pad as object, hasKeys = true as boolean)
    for i = 0 to pad.keys.count() - 1
        tone = "surfaceRaised"
        if hasKeys and i = pad.cursor then tone = "focus"
        paintCap(pad.keys[i],tone)
    end for
end sub

' A key of a keyboard on the screen.
function newCap(parent as object, x as float, y as float, width as float, shape as string, text = "" as string) as object
    s = m.s
    cap = {cap:picture(parent,x,y,width,s.keyHeight), shape:shape}
    cap.text = label(cap.cap,text,0,(s.keyHeight - m.t.key.fontSize * m.t.key.height) / 2,width,m.t.key)
    cap.text.horizAlign = "center"
    return cap
end function

sub paintCap(cap as object, tone as string)
    if cap.tone = tone then return
    cap.tone = tone
    cap.cap.uri = "pkg:/images/" + cap.shape + "-" + tone + "-" + m.density + ".png"
    cap.text.color = m.c.onFocus
    if tone = "surfaceRaised" then cap.text.color = m.c.text
end sub
