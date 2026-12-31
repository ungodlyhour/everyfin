' Somebody's own account: their password, their picture, their other devices and leaving. profile_page.dart in the client.
' Says where this head of the page ends.
function profileHead(parent as object, x as float, y as float) as float
    s = m.s
    showInitial(drawInitial(parent,x,y,s.profileFace),m.current.serverId,m.user,m.current.name)
    if m.face <> invalid then loadPicture(picture(parent,x,y,s.profileFace,s.profileFace),"/UserImage?userId=" + m.user + "&tag=" + m.face + "&",true)
    picture(parent,x,y,s.profileFace,s.profileFace,"profileFace-" + m.density)
    x += s.profileFace + s.profileSpace
    name = m.t.title.height * m.t.title.fontSize
    down = y + (s.profileFace - name - m.t.small.height * m.t.small.fontSize) / 2
    label(parent,m.current.name,x,down,m.options.width - s.profileFace - s.profileSpace,m.t.title)
    label(parent,serverHere(),x,down + name,m.options.width - s.profileFace - s.profileSpace,m.t.small)
    return y + s.profileFace
end function

function serverHere() as string
    if usableText(m.current.serverName) then return m.current.serverName
    return m.server
end function

' Whether it was one of these.
function chosenInProfile(row as object) as boolean
    if row.key = "password"
        m.own = {}
        askOwn("current",m.words.password_none)
    else if row.key = "elsewhere"
        m.own = {isElsewhere:true}
        askOwn("current",m.words.sign_out_elsewhere_detail,m.words.sign_out_elsewhere)
    else if row.key = "passwordless"
        askQuestion(m.words.password_remove_question,m.words.password_remove_detail,[m.words.cancel,m.words.password_remove],"passwordless")
    else if row.key = "pictureless"
        askQuestion(m.words.picture_remove_question,"",[m.words.cancel,m.words.picture_remove],"pictureless")
    else if row.key = "leave"
        askQuestion(m.words.sign_out_question.replace("{name}",m.current.name),"",[m.words.sign_out,m.words.cancel],"leave")
    else if row.key = "approve"
        askOwnServer("ownApproval","/QuickConnect/Enabled")
    else if row.key = "people"
        showPeople()
        if m.current <> invalid then m.peopleBehind = {page:"settings",options:m.options}
    else
        return false
    end if
    return true
end function

' What was said to one of the questions.
sub profileAnswered(action as string, index as integer)
    if action = "passwordless" and index = 1
        askOwnServer("ownPassword","/Users/Password?userId=" + m.user,{ResetPassword:true})
    else if action = "pictureless" and index = 1
        askOwnServer("ownPicture","/UserImage?userId=" + m.user,{},{method:"DELETE"})
    else if action = "leave" and index = 0
        savePeople({remove:personIndex(m.people,m.current)})
    end if
end sub

sub askOwnServer(kind as string, path as string, body = invalid as dynamic, extra = invalid as dynamic)
    m.turn++
    waiting()
    m.asksOwn = m.turn
    ask(kind,path,body,0,extra)
end sub

' Back while the server thinks about it. What was typed goes with that.
sub leaveOwn()
    m.turn++
    m.own = invalid
    drawSettings()
end sub

' One line after the other. What was typed never stays on the page.
sub askOwn(line as string, detail = "" as string, title = "" as string)
    titles = {current:m.words.password_current, next:m.words.password_new, again:m.words.password_repeat}
    if title = "" then title = titles[line]
    m.turn++
    askFor({key:"own" + line, title:title, detail:detail, isSecret:true})
end sub

sub ownTyped(key as string, text as string)
    own = m.own
    if key = "owncurrent"
        own.current = text
        if own.isElsewhere = true then own.next = text
        ' Only the first one was wrong.
        if own.next <> invalid then sendPassword() else askOwn("next")
    else if key = "ownnext"
        if text = "" and m.administers
            askOwn("next",m.words.password_needed)
        else
            own.chosen = text
            askOwn("again")
        end if
    else if text = own.chosen
        own.next = text
        sendPassword()
    else
        askOwn("next",m.words.password_different)
    end if
end sub

' The same one once more ends every other sign-in as well.
sub sendPassword()
    askOwnServer("ownPassword","/Users/Password?userId=" + m.user,{CurrentPw:m.own.current, NewPw:m.own.next})
end sub

sub ownReply(reply as object, ok as boolean)
    if reply.kind = "ownApprove"
        approvalReply(reply,ok)
    else if reply.kind = "ownPeople"
        chooseGuest(reply,ok)
    else if reply.kind = "ownPassword" and reply.status = 403 and reply.wrong = true and m.own <> invalid
        askOwn("current",m.words.password_wrong)
    else if reply.kind = "ownApproval" and ok and reply.data = true
        approvePage()
    else
        drawSettings()
        if not ok
            tellOwn(loadWords(reply.status,m.words))
        else if reply.kind = "ownApproval"
            tellOwn(m.words.approve_off,m.words.approve_off_detail)
        else if reply.kind = "ownPicture"
            pictureGone()
        else if m.own = invalid
            tellOwn(m.words.password_removed)
        else if m.own.isElsewhere = true
            tellOwn(m.words.signed_out_elsewhere)
        else
            tellOwn(m.words.password_changed,m.words.password_changed_detail)
        end if
        m.own = invalid
    end if
end sub

sub tellOwn(title as string, detail = "" as string)
    askQuestion(title,detail,[m.words.ok])
