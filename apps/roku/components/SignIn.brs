sub startDoor()
    m.door = {index:0,proof:false,message:""}
    ask("public","/Users/Public")
    askForNotice()
    askForNumbers()
end sub

' What whoever runs the server has to say before somebody signs in.
sub askForNotice()
    ask("branding","/Branding/Configuration")
end sub

sub doorReply(reply as object, ok as boolean)
    door = m.door
    if door = invalid then return
    if reply.kind = "code"
        numberReply(reply,ok)
    else if reply.kind = "poll" or reply.kind = "guest"
        guestReply(reply,ok)
    else if reply.kind = "branding"
        door.notice = ""
        if ok then door.notice = unformatted(reply.data.loginDisclaimer)
        if door.notice <> "" and m.pageName = "code" and m.menu = invalid then showDoor()
    else
        door.people = []
        if ok
            for each person in itemsOf(reply.data)
                if not validCard(person) then continue for
                keepUsable(person,"primaryImageTag")
                door.people.push(person)
            end for
        end if
        door.people.push({name:m.words.another_person, icon:"add"})
        door.people.push({name:m.words.password_forgotten, icon:"password"})
        if door.code <> invalid then showDoor()
    end if
end sub

sub showDoor()
    newPage("code")
    door = m.door
    s = m.s
    x = s.signInLeft
    title = m.words.sign_in
    if m.serverName <> invalid then title = m.words.sign_in_title.replace("{server}",m.serverName)
    label(m.page,title,x,s.signInTop - s.smallGap,s.canvas.w - 2*x,m.t.display)
    y = s.signInTop + m.t.display.fontSize * m.t.display.height + s.faceGap
    width = (s.canvas.w - 2*x) * 5 / 9
    heading = m.words.sign_in_with_password
    guests = guestsIn(door)
    door.goOn = invalid
    ends = drawNotice()
    if guests.count() > 0
        door.goOn = drawGuests(guests,x,y)
    else if door.code <> ""
        label(m.page,m.words.sign_in_code_title,x,y,s.codeWidth,m.t.heading)
        top = y + m.t.heading.fontSize * m.t.heading.height + s.codeGap
        drawCode(left(door.code,3) + " " + mid(door.code,4),x,top)
        top += m.t.code.fontSize + s.codeGap
        root = place(m.page,"Group",x,top)
        if door.unsaid = 0 then drawQr(root,0,0,"signInCode",deviceRequest(m.server,saidNumbers(door.numbers),m.serverId))
        help = m.words.sign_in_code_help.replace("{app}","Everyfin").replace("{action}",m.words.sign_in_tv)
        extent = drawParagraphs(root,help.split(chr(10)+chr(10)),s.signInCode+s.helpGap,0,s.codeWidth-s.signInCode-s.helpGap)
        if extent < s.signInCode then extent = s.signInCode
        ' It makes way for what the server has to say.
        share = (ends - top) / extent
        if share < 1 then root.scale = [share,share]
        if door.busy <> true then m.poll.control = "start"
    end if
    if guests.count() > 0 or door.code <> ""
        heading = m.words.sign_in_choose_person
        x += s.codeWidth + s.doorGap
        width = s.canvas.w - s.signInLeft - x
    end if
    label(m.page,heading,x,y,width,m.t.heading)
    advance = m.t.heading.fontSize * m.t.heading.height
    if door.signing = true then drawFins(m.page,x + textWidth(heading,m.t.heading) + s.doorBusy,y + (advance - s.statusFins) / 2,"statusFins")
    y += advance + s.doorInset + s.overlap
    if door.message <> ""
        for each line in storyLines(door.message,width,4,m.t.body)
            label(m.page,line,x,y,width + s.gap,m.t.body).color = m.c.accent
            y += m.t.body.fontSize * m.t.body.height
        end for
        y += s.doorMessage
    end if
    door.choices = []
    while y + s.optionHeight <= ends and door.choices.count() < door.people.count()
        b = capsule(m.page,x,y,width,s.optionHeight - s.overlap,s.radius,"focus")
        b.quiet = true
        b.glyph = label(b.group,"",s.optionInset + (s.listFace - s.icon) / 2,(s.optionHeight - s.overlap - s.icon) / 2,s.icon,m.t.icon)
        mask = cutOut(b.group,s.optionInset,(s.optionHeight - s.overlap - s.listFace) / 2,s.listFace,s.listFace,"listFace")
        b.initial = drawInitial(mask,0,0,s.listFace)
        b.face = picture(mask,0,0,s.listFace,s.listFace)
        offset = s.optionInset + s.listFace + s.actionSpace
        b.caption = label(b.group,"",offset,(s.optionHeight - s.overlap - s.factHeight) / 2,width - offset - s.optionInset,m.t.label)
        door.choices.push(b)
        y += s.optionHeight
    end while
    refreshDoor()
    if door.goOn <> invalid then focusAction(door.goOn,true)
