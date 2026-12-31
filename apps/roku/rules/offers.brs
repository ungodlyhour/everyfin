' What could be passed over in a video, and when the next one is offered: packages/core/lib/src/playback/offers.dart. Places are
' seconds.
function newOffers() as object
    return {found:[], parts:[], skipHidden:false, nextHidden:false, nextOffered:false}
end function

function partKinds() as object
    return ["Intro","Outro","Recap","Preview","Commercial"]
end function

function partSetting(kind as string) as string
    return "segment_"+lcase(kind)
end function

function samePart(a as dynamic, b as dynamic) as boolean
    if a = invalid or b = invalid then return a = invalid and b = invalid
    return a.kind = b.kind and a.first = b.first
end function

' Two detectors on a server find the same intro, and hardly ever agree about the second it starts.
function joinedParts(parts as object) as object
    parts.sortBy("first")
    joined = []
    for each part in parts
        same = invalid
        for each other in joined
            if other.kind = part.kind then same = other
        end for
        if same = invalid or same.last < part.first
            joined.push(part)
        else if part.last > same.last
            same.last = part.last
        end if
    end for
    return joined
end function

' What the server found.
sub useParts(offers as object, answer as dynamic)
    kinds = {}
    for each kind in partKinds()
        kinds[kind] = true
    end for
    found = []
    for each part in itemsOf(answer)
        if not isMap(part) or not usableText(part.type) or part.endTicks = invalid or kinds[part.type] = invalid then continue for
        first = 0#
        if part.startTicks <> invalid then first = part.startTicks/10000000#
        last = part.endTicks/10000000#
        if last > first then found.push({kind:part.type, first:first, last:last, guessed:false})
    end for
    offers.found = joinedParts(found)
    ' Whoever is in one of them already has not come from before it.
    if offers.known <> true then offers.last = invalid
    offers.known = true
end sub

' The names of the chapters fill in only the kinds that the server did not find.
sub nameParts(offers as object, chapters as dynamic, length as double, episode as boolean)
    known = {}
    parts = []
    for each part in offers.found
        known[part.kind] = true
        parts.push(part)
    end for
    for each part in namedParts(chapters, length, episode)
        if known[part.kind] = invalid then parts.push(part)
    end for
    offers.parts = joinedParts(parts)
end sub

function actionForPart(part as object, who as dynamic) as string
    return setting(who, partSetting(part.kind))
end function

' What only the name of a chapter says can mean something else.
function partAt(offers as object, at as double, who as dynamic) as dynamic
    found = invalid
    for each part in offers.parts
        if at < part.first or at >= part.last or actionForPart(part,who) = "none" then continue for
        if found = invalid or found.guessed or not part.guessed then found = part
    end for
    return found
end function

' Tells where somebody goes. Players may begin a little before that, and so outside of the part that is there.
sub jumpInOffers(offers as object, before as double, target as double, who as dynamic)
    found = partAt(offers, target, who)
    if target >= before and not samePart(found, offers.wanted) then found = invalid
    offers.wanted = found
end sub

' Whether nothing worth seeing comes after these credits. The length is 0 when nobody knows it.
function isLastPart(offers as object, part as object, length as double) as boolean
    if part.kind <> "Outro" or length <= 0 or part.last < length-10 then return false
    for each other in offers.parts
        if not samePart(other, part) and other.last > part.last then return false
    end for
    return true
end function

' What to offer at this place, or what to pass over without asking. The video has its length, whether it is an episode, and
' whether something follows that may be offered.
function followOffers(offers as object, at as double, video as object, who as dynamic) as object
    found = partAt(offers, at, who)
    before = offers.last
    ' Whoever goes back into a part wants to see it.
    entered = found <> invalid and not samePart(found, offers.current) and not samePart(found, offers.wanted) and (before = invalid or before <= found.first)
    offers.skipHidden = offers.skipHidden and samePart(found, offers.current)
    offers.current = found
    offers.last = at
    if entered and actionForPart(found, who) = "skip" and not found.guessed and found.last-found.first >= 1 then return {skipped:found}

    if video.following = true
        closing = false
        if found <> invalid then closing = isLastPart(offers, found, video.length)
        if closing or (video.episode and nearEnd(offers, at, video.length))
            offers.nextOffered = not offers.nextHidden
            if offers.nextHidden then return {}
            return {offer:{kind:"next"}}
        end if
    end if
    if found <> invalid and not offers.skipHidden and found.last-at >= 3 then return {offer:{kind:"skip", part:found}}
    return {}
end function

