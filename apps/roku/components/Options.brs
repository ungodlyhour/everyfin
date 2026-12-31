' Choices under each other with one highlight, as OptionList in the client.
function newOptions(parent as object, x as float, y as float, shape as string, width as float, extent as float) as object
    root = place(parent,"Group",x,y)
    edges = picture(root,0,m.s.overlap,width,extent-m.s.smallGap,shape+"-"+m.density)
    return {root:root,edges:edges,width:width,extent:extent,room:int((m.s.canvas.h-y)/extent),slots:[]}
end function

sub paintOptions(list as object, rows as object, index as integer, selected = -1 as integer)
    s = m.s
    lit = index
    if list.above <> true
        list.rows = rows
        list.index = index
        list.lit = index >= 0
        if list.lit then m.lit = list
        if m.menu <> invalid then lit = -1
    end if
    while list.slots.count() < rows.count() and list.slots.count() < list.room
        root = place(list.root,"Group",0,list.slots.count()*list.extent)
        slot = {root:root}
        slot.glyph = label(root,"",s.optionInset,(list.extent-s.optionIcon)/2,s.optionIcon,m.t.optionIcon)
        slot.lines = place(root,"Group",0,0)
        slot.name = label(slot.lines,"",0,0,list.width,m.t.label)
        slot.detail = label(slot.lines,"",0,m.t.label.height*m.t.label.fontSize,list.width,m.t.small)
        slot.tick = label(root,chr(m.icons.check),list.width-s.optionInset-s.optionIcon,(list.extent-s.optionIcon)/2,s.optionIcon,m.t.optionIcon)
        list.slots.push(slot)
    end while
    visible = list.slots.count()
    if visible > rows.count() then visible = rows.count()
    first = firstOption(index,rows.count(),visible)
    wide = s.optionIcon
    for each row in rows
        if row.face <> invalid then wide = s.listFace
    end for
    list.edges.visible = lit >= 0 and visible > 0
    list.edges.translation = [0,((index-first)*list.extent+s.overlap)*m.scale]
    for i = 0 to list.slots.count()-1
        slot = list.slots[i]
        slot.root.visible = i < visible
        if i >= visible then continue for
        row = rows[first+i]
        leftEdge = s.optionInset
        slot.glyph.text = ""
        if list.picture <> invalid
            size = s[list.picture]
            leftEdge += size.w+list.beside
            if slot.picture <> invalid and slot.path <> row.picture then slot.root.removeChild(slot.picture)
            if slot.path <> row.picture or slot.picture = invalid
                slot.path = row.picture
                slot.picture = framedPicture(slot.root,s.optionInset,(list.extent-list.apart-size.h)/2,list.picture,row.picture)
            end if
            slot.picture.visible = row.playing <> true
            if slot.sign = invalid
                slot.sign = label(slot.root,chr(m.icons.playing),s.optionInset,(list.extent-m.t.playing.fontSize)/2,size.w,m.t.playing)
                slot.sign.horizAlign = "center"
            end if
            slot.sign.visible = row.playing = true
        else if row.icon <> invalid
            slot.glyph.text = chr(m.icons[row.icon])
            slot.glyph.translation = [(leftEdge+(wide-s.optionIcon)/2)*m.scale,slot.glyph.translation[1]]
            leftEdge += wide+s.optionGap
        else if row.face <> invalid
            leftEdge += wide+s.optionGap
        end if
        if row.face <> invalid or slot.face <> invalid then paintListed(slot,row.face,(list.extent-s.listFace)/2)
        slot.tick.visible = first+i = selected or row.ticked = true
        width = list.width-leftEdge-s.optionInset
        if slot.tick.visible then width -= s.optionIcon+s.optionGap
        if row.chosen <> invalid or row.isOn <> invalid or row.leadsOn = true or slot.ended = true
            slot.ended = true
            width -= paintEnd(slot,row,list.width,list.extent-s.smallGap,first+i = lit)
        end if
        height = m.t.label.height*m.t.label.fontSize
        write(slot.name, row.name)
        slot.name.width = width*m.scale
        write(slot.detail, "")
        if row.detail <> invalid
            write(slot.detail, row.detail)
            slot.detail.width = width*m.scale
            height += m.t.small.height*m.t.small.fontSize
        end if
        slot.lines.translation = [leftEdge*m.scale,(list.extent-height)*m.scale/2]
        slot.name.color = m.c.text
        if row.playing = true then slot.name.color = m.c.accent
        slot.detail.color = m.c.textMuted
        slot.tick.color = m.c.accent
        if first+i = lit
            slot.name.color = m.c.onFocus
            slot.detail.color = m.c.surface
            slot.tick.color = m.c.onFocus
        end if
        slot.glyph.color = slot.name.color
        if slot.sign <> invalid then slot.sign.color = slot.name.color
    end for
