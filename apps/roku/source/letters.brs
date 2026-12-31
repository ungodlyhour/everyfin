' Where a phone leaves the server and the people for this TV, as EntryWait and LetterKey in packages/core. It comes to a small
' web server here, or to our meeting point where Roku knows WebSockets. Only whoever has read the code on the screen can write
' or read such a letter.
sub waitForLetters(delivery as object, request as object, port as object)
    endLetters(delivery)
    key = newKey()
    ' No server was at the address that somebody has typed there. The page can send another one with this key.
    if request.again <> true then delivery.page = invalid
    if delivery.page <> invalid then delivery.page.next = pageWord("key", keyText(key))
    delivery.post = {
        index:request.index, device:request.device, key:key, name:letterName(key), port:port, clock:CreateObject("roTimespan")
        lines:{}, addresses:[], openAt:0, meetAt:0, canMeet:true, isMet:false
    }
end sub

sub endLetters(delivery as object)
    post = delivery.post
    if post = invalid then return
    if post.socket <> invalid then post.socket.close()
    for each id in post.lines
        post.lines[id].socket.close()
    end for
    if post.meeting <> invalid then post.meeting.close()
    delivery.post = invalid
end sub

' A letter counts once: a phone comes to every address of this TV at the same time.
sub bringLetter(scene as dynamic, delivery as object, reply as dynamic)
    if reply = invalid then return
    if reply.kind = "entry"
        delivery.page = invalid
        if reply.data.address <> invalid then delivery.page = {key:backKey(delivery.post.key), port:delivery.post.port, clock:CreateObject("roTimespan"), tries:0, send:postLetter}
        ' The phone still has to hear that its letter has arrived.
        if delivery.post.meeting <> invalid then delivery.parting = {meeting:delivery.post.meeting, clock:CreateObject("roTimespan")}
        delivery.post.meeting = invalid
        endLetters(delivery)
    else if delivery.page <> invalid and delivery.page.next <> invalid and reply.data.address <> ""
        tellPage(delivery, delivery.page.next)
        delivery.page.next = invalid
    end if
    if scene <> invalid then scene.reply = reply
end sub

' Our page on the web waits there after somebody has typed the address on it: EntryPage in packages/core. It hears where the
' server lets this TV in, or the key of the next code. A phone that sleeps may be back in a moment, so it is told again.
sub tellPage(delivery as object, word as string)
    if delivery.page = invalid then return
    delivery.page.append({word:word, tries:10, at:0})
end sub

sub tendPage(delivery as object, elapsed as integer)
    page = delivery.page
    if page = invalid or page.tries = 0 or elapsed < page.at then return
    if page.transfer <> invalid
        ' Nobody has said whether it was heard.
        page.transfer.asyncCancel()
        pageHeard(delivery, 0, elapsed)
        return
    end if
    page.at = elapsed + 4000
    page.transfer = page.send(page)
end sub

function postLetter(page as object) as dynamic
    if not sealLetter(page.key, page.word).writeFile("tmp:/letter") then return invalid
    transfer = CreateObject("roUrlTransfer")
    transfer.setMessagePort(page.port)
    transfer.setCertificatesFile("common:/certs/ca-bundle.crt")
    transfer.setUrl("https://meet.everyfin.org/" + letterName(page.key))
    transfer.asyncPostFromFile("tmp:/letter")
    return transfer
end function

' Once it has led somewhere the page is on its own.
sub pageHeard(delivery as object, status as integer, elapsed as integer)
    page = delivery.page
    page.transfer = invalid
    page.tries--
    page.at = elapsed + 2000
    if status >= 200 and status < 300 then page.tries = 0
end sub

' Written out, as Roku may write the names of an associative array small.
function pageWord(name as string, value as string) as string
    return "{" + chr(34) + name + chr(34) + ":" + formatJson(value) + "}"
end function

