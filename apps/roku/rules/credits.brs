' Who is in a title and who made it, as Credits in people.dart in packages/core: everybody once, with all they did, and the guests
' after the others.
function castCards(people as dynamic, words as object) as object
    cast = []
    guests = []
    known = {}
    for each person in itemsOf(people)
        if not validCard(person) or person.type = "Artist" or person.type = "AlbumArtist" then continue for
        isGuest = person.type = "GuestStar"
        key = person.id
        if isGuest then key += " guest"
        credit = known[key]
        if credit = invalid
            credit = {id:person.id, name:person.name, type:"Person", primary:person.primaryImageTag, roles:[], jobs:[]}
            known[key] = credit
            if isGuest then guests.push(credit) else cast.push(credit)
        end if
        if usableText(person.role) then addOnce(credit.roles, person.role)
        job = jobName(person.type, words)
        if job <> "" then addOnce(credit.jobs, job)
    end for
    cast.append(guests)
    for each credit in cast
        did = []
        did.append(credit.roles)
        did.append(credit.jobs)
        credit.caption = did.join(" / ")
    end for
    return cast
end function

sub addOnce(texts as object, text as string)
    for each known in texts
        if known = text then return
    end for
    texts.push(text)
end sub

' What somebody did besides acting: _describeJob in title_words.dart.
function jobName(kind as dynamic, words as object) as string
    if not usableText(kind) then return ""
    names = {Director:words.job_director, Writer:words.job_writer, Producer:words.job_producer, Composer:words.job_composer
        Creator:words.job_creator, Author:words.job_author, Editor:words.job_editor, Conductor:words.job_conductor
        Lyricist:words.job_lyricist, Arranger:words.job_arranger, Engineer:words.job_engineer, Mixer:words.job_mixer
        Remixer:words.job_mixer, Illustrator:words.job_illustrator, Penciller:words.job_illustrator, Inker:words.job_illustrator
        CoverArtist:words.job_illustrator, Colorist:words.job_colourist, Letterer:words.job_letterer
        Translator:words.job_translator, Narrator:words.job_narrator}
    name = names.lookupCI(kind)
    if name = invalid then return ""
    return name
end function

' Whether there is something to tell about what plays that is not on the screen already: hasStory in about_panel.dart.
function canTell(item as object) as boolean
    return usableText(item.overview) or itemsOf(item.people).count() > 0
end function

' An episode from a list knows less about itself than the server.
sub learnStory(item as object, answer as object)
    if not usableText(item.overview) then item.overview = answer.overview
    if itemsOf(item.people).count() = 0 then item.people = answer.people
end sub

' The rows of the panel about a title.
function creditRows(people as dynamic, words as object) as object
    rows = []
    for each credit in castCards(people, words)
        row = {id:credit.id, name:credit.name, picture:pictureOf(credit)}
        if credit.caption <> "" then row.detail = credit.caption
        rows.push(row)
    end for
    return rows
end function

' Each press goes on through the text, and after it to the next person: _onPress in about_panel.dart. "index" is -1 in the text,
' which "ends" that far down.
sub moveInStory(view as object, key as string, s as object)
    if key = "down" and view.index < 0 and view.offset + view.room < view.ends
        view.offset += s.aboutStep
    else if key = "down" and view.index + 1 < view.rows.count()
        view.index++
    else if key = "up" and view.index > 0
        view.index--
    else if key = "up" and view.index = 0
        view.index = -1
        view.offset = view.ends - view.room
    else if key = "up"
        view.offset -= s.aboutStep
    end if
    if view.index >= 0 then view.offset = view.ends + (view.index + .5) * s.aboutRow - view.room / 2
    most = view.ends + view.rows.count() * s.aboutRow - view.room
    if view.offset > most then view.offset = most
    if view.offset < 0 then view.offset = 0
end sub
