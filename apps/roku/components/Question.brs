' Asks something over whatever is on the page, as QuestionPanel in the client. Whoever handles the keys of that page knows the
' action.
sub askQuestion(title as string, detail as string, answers as object, action = "" as string, cell = invalid as dynamic)
    closeMenu()
    overCards = cardHere() <> invalid
    s = m.s
    width = s.questionWidth - 2 * s.questionInset
    titles = storyLines(title,width,2,m.t.title)
    details = storyLines(detail,width,14,m.t.body)
    height = 2 * s.questionTop + titles.count() * m.t.title.fontSize * m.t.title.height + s.questionActions + s.buttonHeight
    if details.count() > 0 then height += s.questionGap + details.count() * m.t.body.fontSize * m.t.body.height
    root = panel(m.page,0,0,s.canvas.w,s.canvas.h)
    root.color = m.c.scrim
    x = (s.canvas.w - s.questionWidth) / 2
    y = (s.canvas.h - height) / 2
    drawQuestionBox(root,x,y,height)
    y = centredLines(root,titles,y + s.questionTop,m.t.title)
    if details.count() > 0 then y = centredLines(root,details,y + s.questionGap,m.t.body)
    y += s.questionActions
    width = (answers.count() - 1) * s.actionSpace
    for each answer in answers
        width += textWidth(answer,m.t.label) + 2 * s.actionInset
    end for
    x = (s.canvas.w - width) / 2
    buttons = []
    for each answer in answers
        choice = actionButton(root,{label:answer},x,y)
        x += choice.width + s.actionSpace
        buttons.push(choice)
    end for
    m.menu = {root:root,action:action,cell:cell,index:0,answers:buttons,overCards:overCards}
    paintLit()
    if overCards then layoutCards()
    paintButtons(buttons, 0)
end sub

function centredLines(parent as object, lines as object, y as float, style as object) as float
    for each line in lines
        label(parent,line,0,y,m.s.canvas.w,style).horizAlign = "center"
        y += style.fontSize * style.height
    end for
    return y
end function

' Its corners keep their shape whatever the height.
sub drawQuestionBox(parent as object, x as float, y as float, height as float)
    s = m.s
    edge = int(s.questionRadius * m.scale + .5)
    top = picture(parent,x,y,s.questionWidth,s.questionRadius,"question-top-" + m.density)
    top.translation = [int(x * m.scale),int(y * m.scale)]
    middle = panel(parent,x,y,s.questionWidth,height)
    middle.translation = [top.translation[0],top.translation[1] + edge]
    middle.width = top.width
    middle.height = int(height * m.scale) - 2 * edge
    bottom = picture(parent,x,y,s.questionWidth,s.questionRadius,"question-bottom-" + m.density)
    bottom.translation = [top.translation[0],middle.translation[1] + middle.height]
end sub

' Those of a panel, where nothing on the page behind it is lit.
sub paintButtons(buttons as object, index as integer)
    for i = 0 to buttons.count() - 1
        choice = buttons[i]
        if i = index
            paintCapsule(choice,"focus")
            choice.caption.color = m.c.onFocus
        else
            paintCapsule(choice,"surfaceRaised")
            choice.caption.color = m.c.text
        end if
    end for
end sub

' Whether that was all there is to do for the key. OK is for whoever has asked.
function questionKey(key as string) as boolean
    menu = m.menu
    if menu.answers = invalid or key = "OK" then return false
    if key = "back"
        closeMenu()
        return true
    end if
    if key = "left" and menu.index > 0 then menu.index--
    if key = "right" and menu.index + 1 < menu.answers.count() then menu.index++
    paintButtons(menu.answers, menu.index)
    return true
end function
