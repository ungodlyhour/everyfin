sub savePeople(change as object)
    m.change = change
    m.turn++
    waiting()
    if change.pending = invalid
        change.pending = []
        for each original in m.people
            copy = {}
            copy.append(original)
            change.pending.push(copy)
        end for
    end if
    if change.account <> invalid
        account = change.account
        if change.managed = true and account.pin <> invalid and not knownServer(account)
            checkPinIdentity(account)
            return
        end if
        for each previous in change.pending
            if previous.userId <> account.userId then continue for
            if previous.server = account.server and knownServer(account)
                if not knownServer(previous) then previous.serverId = account.serverId
            else if previous.server <> account.server
                if not knownServer(account)
                    checkPinIdentity(account)
                    return
                end if
                if not knownServer(previous)
                    checkPinIdentity(previous)
                    return
                end if
            end if
        end for
        if change.login = true or change.resumeAction <> invalid
            account = identityFor(change.pending,account)
            if change.login = true and account.pin <> invalid and m.door <> invalid and not m.door.proof
                m.change = invalid
                ' The server has ended the sign-in that they had here, whether they know the PIN or not.
                keepSignIn(account)
                choosePerson("login",account)
                return
            end if
        end if
    end if
    people = []
    people.append(change.pending)
    if change.account <> invalid
        people = rememberPerson(people, change.account)
    else
        if change.expired <> true then change.leaving = people[change.remove]
        people.delete(change.remove)
    end if
    m.change.people = people
    if m.persist
        m.top.request = {kind:"remember", turn:m.turn, people:people}
    else
        savedPeople(true)
    end if
end sub

sub keepSignIn(account as object)
    index = personIndex(m.people,account)
    if index < 0 then return
    m.people[index].token = account.token
    m.top.request = {kind:"preferences", turn:m.turn, people:m.people}
end sub

' The server forgets this device for whoever is not here any more, if it can be reached.
sub sendAway(person as object)
    m.top.request = {kind:"farewell", turn:m.turn, index:0, url:person.server + "/Sessions/Logout", auth:authorization(person.token), body:{}}
    m.top.request = {}
end sub

' Resolve a pre-upgrade record at its saved address, with its own session.
sub checkPinIdentity(person as object)
    m.change.checking = person
    m.top.request = {kind:"pinIdentity",turn:m.turn,url:person.server + "/Users/Me",auth:authorization(person.token)}
end sub

sub pinIdentityReply(data as dynamic, ok as boolean)
    person = m.change.checking
    if not ok or not isMap(data) or data.id <> person.userId or not knownServer(data)
        trouble(m.words.people_save_failed)
        return
    end if
    person.serverId = data.serverId
    m.change.checking = invalid
    savePeople(m.change)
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
    if change.leaving <> invalid then sendAway(change.leaving)
    if change.resumeAction <> invalid
        m.person = personIndex(m.people,change.account)
        choosePerson(change.resumeAction)
        if m.guard <> invalid then m.guard.fromHere = change.fromHere
    else if change.entry <> invalid
        saveNext(change.entry)
    else if change.managed = true
        if personIndex(m.people,m.current) = personIndex(m.people,change.account) then m.current = change.account
        if change.account.pin = invalid then m.management = -1
        backToPeople()
    else if change.account <> invalid
        signedIn(change.account)
    else if change.expired = true
        trouble(m.words.error_signed_out)
    else
        m.management = -1
        backToPeople()
    end if
end sub

sub showPeople()
    index = personIndex(m.people,m.current)
    if m.current <> invalid and m.current.pin <> invalid then forgetAccount()
    m.management = -1
    listPeople(index)
end sub

' To the page that was open already, with the highlight where it was. Whoever has just set a PIN is still here.
sub backToPeople()
    listPeople(lesser(m.person,m.people.count()))
end sub

sub listPeople(index as integer)
    if m.song <> invalid then stopSong()
    m.guard = invalid
    m.door = invalid
    m.cameFrom = invalid
    m.turn++
    newPage("people")
    m.person = index
    if m.person < 0 then m.person = 0
    s = m.s
    m.faces = []
    topY = (s.canvas.h - (m.t.display.fontSize * m.t.display.height + s.peopleGap + s.face + s.faceWords + s.actionGap + s.navHeight + s.smallGap)) / 2
    centred(m.words.people_title, topY - s.smallGap, m.t.display)
    m.faceTop = topY + m.t.display.fontSize * m.t.display.height + s.peopleGap
    m.actions = m.page.createChild("Group")
    m.actedOn = invalid
    refreshPeople()
end sub

