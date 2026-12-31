' Lets in several people at once with the numbers of one QR code, as QuickConnect in packages/core.
sub askForNumbers()
    door = m.door
    door.numbers = []
    door.busy = false
    ' As placesInCode there.
    for i = 1 to 6
        door.numbers.push({open:false})
    end for
    door.unsaid = door.numbers.count()
    for i = 0 to door.numbers.count() - 1
        ask("code","/QuickConnect/Initiate",{},i)
    end for
end sub

' The first number is there as soon as the server has said it, whatever becomes of the others.
sub numberReply(reply as object, ok as boolean)
    door = m.door
    door.unsaid--
    number = door.numbers[reply.index]
    if ok
        number.code = reply.data.code
        number.secret = reply.data.secret
        number.open = true
    end if
    if reply.index = 0
        door.code = ""
        if ok
            door.code = number.code
            ' For the page on a phone where somebody has typed the address of this server. It hears of no other one.
            if m.choose <> invalid and m.choose.byPage = true then m.top.request = {kind:"lead", turn:m.turn, link:deviceRequest(m.server,[number.code],m.serverId)}
        end if
    end if
    if door.people <> invalid and door.code <> invalid and (reply.index = 0 or door.unsaid = 0) then showDoor()
end sub

' What was left out while somebody typed is asked for again.
sub resumeDoor()
    ' The answers that were on their way are for an older turn.
    m.door.busy = false
    m.door.entering = false
    m.door.signing = false
    if m.door.unsaid > 0 then askForNumbers()
    if m.door.notice = invalid then askForNotice()
    showDoor()
end sub

sub pollCode()
    door = m.door
    if m.pageName <> "code" or door = invalid then return
    if door.busy = true then return
    ' Whoever comes would take away what somebody reads.
    if m.menu <> invalid
        m.poll.control = "start"
        return
    end if
    if door.leaving = true
        enterGuests()
    else
        ' While nobody comes, these two are enough. They are used before the others.
        lookForGuests(2)
    end if
end sub

sub lookForGuests(most as integer)
    door = m.door
    door.busy = true
    door.approved = []
    asked = []
    for i = 0 to door.numbers.count() - 1
        if door.numbers[i].open and asked.count() < most then asked.push(i)
    end for
    door.asked = asked.count()
    for each i in asked
        ask("poll","/QuickConnect/Connect?secret=",invalid,i)
    end for
    if door.asked = 0 then letGuestIn()
end sub

sub guestReply(reply as object, ok as boolean)
    door = m.door
    number = door.numbers[reply.index]
    if reply.kind = "guest" then door.entering = false
    if reply.kind = "poll"
        door.asked--
        if ok and reply.data.authenticated = true then door.approved.push(reply.index)
        if reply.status = 404 or reply.status = 410 then number.open = false
        if door.asked > 0 then return
        door.approved.sort()
    else if ok
        number.open = false
        number.account = newAccount(reply.data, m)
        ' Two phones may let in the same person. The server keeps only the last sign-in.
        for each other in door.numbers
            if other.account <> invalid and other.account.userId = number.account.userId then other.account = number.account
        end for
        door.quiet = CreateObject("roTimespan")
        door.isNews = true
        showDoor()
    else if reply.status >= 200
        number.open = false
        if reply.status <> 404 and guestsIn(door).count() = 0
            door.busy = false
            door.code = ""
            signInFailed(reply.status)
            return
        end if
    end if
    letGuestIn()
end sub

' One after the other, then whoever was let in meanwhile.
sub letGuestIn()
    door = m.door
    index = door.approved.shift()
    if index <> invalid
        door.entering = true
        ask("guest","/Users/AuthenticateWithQuickConnect",{Secret:door.numbers[index].secret},index)
        return
    end if
    if door.isNews = true
        door.isNews = false
        lookForGuests(door.numbers.count())
        return
    end if
    door.busy = false
    people = guestsIn(door)
    ' A phone uses the first number last.
    isLast = not door.numbers[0].open
    if people.count() = 0
        ' New ones may be on their way already.
        if isLast and door.unsaid = 0 then askForNumbers() else m.poll.control = "start"
        return
    end if
    if isLast or door.quiet.totalMilliseconds() >= 6000
        if door.enough = true or people.count() = 1
            enterGuests()
            return
        end if
        door.leaving = true
    else if door.enough = true
        enterGuests()
        return
    end if
    m.poll.control = "start"
end sub

' Each of them once, and whoever was chosen first on the phone comes first.
function guestsIn(door as object) as object
    people = []
    if door.numbers = invalid then return people
    known = {}
    for each number in door.numbers
        if number.account <> invalid and known[number.account.userId] = invalid
            known[number.account.userId] = true
            people.push(number.account)
        end if
    end for
    return people
end function

' Somebody goes back while others were let in already, or are about to be.
sub leaveGuests(people as object, isEntering as boolean)
    if isEntering then m.leaving = {turn:m.turn, server:m.server, serverId:m.serverId, serverName:m.serverName}
    isChanged = false
    for each person in people
        index = personIndex(m.people,person)
        if index < 0
            sendAway(person)
        else
            ' The server has ended the sign-in that they had here.
            m.people[index].token = person.token
            if m.current <> invalid and samePerson(m.people[index],m.current)
                m.current = m.people[index]
                m.token = person.token
            end if
            isChanged = true
        end if
    end for
    if isChanged then m.top.request = {kind:"preferences", turn:m.turn, people:m.people}
