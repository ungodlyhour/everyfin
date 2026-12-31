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

' What the QR code for signing in says, as DeviceRequest in packages/core. A phone opens the app with it.
function deviceRequest(server as string, code as string, serverId as string) as string
    return "https://everyfin.org/in#" + server + "?code=" + code + "&at=" + left(serverId, 8).encodeUriComponent() + "&on=Roku"
end function
