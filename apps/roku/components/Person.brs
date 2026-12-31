' Somebody from the cast or crew, and everything they are in. As PersonScreen in the client.
sub preparePerson()
    parts = workParts(m.item,m.user,m.words)
    m.details = {section:0,action:0,rows:[],parts:parts,remaining:parts.count()}
    for i = 0 to parts.count() - 1
        ask("work",parts[i].path,invalid,i)
    end for
    showTitle()
end sub

' The rows come all at once.
sub workReply(reply as object, ok as boolean)
    page = m.details
    if page = invalid or page.parts = invalid then return
    page.remaining--
    if ok then page.parts[reply.index].row = workRow(page.parts[reply.index],reply.data,m.item,m.words) else page.status = reply.status
    if page.remaining > 0 then return
    for each part in page.parts
        if part.row <> invalid
            page.rows.push(part.row)
            if page.wall = invalid
                for each card in part.row.items
                    if page.wall = invalid and backdropOf(card) <> "" then page.wall = card
                end for
            end if
        end if
    end for
    page.parts = invalid
    if m.pageName = "title" then showTitle()
end sub

sub drawPerson()
    s = m.s
    page = m.details
    if page.wall <> invalid then titleWall()
    stack = place(m.page,"Group",0,0)
    stack.id = "details"
    content = place(stack,"Group",0,0)
    m.detailsView = {stack:stack,content:content,scroll:motion(stack.id),shelves:[],actionsTop:s.headingHeight,head:s.headingHeight + s.actionHeight + s.sectionGap,peek:s.peek}
    drawLife(content)
    drawActions()
    if page.parts <> invalid
        drawFins(content,s.gutter,m.detailsView.head,"statusFins")
    else if page.rows.count() = 0 and page.status <> invalid
        page.said = sayFailure(content,{x:s.gutter,y:m.detailsView.head,w:s.canvas.w-2*s.gutter,h:s.canvas.h-m.detailsView.head},page.status)
        lightWork()
    else if page.rows.count() = 0
        empty = label(content,m.words.person_empty,s.gutter,m.detailsView.head,s.titleWidth,m.t.heading)
        empty.color = m.c.textMuted
    end if
    layoutTitle()
    titleFace(content)
end sub

sub lightWork()
    index = -1
    if m.details.section = 1 then index = m.details.said.index
    paintButtons(m.details.said.buttons,index)
end sub

' The buttons that stand where everything somebody is in did not come.
function workKey(key as string) as boolean
    page = m.details
    if page.said = invalid or (page.section < 1 and (page.section < 0 or key <> "down")) then return false
    if page.section = 1 and key <> "up"
        chosen = saidKey(page.said,key)
        if chosen = "report" then askForReport()
        if chosen = "again" then preparePerson()
        return true
    end if
    page.section = 1-page.section
    lightWork()
    layoutTitle()
    return true
end function

sub drawLife(content as object)
    s = m.s
    view = m.detailsView
    bottom = s.headingHeight - s.personBottom
    portrait(content,s.gutter,bottom - s.poster.h)
    x = s.gutter + s.poster.w + s.personGap
    width = s.personWords - 2 * s.storyInset
    y = bottom - s.personRoom
    names = storyLines(m.item.name,width,2,m.t.display)
    advance = m.t.display.fontSize * m.t.display.height
    for i = 0 to names.count() - 1
        label(content,names[i],x,y - (names.count() - i) * advance - s.smallGap,width,m.t.display)
    end for
    view.life = lifeLines(m.item,CreateObject("roDateTime").toISOString(),m.words)
    y += s.personLife
    for each line in view.life
        label(content,line,x,y,width,m.t.life)
        y += m.t.life.fontSize * m.t.life.height
    end for
    y += s.personStory
    limit = 4
    if view.life.count() > 2 then limit = 3
    lines = storyLines(m.item.overview,width,limit)
    view.hasStory = lines.count() > 0
    view.highlight = raisedBox(content,x - s.storyInset,y,s.personWords,lines.count() * s.summaryLeading + 2 * s.storySpace)
    view.highlight.visible = false
    y += s.storySpace
    for each line in lines
        label(content,line,x,y,width + s.gap,m.t.body)
        y += s.summaryLeading
    end for
end sub

sub portrait(parent as object, x as float, y as float)
    s = m.s
    size = s.poster
    frame = cutOut(parent,x,y,size.w,size.h,"poster")
    ground = panel(frame,0,0,size.w,size.h)
    ground.color = m.c.surfaceRaised
    symbol = label(ground,chr(m.icons.person),0,(size.h - m.t.missing.fontSize) / 2,size.w,m.t.missing)
    symbol.horizAlign = "center"
    loadPicture(picture(frame,0,0,size.w,size.h),pictureOf(m.item))
end sub

function personActions() as object
    actions = [{key:"favorite",icon:likedChoice(m.item,m.words).icon,label:m.words.favorite}]
    if m.details.rows.count() > 0 then actions.push({key:"shuffle",icon:"shuffle",label:m.words.shuffle})
    actions.push({key:"more",icon:"more",label:m.words.more})
    return actions
end function

' Plays everything of a person, a genre, a studio or a tag, on whatever page somebody is.
sub playSubject(card as object, mixed as boolean, heard = false as boolean)
    m.subject = {card:card,mixed:mixed,heard:heard,turn:m.turn}
    ask("subject",subjectPath(subjectQuery(card),m.user,mixed,heard))
end sub

sub subjectReply(reply as object, ok as boolean)
    subject = m.subject
    if subject = invalid or reply.turn <> subject.turn or reply.turn <> m.turn then return
    m.subject = invalid
    if not ok
        notify(failureWords(reply.status,m.words))
        return
    end if
    if subject.heard
        songs = musicCards(reply.data,true)
        if songs.count() = 0 then notify(m.words.nothing_to_play) else startQueue(songs,0,true)
        return
    end if
    cards = insideCards(itemsOf(reply.data),false)
    if cards.count() = 0
        playSubject(subject.card,subject.mixed,true)
    else
        startFilm(true,cards.shift(),cards)
    end if
end sub
