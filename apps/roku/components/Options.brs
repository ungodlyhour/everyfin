' Choices under each other with one highlight, as OptionList in the client.
function newOptions(parent as object, x as float, y as float, shape as string, width as float, extent as float) as object
    root = place(parent,"Group",x,y)
    edges = picture(root,0,m.s.overlap,width,extent-m.s.smallGap,shape+"-"+m.density)
    return {root:root,edges:edges,width:width,extent:extent,room:int((m.s.canvas.h-y)/extent),slots:[],passing:0,passed:-1}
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
        endStyle = m.t.optionIcon
        endWidth = s.optionIcon
        if list.carries = true
            endStyle = m.t.heart
            endWidth = s.songHeart
        end if
        slot.tick = label(root,"",list.width-s.optionInset-endWidth,(list.extent-endStyle.fontSize)/2,endWidth,endStyle)
        slot.tick.horizAlign = "center"
        list.slots.push(slot)
    end while
    visible = list.slots.count()
    if visible > rows.count() then visible = rows.count()
    first = list.first
    if first = invalid then first = firstOption(index,rows.count(),visible)
    wide = s.optionIcon
    for each row in rows
        if row.face <> invalid then wide = s.listFace
    end for
    list.edges.visible = lit >= 0 and visible > 0
    if lit < 0 then dimLines(list.passing)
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
                sign = "movie"
                if list.sign <> invalid then sign = list.sign
                slot.picture = framedPicture(slot.root,s.optionInset,(list.extent-list.apart-size.h)/2,list.picture,row.picture,sign)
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
        slot.tick.visible = first+i = selected or row.ticked = true or row.moved = true
        slot.tick.text = chr(m.icons.check)
        if row.moved = true then slot.tick.text = chr(m.icons.move)
        width = list.width-leftEdge-s.optionInset
        if slot.tick.visible and list.carries = true
            width -= s.songHeart
        else if slot.tick.visible
            width -= s.optionIcon+s.optionGap
        end if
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
            slot.detail.color = m.c.surfaceRaised
            slot.tick.color = m.c.onFocus
        end if
        slot.glyph.color = slot.name.color
        if slot.sign <> invalid then slot.sign.color = slot.name.color
        if first+i = lit
            if list.passed <> i then list.passing = 0
            list.passed = i
            list.passing = lightLines({label:slot.name,small:slot.detail},list.passing)
        end if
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

' A few words at the top right for a moment, over whatever is there: Notice in toasts.dart.
' Why the server did not do something: attempt.dart. Whoever looks at a page meanwhile is not kept from it.
sub sayRefused(status as integer)
    notify(failureWords(status,m.words))
end sub

sub notify(text as string, title = "" as string, icon = "" as string)
    s = m.s
    endNotice()
    style = m.t.label
    if title <> "" then style = m.t.small
    beside = 0
    if icon <> "" then beside = s.optionIcon+s.noticeSpace
    width = s.noticeWidth-2*s.actionInset-beside
    lines = storyLines(text,width,5,style)
    if lines.count() = 1
        width = textWidth(text,style)
        if textWidth(title,m.t.label) > width then width = textWidth(title,m.t.label)
    end if
    advance = style.fontSize*style.height
    height = lines.count()*advance+2*s.noticeInset
    if title <> "" then height += m.t.label.fontSize*m.t.label.height
    root = place(m.top,"Group",0,0)
    x = s.canvas.w-s.gutter-width-beside-2*s.actionInset
    raisedBox(root,x,s.noticeTop,width+beside+2*s.actionInset,height)
    x += s.actionInset
    if icon <> ""
        glyph = label(root,chr(m.icons[icon]),x,s.noticeTop+(height-s.optionIcon)/2,s.optionIcon,m.t.optionIcon)
        glyph.color = m.c.accent
    end if
    y = s.noticeTop+s.noticeInset
    if title <> ""
        label(root,title,x+beside,y,width+s.actionInset,m.t.label)
        y += m.t.label.fontSize*m.t.label.height
    end if
    for each line in lines
        label(root,line,x+beside,y,width+s.actionInset,style)
        y += advance
    end for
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
    m.noticeAbout = invalid
end sub
