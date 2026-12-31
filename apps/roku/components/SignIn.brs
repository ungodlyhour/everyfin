sub startDoor()
    m.door = {index:0,proof:false,code:"",message:""}
    ask("public","/Users/Public")
    ask("code","/QuickConnect/Initiate",{})
end sub

sub doorReply(reply as object, ok as boolean)
    door = m.door
    if door = invalid then return
    data = reply.data
    if reply.kind = "poll"
        if ok and isMap(data) and data.authenticated = true
            m.turn++
            waiting()
            door.proof = true
            ask("signIn", "/Users/AuthenticateWithQuickConnect", {Secret:m.secret})
            m.secret = invalid
        else if reply.status = 404 or reply.status = 410
            ask("code","/QuickConnect/Initiate",{})
        else
            m.poll.control = "start"
        end if
        return
    end if
    if reply.kind = "public"
        door.people = []
        if ok
            for each person in itemsOf(data)
                if validCard(person) then door.people.push(person)
            end for
        end if
        door.people.push({name:m.words.another_person})
    else
        door.ready = true
        door.code = ""
        m.secret = invalid
        if ok and isMap(data) and data.code <> invalid and data.secret <> invalid
            door.code = data.code
            m.secret = data.secret
        end if
    end if
    if door.people <> invalid and door.ready = true then showDoor()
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
    if door.code <> ""
        label(m.page,m.words.sign_in_code_title,x,y,s.codeWidth,m.t.heading)
        top = y + m.t.heading.fontSize * m.t.heading.height + s.codeGap
        drawCode(left(door.code,3) + " " + mid(door.code,4),x,top)
        top += m.t.code.fontSize + s.codeGap
        drawQr(m.page,x,top,"signInCode",deviceRequest(m.server,door.code,m.serverId))
        ' The words in the middle are about several people at once, which takes a number for each of them.
        paragraphs = m.words.sign_in_code_help.split(chr(10)+chr(10))
        paragraphs.delete(1)
        drawParagraphs(m.page,paragraphs,x+s.signInCode+s.helpGap,top,s.codeWidth-s.signInCode-s.helpGap)
        m.poll.control = "start"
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
        b.glyph = label(b.group,chr(m.icons.add),s.optionInset + (s.listFace - s.icon) / 2,(s.optionHeight - s.overlap - s.icon) / 2,s.icon,m.t.icon)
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
end sub

' Roku has no space between letters, so each stands for itself. A line lower than the font would not be in its middle.
sub drawCode(number as string, x as float, y as float)
    style = {}
    style.append(m.t.code)
    style.height = 1.2
    y -= (style.height - m.t.code.height) * style.fontSize / 2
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
        b.caption.text = person.name
        b.face.visible = person.primaryImageTag <> invalid
        b.glyph.visible = person.id = invalid
        b.initial.ground.visible = person.id <> invalid
        b.initial.letter.visible = person.id <> invalid
        if person.id <> invalid then showInitial(b.initial, m.serverId, person.id, person.name)
        if b.face.visible then loadPicture(b.face, "/UserImage?userId=" + person.id + "&tag=" + person.primaryImageTag + "&",true)
        focusAction(b,door.index = first + i)
        if door.index <> first + i
            b.caption.color = m.c.text
            b.glyph.color = m.c.text
        end if
    end for
end sub

sub credentialPage(secret as boolean)
    m.turn++
    s = m.s
    if secret
        newPage("password")
        heading = m.words.password.replace("{name}",m.door.username)
        label(m.page,m.words.password_none,s.gutter,s.topBar,s.widestText,m.t.body)
    else
        newPage("username")
        heading = m.words.username
    end if
    label(m.page,heading,s.gutter,s.titleTop,s.titleWidth,m.t.title)
    m.keyboard = place(m.page,"Keyboard",s.keyboardLeft,s.keyboardTop)
    m.keyboard.textEditBox.secureMode = secret
    action = m.words.next
    if secret then action = m.words.sign_in
    m.connect = button(action,s.keyboardLeft,s.connectTop)
    m.keyboard.setFocus(true)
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
    if m.secret = invalid then m.door.code = ""
    showDoor()
end sub

function signInKey(key as string) as boolean
    door = m.door
    if key = "back"
        if m.pageName = "code"
            signIn()
        else
            m.keyboard.text = ""
            showDoor()
        end if
    else if m.pageName = "code"
        if key = "up" and door.index > 0 then door.index--
        if key = "down" and door.index + 1 < door.people.count() then door.index++
        if key = "OK"
            person = door.people[door.index]
            door.username = person.name
            if person.id <> invalid and person.hasPassword = false
                submitLogin("")
            else
                credentialPage(person.id <> invalid)
            end if
        else
            refreshDoor()
        end if
    else if key = "play" or (key = "OK" and not m.keyboard.isInFocusChain())
        value = m.keyboard.text
        m.keyboard.text = ""
        if m.pageName = "username"
            if value.trim() <> ""
                door.username = value.trim()
                credentialPage(true)
            end if
        else
            submitLogin(value)
        end if
    else if key = "right" or key = "down"
        m.top.setFocus(true)
        highlight(m.connect,true)
    else if key = "left" or key = "up"
        highlight(m.connect,false)
        m.keyboard.setFocus(true)
    end if
    return true
end function