' How long before the end goes by how long this one is. Shorter ones get no offer.
function nearEnd(offers as object, at as double, length as double) as boolean
    lead = 0
    if length >= 600 then lead = 30
    if length >= 2400 then lead = 35
    if length >= 3000 then lead = 40
    remaining = length-at
    return lead > 0 and remaining <= lead and (remaining >= 20 or offers.nextOffered)
end function

' The next one is then not offered again during this video.
sub dismissOffer(offers as object, offer as object)
    if offer.kind = "next" then offers.nextHidden = true else offers.skipHidden = true
end sub

function sameOffer(a as dynamic, b as dynamic) as boolean
    if a = invalid or b = invalid then return a = invalid and b = invalid
    return a.kind = b.kind and a.id = b.id and samePart(a.part, b.part)
end function

function skipWords(kind as string, words as object) as string
    if kind = "Outro" then return words.skip_credits
    if kind = "Recap" then return words.skip_recap
    if kind = "Preview" then return words.skip_preview
    if kind = "Commercial" then return words.skip_commercial
    return words.skip_intro
end function

' The intro, the credits and so on, as far as the chapters are named after them, as in chapters.dart. For servers that find none.
function namedParts(chapters as dynamic, length as double, episode as boolean) as object
    parts = []
    all = itemsOf(chapters)
    for i = 0 to all.count()-1
        kind = invalid
        if isMap(all[i]) and usableText(all[i].name) then kind = kindOfChapter(all[i].name, episode)
        if kind = invalid then continue for
        first = chapterStart(all[i])
        last = length
        if i+1 < all.count() then last = chapterStart(all[i+1])
        ' Only the credits of a film take long, and then nothing follows them.
        likely = last-first <= 180 or (kind = "Outro" and last >= length-10)
        if last > first and likely then parts.push({kind:kind, first:first, last:last, guessed:true})
    end for
    return parts
end function

function chapterStart(chapter as dynamic) as double
    if isMap(chapter) and chapter.startPositionTicks <> invalid then return chapter.startPositionTicks/10000000#
    return 0#
end function

' In films only the whole, unambiguous names count. Roku only knows the small letters of English.
function chapterNames() as object
    return [
        {kind:"Intro", films:true, names:"opening credits|opening titles|main titles|title sequence"}
        {kind:"Outro", films:true, names:"credits|end credits|closing credits"}
        {kind:"Intro", names:"intro|introduction|opening|main title|opening title|OP|opening theme|opening song|opening sequence|theme song|intro sequence|intro theme|intro song"}
        {kind:"Outro", names:"outro|ending|end titles|closing titles|ED|ending theme|ending song|ending sequence|closing theme|outro sequence|outro theme|outro song"}
        {kind:"Intro", names:"vorspann|générique de début|sigla iniziale|заставка|Заставка|опенинг|Опенинг|introducción|créditos iniciales|abertura|créditos iniciais|オープニング|片头|片頭|片头曲|片頭曲"}
        {kind:"Outro", names:"abspann|générique de fin|sigla finale|титры|Титры|эндинг|Эндинг|créditos|créditos finales|encerramento|créditos finais|エンディング|片尾|片尾曲"}
        {kind:"Recap", names:"recap|previously|previously on"}
        {kind:"Preview", names:"preview|next time|next episode|次回予告"}
    ]
end function

function kindOfChapter(name as string, episode as boolean) as dynamic
    ' Numbers as well, as in OP1.
    between = CreateObject("roRegex","[\x00-\x40\x5b-\x60\x7b-\x7f]+","")
    parts = []
    for each part in between.replaceAll(name," ").trim().split(" ")
        if part <> "OP" and part <> "ED" then part = lcase(part)
        if part <> "" then parts.push(part)
    end for
    if episode and parts.count() > 0 and (parts[0] = "part" or parts[0] = "chapter") then parts.shift()
    if parts.count() = 0 then return invalid
    for i = 1 to parts.count()-1
        if parts[i] = "end" or parts[i] = "ends" or parts[i] = "stop" then return invalid
    end for
    ' The name of a song or series may follow "OP" or "Opening Theme". "Opening" alone could be "Opening Night".
    lead = parts[0]
    if parts.count() > 1 and lead <> "OP" and lead <> "ED" and parts[1] <> "start" then lead += " "+parts[1]
    whole = parts.join(" ")
    for each entry in chapterNames()
        if not episode and entry.films <> true then continue for
        for each known in entry.names.split("|")
            if known = whole or (episode and known = lead) then return entry.kind
        end for
    end for
    return invalid
end function
