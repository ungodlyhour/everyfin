' Flush commits all changes together. Restore the in-memory keys too if it fails.
function storePeople(registry as object, people as object) as boolean
    previous = registry.read("people")
    legacy = registry.read("account")
    if not registry.write("people", formatJson(people)) then return false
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
