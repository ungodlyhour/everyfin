' The facts under a title. packages/core/lib/title_words.dart and format.dart have the same ones in the same order.
function shortFact(text as string, isRating = false as boolean) as object
    return {text:text, isRating:isRating}
end function

function textsOf(facts as object) as object
    texts = []
    for each fact in facts
        texts.push(fact.text)
    end for
    return texts
end function

' "S1 E2", or as much of it as is known.
function episodeCode(item as object) as string
    if item.type <> "Episode" and item.type <> "Program" and item.type <> "Recording" then return ""
    if item.indexNumber = invalid then return ""
    code = "E" + item.indexNumber.toStr()
    if item.indexNumberEnd <> invalid and item.indexNumberEnd <> item.indexNumber then code += "–" + item.indexNumberEnd.toStr()
    if item.parentIndexNumber = invalid then return code
    return "S" + item.parentIndexNumber.toStr() + " " + code
end function

' "2019", or for a series "2019–2023", and "2019–" while it goes on.
function yearsOf(item as object) as string
    if item.productionYear = invalid then return ""
    first = item.productionYear.toStr()
    if item.type <> "Series" then return first
    if item.status = "Continuing" then return first + "–"
    if not usableText(item.endDate) then return first
    last = left(item.endDate, 4)
    if last = first then return first
    return first + "–" + last
end function

function onServer(item as object) as boolean
    return item.type <> "Episode" or item.locationType <> "Virtual"
end function

function isToCome(item as object) as boolean
    return usableText(item.premiereDate) and guideTime(item.premiereDate) > CreateObject("roDateTime").asSeconds()
end function

function hasRuntime(item as object) as boolean
    return item.runTimeTicks <> invalid and item.runTimeTicks > 0
end function

' With one digit behind the point, as they stand on the server.
function ratingText(rating as dynamic, words as object) as string
    tenths = int(rating * 10 + 0.5)
    return int(tenths / 10).toStr() + words.decimal_separator + (tenths mod 10).toStr()
end function

sub addRatings(facts as object, item as object, words as object)
    if item.communityRating <> invalid and item.communityRating > 0 then facts.push(shortFact(ratingText(item.communityRating, words), true))
end sub

function firstVideo(file as object) as dynamic
    for each track in itemsOf(file.mediaStreams)
        if isMap(track) and track.type = "Video" then return track
    end for
    return invalid
end function

' What everyone calls the colours of a picture in HDR. Older servers only say that it is.
function coloursOf(video as object) as string
    kind = video.videoRangeType
    if kind = "HDR10" or kind = "HLG" then return kind
    if kind = "HDR10Plus" then return "HDR10+"
    if usableText(kind) and left(kind, 4) = "DOVI" and kind <> "DOVIInvalid" then return "Dolby Vision"
    if video.videoRange = "HDR" then return "HDR"
    return ""
end function

' The films in this row and the next whose colours nobody has said. The next is likely to be lit soon.
function unknownColours(rows as object, row as integer, known as object) as object
    ids = []
    for each index in [row,row + 1]
        if index >= rows.count() then exit for
        for each item in rows[index].items
            if item.width <> invalid and firstVideo(item) = invalid and not known.doesExist(item.id) then ids.push(item.id)
        end for
    end for
    return ids
end function

sub addPicture(facts as object, video as dynamic, words as object)
    if video = invalid then return
    for each text in [quality(video, words.filter_is_sd), coloursOf(video)]
        if text <> "" then facts.push(shortFact(text))
    end for
end sub

sub addKnown(facts as object, text as dynamic)
    if usableText(text) then facts.push(shortFact(text))
end sub

' Under the name of a card on Home.
function cardFacts(item as object, words as object) as object
    facts = []
    addKnown(facts, episodeCode(item))
    if item.productionYear <> invalid then facts.push(shortFact(item.productionYear.toStr()))
    if playable(item) and hasRuntime(item) then facts.push(shortFact(durationText(item.runTimeTicks, words)))
    addKnown(facts, item.officialRating)
    addRatings(facts, item, words)
    video = firstVideo(item)
    ' The plugin says only how large the picture is. Its colours come after (unknownColours).
    if video = invalid and item.width <> invalid then video = item
    addPicture(facts, video, words)
    return facts
end function

function counted(count as integer, one as string, other as string) as object
    return shortFact(countText(count, one, other))
end function

function countText(count as integer, one as string, other as string) as string
    text = other
    if count = 1 then text = one
    return text.replace("{count}", count.toStr())
end function

' On the page of a title. "ending" is when it would end, and with "badges" those say what the file is like.
function titleFacts(item as object, words as object, options as object) as object
    facts = []
    isHere = onServer(item)
    holds = item.type = "Series" or item.type = "Season" or item.type = "BoxSet" or item.type = "Playlist"
    timed = isHere and not holds and hasRuntime(item)
    addKnown(facts, episodeCode(item))
    if item.type = "Episode" and usableText(item.premiereDate)
        facts.push(shortFact(releaseDate(item.premiereDate, words)))
    else
        addKnown(facts, yearsOf(item))
    end if
    if timed then facts.push(shortFact(durationText(item.runTimeTicks, words)))
    addKnown(facts, item.officialRating)
    addRatings(facts, item, words)
    if item.criticRating <> invalid and item.criticRating > 0
        facts.push(shortFact(words.critics.replace("{percent}", int(item.criticRating + 0.5).toStr())))
    end if
    if item.childCount <> invalid
        if item.type = "Series" then facts.push(counted(item.childCount, words.season_count_one, words.season_count_other))
        if item.type = "BoxSet" or item.type = "Playlist" then facts.push(counted(item.childCount, words.items_one, words.items_other))
    end if
    if isHere and options.badges <> true
        video = firstVideo(fileOf(item))
        addPicture(facts, video, words)
        if video <> invalid and usableText(item.video3DFormat) then facts.push(shortFact("3D"))
    end if
    if not isHere
        if isToCome(item) then facts.push(shortFact(words.unaired)) else facts.push(shortFact(words.not_on_server))
    end if
    if timed then facts.push(shortFact(words.ends_at.replace("{time}", options.ending)))
    return facts
end function
