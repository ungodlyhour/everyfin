' What this TV plays by itself, with what somebody leaves to the server.
function decodersHere() as object
    facts = capabilities(m.info)
    facts.drawn = hereSetting(m.here, "drawn_in_subtitles")
    facts.choices = conversionChoices(m.here)
    return facts
end function

' The line below the buttons of a title. It belongs to the same part of the page as these.
sub drawChoices()
    s = m.s
    view = m.detailsView
    if view.picks <> invalid then view.content.removeChild(view.picks)
    view.picks = invalid
    view.pickButtons = []
    m.details.choices = titleChoices(m.item, m.words, m.wishes, decodersHere())
    view.head = s.headingHeight + s.actionHeight + s.sectionGap
    if m.details.choices.count() = 0
        m.details.inChoices = false
        return
    end if
    view.head += s.choicesHeight
    if m.details.choice = invalid or m.details.choice >= m.details.choices.count() then m.details.choice = 0
    view.picks = place(view.content, "Group", 0, s.headingHeight + s.actionHeight)
    x = s.gutter - s.actionInset
    for each choice in m.details.choices
        control = actionButton(view.picks, choice, x, 0, true)
        view.pickButtons.push(control)
        x += control.width + s.quietGap
    end for
end sub

sub lightChoices()
    view = m.detailsView
    if view.pickButtons = invalid then return
    for i = 0 to view.pickButtons.count() - 1
        focusAction(view.pickButtons[i], m.details.inChoices = true and i = m.details.choice)
    end for
end sub

function choiceKey(key as string) as boolean
    page = m.details
    if key = "up"
        page.inChoices = false
    else if key = "down"
        if page.rows.count() = 0 then return true
        page.inChoices = false
        page.section = 1
        layoutTitle()
        return true
    else if key = "left"
        if page.choice > 0 then page.choice--
    else if key = "right"
        if page.choice + 1 < page.choices.count() then page.choice++
    else if key = "OK"
        choice = page.choices[page.choice]
        openMenu(choice.name, choice.options, choice.index)
        return true
    else
        return false
    end if
    highlightTitle()
    return true
end function

sub useChoice(option as object)
    if m.nowPlaying <> invalid and chosenInMore(option) then return
    if option.pick = "person"
        usePerson(option)
        return
    else if option.pick = "unnoted"
        switchUnnoted()
        return
    end if
    if m.pageName = "video"
        switchTrack(option)
        return
    end if
    if m.pageName = "error"
        tryWay(option.value)
        return
    end if
    if stationOn() and chosenInMore(option) then return
    pickOption(m.item, option)
    recallTracks(m.item)
    ' Each version has a place of its own to go on from.
    if option.pick = "version" then ask("versionPlace", "/Items/" + option.value + "?userId=" + m.user)
    showChosen()
end sub

sub placeOfVersion(data as dynamic)
    if not isMap(data) or data.id = invalid or m.item.sourceId = invalid or not sameSource(data.id, m.item.sourceId) then return
    takeVersion(m.item, data)
    showChosen()
end sub

sub showChosen()
    view = m.detailsView
    view.content.removeChild(view.heading)
    view.logo = invalid
    drawHeading(view.content)
    drawActions()
    drawChoices()
    layoutTitle()
end sub