end sub

' The face of somebody in place of an icon.
sub paintListed(slot as object, person as dynamic, y as float)
    who = ""
    if person <> invalid then who = markOf(person)
    if slot.who = who then return
    slot.who = who
    if slot.face <> invalid then slot.root.removeChild(slot.face)
    slot.face = invalid
    if person = invalid then return
    s = m.s
    slot.face = cutOut(slot.root,s.optionInset,y,s.listFace,s.listFace,"listFace")
    showInitial(drawInitial(slot.face,0,0,s.listFace),person.serverId,person.userId,person.name)
    if person.face <> invalid then loadFace(picture(slot.face,0,0,s.listFace,s.listFace),person)
end sub

sub focusAction(action as object, active as boolean)
    action.lit = active
    if active then m.lit = action
    if m.menu <> invalid or m.timing <> invalid then active = false
    ink = m.c.text
    tone = "surfaceRaised"
    if active
        ink = m.c.onFocus
        tone = "focus"
    end if
    if action.quiet
        action.middle.visible = active
        action.first.visible = active
        action.last.visible = active
        if not active then ink = m.c.textMuted
    end if
    paintCapsule(action, tone)
    if action.caption <> invalid then action.caption.color = ink
    if action.glyph <> invalid then action.glyph.color = ink
end sub

' While a panel is open, nothing on the page behind it is lit.
sub paintLit()
    lit = m.lit
    if lit = invalid then return
    if lit.lit <> true then return
    if lit.names = true
        paintNames()
        return
    else if lit.cards = true
        paintCards(lit,lit.index)
        return
    end if
    if lit.area <> invalid
        lit.edges.visible = m.menu = invalid
        if lit.songs <> invalid then inkSongs(lit)
    else if lit.slots = invalid
        focusAction(lit,true)
    else
        paintOptions(lit,lit.rows,lit.index)
    end if
end sub

' A few words at the top right for a moment, over whatever is there.
sub notify(words as string)
    s = m.s
    endNotice()
    width = textWidth(words,m.t.label)+2*s.actionInset
    height = m.t.label.fontSize*m.t.label.height+2*s.noticeInset
    root = place(m.top,"Group",0,0)
    picture(root,s.canvas.w-s.gutter-width,s.noticeTop,s.radius,height,"notice-left-"+m.density)
    middle = panel(root,s.canvas.w-s.gutter-width+s.radius,s.noticeTop,width-2*s.radius,height)
    middle.color = m.c.surfaceRaised
    picture(root,s.canvas.w-s.gutter-s.radius,s.noticeTop,s.radius,height,"notice-right-"+m.density)
    label(root,words,s.canvas.w-s.gutter-width+s.actionInset,s.noticeTop+s.noticeInset,width-s.actionInset,m.t.label)
    m.notice = root
    keepRestInFront()
    ending = root.createChild("Timer")
    ending.duration = m.look.durations.noticeDuration/1000
    ending.observeField("fire","endNotice")
    ending.control = "start"
end sub

sub endNotice()
    if m.notice = invalid then return
    m.top.removeChild(m.notice)
    m.notice = invalid
end sub
