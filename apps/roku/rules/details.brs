function clockLabel(seconds as integer) as string
    minutes = int(seconds / 60)
    tail = ":" + right("0" + (seconds mod 60).toStr(), 2)
    if minutes < 60 then return minutes.toStr() + tail
    return int(minutes / 60).toStr() + ":" + right("0" + (minutes mod 60).toStr(), 2) + tail
end function

function sectionOffset(heights as object, section as integer, head as integer, peek as integer) as integer
    if section <= 0 then return 0
    y = head - peek
    for i = 0 to section - 2
        y += heights[i]
    end for
    return y
end function

function creditsLine(item as object, words as object) as string
    parts = []
    genres = []
    for each genre in itemsOf(item.genres)
        if genres.count() < 3 then genres.push(genre)
    end for
    if genres.count() > 0 then parts.push(genres.join(", "))
    names = []
    for each person in itemsOf(item.people)
        if person.type = "Director" and person.name <> invalid and names.count() < 2 then names.push(person.name)
    end for
    if names.count() > 0 then parts.push(words.directed_by.replace("{names}", names.join(", ")))
    return parts.join("   ·   ")
end function

function fileOf(item as object) as object
    for each source in itemsOf(item.mediaSources)
        if item.sourceId = invalid or (source.id <> invalid and sameSource(source.id, item.sourceId)) then return source
    end for
    return item
end function

function codecName(codec as string) as string
    if lcase(codec) = "h264" then return "H.264"
    if lcase(codec) = "hevc" then return "HEVC"
    if lcase(codec) = "ac3" then return "Dolby Digital"
    if lcase(codec) = "eac3" then return "Dolby Digital Plus"
    return ucase(codec)
end function

function fileBadges(item as object, words as object) as object
    file = fileOf(item)
    badges = []
    video = invalid
    audio = invalid
    for each track in itemsOf(file.mediaStreams)
        if not isMap(track) then continue for
        if track.type = "Video" and video = invalid then video = track
        if track.type = "Audio" and (audio = invalid or track.index = file.defaultAudioStreamIndex) then audio = track
    end for
    if video <> invalid
        size = quality(video, words.filter_is_sd)
        if size <> "" then badges.push(size)
        if video.videoRangeType <> invalid and video.videoRangeType <> "SDR" and video.videoRangeType <> "Unknown" then badges.push(video.videoRangeType)
        if video.codec <> invalid then badges.push(codecName(video.codec))
    end if
    if audio <> invalid and audio.codec <> invalid
        sound = codecName(audio.codec)
        if audio.channels = 1 then sound += " " + words.mono
        if audio.channels = 2 then sound += " " + words.stereo
        if audio.channels = 6 then sound += " 5.1"
        if audio.channels = 8 then sound += " 7.1"
        badges.push(sound)
    end if
    parts = []
    if file.container <> invalid then parts.push(ucase(file.container.split(",")[0]))
    if file.bitrate <> invalid and file.bitrate > 0
        parts.push(rateText(file.bitrate))
    end if
    if parts.count() > 0 then badges.push(parts.join(" · "))
    return badges
end function

