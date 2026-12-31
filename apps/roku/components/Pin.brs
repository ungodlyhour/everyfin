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
    gate.dots = []
    title = m.words.pin_for
    if stage = "choose" then title = m.words.pin_choose
    if stage = "confirm" then title = m.words.pin_repeat
    s = m.s
    titleHeight = m.t.title.fontSize * m.t.title.height + s.pinTitleGap
    top = (s.canvas.h - titleHeight - s.pinDot - s.pinMessage - padHigh()) / 2
    centred(title.replace("{name}",gate.person.name),top,m.t.title)
    y = top + titleHeight
    x = (s.canvas.w - s.pinLength * (s.pinDot + s.pinSpace) + s.pinSpace) / 2
    for i = 1 to s.pinLength
        gate.dots.push(picture(m.page,x,y,s.pinDot,s.pinDot,"pin-empty-" + m.density))
        x += s.pinDot + s.pinSpace
    end for
    gate.message = centred("",y + s.pinDot + (s.pinMessage - m.t.body.fontSize * m.t.body.height) / 2,m.t.body)
    gate.message.color = m.c.accent
    gate.pad = newPad(y + s.pinDot + s.pinMessage)
end sub

sub refreshPin()
    gate = m.guard
    for i = 0 to gate.dots.count() - 1
        state = "empty"
        if i < len(gate.pad.digits) then state = "filled"
        gate.dots[i].uri = "pkg:/images/pin-" + state + "-" + m.density + ".png"
    end for
    paintPad(gate.pad)
end sub

function pinKey(key as string) as boolean
    gate = m.guard
    if key = "back"
        if gate.fromHere = true
            leavePeople()
        else
            ' Whoever has come in at the door was not chosen on that page.
            if gate.action = "login"
                m.person = personIndex(m.people,gate.person)
                m.management = -1
            end if
            backToPeople()
        end if
        return true
    end if
    pad = gate.pad
    pad.cursor = moveDigit(pad.cursor,key)
    digits = digitsAfter(pad.digits,key,pad.cursor)
    if digits <> invalid
        gate.message.text = ""
        pad.digits = digits
    end if
    if len(pad.digits) = m.s.pinLength
        digits = pad.digits
        pad.digits = ""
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
