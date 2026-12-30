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
    hour = now.getHours()
    minutes = ":" + right("0" + now.getMinutes().toStr(), 2)
    format = setting(m.current,"clock")
    if format = "hours12" or (format = "automatic" and m.systemTwelve = true)
        pattern = m.words.time_am
        if hour >= 12 then pattern = m.words.time_pm
        return pattern.replace("{time}",((hour+11) mod 12+1).toStr()+minutes)
    end if
    return right("0"+hour.toStr(),2)+minutes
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

function voiceField(parent as object, width as float) as dynamic
    remote = CreateObject("roRemoteInfo")
    if remote = invalid or not remote.hasFeature("voicecapture",-1) then return invalid
    field = parent.createChild("VoiceTextEditBox")
    if field = invalid then return invalid
    field.width = width * m.scale
    field.height = m.s.searchLine * m.scale
    field.textColor = m.c.text
    field.hintTextColor = m.c.textMuted
    field.backgroundUri = "pkg:/images/search-line-" + m.density + ".png"
    field.hintText = m.words.search
    field.maxTextLength = 96
    field.clearOnDownKey = false
    field.active = true
    field.voiceEntryType = "generic"
    field.voiceEnabled = true
    return field
end function
