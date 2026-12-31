' Settings in groups on a surface, as OptionList on cards in the client. Rows are as high as their words need, and what
' is above them goes up with them.
function newCards(parent as object, x as float, y as float, width as float) as object
    window = place(parent,"Group",x,y)
    window.clippingRect = [0,0,width*m.scale,(m.s.canvas.h-y)*m.scale]
    return {cards:true,window:window,sheet:place(window,"Group",0,0),width:width,room:m.s.canvas.h-y-m.s.cardsFoot,head:0,extent:0,slots:[],lights:{},index:-1,rows:[],lit:false}
end function

sub fillCards(list as object, rows as object)
    s = m.s
    list.rows = rows
    side = s.cardSide+s.optionInset
    y = list.head
    plans = []
    titles = []
    top = y
    for i = 0 to rows.count()-1
        row = rows[i]
        plan = rowPlan(row,list.width)
        if row.begins <> invalid
            if i > 0 and row.begins = "" then y += s.cardSpace
            if i > 0 and row.begins <> "" then y += s.cardTitle
            if row.begins <> ""
                titles.push({name:row.begins,y:y})
                y += m.t.small.height*m.t.small.fontSize+s.cardUnder
            end if
            top = y
            y += s.cardSide/2
        else
            plan.line = y
            y += 1
        end if
        plan.y = y
        y += plan.height
        if i = rows.count()-1 or rows[lesser(i+1,rows.count()-1)].begins <> invalid
            y += s.cardSide/2
            raisedBox(list.sheet,0,top,list.width,y-top,"surface",s.radius+s.cardSide)
        end if
        plans.push(plan)
    end for
    list.extent = y
    for each title in titles
        label(list.sheet,title.name,side,title.y,list.width-2*side,m.t.small)
    end for
    list.light = place(list.sheet,"Group",0,0)
    for i = 0 to rows.count()-1
        plan = plans[i]
        if plan.line <> invalid then panel(list.sheet,side,plan.line,list.width-2*side,1).color = m.c.surfaceRaised
        slot = {root:place(list.sheet,"Group",s.cardSide,plan.y),names:[],below:[],y:plan.y,height:plan.height}
        line = m.t.label.height*m.t.label.fontSize
        small = m.t.small.height*m.t.small.fontSize
        down = (plan.height-plan.names.count()*line-plan.below.count()*small)/2
        for each part in plan.names
            slot.names.push(label(slot.root,part,s.optionInset,down,plan.room+s.gap,m.t.label))
            down += line
        end for
        for each part in plan.below
            slot.below.push(label(slot.root,part,s.optionInset,down,plan.room+s.gap,m.t.small))
            down += small
        end for
        list.slots.push(slot)
        paintRow(list,i,false)
    end for
end sub

' What of a row goes where. What is chosen stands at its end if the name keeps its line, and below the name otherwise.
function rowPlan(row as object, width as float) as object
    s = m.s
    room = width-2*(s.cardSide+s.optionInset)
    if row.isOn <> invalid then room -= s.optionGap+s.flag.w
    if row.leadsOn = true then room -= s.optionGap+s.optionArrow
    plan = {below:[]}
    parts = []
    if row.chosen <> invalid
        wide = textWidth(row.chosen,m.t.small)
        if textWidth(row.name,m.t.label)+s.optionGap+wide <= room
            room -= s.optionGap+wide
        else
            parts.push(row.chosen)
            row.chosenBelow = true
        end if
    end if
    if row.detail <> invalid then parts.push(row.detail)
    plan.names = storyLines(row.name,room,3,m.t.label)
    if parts.count() > 0 then plan.below = storyLines(parts.join(" "+chr(160)+"·"+chr(160)+" "),room,4,m.t.small)
    plan.room = room
    plan.height = plan.names.count()*m.t.label.height*m.t.label.fontSize+plan.below.count()*m.t.small.height*m.t.small.fontSize+2*s.optionAir+s.smallGap
    if plan.height < s.cardRow then plan.height = s.cardRow
    return plan
