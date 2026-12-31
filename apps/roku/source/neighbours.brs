' Asks the home network for Jellyfin servers with the question of the server itself, as LanDiscovery in the client: three times,
' two seconds apart. The page asks again while there is none.
sub lookAround(delivery as object, request as object, port as object)
    endLook(delivery)
    delivery.look = {index:request.index, clock:CreateObject("roTimespan"), asked:0, port:port, seen:{}}
end sub

sub endLook(delivery as object)
    if delivery.look = invalid then return
    if delivery.look.socket <> invalid then delivery.look.socket.close()
    delivery.look = invalid
end sub

' What the page is to hear after this time, if anything.
function askNeighbours(look as object, elapsed as integer) as dynamic
    if elapsed < look.asked * 2000 then return invalid
    if look.asked = 3 then return {kind:"looked", index:look.index, status:200}
    look.asked++
    if look.socket = invalid then look.socket = askingSocket(look.port)
    ' Without a network the next time may do better.
    if look.socket <> invalid and look.socket.sendStr("who is JellyfinServer?") <= 0
        look.socket.close()
        look.socket = invalid
    end if
    return invalid
end function

function askingSocket(port as object) as dynamic
    socket = CreateObject("roDatagramSocket")
    own = CreateObject("roSocketAddress")
    own.setPort(0)
    everybody = CreateObject("roSocketAddress")
    everybody.setAddress("255.255.255.255:7359")
    if socket = invalid or not socket.setAddress(own) or not socket.setBroadcast(true) or not socket.setSendToAddress(everybody) then return invalid
    socket.setMessagePort(port)
    socket.notifyReadable(true)
    return socket
end function

function heardNeighbour(look as object, id as integer) as dynamic
    if look.socket = invalid or look.socket.getID() <> id or not look.socket.isReadable() then return invalid
    found = neighbourOf(look.socket.receiveStr(4096))
    if found = invalid or look.seen[found.id] <> invalid then return invalid
    look.seen[found.id] = true
    return {kind:"neighbour", index:look.index, status:200, data:found}
end function

' Anybody can answer, so it has to be the address of a web server at least.
function neighbourOf(text as string) as dynamic
    said = parseJson(text)
    if not isMap(said) or not usableText(said.id) or not usableText(said.name) or not usableText(said.address) then return invalid
    if not CreateObject("roRegex", "^https?://[^\s/?#]+", "i").isMatch(said.address) then return invalid
    return {id:said.id, name:said.name, address:said.address}
end function
