function knownServer(person as object) as boolean
    return getInterface(person.serverId,"ifString") <> invalid and person.serverId.trim() <> ""
end function

function identityFor(people as object, account as object) as object
    index = personIndex(people,account)
    if index >= 0
        for each key in ["pin","salt","pad","searches"]
            if people[index][key] <> invalid then account[key] = people[index][key]
        end for
    end if
    return account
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

function moveDigit(index as integer, key as string) as integer
    if key = "up" and index >= 3 then return index - 3
    if key = "down" and index = 6 then return 10
    if key = "down" and index < 9 then return index + 3
    if key = "right" and index mod 3 < 2 then return index + 1
    if key = "left" and index mod 3 > 0 and index <> 10 then return index - 1
    return index
end function