sub endParting(delivery as object)
    if delivery.parting = invalid or delivery.parting.clock.totalMilliseconds() < 1000 then return
    delivery.parting.meeting.close()
    delivery.parting = invalid
end sub

' Opens what is closed. A network can come later. Returns what the page is to hear, if anything.
function tendLetters(post as object, elapsed as integer) as dynamic
    for each id in post.lines.keys()
        if elapsed - post.lines[id].since > 10000 then dropLine(post, id)
    end for
    isNews = false
    if post.socket = invalid and elapsed >= post.openAt
        post.openAt = elapsed + 20000
        isNews = openBox(post) or post.said = invalid
    end if
    if post.canMeet and post.meeting = invalid and elapsed >= post.meetAt
        post.meetAt = elapsed + 20000
        meetPhones(post, elapsed)
    else if post.isMet and elapsed >= post.pingAt
        post.pingAt = elapsed + 30000
        post.meeting.sendPing("", 0)
    end if
    if isNews then return codeReply(post)
    return invalid
end function

' The page has no code while no phone could reach this TV.
function codeReply(post as object) as object
    address = ""
    if post.addresses.count() > 0 or post.isMet then address = entryAddress(post.key, post.device, post.addresses)
    post.said = address
    return {kind:"entryCode", index:post.index, status:200, data:{address:address, canMeet:post.canMeet}}
end function

function openBox(post as object) as boolean
    addresses = homeAddresses(CreateObject("roDeviceInfo").getIPAddrs())
    if addresses.count() = 0 then return false
    for attempt = 1 to 5
        ' Chosen here, as not every Roku says which one the system has chosen.
        number = 49151 + rnd(16384)
        socket = CreateObject("roStreamSocket")
        own = CreateObject("roSocketAddress")
        own.setPort(number)
        if socket.setAddress(own)
            socket.setMessagePort(post.port)
            socket.notifyReadable(true)
            if socket.listen(4)
                post.socket = socket
                for each address in addresses
                    post.addresses.push(address + ":" + number.toStr())
                end for
                return true
            end if
        end if
        socket.close()
    end for
    return false
end function

' A phone comes to no other address because of a code, see EntryCode in packages/core. The usual networks come first.
function homeAddresses(networks as object) as object
    found = []
    for each home in ["^192\.168\.", "^10\.", "^172\.(1[6-9]|2\d|3[01])\."]
        for each name in networks
            if found.count() < 2 and CreateObject("roRegex", home, "").isMatch(networks[name]) then found.push(networks[name])
        end for
    end for
    return found
end function

' What the event of a socket has brought: a letter that could be read, or invalid.
function heardLine(post as object, id as integer, elapsed as integer) as dynamic
    if post.socket <> invalid and post.socket.getID() = id
        if not post.socket.isReadable() then return invalid
        socket = post.socket.accept()
        if socket = invalid then return invalid
        ' Whoever only holds lines open keeps nobody else out.
        if post.lines.count() >= 8 then dropLine(post, oldestLine(post.lines))
        socket.setMessagePort(post.port)
        socket.notifyReadable(true)
        bytes = CreateObject("roByteArray")
        bytes.setResize(20480, false)
        post.lines[socket.getID().toStr()] = {socket:socket, bytes:bytes, used:0, since:elapsed}
        id = socket.getID()
    end if
    line = post.lines[id.toStr()]
    if line = invalid then return invalid
    while line.socket.isReadable()
        count = line.socket.receive(line.bytes, line.used, 20480 - line.used)
        if count <= 0
            dropLine(post, id.toStr())
            return invalid
        end if
        line.used += count
        part = postedLetter(line.bytes, line.used, post.name)
        if part.status = 404
            answerLine(post, id.toStr(), "404 Not Found")
            return invalid
        else if part.status = 200
            word = entryWord(openLetter(post.key, bytesOf(line.bytes, part.start, part.count)))
            if word = invalid
                answerLine(post, id.toStr(), "404 Not Found")
            else
                answerLine(post, id.toStr(), "204 No Content")
            end if
            return word
        end if
    end while
    return invalid