' Stands below the photo, which may not come. The parent makes it round.
function drawInitial(parent as object, x as float, y as float, size as float) as object
    ground = panel(parent, x, y, size, size)
    ' Half a pixel would stand out beside a mark that hides its corners.
    ground.width = int(size * m.scale)
    ground.height = ground.width
    letter = label(parent, "", x, y, size, {fontSize:size * .45, height:1 / .45, fontWeight:700, color:m.c.text})
    letter.horizAlign = "center"
    return {ground:ground, letter:letter}
end function

sub showInitial(face as object, serverId as dynamic, userId as string, name as dynamic)
    face.ground.color = m.c.people[personTone(serverId, userId, m.c.people.count())]
    write(face.letter, initialOf(name))
end sub

' Everybody has their own server, and their own right to ask it.
sub loadFace(photo as object, person as object)
    useServer(photo, person.token)
    photo.loadWidth = photo.width
    photo.loadHeight = photo.height
    photo.uri = person.server + "/UserImage?format=Png&userId=" + person.userId + "&tag=" + person.face + "&width=" + int(photo.width).toStr()
end sub

' Whoever is watching.
function ownFace(parent as object, x as float, y as float) as object
    showInitial(drawInitial(parent, x, y, m.s.avatar), m.current.serverId, m.user, m.current.name)
    photo = picture(parent, x, y, m.s.avatar, m.s.avatar)
    if m.face <> invalid then loadPicture(photo, "/UserImage?userId=" + m.user + "&tag=" + m.face + "&", true)
    return photo
end function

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
            face = drawInitial(art,0,0,s.face)
            initial = label(art, "", 0, (s.face - s.addSize) / 2, s.face, m.t.add)
            initial.color = m.c.textMuted
            initial.horizAlign = "center"
            photo = picture(art,0,0,s.face,s.face)
            edge = picture(art,0,0,s.face,s.face,"face-" + m.density)
            name = label(root,"",0,s.face + s.cardGap, s.face,m.t.heading)
            name.horizAlign = "center"
            lock = label(root,chr(m.icons.lock),0,s.face + s.cardGap,s.icon,m.t.icon)
            lock.color = m.c.textMuted
            m.faces.push({lock:lock,art:art, face:face, initial:initial, photo:photo, edge:edge, name:name, shape:"face"})
        end if
        tile = m.faces[i]
        if tile.index <> index
            tile.index = index
            tile.photo.uri = ""
            tile.lock.visible = false
            tile.initial.text = chr(m.icons.add)
            tile.face.letter.text = ""
            tile.face.ground.color = m.c.surfaceRaised
            write(tile.name, m.words.add_person)
            if index < m.people.count()
                person = m.people[index]
                write(tile.name, m.words.sign_in)
                if person.name <> invalid then write(tile.name, person.name)
                tile.initial.text = ""
                showInitial(tile.face, person.serverId, person.userId, tile.name.text)
                tile.lock.visible = person.pin <> invalid
                if tile.lock.visible
                    offset = (s.face - textWidth(tile.name.text, m.t.heading)) / 2 - s.icon - s.smallGap
                    tile.lock.translation = [offset * m.scale,(s.face + s.cardGap) * m.scale]
                end if
                if person.face <> invalid then loadFace(tile.photo, person)
            end if
        end if
        zoomTile(tile, index = m.person and m.management < 0)
        x += s.faceSlot
    end for
    if m.actedOn <> m.person
        m.actedOn = m.person
        if m.actions.getChildCount() > 0 then m.actions.removeChildrenIndex(m.actions.getChildCount(),0)
        m.buttons = []
        x = 0
        if m.person < m.people.count()
            for each action in manageActions(m.people[m.person],m.words)
                b = actionButton(m.actions,action,x,0)
                x += b.width + s.actionSpace
                m.buttons.push(b)
            end for
            m.actions.translation = [(s.canvas.w - x + s.actionSpace) / 2 * m.scale,(m.faceTop + s.face + s.faceWords + s.actionGap + s.overlap) * m.scale]
        end if
    end if
    for i = 0 to m.buttons.count() - 1
        focusAction(m.buttons[i], m.management = i)
    end for
end sub

sub addPerson()
    cameFrom = invalid
    if m.current <> invalid
        cameFrom = {account:m.current, known:{}, behind:m.peopleBehind, unnoted:m.unnoted, page:m.pageName, find:m.find, sleep:m.sleep, libraries:m.libraries, rows:m.rows}
        for each key in ["policy","features","profile","configuration","languages","wishes","mayChange","administers","collects","subtitles","converts","convertsSound","away"]
            cameFrom.known[key] = m[key]
        end for
    end if
    forgetAccount()
    if m.address = "" and m.people.count() > 0 then m.address = m.people[0].server
    signIn()
    m.cameFrom = cameFrom
