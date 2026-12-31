sub showTitle()
    newPage("title")
    s = m.s
    if m.details = invalid
        m.details = {section:0, action:0, rows:[]}
    end if
    m.details.shuffling = false
    m.details.loading = invalid
    m.details.enter = false
    if m.details.tabs <> invalid then m.details.tabs.column = m.details.chosen
    if m.item.type = "Season"
        drawSeason()
        return
    else if entryList(m.item)
        drawEntries()
        return
    else if recordPage(m.item)
        drawRecord()
        return
    else if personPage(m.item)
        drawPerson()
        return
    end if
    if m.details.castReady <> true
        m.details.castReady = true
        cast = castCards(m.item.people, m.words)
        if cast.count() > 0 then m.details.rows.push(titleRow("cast", m.words.cast_and_crew, "portrait", cast))
    end if
    titleWall()
    stack = place(m.page, "Group", 0, 0)
    stack.id = "details"
    content = place(stack, "Group", 0, 0)
    m.detailsView = {stack:stack, content:content, scroll:motion(stack.id), shelves:[], actionsTop:s.headingHeight, head:s.headingHeight + s.actionHeight + s.sectionGap, peek:s.peek}
    drawHeading(content)
    drawActions()
    drawChoices()
    if collectionPage(m.item) and m.details.rows.count() = 0
        text = m.words.nothing_in_it
        if m.collects = true then text = m.words.collection_empty_on_tv
        m.detailsView.empty = label(content, text, s.gutter, m.detailsView.head, s.titleWidth, m.t.heading)
        m.detailsView.empty.color = m.c.textMuted
    end if
    if m.details.book <> invalid then dropPending(m.details.book)
    layoutTitle()
    titleFace(content)
    requestRelated()
end sub

sub titleWall()
    s = m.s
    wall = picture(m.page, s.canvas.w - s.backdrop.w, 0, s.backdrop.w, s.backdrop.h)
    shown = m.item
    if collectionPage(shown) and backdropOf(shown) = "" then shown = m.details.target
    if personPage(shown) then shown = m.details.wall
    if setting(m.current,"backdrops") = "on" and shown <> invalid then loadPicture(wall, pictureOf(shown, "wall"))
    backdropFades()
end sub

' Something has come for the page. The remote stays where it is, and so does what is open over it.
sub redrawTitle()
    menu = m.menu
    spot = m.corner.spot
    key = m.detailsView.buttons[m.details.action].key
    showTitle()
    drawActions(key)
    if spot <> "" then goToCorner(spot)
    if menu = invalid or menu.ofSong = true then return
    m.page.appendChild(menu.root)
    m.menu = menu
    placeSign()
    paintLit()
    if menu.overCards then layoutCards()
end sub

sub titleFace(content as object)
    s = m.s
    x = s.canvas.w - s.gutter - s.avatar + s.border
    y = s.navTop + s.smallGap
    face = place(content, "Group", 0, 0)
    if m.pageName = "title" or topPage() <> invalid then newCorner(face)
    ownFace(cutOut(face, x, y, s.avatar, s.avatar, "avatar"), 0, 0)
    unnotedSign(face, x + (s.avatar - s.cornerWidth + s.gap) / 2 - s.gap - s.icon, y + (s.avatar - s.icon) / 2)
end sub

