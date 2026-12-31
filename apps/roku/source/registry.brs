' Flush commits all changes together. Restore the in-memory keys too if it fails.
function storePeople(registry as object, people as object) as boolean
    previous = registry.read("people")
    legacy = registry.read("account")
    suggested = registry.read("suggested")
    if suggested <> "" and not isAmong(people, parseJson(suggested).user) then registry.delete("suggested")
    ' What is suggested can be found again when there is no room for both.
    text = formatJson(people)
    if not registry.write("people", text) and not (registry.delete("suggested") and registry.write("people", text)) then return false
    removed = legacy <> "" and registry.delete("account")
    if (legacy = "" or removed) and registry.flush() then return true

    if previous = ""
        registry.delete("people")
    else
        registry.write("people", previous)
    end if
    if removed then registry.write("account", legacy)
    return false
end function

function isAmong(people as object, user as dynamic) as boolean
    for each person in people
        if person.userId = user then return true
    end for
    return false
end function
