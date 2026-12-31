sub init()
    m.look = clientLook()
    m.c = m.look.palette
    m.s = m.look.sizes
    m.t = m.look.styles
    m.icons = m.look.icons
    m.top.backgroundColor = m.c.background
    m.top.backgroundUri = ""
    m.page = m.top.findNode("page")
    m.poll = m.top.findNode("poll")
    m.poll.observeField("fire", "pollCode")
    m.beacon = m.top.findNode("beacon")
    m.beacon.observeField("fire", "checkPictures")
    m.beat = m.top.findNode("beat")
    m.beat.observeField("fire", "debugBeat")
    m.again = m.top.findNode("again")
    m.again.duration = m.look.durations.retryDelay / 1000
    m.again.observeField("fire", "askMissing")
    m.words = parseJson(readAsciiFile("pkg:/words.json"))
    m.fonts = {}
    m.info = CreateObject("roDeviceInfo")
    m.refresh = false
    m.turn = 0
    m.menuSerial = 0
    m.tileSerial = 0
    m.changeSerial = 0
    m.changing = {}
    m.awaited = []
    m.locale = left(m.info.getCurrentLocale(),2)
    m.region = m.info.getCurrentLocale()
    m.systemTwelve = m.info.getClockFormat() = "12h"
    m.trail = []
    m.details = invalid
    m.rows = []
    m.find = invalid
    m.libraries = []
    m.grid = invalid
    m.memory = {}
    m.earlier = []
    m.loop = "off"
    m.earliest = invalid
    m.posters = []
    m.sending = false
    m.address = ""
    m.server = ""
    m.token = ""
    m.launched = false
    m.wishes = trackWishes()
    m.dialogOpen = false
    m.unnoted = false
    m.signs = []
    m.likes = {}
    m.persist = true
    m.person = 0
    m.management = -1
    m.top.setFocus(true)
end sub

sub begin()
    m.boot = m.top.boot
    fitSize()
    m.smooth = hasRoom(m.info.getModel())
    m.bar = -1
    m.people = m.boot.people
    if type(m.people) <> "roArray" then m.people = []
    m.here = m.boot.here
    if not isMap(m.here) then m.here = {}
    watchRest()
    m.people = savedFaces(m.people)
    '@trial if beginTrial() then return
    last = lastPerson(m.people,hereSetting(m.here,"last_person"))
    if m.people.count() = 1 or (last >= 0 and hereSetting(m.here,"ask_who") = "off")
        m.person = intAtLeast(last,0)
        choosePerson("watch")
    else if m.people.count() > 1
        showPeople()
    else
        signIn()
    end if
end sub

sub signIn()
    m.turn++
    m.door = invalid
    if not m.dialogOpen and not m.launched
        m.top.signalBeacon("AppDialogInitiate")
        m.dialogOpen = true
    end if
    showServers()
end sub

sub forgetAccount()
    if m.song <> invalid then stopSong()
    endJournal()
    m.turn++
    m.refresh = false
    m.lastStop = invalid
    m.retry = invalid
    m.parts = invalid
    m.playItem = invalid
    m.viewsTurn = invalid
    m.awaitingLibraries = false
    m.current = invalid
    m.sync = invalid
    m.options = invalid
    m.memory = {}
    m.suggested = invalid
    m.gathering = invalid
    m.features = invalid
    m.policy = invalid
    m.unnoted = false
    m.away = invalid
    m.line = invalid
    m.testing = invalid
    m.changing = {}
    m.awaited = []
    m.joining = invalid
    m.planning = invalid
    m.naming = invalid
    m.cameFrom = invalid
    m.peopleBehind = invalid
    m.token = ""
    m.user = invalid
    m.trail = []
    m.details = invalid
    m.rows = []
    m.find = invalid
    m.libraries = []
    m.grid = invalid
    m.item = invalid
    m.posters = []
end sub

' A list entry waits for OK to be let go, as holding it opens the menu.
sub holdOK(card = invalid as dynamic)
    dropHold()
    m.heldCard = card
    m.hold = m.top.createChild("Timer")
    m.hold.duration = m.look.durations.holdDelay/1000
    m.hold.observeField("fire","heldOK")
    m.hold.control = "start"
end sub

sub dropHold()
    if m.hold = invalid then return
    m.hold.control = "stop"
    m.top.removeChild(m.hold)
    m.hold = invalid
end sub

sub heldOK()
    if m.hold = invalid then return
    dropHold()
    if m.heldCard <> invalid then openCardMenu(m.heldCard,aboutHere(),specialHere()) else entryHeld()
end sub

function letGo(key as string) as boolean
    if key <> "OK" or m.hold = invalid then return false
    dropHold()
    if m.heldCard <> invalid then return pressKey(key)
    entryChosen()
    return true
end function