end function

sub answerLine(post as object, id as string, status as string)
    ending = chr(13) + chr(10)
    text = "HTTP/1.1 " + status + ending
    if left(status, 3) <> "204" then text += "Content-Length: 0" + ending
    post.lines[id].socket.sendStr(text + "Connection: close" + ending + ending)
    dropLine(post, id)
end sub

function oldestLine(lines as object) as string
    oldest = ""
    for each id in lines
        if oldest = "" or lines[id].since < lines[oldest].since then oldest = id
    end for
    return oldest
end function

sub dropLine(post as object, id as string)
    post.lines[id].socket.close()
    post.lines.delete(id)
end sub

' Where the letter is in what came so far. The status is 100 while there is more to come, and 404 for anything else than a letter.
function postedLetter(bytes as object, used as integer, name as string) as object
    head = ""
    for i = 0 to used - 1
        if i >= 4096 then return {status:404}
        if bytes[i] = 0 or bytes[i] > 126 then return {status:404}
        head += chr(bytes[i])
        if bytes[i] = 10 and right(head, 4) = chr(13) + chr(10) + chr(13) + chr(10)
            address = "POST /" + name + " HTTP/1."
            if left(head, len(address)) <> address then return {status:404}
            length = CreateObject("roRegex", "\ncontent-length:[ \t]*(\d{1,5})[ \t]*\r", "i").match(head)
            if length.count() = 0 or length[1].toInt() < 1 or length[1].toInt() > 16384 then return {status:404}
            if used < i + 1 + length[1].toInt() then return {status:100}
            return {status:200, start:i + 1, count:length[1].toInt()}
        end if
    end for
    return {status:100}
end function

sub meetPhones(post as object, elapsed as integer)
    meeting = CreateObject("roWebSocket")
    ' Roku has these only since version 16 of its system.
    if meeting = invalid
        post.canMeet = false
        return
    end if
    meeting.setMessagePort(post.port)
    meeting.setCertificatesFile("common:/certs/ca-bundle.crt")
    meeting.setUrl("wss://meet.everyfin.org/" + post.name)
    if meeting.open(0) then post.meeting = meeting
    post.pingAt = elapsed + 30000
end sub

' Returns the reply for the page, or invalid. The types are those of roWebSocketEvent.
function heardMeeting(post as object, id as integer, kind as integer, info as dynamic, elapsed as integer) as dynamic
    opened = 1
    closed = 2
    failed = 3
    text = 5
    if post.meeting = invalid or post.meeting.getSocketId() <> id then return invalid
    if kind = opened
        post.isMet = true
        if post.said = "" then return codeReply(post)
    else if kind = closed or kind = failed
        post.meeting.close()
        post.meeting = invalid
        post.isMet = false
        post.meetAt = elapsed + 20000
    else if kind = text and isMap(info) and usableText(info.text)
        said = parseJson(info.text)
        if not isMap(said) or not usableText(said.id) or not usableText(said.letter) then return invalid
        letter = CreateObject("roByteArray")
        letter.fromBase64String(said.letter)
        word = entryWord(openLetter(post.key, letter))
        isRead = "false"
        if word <> invalid then isRead = "true"
        ' Written out, as Roku may write the names of an associative array small.
        post.meeting.send("{" + chr(34) + "id" + chr(34) + ":" + formatJson(said.id) + "," + chr(34) + "isRead" + chr(34) + ":" + isRead + "}", 1000)
        if word <> invalid then return {kind:"entry", index:post.index, status:200, data:word}
    end if
    return invalid
end function

