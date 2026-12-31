' What the app did lately, for whoever runs the server. In memory only, as Journal in the client.
function newJournal() as object
    return {lines:[], size:0, added:0}
end function

sub writeLine(journal as object, stamp as string, text as string)
    line = stamp + " " + text
    if len(line) > 2000 then line = left(line, 2000)
    journal.lines.push(line)
    journal.size += len(line)
    journal.added++
    while journal.size > 60000
        journal.size -= len(journal.lines.shift())
    end while
end sub

' Addresses go as a whole. They name the server, and can hold a key to it or the sign-in of a provider of channels.
function withoutSecrets(text as string, server as string) as string
    address = CreateObject("roRegex", "[a-z][a-z0-9+.-]*://[^\s""']+", "i")
    secret = CreateObject("roRegex", "((?:api_?key|token|secret|searchterm|passw(?:or)?d|user_?name|pw|pin)[""']?\s*[:=]\s*)(?:""[^""]*""|'[^']*'|[^\s&,;}]+)", "i")
    text = secret.replaceAll(address.replaceAll(text, "…"), "\1…")
    host = server.split("://").peek().split("/")[0]
    for each name in [host, host.split(":")[0]]
        ' One such as nas can be a word or a part of one too.
        if instr(1, name, ".") > 0 or instr(1, name, ":") > 0 then text = text.replace(name, "…")
    end for
    return text
end function

' What has not been sent yet, after the number of lines there was no room for.
function journalPart(journal as object, cursor as integer, head = "" as string) as object
    text = head
    first = journal.added - journal.lines.count()
    if cursor < first
        text += "[" + (first - cursor).toStr() + " journal entries missing]" + chr(10)
        cursor = first
    end if
    ' A letter can become six bytes, and the server takes 256 KiB.
    while cursor < journal.added and len(text) < 38000
        text += journal.lines[cursor - first] + chr(10)
        cursor++
    end while
    return {text:text, cursor:cursor}
end function

' Only a fresh wish of an administrator counts, and one for a week at most.
function debugOffer(answer as dynamic) as dynamic
    if not isMap(answer) or not isMap(answer.features) then return invalid
    offer = answer.features.debug
    if not isMap(offer) or offer.on <> true or not knowsFirst(offer.v) then return invalid
    if not usableText(offer.period) or len(offer.period) > 64 or not usableText(offer.until) then return invalid
    remaining = offer.remainingMs
    if getInterface(remaining, "ifInt") = invalid and getInterface(remaining, "ifLongInt") = invalid then return invalid
    if remaining <= 0 or remaining > 604800000 then return invalid
    wish = {period:offer.period, remaining:remaining, until:offer.until, server:"of an unknown version"}
    if usableText(offer.server) then wish.server = offer.server
    return wish
end function

function knowsFirst(versions as dynamic) as boolean
    if type(versions) <> "roArray" then return false
    for each version in versions
        if version = 1 then return true
    end for
    return false
end function

' What is in a file, and why the server changes it if it does, in one line.
function describeFile(plan as object) as string
    file = plan.file
    parts = [file.container]
    for each stream in itemsOf(file.mediaStreams)
        about = []
        if stream.type = "Video"
            about = [stream.codec, stream.profile]
            if stream.width <> invalid and stream.height <> invalid then about.push(stream.width.toStr() + "x" + stream.height.toStr())
            about.push(stream.videoRangeType)
        else if stream.type = "Audio" and stream.index = plan.heard
            about = ["sound", stream.codec, stream.profile, stream.channelLayout]
        else if stream.type = "Subtitle" and stream.index = plan.shown
            about = ["subtitles", stream.codec]
        end if
        if about.count() > 0 then parts.push(spaced(about))
    end for
    if usableText(file.transcodingUrl)
        reasons = CreateObject("roRegex", "[?&]transcodereasons=([^&]+)", "i").match(file.transcodingUrl)
        if reasons.count() > 1 then parts.push("because of " + reasons[1].decodeUriComponent())
    end if
    return spaced(parts, ", ")
end function

function spaced(parts as object, between = " " as string) as string
    kept = []
    for each part in parts
        if usableText(part) then kept.push(part)
    end for
    return kept.join(between)
end function

' Every ten seconds during a video. The first look has nothing to count from.
function describePlayback(method as string, before as dynamic, now as object) as string
    incoming = "?"
    dropped = "?"
    if before <> invalid
        if before.received <> invalid and now.received <> invalid and now.at > before.at then incoming = int((now.received - before.received) * 1000# / (now.at - before.at)).toStr()
        if before.dropped <> invalid and now.dropped <> invalid and now.dropped >= before.dropped then dropped = (now.dropped - before.dropped).toStr()
    end if
    buffer = "?"
    if now.buffer <> invalid then buffer = int(now.buffer).toStr() + " s"
    return "Playback " + method + " at " + int(now.position).toStr() + " s, buffer " + buffer + ", incoming " + incoming + " bit/s, dropped " + dropped
end function
