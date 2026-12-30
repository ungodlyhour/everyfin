function capabilities(info as object) as object
    display = info.getDisplayProperties()
    video = {}
    video.h264 = info.canDecodeVideo({codec: "mpeg4 avc", profile: "high", level: "4.1"}).result
    video.hevc = info.canDecodeVideo({codec: "hevc", profile: "main"}).result
    '@trial video.av1 = info.canDecodeVideo({codec: "av1"}).result
    '@trial video.vp9 = info.canDecodeVideo({codec: "vp9"}).result
    audio = {}
    for each codec in ["aac", "ac3", "eac3", "mp3"]
        audio[codec] = 0
        if info.canDecodeAudio({codec: codec, chcnt: 2}).result then audio[codec] = 2
        if codec = "ac3" or codec = "eac3"
            if info.canDecodeAudio({codec: codec, chcnt: 6}).result then audio[codec] = 6
        end if
    end for
    uhd = left(info.getVideoMode(), 5) = "2160p" and info.canDecodeVideo({codec: "hevc", profile: "main", level: "5.1"}).result
    if uhd and info.getModelType() = "STB" then uhd = CreateObject("roHdmiStatus").isHdcpActive("2.2")
    return {
        video: video, audio: audio, uhd: uhd
        main10: info.canDecodeVideo({codec: "hevc", profile: "main 10"}).result
        hdr10: display.hdr10 = true, hlg: display.hlg = true, dolbyVision: display.dolbyVision = true
    }
end function

function authorization(token = invalid as dynamic) as string
    if token = invalid then token = m.token
    header = "MediaBrowser Client=""Everyfin"", Device=""Roku"", DeviceId=""" + m.boot.device + """, Version=""" + m.boot.version + """"
    if token <> "" then header += ", Token=""" + token + """"
    return header
end function

sub useServer(node as object, token = invalid as dynamic)
    agent = CreateObject("roHttpAgent")
    agent.setCertificatesFile("common:/certs/ca-bundle.crt")
    agent.addHeader("Authorization", authorization(token))
    node.setHttpAgent(agent)
end sub

function clockTime(stamp = invalid as dynamic, ahead = 0 as integer) as string
    now = CreateObject("roDateTime")
    now.mark()
    if stamp <> invalid then now.fromISO8601String(stamp)
    if ahead > 0 then now.fromSeconds(now.asSeconds() + ahead)
    now.toLocalTime()
    return now.getHours().toStr() + ":" + right("0" + now.getMinutes().toStr(), 2)
end function

function hasAirtime(item as object) as boolean
    if getInterface(item.startDate, "ifString") = invalid or getInterface(item.endDate, "ifString") = invalid then return false
    return len(item.startDate) >= 16 and len(item.endDate) >= 16
end function

function airing(item as object) as string
    if not hasAirtime(item) then return ""
    return clockTime(item.startDate) + "–" + clockTime(item.endDate)
end function

function elapsedShare(item as object) as double
    if item.type <> "Program" then return watchedFraction(item)
    if not hasAirtime(item) then return 0
    now = CreateObject("roDateTime")
    now.mark()
    when = now.asSeconds()
    now.fromISO8601String(item.startDate)
    first = now.asSeconds()
    now.fromISO8601String(item.endDate)
    last = now.asSeconds()
    if when <= first or when >= last then return 0
    return (when - first) / (last - first)
end function

function pinMark(salt as string, digits as string) as string
    digest = CreateObject("roEVPDigest")
    digest.setup("sha256")
    bytes = CreateObject("roByteArray")
    bytes.fromAsciiString(salt + ":" + digits)
    return digest.process(bytes)
end function
