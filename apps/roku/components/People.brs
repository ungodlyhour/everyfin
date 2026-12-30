sub savePeople(change as object)
    m.change = change
    m.turn++
    waiting()
    people = []
    people.append(m.people)
    if change.account <> invalid
        people = rememberPerson(people, change.account)
    else
        people.delete(change.remove)
    end if
    m.change.people = people
    if m.persist
        m.top.request = {kind:"remember", turn:m.turn, people:people}
    else
        savedPeople(true)
    end if
end sub

sub savedPeople(ok as boolean)
    if not ok
        trouble(m.words.people_save_failed)
        return
    end if
    change = m.change
    m.change = invalid
    if change.remove = personIndex(m.people, m.current) then forgetAccount()
    m.people = change.people
    if change.account <> invalid
        signedIn(change.account)
    else if change.expired = true
        trouble(m.words.error_signed_out)
    else
        showPeople()
    end if
end sub

sub showPeople()
    m.turn++
    newPage("people")
    m.person = personIndex(m.people, m.current)
    if m.person < 0 then m.person = 0
    m.onRemove = false
    s = m.s
    m.faces = []
    topY = (s.canvas.h - (m.t.display.fontSize * m.t.display.height + s.peopleGap + s.face + s.faceWords + s.actionGap + s.navHeight + s.smallGap)) / 2
    centred(m.words.people_title, topY - s.smallGap, m.t.display)
    m.faceTop = topY + m.t.display.fontSize * m.t.display.height + s.peopleGap
    m.remove = button(m.words.remove_person.replace("{device}", m.words.device_on_tv), (s.canvas.w - s.faceButton) / 2, m.faceTop + s.face + s.faceWords + s.actionGap + s.overlap)
    m.remove.background.width = s.faceButton * m.scale
    m.remove.caption.width = m.remove.background.width - s.icon * m.scale
    m.remove.caption.translation = [s.icon * m.scale, s.gap * m.scale]
    m.remove.glyph = label(m.remove.background, chr(m.icons.signOut), s.cardGap, (s.navHeight - s.icon) / 2, s.icon, m.t.icon)
    m.remove.edge.visible = false
    picture(m.remove.background,0,0,s.faceButton,s.navHeight,"button-" + s.faceButton.toStr())
    refreshPeople()
end sub

sub refreshPeople()
    s = m.s
    count = m.people.count() + 1
    first = 0
    capacity = int((s.canvas.w - s.gutter * 2 + s.faceGap) / s.faceSlot)
    if count > capacity
        first = m.person - int(capacity / 2)
        if first < 0 then first = 0
        if first + capacity > count then first = count - capacity
        count = capacity
    end if
    m.firstFace = first
    x = (s.canvas.w - count * s.faceSlot + s.faceGap) / 2
    for i = 0 to count - 1
        index = first + i
        if i = m.faces.count()
            root = place(m.page,"Group", x, m.faceTop)
            art = place(root,"Group",0,0)
            base = panel(art,0,0,s.face,s.face)
            base.color = m.c.surfaceRaised
            initial = label(art, "", 0, (s.face - s.addSize) / 2, s.face, m.t.add)
            initial.color = m.c.textMuted
            initial.horizAlign = "center"
            photo = picture(art,0,0,s.face,s.face)
            edge = picture(art,0,0,s.face,s.face,"face-" + m.density)
            name = label(root,"",0,s.face + s.cardGap, s.face,m.t.heading)
            name.horizAlign = "center"
            m.faces.push({art:art, initial:initial, photo:photo, edge:edge, name:name, shape:"face"})
        end if
        tile = m.faces[i]
        if tile.index <> index
            tile.index = index
            tile.photo.uri = ""
            tile.initial.text = chr(m.icons.add)
            tile.name.text = m.words.add_person
            if index < m.people.count()
                person = m.people[index]
                tile.name.text = m.words.sign_in
                if person.name <> invalid then tile.name.text = person.name
                tile.initial.text = chr(m.icons.person)
                if person.face <> invalid
                    useServer(tile.photo, person.token)
                    tile.photo.loadWidth = tile.photo.width
                    tile.photo.loadHeight = tile.photo.height
                    tile.photo.uri = person.server + "/UserImage?format=Png&userId=" + person.userId + "&tag=" + person.face + "&width=" + int(tile.photo.width).toStr()
                end if
            end if
        end if
        zoomTile(tile, index = m.person and not m.onRemove)
        x += s.faceSlot
    end for
    m.remove.background.visible = m.person < m.people.count()
    highlight(m.remove, m.onRemove)
    m.remove.glyph.color = m.remove.caption.color
end sub

function peopleKey(key as string) as boolean
    if m.pageName = "remove"
        if key = "back" or (key = "OK" and m.selected = 0)
            showPeople()
        else if key = "OK"
            savePeople({remove:m.person})
        else if key = "left" or key = "right"
            selectButton(1 - m.selected)
        end if
        return true
    end if
    if key = "back" and not m.onRemove
        if m.current <> invalid
            if m.rows.count() > 0
                drawHome()
            else
                loadHome()
            end if
        else
            m.top.request = {kind:"exit"}
        end if
        return true
    end if
    if key = "OK"
        if m.onRemove
            wording = m.remove.caption.text
            title = m.faces[m.person - m.firstFace].name.text
            newPage("remove")
            centred(title, m.s.rowsTop - m.s.topBar, m.t.title)
            m.buttons = [button(m.words.cancel, m.s.canvas.w / 2 - m.s.buttonWidth - m.s.gap, m.s.rowsTop), button(wording, m.s.canvas.w / 2 + m.s.gap, m.s.rowsTop)]
            selectButton(0)
        else if m.person = m.people.count()
            m.current = invalid
            m.token = ""
            m.rows = []
            m.user = invalid
            signIn()
        else
            signedIn(m.people[m.person])
        end if
        return true
    end if
    if key = "left" and not m.onRemove and m.person > 0 then m.person--
    if key = "right" and not m.onRemove and m.person < m.people.count() then m.person++
    if key = "down" and m.person < m.people.count() then m.onRemove = true
    if key = "up" or key = "back" then m.onRemove = false
    refreshPeople()
    return true
end function
