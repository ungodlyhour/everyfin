' Lets somebody search for subtitles, which the server then keeps with this version of a title: subtitle_files.dart.
sub findSubtitles(item as object, file as object)
    title = m.words.search_subtitles
    if m.languages = invalid then loadMenu(title, languagesRequest()) else openMenu(title, [])
    m.menu.finding = {item:item, file:file}
    if m.languages <> invalid then offerSearch()
end sub

' The next search starts at the language of the last one, because one is rarely enough.
sub offerSearch()
    choices = likelyLanguages([])
    wanted = m.searched
    if wanted = invalid and m.profile <> invalid then wanted = m.profile.subtitleLanguagePreference
    fillMenu(choices, placeIn(choices, wanted))
end sub

sub useFinding(finding as object, choice as object)
    if finding.language <> invalid
        notify(m.words.subtitles_fetching)
        path = "/Items/" + finding.file.id + "/RemoteSearch/Subtitles/" + choice.value.encodeUriComponent()
        changeCard("cardFile", path, invalid, finding, {method:"POST"})
        return
    end if
    m.searched = choice.value
    finding.language = choice.value
    loadMenu(m.words.search_subtitles, {kind:"found", path:"/Items/" + finding.file.id + "/RemoteSearch/Subtitles/" + choice.value})
    m.menu.finding = finding
end sub

sub foundReply(reply as object, ok as boolean)
    if m.menu = invalid or m.menu.serial <> reply.index then return
    if not ok
        menuFailed(reply.status)
        return
    end if
    choices = foundChoices(reply.data, m.words)
    fillMenu(choices)
    if choices.count() = 0 then tellInPanel(m.words.search_subtitles, [m.words.nothing_found])
end sub

' The server looks for a new file by itself, a while after it was saved.
sub awaitFile(about as object)
    m.changeSerial++
    about.append({serial:m.changeSerial, tries:0})
    m.awaited.push(about)
    if m.arrivals = invalid
        m.arrivals = m.top.createChild("Timer")
        m.arrivals.duration = m.look.durations.subtitleArrival / 1000
        m.arrivals.repeat = true
        m.arrivals.observeField("fire", "lookForFiles")
    end if
    m.arrivals.control = "start"
    if about.deleted = true then askForFile(about)
end sub

sub lookForFiles()
    if m.awaited.count() = 0 then m.arrivals.control = "stop"
    for each about in m.awaited
        if about.asked <> true then askForFile(about)
    end for
end sub

sub askForFile(about as object)
    about.asked = true
    about.tries++
    ask("arrived", "/Items/" + about.item.id + "?userId=" + m.user, invalid, about.serial)
end sub

sub arrivedReply(reply as object, ok as boolean)
    for i = 0 to m.awaited.count() - 1
        about = m.awaited[i]
        if about.serial <> reply.index then continue for
        about.asked = false
        added = invalid
        if ok
            file = versionOf(reply.data, about.file.id)
            if file <> invalid then added = newFile(about.file, file)
        end if
        if ok and added = invalid and about.tries < m.look.limits.subtitleTries and about.deleted <> true then return
        m.awaited.delete(i)
        if ok then useFiles(reply.data, about.file.id)
        if about.deleted = true then return
        if added = invalid
            notify(m.words.subtitles_late)
            return
        end if
        if playsFile(about.file.id) then switchTrack({pick:"subtitles", value:added.index})
        notify(m.words.subtitles_added)
        return
    end for
end sub

function playsFile(id as string) as boolean
    return m.video <> invalid and m.controls <> invalid and sameSource(m.plan.file.id, id)
end function

' What the server read anew, wherever this title is shown.
sub useFiles(item as object, id as string)
    isOn = m.playItem <> invalid and m.playItem.id = item.id
    before = {}
    if isOn then before = fileOf(m.playItem)
    if playsFile(id) and versionOf(item, id) <> invalid
        before = m.plan.file
        file = {}
        file.append(before)
        file.mediaStreams = versionOf(item, id).mediaStreams
        m.plan.file = file
        m.plan.heard = renumbered(m.plan.heard, before, file)
        m.plan.shown = renumbered(m.plan.shown, before, file)
        m.plan.second = renumbered(m.plan.second, before, file)
        refreshTracks()
    end if
    ' Also while it is opened again.
    if isOn then takeFiles(m.playItem, item, before)
    for each previous in m.trail
        if previous.item <> invalid and previous.item.id = item.id then takeFiles(previous.item, item, fileOf(previous.item))
    end for
    if m.item = invalid or m.item.id <> item.id then return
    takeFiles(m.item, item, fileOf(m.item))
    if m.pageName = "title" and m.detailsView <> invalid then showChosen()
end sub

' What somebody chose stays chosen under its new number.
sub takeFiles(shown as object, item as object, before as object)
    shown.mediaSources = item.mediaSources
    if shown.picked = invalid or itemsOf(before.mediaStreams).count() = 0 then return
    picked = {}
    for each key in shown.picked
        picked[key] = renumbered(shown.picked[key], before, fileOf(shown))
    end for
    if picked.audio <> invalid and picked.audio < 0 then picked.delete("audio")
    shown.picked = picked
end sub

sub offerFiles(item as object, file as object)
    openMenu(m.words.delete_subtitles, fileChoices(file, m.words, m.wishes.subtitles.languages))
    m.menu.append({card:item, file:file})
end sub

sub askToDeleteFile(item as object, file as object, choice as object)
    title = m.words.delete_question.replace("{name}", choice.name)
    detail = countText(1, m.words.delete_detail_versions_one, m.words.delete_detail_versions_other)
    askQuestion(title, detail, [m.words.keep, m.words.delete])
    m.menu.append({card:item, file:file, track:choice})
end sub

sub removeFile(menu as object)
    about = {item:menu.card, file:menu.file, deleted:true, name:menu.track.name}
    changeCard("cardFileGone", "/Videos/" + menu.file.id + "/Subtitles/" + menu.track.index.toStr(), invalid, about, {method:"DELETE"})
end sub

sub filesChanged(reply as object, about as object, ok as boolean)
    if reply.kind = "cardFile"
        if ok then awaitFile(about) else notify(m.words.subtitles_refused)
    else if ok
        notify(m.words.deleted.replace("{name}", about.name))
        awaitFile(about)
    else
        notify(failureWords(reply.status, m.words))
    end if
end sub
