sub startDoor()
    m.door = {index:0,proof:false,message:""}
    ask("public","/Users/Public")
    askForNumbers()
end sub

sub doorReply(reply as object, ok as boolean)
    door = m.door
    if door = invalid then return
    if reply.kind = "code"
        numberReply(reply,ok)
    else if reply.kind = "poll" or reply.kind = "guest"
        guestReply(reply,ok)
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
    if guests.count() > 0
        door.goOn = drawGuests(guests,x,y)
    else if door.code <> ""
        label(m.page,m.words.sign_in_code_title,x,y,s.codeWidth,m.t.heading)
        top = y + m.t.heading.fontSize * m.t.heading.height + s.codeGap
        drawCode(left(door.code,3) + " " + mid(door.code,4),x,top)
        top += m.t.code.fontSize + s.codeGap
        if door.unsaid = 0 then drawQr(m.page,x,top,"signInCode",deviceRequest(m.server,saidNumbers(door.numbers),m.serverId))
        help = m.words.sign_in_code_help.replace("{app}","Everyfin").replace("{action}",m.words.sign_in_tv)
        drawParagraphs(m.page,help.split(chr(10)+chr(10)),x+s.signInCode+s.helpGap,top,s.codeWidth-s.signInCode-s.helpGap)
        if door.busy <> true then m.poll.control = "start"
    end if
    if guests.count() > 0 or door.code <> ""
        heading = m.words.sign_in_choose_person
        x += s.codeWidth + s.doorGap
        width = s.canvas.w - s.signInLeft - x
    end if
    label(m.page,heading,x,y,width,m.t.heading)
    y += m.t.heading.fontSize * m.t.heading.height + s.doorInset + s.overlap
    if door.message <> ""
        notice = label(m.page,door.message,x,y,width,m.t.label,2)
        notice.color = m.c.problem
        y += s.optionHeight
    end if
    door.choices = []
    while y + s.optionHeight < s.canvas.h - s.titleTop and door.choices.count() < door.people.count()
        b = capsule(m.page,x,y,width,s.optionHeight - s.overlap,s.radius,"focus")
        b.quiet = true
        b.glyph = label(b.group,"",s.optionInset + (s.listFace - s.icon) / 2,(s.optionHeight - s.overlap - s.icon) / 2,s.icon,m.t.icon)
        mask = place(b.group,"MaskGroup",s.optionInset,(s.optionHeight - s.overlap - s.listFace) / 2)
        mask.maskUri = "pkg:/images/mask-listFace-" + m.density + ".png"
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
    waiting()
    ask("signIn","/Users/AuthenticateByName",{Username:m.door.username,Pw:password})
end sub

sub signInFailed(status as integer)
    m.door.message = m.words.page_failed
    if status = 401 then m.door.message = m.words.sign_in_error_password
    if status = 403 then m.door.message = m.words.sign_in_error_refused
    resumeDoor()
end sub

function signInKey(key as string) as boolean
    door = m.door
    if m.menu <> invalid
        doorMenuKey(key)
    else if key = "back"
        leaveGuests(guestsIn(door),door.entering = true)
        signIn()
    else if door.entering = true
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