sub drawHeading(content as object)
    s = m.s
    item = m.item
    view = m.detailsView
    parent = place(content, "Group", 0, 0)
    view.heading = parent
    width = s.canvas.w - 2 * s.gutter
    view.about = aboutLines(item, m.words)
    view.hasStory = view.about.count() > 0
    story = item.overview
    colour = m.c.text
    if view.hasStory and (story = invalid or story = "")
        story = m.words.about_more
        colour = m.c.textMuted
    end if
    limit = 3
    tags = itemsOf(item.taglines)
    if item.type = "Episode" and tags.count() > 0 and tags[0] <> "" then limit = 2
    storyTop = s.storyTop + (3 - limit) * s.summaryLeading
    lines = storyLines(story, width, limit)
    view.highlight = raisedBox(parent, s.gutter - s.storyInset, storyTop - s.storySpace, width + 2 * s.storyInset, lines.count() * s.summaryLeading + 2 * s.storySpace)
    labels = storyLabels(parent, width, limit)
    for each node in labels
        node.color = colour
    end for
    putStory(labels, lines, storyTop)
    y = storyTop - s.factHeight - s.sectionGap + s.border
    label(parent, creditsLine(item, m.words), s.gutter, y, width, m.t.credit)
    y -= s.factHeight + s.lineInset
    badges = []
    if setting(m.current,"file_badges") = "on" then badges = fileBadges(item, m.words)
    if badges.count() > 0
        y -= s.badgeHeight - s.factHeight
        drawBadges(parent, badges, s.gutter, y, s.canvas.w - s.gutter)
        y -= s.factHeight + s.lineInset
    end if
    view.facts = factsLine(parent, s.gutter, y, width)
    updateEnding()
    timer = parent.createChild("Timer")
    timer.duration = 30
    timer.repeat = true
    timer.observeField("fire", "updateEnding")
    timer.control = "start"
    if tags.count() > 0 and tags[0] <> ""
        y -= s.summaryLeading + s.lineInset
        label(parent, tags[0], s.gutter, y, s.titleWidth, m.t.body, 1, true)
    end if
    name = item.name
    if item.type = "Episode" and item.seriesName <> invalid
        name = item.seriesName
        y -= m.t.heading.fontSize * m.t.heading.height + s.lineInset
        label(parent, item.name, s.gutter, y, s.titleWidth, m.t.heading)
    end if
    view.baseline = y - s.lineInset
    style = m.t.display
    if len(name) > s.longName then style = m.t.longTitle
    lines = storyLines(name, s.titleWidth, 3, style)
    view.title = place(parent, "Group", 0, 0)
    advance = style.fontSize * style.height
    ' Roku puts letters of this size lower than the other clients.
    y = view.baseline - lines.count() * advance - s.smallGap
    for each line in lines
        label(view.title, line, s.gutter, y, s.titleWidth, style)
        y += advance
    end for
    id = item.id
    tag = invalid
    if isMap(item.imageTags) then tag = item.imageTags.logo
    if item.parentLogoItemId <> invalid and item.parentLogoImageTag <> invalid
        id = item.parentLogoItemId
        tag = item.parentLogoImageTag
    end if
    if tag <> invalid
        logo = picture(parent, s.gutter, view.baseline - s.logoHeight, 0, 0)
        view.logo = logo
        logo.loadWidth = s.logoWidth * m.scale
        logo.loadHeight = s.logoHeight * m.scale
        logo.loadDisplayMode = "limitSize"
        logo.observeField("loadStatus", "logoReady")
        logo.uri = m.server + "/Items/" + id + "/Images/Logo?format=Png&tag=" + tag + "&maxWidth=" + logo.loadWidth.toStr() + "&maxHeight=" + logo.loadHeight.toStr()
    end if
end sub

sub drawBadges(parent as object, badges as object, x as float, y as float, right as float)
    s = m.s
    widths = []
    for each badge in badges
        widths.push(textWidth(badge.text, m.t.badge) + 2 * s.lineInset)
    end for
    for each index in fittingBadges(badges, widths, right - x, s.badgeGap)
        badge = badges[index]
        w = widths[index]
        cap = capsule(parent, x, y, w, s.badgeHeight, s.badgeRadius, badge.tone)
        caption = label(cap.group, badge.text, s.lineInset, s.smallGap, w - s.lineInset, m.t.badge)
        if badge.tone = "behindHdr" then caption.color = m.c.hdr
        if badge.tone = "behindCinemaSound" then caption.color = m.c.cinemaSound
        x += w + s.badgeGap
    end for
end sub

sub logoReady(event as object)
    view = m.detailsView
    if view = invalid or view.logo = invalid or not event.getRoSGNode().isSameNode(view.logo) then return
    logo = view.logo
    if logo.loadStatus <> "ready" then return
    rect = logo.boundingRect()
    if rect.width <= 0 or rect.height <= 0 then return
    factor = m.s.logoWidth * m.scale / rect.width
    if rect.height * factor > m.s.logoHeight * m.scale then factor = m.s.logoHeight * m.scale / rect.height
    logo.width = rect.width * factor
    logo.height = rect.height * factor
    logo.translation = [m.s.gutter * m.scale, view.baseline * m.scale - logo.height]
    view.title.visible = false