' What a phone may say: where the server is and who may be in, or only the address that somebody has typed.
function entryWord(text as string) as dynamic
    if left(text, 1) <> "{" then return invalid
    said = parseJson(text)
    if not isMap(said) then return invalid
    if usableText(said.serverId) and type(said.addresses) = "roArray" and type(said.secrets) = "roArray"
        word = {serverId:said.serverId, addresses:[], secrets:[]}
        for each address in said.addresses
            if usableText(address) and CreateObject("roRegex", "^https?://[^\s/?#]+", "i").isMatch(address) then word.addresses.push(CreateObject("roRegex", "/+$", "").replace(address, ""))
        end for
        for each secret in said.secrets
            if usableText(secret) then word.secrets.push(secret)
        end for
        if word.addresses.count() > 0 then return word
    else if usableText(said.address)
        return {address:said.address}
    end if
    return invalid
end function

' As EntryCode in packages/core. Behind a # no browser sends any of it to anyone.
function entryAddress(key as object, device as string, addresses as object) as string
    address = "https://everyfin.org/in#new?key=" + keyText(key) + "&id=" + device
    if addresses.count() > 0 then address += "&by=" + addresses.join(",")
    return address + "&on=Roku"
end function

function keyText(key as object) as string
    return key.toBase64String().replace("+", "-").replace("/", "_").replace("=", "")
end function

function newKey() as object
    info = CreateObject("roDeviceInfo")
    digest = CreateObject("roEVPDigest")
    digest.setup("sha256")
    drawn = CreateObject("roByteArray")
    drawn.fromHexString(digest.process(textBytes(info.getRandomUUID() + info.getRandomUUID())))
    return bytesOf(drawn, 0, 16)
end function

' Where they meet. It says nothing about the key.
function letterName(key as object) as string
    return lcase(left(sealerOf(key).process(textBytes("name")).toHexString(), 32))
end function

' For what is written back. Nobody can pass off a letter of one direction as one of the other.
function backKey(key as object) as object
    return bytesOf(sealerOf(key).process(textBytes("back")), 0, 16)
end function

' Letters come in steps of 1024, so that nobody sees how much is in one.
function sealLetter(key as object, text as string) as object
    plain = textBytes(text)
    while plain.count() mod 1024 <> 0
        plain.push(32)
    end while
    body = newKey()
    body.append(hideText(key, body, plain))
    body.append(sealerOf(sealerOf(key).process(textBytes("seal"))).process(bytesOf(body, 0, body.count())))
    return body
end function

' The same once more shows it again.
function hideText(key as object, nonce as object, text as object) as object
    hiding = sealerOf(sealerOf(key).process(textBytes("hide")))
    number = bytesOf(nonce, 0, 16)
    hidden = CreateObject("roByteArray")
    block = 0
    for start = 0 to text.count() - 1 step 32
        number[16] = 0
        number[17] = 0
        number[18] = block \ 256
        number[19] = block mod 256
        noise = hiding.process(number)
        for i = 0 to 31
            if start + i < text.count() then hidden.push(differing(text[start + i], noise[i]))
        end for
        block++
    end for
    return hidden
end function

' Empty when somebody without the key has written the letter, or changed it on its way.
function openLetter(key as object, letter as object) as string
    ending = letter.count() - 32
    if ending < 16 then return ""
    expected = sealerOf(sealerOf(key).process(textBytes("seal"))).process(bytesOf(letter, 0, ending))
    difference = 0
    for i = 0 to 31
        difference = difference or differing(letter[ending + i], expected[i])
    end for
    if difference <> 0 then return ""
    return hideText(key, letter, bytesOf(letter, 16, ending - 16)).toAsciiString().trim()
end function

function sealerOf(key as object) as object
    sealer = CreateObject("roHMAC")
    sealer.setup("sha256", key)
    return sealer
end function

' The bits that are not the same in both.
function differing(a as integer, b as integer) as integer
    return a + b - 2 * (a and b)
end function

function textBytes(text as string) as object
    bytes = CreateObject("roByteArray")
    bytes.fromAsciiString(text)
    return bytes
end function

function bytesOf(bytes as object, start as integer, count as integer) as object
    some = CreateObject("roByteArray")
    for i = start to start + count - 1
        some.push(bytes[i])
    end for
    return some
end function
