' Keep in step with conformance/address_candidates.json.
function addressCandidates(input as string) as object
    typed = CreateObject("roRegex", "/+$", "").replace(input.trim(), "")
    parts = CreateObject("roRegex", "^(?:(https?)://)?(\[[0-9a-f:]+\]|[a-z0-9_.-]+)(?::([0-9]+))?(/[^/?#\s][^?#\s]*)?$", "i").match(typed)
    if parts.count() = 0 then return []
    scheme = lcase(parts[1])
    host = lcase(parts[2])
    port = parts[3]
    path = parts[4]
    if port <> ""
        if val(port) < 1 or val(port) > 65535 then return []
        port = ":" + port.toInt().toStr()
    end if
    http = "http://" + host
    https = "https://" + host
    usual = http + ":8096" + path
    if port <> ":80" then http += port
    if port <> ":443" then https += port
    http += path
    https += path
    if scheme = "https" then return [https]
    if scheme = "http" and port <> "" then return [http]
    if scheme = "http" then return [http, usual]
    if port <> "" then return [http, https]
    localName = CreateObject("roRegex", "\.(local|lan|home|internal|localdomain|home\.arpa)$", "")
    privateIp = CreateObject("roRegex", "^(10|127|169\.254|192\.168|172\.(1[6-9]|2\d|3[01]))\.[\d.]+$", "")
    if instr(1, host, ".") = 0 or localName.isMatch(host) or privateIp.isMatch(host) then return [usual, http, https]
    return [https, usual, http]
end function

''' Why nobody can sign in there. Empty when somebody can.
function serverProblem(status as integer, data as dynamic, words as object) as string
    if status = 503 then return words.connect_error_not_ready
    if status < 200 then return words.connect_error_unreachable
    if not isMap(data) then return words.connect_error_not_jellyfin
    parts = data.version.split(".")
    if val(parts[0]) < 10 or (val(parts[0]) = 10 and (parts[1] = invalid or val(parts[1]) < 11)) then return words.connect_error_too_old
    if data.startupWizardCompleted <> true then return words.connect_error_not_set_up
    return ""
end function

function serverName(name as dynamic, address as string) as string
    if usableText(name) then return name
    return address
end function

' The servers to choose from: those somebody here is signed in to, those that answered at home, and any other.
function serverRows(people as object, found as object, words as object) as object
    rows = []
    known = {}
    for each person in people
        id = person.server
        if knownServer(person) then id = person.serverId
        if known[id] <> invalid then continue for
        known[id] = {key:"server", icon:"server", name:serverName(person.serverName,person.server), detail:person.server, address:person.server, id:id}
        rows.push(known[id])
    end for
    for each server in found
        if known[server.id] = invalid
            rows.push({key:"server", icon:"server", name:server.name, detail:server.address, address:server.address})
        else if known[server.id].address <> server.address
            known[server.id].moved = server.address
        end if
    end for
    rows.push({key:"typed", icon:"add", name:words.connect_enter_address, detail:words.connect_enter_address_detail})
    return rows
end function

' What the QR code for signing in says, as DeviceRequest in packages/core. A phone opens the app with it.
function deviceRequest(server as string, numbers as object, serverId as string) as string
    facts = "?code=" + numbers[0]
    if numbers.count() > 1
        more = []
        more.append(numbers)
        more.delete(0)
        facts += "&more=" + more.join("")
    end if
    return "https://everyfin.org/in#" + server + facts + "&at=" + left(serverId, 8).encodeUriComponent() + "&on=Roku"
end function

' Those the server has given. The first is the one that people type.
function saidNumbers(numbers as object) as object
    said = []
    for each number in numbers
        if number.code <> invalid then said.push(number.code)
    end for
    return said
end function