end sub

sub pictureGone()
    m.face = invalid
    m.current.face = invalid
    cacheChoices()
    drawSettings()
end sub

' Signs in another device by the code that it shows: approve_device_screen.dart.
sub approvePage()
    if m.guest = invalid then m.guest = {id:m.user, name:m.current.name}
    newPage("approve")
    titleFace(m.page)
    s = m.s
    help = storyLines(m.words.approve_help,s.approveHelp,3,m.t.body)
    title = m.t.title.fontSize * m.t.title.height
    line = m.t.body.fontSize * m.t.body.height
    height = title + s.approveTop + help.count() * line + s.approveGap + s.digitCell.h + s.approveMessage + padHigh()
    if m.administers then height += s.approveBelow + s.buttonHeight
    y = (s.canvas.h - height) / 2
    centred(m.words.approve_device,y,m.t.title)
    y += title + s.approveTop
    for each text in help
        centred(text,y,m.t.body).color = m.c.textMuted
        y += line
    end for
    y += s.approveGap
    view = {cells:[]}
    m.approval = view
    x = (s.canvas.w - s.codeLength * (s.digitCell.w + s.digitSpace) + s.digitSpace) / 2
    for i = 1 to s.codeLength
        cell = {ground:picture(m.page,x,y,s.digitCell.w,s.digitCell.h,"code-empty-" + m.density)}
        cell.text = label(cell.ground,"",0,(s.digitCell.h - title) / 2,s.digitCell.w,m.t.title)
        cell.text.horizAlign = "center"
        view.cells.push(cell)
        x += s.digitCell.w + s.digitSpace
    end for
    y += s.digitCell.h
    view.message = centred("",y + (s.approveMessage - line) / 2,m.t.body)
    view.message.color = m.c.accent
    y += s.approveMessage
    view.pad = newPad(y)
    if m.administers then view.y = y + padHigh() + s.approveBelow
    view.onGuest = false
    paintApproval()
end sub

sub paintApproval()
    view = m.approval
    for i = 0 to view.cells.count() - 1
        digit = mid(view.pad.digits,i + 1,1)
        state = "filled"
        if digit = "" then state = "empty"
        view.cells[i].text.text = digit
        view.cells[i].ground.uri = "pkg:/images/code-" + state + "-" + m.density + ".png"
    end for
    paintPad(view.pad,not view.onGuest)
    if view.y = invalid then return
    if view.named <> m.guest.name
        if view.group <> invalid then m.page.removeChild(view.group)
        view.named = m.guest.name
        view.group = m.page.createChild("Group")
        view.button = actionButton(view.group,{icon:"person",label:m.words.approve_as.replace("{name}",m.guest.name)},0,view.y)
        view.group.translation = [int((m.s.canvas.w - view.button.width) / 2 * m.scale + .5),0]
    end if
    focusAction(view.button,view.onGuest)
end sub

function approveKey(key as string) as boolean
    view = m.approval
    if m.menu <> invalid
        menu = m.menu
        if menu.answers <> invalid
            if key = "OK" or key = "back"
                closeMenu()
                leaveApproval()
            end if
            return true
        end if
        if key <> "OK" then return menuKey(key)
        closeMenu()
        m.guest = menu.choices[menu.index].guest
        paintApproval()
        return true
    end if
    if key = "back"
        leaveApproval()
        return true
    end if
    pad = view.pad
    if view.onGuest
        if key = "up" then view.onGuest = false
        if key = "OK" then ask("ownPeople","/Users?isDisabled=false")
        if key = "OK" or key = "up" or key = "down" or key = "left" or key = "right"
            paintApproval()
            return true
        end if
    else if key = "down" and pad.cursor > 8 and view.y <> invalid
        view.onGuest = true
    else
        pad.cursor = moveDigit(pad.cursor,key)
    end if
    digits = digitsAfter(pad.digits,key,pad.cursor)
    if digits <> invalid and view.sent <> true
        view.message.text = ""
        pad.digits = digits
        if len(digits) = view.cells.count()
            view.sent = true
            ask("ownApprove","/QuickConnect/Authorize?code=" + digits + "&userId=" + m.guest.id,{})
        end if
    end if
    paintApproval()
    return true
end function

sub leaveApproval()
    m.approval = invalid
    m.guest = invalid
    m.turn++
    drawSettings()
end sub

' The server fails on a code that has been used already.
sub approvalReply(reply as object, ok as boolean)
    view = m.approval
    if view = invalid then return
    view.sent = false
    view.pad.digits = ""
    if ok and reply.data = true
        askQuestion(m.words.approved,m.words.approved_detail.replace("{name}",m.guest.name),[m.words.ok])
    else if reply.off = true
        view.message.text = m.words.approve_off
    else if ok or reply.status = 404 or reply.status = 500
        view.message.text = m.words.approve_unknown
    else
        view.message.text = loadWords(reply.status,m.words)
    end if
    paintApproval()
end sub

' Only those who run the server may say who it is for.
sub chooseGuest(reply as object, ok as boolean)
    if m.approval = invalid then return
    choices = []
    for each person in itemsOf(reply.data)
        if validCard(person) then choices.push({name:person.name, icon:"person", value:person.id, guest:{id:person.id, name:person.name}})
    end for
    if ok and choices.count() > 0
        openMenu(m.words.approve_for,choices,placeIn(choices,m.guest.id))
    else
        m.approval.message.text = loadWords(reply.status,m.words)
    end if
end sub