end sub

' At the foot of the page. Says how far down the rest can go.
function drawNotice() as float
    s = m.s
    ends = s.canvas.h - s.doorEnd
    if not usableText(m.door.notice) then return ends
    width = s.canvas.w - 2 * s.signInLeft
    lines = noticeLines(m.door.notice,width,3,m.t.small)
    advance = m.t.small.fontSize * m.t.small.height
    y = ends - lines.count() * advance
    ends = y - s.doorNotice
    for each line in lines
        label(m.page,line,s.signInLeft,y,s.canvas.w - s.signInLeft,m.t.small)
        y += advance
    end for
    return ends
end function

' Roku has no space between letters, so each stands for itself. A line lower than the font would not be in its middle.
sub drawCode(number as string, x as float, y as float)
    style = {}
    style.append(m.t.code)
    style.height = 1.2
    y -= (style.height - m.t.code.height) * style.fontSize / 2 + m.s.smallGap
    x += style.letterSpacing / 2
    for i = 1 to len(number)
        width = textWidth(mid(number,i,1),style) + style.letterSpacing
        digit = label(m.page,mid(number,i,1),x,y,width,style)
        digit.color = m.c.accent
        x += width
    end for
end sub

sub refreshDoor()
    door = m.door
    first = intAtLeast(door.index - door.choices.count() + 1,0)
    for i = 0 to door.choices.count() - 1
        b = door.choices[i]
        person = door.people[first + i]
        write(b.caption, person.name)
        b.face.visible = person.primaryImageTag <> invalid
        b.glyph.visible = person.id = invalid
        if person.id = invalid then b.glyph.text = chr(m.icons[person.icon])
        b.initial.ground.visible = person.id <> invalid
        b.initial.letter.visible = person.id <> invalid
        if person.id <> invalid then showInitial(b.initial, m.serverId, person.id, person.name)
        if b.face.visible then loadPicture(b.face, "/UserImage?userId=" + person.id + "&tag=" + person.primaryImageTag + "&",true)
        isLit = door.goOn = invalid and door.index = first + i
        focusAction(b,isLit)
        if not isLit
            b.caption.color = m.c.text
            b.glyph.color = m.c.text
        end if
    end for
end sub

sub askForPassword()
    askFor({key:"password", title:m.words.password.replace("{name}",m.door.username), detail:m.words.password_none, isSecret:true})
end sub

' The keyboard of a phone puts a space after every word. No name begins or ends with one, but a password may.
sub credentialTyped(key as string, text as string)
    if key = "password"
        submitLogin(text)
    else if key = "pin"
        redeemPin(text)
    else if text.trim() = ""
        resumeDoor()
    else if key = "forgotten"
        askForReset(text.trim())
    else
        m.door.username = text.trim()
        askForPassword()
    end if
end sub

sub submitLogin(password as string)
    m.turn++
    m.door.proof = password <> ""
    m.door.message = ""
    m.door.signing = true
    ' Nobody comes in with a number meanwhile.
    m.door.busy = true
    showDoor()
    ask("signIn","/Users/AuthenticateByName",{Username:m.door.username,Pw:password})
end sub

sub signInFailed(status as integer)
    ' On a TV as describeRefusal in server_door.dart without a name, because nobody can look at what was typed.
    m.door.message = loadWords(status,m.words)
    if status = 401 then m.door.message = m.words.sign_in_error_password
    if status = 403 then m.door.message = m.words.sign_in_error_refused
    resumeDoor()
end sub

function signInKey(key as string) as boolean
    door = m.door
    if m.menu <> invalid
        doorMenuKey(key)
    else if key = "back"
        leaveGuests(guestsIn(door),door.entering = true or door.signing = true)
        signIn()
    else if door.entering = true or door.signing = true
        return true
    else if door.goOn <> invalid
        if key = "OK"
            door.enough = true
            if door.busy <> true then enterGuests()
        end if
    else if key = "OK"
        person = door.people[door.index]
        door.username = person.name
        if person.id = invalid
            m.turn++
            wanted = "username"
            if person.icon = "password" then wanted = "forgotten"
            askFor({key:wanted, title:m.words.username})
        else if person.hasPassword = false
            submitLogin("")
        else
            m.turn++
            askForPassword()
        end if
    else
        if key = "up" and door.index > 0 then door.index--
        if key = "down" and door.index + 1 < door.people.count() then door.index++
        refreshDoor()
    end if
    return true
end function