end function

sub paintRow(list as object, index as integer, lit as boolean)
    slot = list.slots[index]
    ink = m.c.text
    if lit then ink = m.c.onFocus
    quiet = m.c.textMuted
    if lit then quiet = m.c.surfaceRaised
    for each part in slot.names
        part.color = ink
    end for
    for each part in slot.below
        part.color = quiet
    end for
    paintEnd(slot,list.rows[index],list.width-2*m.s.cardSide,slot.height,lit)
end sub

' The end of a row: what is chosen, a switch, or an arrow where something opens. Says how much room it takes.
function paintEnd(slot as object, row as object, width as float, height as float, lit as boolean) as float
    s = m.s
    quiet = m.c.textMuted
    if lit then quiet = m.c.surfaceRaised
    edge = width-s.optionInset
    if slot.flag <> invalid then slot.flag.visible = row.isOn <> invalid
    if row.isOn <> invalid
        edge -= s.flag.w
        if slot.flag = invalid then slot.flag = picture(slot.root,edge,(height-s.flag.h)/2,s.flag.w,s.flag.h)
        name = "off"
        if row.isOn then name = "on"
        if lit then name += "-lit"
        slot.flag.uri = "pkg:/images/flag-"+name+"-"+m.density+".png"
        edge -= s.optionGap
    end if
    if slot.arrow <> invalid then slot.arrow.visible = row.leadsOn = true
    if row.leadsOn = true
        edge -= s.optionArrow
        if slot.arrow = invalid then slot.arrow = label(slot.root,chr(m.icons.chevron),edge,(height-s.optionArrow)/2,s.optionArrow,m.t.arrow)
        slot.arrow.color = quiet
        edge -= s.optionGap
    end if
    beside = row.chosen <> invalid and row.chosenBelow <> true
    if slot.chosen <> invalid then slot.chosen.visible = beside
    if beside
        if slot.chosen = invalid
            slot.chosen = label(slot.root,"",s.optionInset,(height-m.t.small.height*m.t.small.fontSize)/2,edge-s.optionInset,m.t.small)
            slot.chosen.horizAlign = "right"
        end if
        write(slot.chosen,row.chosen)
        slot.chosen.width = (edge-s.optionInset)*m.scale
        slot.chosen.color = quiet
        edge -= textWidth(row.chosen,m.t.small)+s.optionGap
    end if
    return width-s.optionInset-edge
end function

' With less than nothing for the index nobody is on these.
sub paintCards(list as object, index as integer)
    s = m.s
    list.lit = index >= 0
    if list.lit then m.lit = list
    lit = index
    if m.menu <> invalid then lit = -1
    if list.shown <> invalid and list.shown <> lit and list.shown < list.slots.count() and list.shown >= 0 then paintRow(list,list.shown,false)
    list.shown = lit
    list.index = index
    list.light.visible = lit >= 0 and lit < list.slots.count()
    if list.slots.count() = 0 then return
    if list.light.visible
        slot = list.slots[lit]
        paintRow(list,lit,true)
        high = int(slot.height*10).toStr()
        for each key in list.lights
            list.lights[key].visible = key = high
        end for
        if list.lights[high] = invalid then list.lights[high] = raisedBox(list.light,s.cardSide,s.smallGap/2,list.width-2*s.cardSide,slot.height-s.smallGap,"focus")
        list.light.translation = [0,slot.y*m.scale]
    end if
    if index < 0 then return
    slot = list.slots[lesser(index,list.slots.count()-1)]
    ' The row stays near the middle. On the first one, what is above it is in sight if it can be.
    offset = slot.y+slot.height/2-list.room/2
    if index = 0 then offset = slot.y+slot.height-list.room
    if offset > list.extent-list.room then offset = list.extent-list.room
    if offset < 0 then offset = 0
    list.sheet.translation = [0,-int(offset*m.scale+.5)]
end sub
