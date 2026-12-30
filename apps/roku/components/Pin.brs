sub choosePerson(action as string, account = invalid as dynamic)
    if account = invalid
        account = m.people[m.person]
        ' Removal checks this face's PIN, without opening or joining accounts.
        if action <> "remove"
            for each other in m.people
                if other.userId = account.userId and other.server <> account.server and (not knownServer(account) or not knownServer(other))
                    selected = {}
                    selected.append(account)
                    savePeople({account:selected,resumeAction:action})
                    return
                end if
            end for
        end if
    end if
    m.guard = {action:action, person:account}
    if account.pin <> invalid
        pinPage("verify")
    else
        allowPerson()
    end if
end sub

sub allowPerson()
    gate = m.guard
    person = gate.person
    if gate.action = "set"
        pinPage("choose")
        return
    end if
    m.guard = invalid
    if gate.action = "remove"
        newPage("remove")
        centred(person.name, m.s.rowsTop - m.s.topBar, m.t.title)
        wording = m.words.remove_person.replace("{device}",m.words.device_on_tv)
        m.buttons = [button(m.words.cancel, m.s.canvas.w / 2 - m.s.buttonWidth - m.s.gap, m.s.rowsTop), button(wording, m.s.canvas.w / 2 + m.s.gap, m.s.rowsTop)]
        selectButton(0)
    else if gate.action = "clear" or gate.action = "save"
        changed = {}
        changed.append(person)
        changed.pin = gate.mark
        changed.salt = gate.salt
        savePeople({account:changed,managed:true})
    else if gate.action = "login"
        savePeople({account:person})
    else
        signedIn(person)
    end if
end sub

sub pinPage(stage as string)
    newPage("pin")
    gate = m.guard
    gate.stage = stage
    gate.digits = ""
    gate.cursor = 0
    gate.keys = []
    gate.dots = []
    title = m.words.pin_for
    if stage = "choose" then title = m.words.pin_choose
    if stage = "confirm" then title = m.words.pin_repeat
    s = m.s
    titleHeight = m.t.title.fontSize * m.t.title.height + s.pinTitleGap
    height = titleHeight + s.pinDot + s.pinMessage + s.pinHeight * 4 + s.pinGap * 3
    top = (s.canvas.h - height) / 2
    centred(title.replace("{name}",gate.person.name),top,m.t.title)
    y = top + titleHeight
    x = (s.canvas.w - s.pinLength * (s.pinDot + s.pinSpace) + s.pinSpace) / 2
    for i = 1 to s.pinLength
        gate.dots.push(picture(m.page,x,y,s.pinDot,s.pinDot,"pin-empty-" + m.density))
        x += s.pinDot + s.pinSpace
    end for
    gate.message = centred("",y + s.pinDot + s.gap,m.t.body)
    gate.message.color = m.c.problem
    y += s.pinDot + s.pinMessage
    width = (s.pinWidth - 2 * s.pinGap) / 3
    for i = 0 to 11
        if i = 9
            gate.keys.push(invalid)
            continue for
        end if
        x = (s.canvas.w - s.pinWidth) / 2 + (i mod 3) * (width + s.pinGap)
        keyTop = y + int(i / 3) * (s.pinHeight + s.pinGap)
        keyFace = panel(m.page,x,keyTop,width,s.pinHeight)
        value = mid("123456789 0",i+1,1)
        style = m.t.heading
        if i = 11
            value = chr(m.icons.erase)
            style = m.t.icon
        end if
        text = label(keyFace,value,0,(s.pinHeight - style.fontSize * style.height) / 2,width,style)
        text.horizAlign = "center"
        gate.keys.push({background:keyFace,caption:text})
    end for
    refreshPin()
end sub

sub refreshPin()
    gate = m.guard
    for i = 0 to gate.dots.count() - 1
        state = "empty"
        if i < len(gate.digits) then state = "filled"
        if i = len(gate.digits) then state = "next"
        gate.dots[i].uri = "pkg:/images/pin-" + state + "-" + m.density + ".png"
    end for
    for i = 0 to gate.keys.count() - 1
        if gate.keys[i] <> invalid then highlight(gate.keys[i],i = gate.cursor)
    end for
end sub

function pinKey(key as string) as boolean
    gate = m.guard
    if key = "back"
        showPeople()
        return true
    end if
    gate.cursor = moveDigit(gate.cursor,key)
    digit = key
    if left(key,4) = "Lit_" then digit = mid(key,5)
    if key = "OK" then digit = mid("123456789 0",gate.cursor+1,1)
    if key = "backspace" or (key = "OK" and gate.cursor = 11)
        if len(gate.digits) > 0 then gate.digits = left(gate.digits,len(gate.digits)-1)
    else if len(digit) = 1 and instr(1,"0123456789",digit) > 0
        gate.message.text = ""
        gate.digits += digit
    end if
    if len(gate.digits) = m.s.pinLength
        digits = gate.digits
        gate.digits = ""
        if gate.stage = "choose"
            gate.salt = m.info.getRandomUUID()
            gate.mark = pinMark(gate.salt,digits)
            pinPage("confirm")
            return true
        else if gate.stage = "verify"
            if gate.person.pin = pinMark(gate.person.salt,digits)
                allowPerson()
                return true
            end if
        else if gate.mark = pinMark(gate.salt,digits)
            gate.action = "save"
            allowPerson()
            return true
        end if
        gate.message.text = m.words.pin_wrong
    end if
    refreshPin()
    return true
end function