end sub

sub enterGuests()
    people = guestsIn(m.door)
    m.turn++
    m.door.proof = true
    waitForLate(people)
    saveNext({people:people, watcher:people[0], isComplete:true})
end sub

' Takes the place of the number. Returns the button that waits for nobody else.
function drawGuests(people as object, x as float, y as float) as object
    s = m.s
    label(m.page,m.words.guests_arrived,x,y,s.codeWidth,m.t.heading)
    y += m.t.heading.fontSize * m.t.heading.height + s.guestGap
    columns = int((s.codeWidth + s.guestSpace) / (s.guestWidth + s.guestSpace))
    height = m.t.label.fontSize * m.t.label.height
    extent = 0
    for i = 0 to people.count() - 1
        if i > 0 and i mod columns = 0
            y += extent + s.guestRows
            extent = 0
        end if
        person = people[i]
        start = x + (i mod columns) * (s.guestWidth + s.guestSpace)
        mask = cutOut(m.page,start + (s.guestWidth - s.guestFace) / 2,y,s.guestFace,s.guestFace,"guestFace")
        showInitial(drawInitial(mask,0,0,s.guestFace),person.serverId,person.userId,person.name)
        if person.face <> invalid then loadPicture(picture(mask,0,0,s.guestFace,s.guestFace),"/UserImage?userId=" + person.userId + "&tag=" + person.face + "&",true)
        top = y + s.guestFace + s.guestName
        for each line in storyLines(person.name,s.guestWidth,2,m.t.label)
            label(m.page,line,start,top,s.guestWidth,m.t.label).horizAlign = "center"
            top += height
        end for
        if top - y > extent then extent = top - y
    end for
    return actionButton(m.page,{label:m.words.continue},x,y + extent + s.guestGap)
end function

' Whoever is let in after the page has closed joins the others, for as long as the server keeps the numbers.
sub waitForLate(people as object)
    endLate()
    left = []
    for each number in m.door.numbers
        if number.open then left.push(number)
    end for
    if left.count() = 0 then return
    if m.lateSerial = invalid then m.lateSerial = 0
    m.lateSerial++
    known = {}
    for each person in people
        known[person.userId] = true
    end for
    timer = m.top.createChild("Timer")
    timer.duration = 5
    timer.repeat = true
    timer.observeField("fire","askForLate")
    timer.control = "start"
    m.late = {serial:m.lateSerial, server:m.server, serverId:m.serverId, serverName:m.serverName, numbers:left, known:known, arrived:[], unsaid:0, timer:timer, clock:CreateObject("roTimespan")}
end sub

sub endLate()
    if m.late = invalid then return
    m.late.timer.control = "stop"
    m.top.removeChild(m.late.timer)
    m.late = invalid
end sub

sub askForLate()
    late = m.late
    if late = invalid then return
    addLate()
    if late.unsaid > 0 then return
    for i = 0 to late.numbers.count() - 1
        if late.numbers[i].open and late.unsaid < 2
            late.unsaid++
            sendLate("latePoll","/QuickConnect/Connect?secret=",i,late.numbers[i].secret)
        end if
    end for
    if (late.unsaid = 0 and late.arrived.count() = 0) or late.clock.totalMilliseconds() > 600000 then endLate()
end sub

sub sendLate(kind as string, path as string, index as integer, secret as string)
    request = {kind:kind, turn:m.late.serial, index:index, url:m.late.server + path, auth:authorization("")}
    if kind = "latePoll" then request.secret = secret else request.body = {Secret:secret}
    m.top.request = request
    m.top.request = {}
end sub

sub lateReply(reply as object, ok as boolean)
    late = m.late
    if late = invalid or reply.turn <> late.serial then return
    late.unsaid--
    number = late.numbers[reply.index]
    if ok and reply.kind = "lateIn"
        number.open = false
        late.arrived.push(newAccount(reply.data, late))
        addLate()
    else if ok and reply.data.authenticated = true
        late.unsaid++
        sendLate("lateIn","/Users/AuthenticateWithQuickConnect",reply.index,number.secret)
    else if not ok and reply.status = 404
        number.open = false
    else if not ok and reply.status >= 200
        endLate()
    end if
end sub

' Waits while other changes to the people are being saved.
sub addLate()
    if m.change <> invalid then return
    while m.late.arrived.count() > 0
        account = identityFor(m.people,m.late.arrived.shift())
        m.people = rememberPerson(m.people,account)
        ' The server has ended the sign-in that they had here.
        if m.current <> invalid and samePerson(account,m.current)
            m.current = account
            m.token = account.token
        end if
        m.top.request = {kind:"preferences", turn:m.turn, people:m.people}
        if m.late.known[account.userId] = invalid then notify(m.words.guests_late.replace("{name}",account.name))
        m.late.known[account.userId] = true
        if m.pageName = "people" then backToPeople()
    end while
end sub