end sub

' What is about whoever is watching, and everybody else within reach.
sub openPersonMenu()
    openMenu(m.current.name, personChoices(m.people, m.current, unnotedChoices(), m.words))
    m.menu.isPerson = true
end sub

sub usePerson(option as object)
    if stationOn() or m.video <> invalid then leaveVideo()
    ' Signing in and out forgets the page that Back leads to.
    if m.pageName = "title" then m.peopleBehind = {below:{item:m.item, details:m.details, trail:m.trail, grid:m.grid}}
    if m.tv <> invalid then m.peopleBehind = leaveLive()
    if option.value = "add"
        addPerson()
    else if option.value = "manage"
        showPeople()
    else
        ' What was asked for until now must not take the next page away.
        m.turn++
        m.person = option.place
        choosePerson("watch")
        if m.guard <> invalid then m.guard.fromHere = true
        if m.change <> invalid then m.change.fromHere = true
    end if
end sub

' Whoever chooses another person ends the video. Nobody comes back to the page it was opened from.
sub leaveVideo()
    m.turn++
    if stationOn()
        disposeLive()
    else
        closeFilm(false)
        forgetQueue()
    end if
    m.item = invalid
    m.details = invalid
    m.trail = []
    m.grid = invalid
    m.find = invalid
end sub

' Back to where whoever is watching was.
sub leavePeople()
    m.guard = invalid
    behind = m.peopleBehind
    m.peopleBehind = invalid
    if behind <> invalid and behind.below <> invalid
        m.append(behind.below)
        showTitle()
        goToCorner("person")
    else if behind <> invalid
        showAgain(behind)
    else if m.find <> invalid
        showSearch()
    else if m.rows.count() > 0
        drawHome()
    else
        loadHome()
    end if
end sub

' Back while people are being saved, or when they could not be.
sub leaveChange()
    change = m.change
    m.change = invalid
    if change.login = true
        ' Whoever else a phone has brought comes no further either.
        people = [change.account]
        if change.entry <> invalid then people.append(change.entry.people)
        leaveGuests(people,false)
    end if
    if change.fromHere = true
        leavePeople()
    else if m.cameFrom <> invalid
        stayHere()
    else
        backToPeople()
    end if
end sub

' Nobody new came, so whoever was here goes on. A phone may have brought them once more, which has ended the sign-in from
' before.
sub stayHere()
    was = m.cameFrom
    index = personIndex(m.people,was.account)
    if index < 0
        showPeople()
        return
    end if
    signedIn(m.people[index])
    m.append(was.known)
    setUnnoted(was.unnoted)
    m.sleep = was.sleep
    if was.page <> "people" and was.find = invalid and was.behind = invalid then return
    ' Home is behind the page they came from, and is asked for again from there.
    m.turn++
    m.libraries = was.libraries
    m.rows = was.rows
    m.refresh = true
    m.find = was.find
    if was.page = "people"
        m.person = m.people.count()
        m.management = -1
        backToPeople()
        m.peopleBehind = was.behind
    else if was.behind <> invalid
        m.peopleBehind = was.behind
        leavePeople()
    else
        showSearch()
    end if
end sub

function peopleKey(key as string) as boolean
    if m.pageName = "remove"
        if key = "back" or (key = "OK" and m.selected = 0)
            backToPeople()
        else if key = "OK"
            savePeople({remove:m.person})
        else if key = "left" or key = "right"
            selectButton(1 - m.selected)
        end if
        return true
    end if
    if key = "back" and m.management < 0
        if m.current = invalid then m.top.request = {kind:"exit"} else leavePeople()
        return true
    end if
    if key = "OK"
        if m.management >= 0
            choosePerson(m.buttons[m.management].key)
        else if m.person = m.people.count()
            addPerson()
        else if m.current <> invalid and m.person = personIndex(m.people,m.current)
            leavePeople()
        else
            choosePerson("watch")
        end if
        return true
    end if
    if m.management < 0
        if key = "left" and m.person > 0 then m.person--
        if key = "right" and m.person < m.people.count() then m.person++
        if key = "down" and m.person < m.people.count() then m.management = 0
    else
        if key = "left" and m.management > 0 then m.management--
        if key = "right" and m.management + 1 < m.buttons.count() then m.management++
        if key = "up" or key = "back" then m.management = -1
    end if
    refreshPeople()
    return true
end function