' The first page counts as shown once its pictures are here, or after a while.
sub beginLaunchClock()
    if m.launched or m.beaconClock <> invalid then return
    m.beaconClock = CreateObject("roTimespan")
    m.beacon.control = "start"
end sub

sub checkPictures()
    loaded = 0
    pending = 0
    for each poster in m.posters
        if poster.loadStatus = "ready"
            loaded++
        else if poster.loadStatus <> "failed"
            pending++
        end if
    end for
    if pending > 0 and m.beaconClock.totalMilliseconds() < 5000 then return
    m.beacon.control = "stop"
    if not m.launched
        m.top.signalBeacon("AppLaunchComplete")
        m.launched = true
    end if
    '@trial homeMeasured(loaded, pending)
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    touch()
    if wakes(key,press) then return true
    if m.pageName = "video" then return videoKey(key, press)
    if not press then return letGo(key)
    dropHold()
    ' The keys for playing are for what plays, whatever is lit.
    forMusic = key = "play" or key = "rewind" or key = "fastforward"
    if m.menu <> invalid and m.menu.ofSong = true and not forMusic then return menuKey(key)
    if m.song <> invalid and songKey(key) then return true
    if m.tv <> invalid and m.menu <> invalid then return liveKey(key)
    if m.change <> invalid
        if m.change.checking <> invalid and key = "back"
            leaveChange()
        else if m.pageName = "error"
            if key = "OK"
                savePeople(m.change)
            else if key = "back"
                leaveChange()
            end if
        end if
        return true
    end if
    if m.menu <> invalid
        if recordingMenuKey(key) then return true
        if m.menu.card <> invalid then return cardMenuKey(key)
        if m.pageName = "home" or m.menu.isPerson = true then return menuKey(key)
    end if
    if cornerKey(key) then return true
    ' On Home the star opens the menu of the person, and over a channel that of the Roku.
    if key = "OK" or (key = "options" and m.pageName <> "home" and not stationOn())
        card = litCard()
        if card <> invalid
            if key = "OK" then holdOK(card) else openCardMenu(card,aboutHere(),specialHere())
            return true
        end if
    end if
    return pressKey(key)
end function

function pressKey(key as string) as boolean
    if m.menu <> invalid and m.menu.seeks = true then return seekKey(key)
    if m.tv <> invalid then return liveKey(key)
    if m.pageName = "error" and troubleKey(key) then return true
    if m.pageName = "servers" then return serversKey(key)
    if m.pageName = "pin" then return pinKey(key)
    if m.pageName = "approve" then return approveKey(key)
    if m.pageName = "typing" then return typingKey(key)
    if m.pageName = "code" then return signInKey(key)
    if m.pageName = "title" then return titleKey(key)
    if m.pageName = "next" then return nextKey(key)
    if m.pageName = "search" then return searchKey(key)
    if m.pageName = "favorites" then return favoritesKey(key)
    if m.pageName = "library" then return libraryKey(key)
    if m.pageName = "settings" then return settingsKey(key)
    if m.pageName = "people" or m.pageName = "remove" then return peopleKey(key)
    if key = "back"
        m.retry = invalid
        if m.pageName = "loading" and m.asksOwn = m.turn
            leaveOwn()
            return true
        end if
        if m.pageName = "empty"
            showPeople()
            return true
        end if
        if m.pageName = "home"
            navigate(key)
            return true
        end if
        if m.pageName = "error" and m.grid = invalid and canForget(m.token, m.item, m.rows)
            showPeople()
            return true
        end if
        m.turn++
        inVideo = m.playItem <> invalid
        forgetQueue()
        if m.pageName = "loading" and not inVideo and m.rows.count() > 0
            leaveTitle()
        else if m.item = invalid and m.trail.count() > 0
            leaveTitle()
        else if m.pageName = "error" and not inVideo and m.item <> invalid and m.details = invalid
            leaveTitle()
        else if m.item <> invalid
            returnToTitle()
        else if m.find <> invalid
            showSearch()
        else if m.grid <> invalid
            showLibrary()
        else if m.rows.count() > 0
            drawHome()
        else if m.token = ""
            signIn()
        else
            return false
        end if
        return true
    end if
    if m.pageName = "home"
        if key = "options" or (key = "OK" and m.bar = 0)
            openPersonMenu()
        else if (key = "OK" or key = "play") and m.bar < 0
            m.opened = CreateObject("roTimespan")
            row = m.rows[m.row]
            chosen = row.items[row.column]
            if chosen.type = "Program" or chosen.type = "Audio" or isGrowing(chosen)
                openRelated(chosen,key = "play")
            else
                openTitle(homeTitle(chosen, row.kind, key = "play"), key = "play")
            end if
        else
            navigate(key)
        end if
    else if m.pageName = "error" and key = "options" and m.grid = invalid and canForget(m.token, m.item, m.rows)
        showPeople()
    else
        return false
    end if
    return true
end function