end sub

sub updateEnding()
    if m.pageName <> "title" or m.detailsView.facts = invalid then return
    seconds = 0
    if m.item.runTimeTicks <> invalid then seconds = int((m.item.runTimeTicks - resumeAt(m.item)) / 10000000#)
    hasBadges = setting(m.current, "file_badges") = "on" and playable(m.item)
    tellFacts(m.detailsView.facts, titleFacts(m.item, m.words, {ending:clockTime(invalid, seconds), badges:hasBadges}))
end sub

sub drawActions(selected = "" as string)
    if m.item.type = "Season"
        seasonActions()
        return
    end if
    view = m.detailsView
    if view.actions <> invalid then view.content.removeChild(view.actions)
    view.actions = place(view.content, "Group", 0, view.actionsTop)
    view.buttons = []
    x = m.s.gutter
    if recordPage(m.item)
        actions = recordActions(m.item, m.details.songs.count() > 0, m.words)
        actions.push({key:"more", icon:"more", label:""})
    else if personPage(m.item)
        actions = personActions()
    else
        actions = titleActions(m.item, m.words, m.details.target)
    end if
    for each action in actions
        if action.key = selected then m.details.action = view.buttons.count()
        control = actionButton(view.actions, action, x, 0)
        control.x = x
        view.buttons.push(control)
        x += control.width + m.s.actionSpace
    end for
    if m.details.action >= view.buttons.count() then m.details.action = 0
    highlightTitle()
end sub

' The remote brings along the buttons that there is no room for, as in button_row.dart.
sub bringAlong(row as object, control as dynamic)
    beyond = 0
    if control <> invalid and control.x <> invalid then beyond = intAtLeast(control.x + control.width - m.s.canvas.w + m.s.gutter, 0)
    row.translation = [-beyond * m.scale, row.translation[1]]
end sub

sub highlightTitle()
    view = m.detailsView
    for i = 0 to view.buttons.count() - 1
        focusAction(view.buttons[i], not inCorner() and m.details.section = 0 and m.details.inSongs <> true and m.details.inChoices <> true and i = m.details.action)
    end for
    if view.actions <> invalid then bringAlong(view.actions, view.buttons[m.details.action])
    lightChoices()
    if view.highlight <> invalid then view.highlight.visible = m.details.section < 0 and not inCorner()
    paintSongs()
end sub

sub layoutTitle()
    layoutSections(m.detailsView, m.details)
    highlightTitle()
end sub

' The rows below the buttons, on the page of a title and of a programme. Pages over each other number their shelves apart.
sub layoutSections(view as object, page as object, first = 0 as integer)
    s = m.s
    heights = []
    for each row in page.rows
        if row.kind = "seasons"
            heights.push(s.seasonHeight)
        else if row.book <> invalid
            heights.push(postersHeight(row))
        else if row.kind = "songs"
            heights.push(s.shelfTitle + row.items.count() * s.songRow + s.artistEnd)
        else
            heights.push(s[row.shape].h + s.rowExtra)
        end if
    end for
    offset = sectionOffset(heights, page.section, view.head, view.peek)
    view.content.translation = [0, -offset * m.scale]
    if view.offset <> invalid and offset <> view.offset then glide(view.stack, view.scroll, 0, offset - view.offset)
    view.offset = offset
    placeSign()
    y = view.head
    below = false
    for i = 0 to heights.count() - 1
        row = page.rows[i]
        if row.kind = "seasons" or row.kind = "songs"
            if row.kind = "seasons" then drawTabs()
            if view.shelves.count() = i then view.shelves.push(invalid)
            y += heights[i]
            continue for
        end if
        if row.book <> invalid
            layoutPosters(row, i, y, page.section = i + 1)
            y += heights[i]
            continue for
        end if
        if view.shelves.count() <= i then view.shelves.push(newShelf(view.content, first + i))
        shelf = view.shelves[i]
        shelf.area.visible = not below and i + 2 >= page.section
        if y - offset >= s.canvas.h then below = true
        if shelf.area.visible
            layoutShelf(shelf, row, i, y, page.section = i + 1)
        else
            clearShelf(shelf)
        end if
        y += heights[i]
    end for
end sub

function titleKey(key as string) as boolean
    if entryList(m.item) then return entriesKey(key)
    view = m.detailsView
    page = m.details
    if m.menu <> invalid then return menuKey(key)
    if page.shuffling = true and key <> "back" then return true
    if key = "back"
        leaveTitle()
        return true
    end if
    if key = "OK" and m.opened <> invalid and m.opened.totalMilliseconds() < 400 then return true
    if m.item.type = "Season" then return seasonKey(key)
    if page.section = 1 and page.tabs <> invalid and tabKey(key) then return true
    if recordPage(m.item) and recordKey(key) then return true
    if collectionPage(m.item) and collectionKey(key) then return true
    if page.inChoices = true and choiceKey(key) then return true
    if personPage(m.item) and workKey(key) then return true
    if key = "OK" or key = "play"
        if page.section > 0
            row = page.rows[page.section - 1]
            openRelated(row.items[row.column], key = "play")
        else if key = "play" and personPage(m.item)
            playSubject(m.item, false)
        else if key = "play"
            if playable(m.item) or page.target <> invalid then startFilm(false, page.target)
        else if page.section < 0
            tellStory()
        else
            runAction(view.buttons[page.action].key)
        end if
    else if key = "up" or key = "down"
        before = page.section
        hasChoices = page.choices <> invalid and page.choices.count() > 0
        if hasChoices and before = 0 and key = "down"
            page.inChoices = true
            highlightTitle()
            return true
        end if
        moveInTitle(page, key, view.buttons.count(), view.hasStory)
        page.inChoices = hasChoices and before = 1 and page.section = 0
        if page.section <> before
            layoutTitle()
        else if key = "up"
            enterCorner()
        end if
    else if key = "left" or key = "right"
        if page.section > 0
            row = page.rows[page.section - 1]
            previous = row.column
            moveInTitle(page, key, view.buttons.count(), view.hasStory)
            along(row, previous, view.shelves[page.section - 1])
            if row.kind = "episodes_in_season" then page.seasons[page.chosen].lastCard = {id:row.items[row.column].id}
        else
            moveInTitle(page, key, view.buttons.count(), view.hasStory)
            highlightTitle()
        end if
    else
        return false
    end if
    return true
end function

sub tellStory()
    if personPage(m.item)
        paragraphs = [m.item.overview]
        if m.detailsView.life.count() > 0 then paragraphs.unshift(m.detailsView.life.join(". "))
        tellInPanel(m.item.name, paragraphs)
    else
        tellInPanel(m.words.about_title, aboutLines(m.item, m.words))
    end if
end sub

sub runAction(key as string)
    if recordPage(m.item) and key <> "favorite"
        recordAction(key)
    else if collectionPage(m.item) and (key = "play" or key = "shuffle")
        playContents(key = "shuffle")
    else if key = "shuffle" and personPage(m.item)
        playSubject(m.item, true)
    else if key = "play" or key = "restart"
        startFilm(key = "restart", m.details.target)
    else if key = "shuffle"
        shuffleEpisodes()
    else if key = "more"
        special = invalid
        if m.item.type = "Season" then special = [likedChoice(m.item,m.words)]
        openCardMenu(m.item,m.item.id,special)
    else if key = "about"
        tellStory()
    else
        markTitle(m.item, key)
    end if
end sub

' One mark is on its way at a time. The page may be drawn again before the answer. After the next page nothing answers it.
sub markTitle(item as object, key as string)
    if m.marking <> invalid and m.marking.turn = m.turn then return
    change = markRequest(item, key)
    change.item = item
    change.turn = m.turn
    m.marking = change
    body = invalid
    if change.method = "POST" then body = {}
    ask("mark", change.path + "?userId=" + m.user, body, 0, change)
end sub