function titleActions(item as object, words as object, target = invalid as dynamic) as object
    actions = []
    empty = collectionPage(item) and target = invalid
    if collectionPage(item)
        if not empty
            actions.push({key:"play", icon:"play", label:words.play})
            actions.push({key:"shuffle", icon:"shuffle", label:words.shuffle})
        end if
    else if seriesTitle(item)
        if target <> invalid
            caption = words.play
            if item.type = "Series" and seasonPart(target) <> ""
                caption = words.play_episode
                if resumeAt(target) > 0 then caption = words.resume_episode
                caption = caption.replace("{episode}",seasonPart(target))
            end if
            actions.push({key:"play", icon:"play", label:caption})
            if item.type = "Series" and resumeAt(target) > 0 then actions.push({key:"restart", icon:"replay", label:words.play_from_start})
            actions.push({key:"shuffle", icon:"shuffle", label:words.shuffle})
        end if
    else if resumeAt(item) > 0
        time = clockLabel(int(resumeAt(item) / 10000000#))
        actions.push({key:"play", icon:"play", label:words.resume.replace("{position}", time)})
        actions.push({key:"restart", icon:"replay", label:words.play_from_start})
    else
        actions.push({key:"play", icon:"play", label:words.play})
    end if
    tick = "check"
    heart = "favoriteBorder"
    if isMap(item.userData)
        if item.userData.played = true then tick = "watched"
        if item.userData.isFavorite = true then heart = "favorite"
    end if
    if not empty then actions.push({key:"watched", icon:tick, label:words.watched})
    actions.push({key:"favorite", icon:heart, label:words.favorite})
    if aboutLines(item, words).count() > 0 or fileBadges(item, words).count() > 0 then actions.push({key:"more", icon:"more", label:words.more})
    return actions
end function

function markRequest(item as object, key as string) as object
    mark = item.userData
    if not isMap(mark) then mark = {}
    if key = "watched"
        id = item.id
        if item.sourceId <> invalid then id = item.sourceId
        path = "/UserPlayedItems/" + id
        remove = mark.played = true
    else
        path = "/UserFavoriteItems/" + item.id
        remove = mark.isFavorite = true
    end if
    method = "POST"
    if remove then method = "DELETE"
    return {method:method, path:path, value:not remove, key:key}
end function

function sharedQueries(item as object) as object
    groups = []
    if item.type <> "Movie" and item.type <> "Series" then return groups
    for each entry in itemsOf(item.genreItems)
        if validCard(entry) then groups.push({name:entry.name, kind:"genre", query:"genreIds=" + entry.id})
    end for
    for each entry in itemsOf(item.studios)
        if validCard(entry) then groups.push({name:entry.name, kind:"studio", query:"studioIds=" + entry.id})
    end for
    for each name in itemsOf(item.tags)
        if name <> "" then groups.push({name:name, kind:"tag", query:"tags=", tag:name})
    end for
    while groups.count() > 24
        groups.pop()
    end while
    return groups
end function

function sharedCards(groups as object, id as string, words as object) as object
    used = {}
    cards = []
    for each entry in groups
        candidate = invalid
        image = invalid
        for each item in itemsOf(entry.answer)
            if validCard(item) and item.id <> id
                if candidate = invalid then candidate = item
                if item.thumb <> invalid or item.backdrop <> invalid or (isMap(item.imageTags) and item.imageTags.thumb <> invalid) or itemsOf(item.backdropImageTags).count() > 0
                    if image = invalid then image = item
                    if used[item.id] = invalid
                        image = item
                        exit for
                    end if
                end if
            end if
        end for
        if image <> invalid then candidate = image
        if candidate <> invalid
            used[candidate.id] = true
            kind = words.genre
            if entry.kind = "studio" then kind = words.studio
            if entry.kind = "tag" then kind = words.tag
            count = entry.answer.totalRecordCount
            if count = invalid then count = itemsOf(entry.answer).count()
            text = words.titles_other
            if count = 1 then text = words.titles_one
            caption = kind + " · " + text.replace("{count}", count.toStr())
            cards.push({id:entry.kind + entry.name, query:entry.query, tag:entry.tag, name:entry.name, type:"Group", icon:entry.kind, example:candidate, caption:caption})
        end if
    end for
    return cards
end function

function castCards(people as dynamic, words as object) as object
    result = []
    for each person in itemsOf(people)
        if not validCard(person) then continue for
        caption = person.role
        if caption = invalid or caption = ""
            caption = ""
            if person.type = "Director" then caption = words.job_director
            if person.type = "Writer" then caption = words.job_writer
            if person.type = "Producer" then caption = words.job_producer
        end if
        result.push({id:person.id, name:person.name, type:"Person", primary:person.primaryImageTag, caption:caption})
    end for
    return result
end function

' The description is above the buttons. Each row remembers its own column.
sub moveInTitle(page as object, key as string, count as integer, hasStory as boolean)
    if key = "up"
        if page.section > 0 or (page.section = 0 and hasStory) then page.section--
    else if key = "down"
        if page.section < page.rows.count() then page.section++
    else if page.section > 0
        moveFocus(page.rows, page.section - 1, key)
    else if page.section = 0
        if key = "left" and page.action > 0 then page.action--
        if key = "right" and page.action + 1 < count then page.action++
    end if
end sub

function filmFacts(item as object, words as object, ending as string) as string
    parts = []
    if item.type = "Episode" then parts.push(seasonPart(item))
    if item.productionYear <> invalid then parts.push(item.productionYear.toStr())
    if item.type = "Series"
        if item.childCount <> invalid
            count = words.season_count_other
            if item.childCount = 1 then count = words.season_count_one
            parts.push(count.replace("{count}", item.childCount.toStr()))
        end if
    else if item.type <> "BoxSet" and item.runTimeTicks <> invalid and item.runTimeTicks > 0
        parts.push(durationText(item.runTimeTicks, words))
        parts.push(words.ends_at.replace("{time}",ending))
    end if
    if item.officialRating <> invalid and item.officialRating <> "" then parts.push(item.officialRating)
    if item.communityRating <> invalid then parts.push(item.communityRating.toStr())
    if item.type = "BoxSet" and item.childCount <> invalid
        count = words.items_other
        if item.childCount = 1 then count = words.items_one
        parts.push(count.replace("{count}", item.childCount.toStr()))
    end if
    return parts.join("     ")
end function

function titleRow(kind as string, title as string, shape as string, items as object) as object
    return {kind:kind, title:title, shape:shape, items:items, column:0}
end function

sub addFact(lines as object, heading as string, value as dynamic)
    if value <> invalid and value <> ""
        lines.push(heading)
        lines.push(value)
    end if
end sub

function aboutLines(item as object, words as object) as object
    lines = []
    tags = itemsOf(item.taglines)
    if tags.count() > 0 and tags[0] <> "" then lines.push(tags[0])
    if item.overview <> invalid and item.overview <> "" then lines.push(item.overview)
    if item.originalTitle <> item.name then addFact(lines, words.about_original_title, item.originalTitle)
    if item.premiereDate <> invalid then addFact(lines, words.about_released, releaseDate(item.premiereDate, words))
    for each job in [["Director",words.about_directors],["Writer",words.about_writers],["Creator",words.about_creators],["Composer",words.about_composers]]
        names = []
        for each person in itemsOf(item.people)
            if person.type = job[0] and person.name <> invalid then names.push(person.name)
        end for
        addFact(lines, job[1], names.join(", "))
    end for
    studios = []
    for each studio in itemsOf(item.studios)
        if studio.name <> invalid then studios.push(studio.name)
    end for
    addFact(lines, words.about_genres, itemsOf(item.genres).join(", "))
    addFact(lines, words.about_studios, studios.join(", "))
    addFact(lines, words.about_countries, itemsOf(item.productionLocations).join(", "))
    addFact(lines, words.about_tags, itemsOf(item.tags).join(", "))
    return lines
end function

' Keep mutable fields in ordinary, case-insensitive maps even for mixed-case JSON.
function editableTitle(dto as object) as object
    item = {}
    item.append(dto)
    data = {}
    if isMap(dto.userData) then data.append(dto.userData)
    item.userData = data
    return item
end function

sub applyMark(item as object, request as object)
    if request.key = "favorite"
        item.userData.isFavorite = request.value
    else
        item.userData.played = request.value
        item.userData.playbackPositionTicks = 0
    end if
end sub

sub updateCards(rows as object, item as object)
    for each row in rows
        for i = 0 to row.items.count() - 1
            card = row.items[i]
            if card.id = item.id and (playable(card) or seriesTitle(card) or collectionPage(card))
                card = editableTitle(card)
                card.userData = item.userData
                if item.runTimeTicks <> invalid then card.runTimeTicks = item.runTimeTicks
                row.items[i] = card
            end if
        end for
    end for
end sub

function releaseDate(stamp as string, words as object) as string
    months = [words.month_1, words.month_2, words.month_3, words.month_4, words.month_5, words.month_6,
        words.month_7, words.month_8, words.month_9, words.month_10, words.month_11, words.month_12]
    if len(stamp) < 10 then return stamp
    month = int(val(mid(stamp,6,2)))
    day = int(val(mid(stamp,9,2)))
    if month < 1 or month > 12 or day < 1 or day > 31 then return left(stamp,4)
    return words.date_day_first.replace("{day}",day.toStr()).replace("{month}",months[month - 1]).replace("{year}",left(stamp,4))
end function
