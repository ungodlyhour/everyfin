function knownServer(person as object) as boolean
    return getInterface(person.serverId,"ifString") <> invalid and person.serverId.trim() <> ""
end function

function samePerson(a as object, b as object) as boolean
    if a.userId <> b.userId then return false
    if knownServer(a) and knownServer(b) then return a.serverId = b.serverId
    return a.server = b.server
end function

' Which of the colours for people without a photo, as Avatar in the client.
function personTone(serverId as dynamic, userId as string, count as integer) as integer
    total = 0
    for each part in [serverId, "/", userId]
        if part = invalid then continue for
        for i = 1 to len(part)
            total += asc(mid(part, i, 1))
        end for
    end for
    return total mod count
end function

' Who somebody is, to find them again at the next start.
function markOf(person as object) as string
    origin = person.server
    if knownServer(person) then origin = person.serverId
    return origin + "/" + person.userId
end function

function lastPerson(people as object, wanted as string) as integer
    for i = 0 to people.count()-1
        if markOf(people[i]) = wanted then return i
    end for
    return -1
end function

function initialOf(name as dynamic) as string
    if not usableText(name) then return ""
    return ucase(left(name.trim(), 1))
end function

function personIndex(people as object, account as dynamic) as integer
    if account = invalid then return -1
    for i = 0 to people.count()-1
        if samePerson(people[i],account) then return i
    end for
    return -1
end function

function identityFor(people as object, account as object) as object
    for each previous in people
        if not samePerson(previous,account) then continue for
        if isMap(previous.settings) then account.settings = newestChoices(previous.settings,account.settings)
        for each key in ["serverId","pad","searches","serverName","tracks","lists","playbackInfo"]
            if account.lookupCI(key) = invalid and previous.lookupCI(key) <> invalid then account[key] = previous.lookupCI(key)
        end for
        if account.pin = invalid and previous.pin <> invalid
            account.pin = previous.pin
            account.salt = previous.salt
        end if
    end for
    return account
end function

function rememberPerson(people as object, account as object) as object
    index = personIndex(people,account)
    if index < 0
        people.push(account)
    else
        people[index] = account
        for i = people.count()-1 to index+1 step -1
            if samePerson(people[i],account) then people.delete(i)
        end for
    end if
    return people
end function

function savedFaces(people as object) as object
    result = []
    for each person in people
        copy = {}
        copy.append(person)
        result = rememberPerson(result,identityFor(result,copy))
    end for
    return result
end function

function manageActions(person as object, words as object) as object
    actions = []
    if person.pin <> invalid
        actions.push({key:"set", label:words.pin_change, icon:"lock"})
        actions.push({key:"clear", label:words.pin_clear})
    else
        actions.push({key:"set", label:words.pin_set, icon:"lock"})
    end if
    actions.push({key:"remove", label:words.remove_person.replace("{device}",words.device_on_tv), icon:"signOut"})
    return actions
end function

' Everybody else here, then what is about the one who is watching: choosePerson in people_screen.dart.
function personChoices(people as object, current as object, about as object, words as object) as object
    choices = []
    for i = 0 to people.count() - 1
        person = people[i]
        if not samePerson(person, current) then choices.push({pick:"person", value:"watch", place:i, name:person.name, detail:person.serverName, face:person})
    end for
    choices.append(about)
    choices.push({pick:"person", value:"add", name:words.add_person, icon:"add"})
    choices.push({pick:"person", value:"manage", name:words.manage_people, icon:"person"})
    return choices
end function

' Below the nine digits are the zero and a wide key that takes the last one away.
function moveDigit(index as integer, key as string) as integer
    if key = "up" and index >= 3 then return index - 3
    if key = "down" and index = 8 then return 10
    if key = "down" and index < 8 then return index + 3
    if key = "right" and index mod 3 < 2 and index < 10 then return index + 1
    if key = "left" and index mod 3 > 0 then return index - 1
    return index
end function

' What a key does to the digits so far. Nothing when it is not for them.
function digitsAfter(digits as string, key as string, index as integer) as dynamic
    digit = key
    if left(key,4) = "Lit_" then digit = mid(key,5)
    if key = "OK" then digit = mid("1234567890",index+1,1)
    if key = "backspace" or (key = "OK" and index = 10) then return left(digits,len(digits)-1)
    if len(digit) = 1 and instr(1,"0123456789",digit) > 0 then return digits + digit
    return invalid
end function
