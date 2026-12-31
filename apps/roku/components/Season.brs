sub drawSeason()
    s = m.s
    page = m.details
    m.detailsView = {about:aboutLines(m.item,m.words), slots:[]}
    view = m.detailsView
    view.hasStory = view.about.count() > 0
    art = picture(m.page, s.gutter, s.titleTop, s.poster.w, s.poster.h)
    loadPicture(art, pictureOf(m.item, false))
    picture(m.page, s.gutter, s.titleTop, s.poster.w, s.poster.h, "poster-" + m.density)
    y = s.titleTop + s.poster.h + s.optionInset
    width = s.side - s.gutter
    if m.item.seriesName <> invalid then label(m.page, m.item.seriesName, s.gutter, y, width, m.t.small)
    y += s.factHeight
    label(m.page, m.item.name, s.gutter, y, width, m.t.title)
    y += s.titleTop
    count = page.episodes.items.count()
    what = m.words.episode_count_other
    if count = 1 then what = m.words.episode_count_one
    facts = what.replace("{count}", count.toStr())
    if m.item.productionYear <> invalid then facts = m.item.productionYear.toStr() + " · " + facts
    label(m.page, facts, s.gutter, y, width, m.t.small)
    view.actionsTop = y + s.factHeight + s.sectionGap
    seasonActions()
    x = s.side + s.splitGap
    width = s.canvas.w - x - s.gutter
    view.extent = s.episode.h + s.listExtra
    y = s.corner + s.listTop
    if count = 0 then label(m.page, m.words.library_empty, x, y, width, m.t.heading)
    while y < s.canvas.h and view.slots.count() < count
        slot = panel(m.page, x, y, width, s.episode.h + s.gap * 2)
        base = panel(slot, s.border, s.border, width - s.border * 2, s.episode.h + (s.gap - s.border) * 2)
        base.color = m.c.background
        photo = picture(slot, s.gap, s.gap, s.episode.w, s.episode.h)
        if m.smooth then picture(slot, s.gap, s.gap, s.episode.w, s.episode.h, "episode-" + m.density)
        leftEdge = s.gap + s.episode.w + s.sectionGap
        available = width - leftEdge - s.gap
        title = label(slot, "", leftEdge, s.gap, available, m.t.label)
        info = label(slot, "", leftEdge, s.gap + s.factHeight, available, m.t.small)
        story = label(slot, "", leftEdge, s.gap + s.factHeight * 2, available, m.t.small, 2)
        story.vertAlign = "top"
        tick = picture(slot, s.episode.w - s.tick, s.cardGap, s.tick, s.tick, "sign")
        label(tick, chr(m.icons.watched), 0, 0, s.tick, m.t.watched)
        view.slots.push({focus:slot,photo:photo,title:title,info:info,story:story,tick:tick})
        y += view.extent
    end while
    refreshSeason()
end sub

sub seasonActions()
    view = m.detailsView
    s = m.s
    if view.actions <> invalid then m.page.removeChild(view.actions)
    view.actions = place(m.page, "Group", s.gutter - s.optionInset, view.actionsTop)
    view.buttons = []
    for each action in titleActions(m.item, m.words, m.details.target)
        y = view.buttons.count() * s.optionHeight
        fill = panel(view.actions, 0, y, s.side - s.gutter + s.optionInset, s.optionHeight - s.smallGap)
        offset = (s.optionHeight - s.smallGap - s.icon) / 2
        glyph = label(fill, chr(m.icons[action.icon]), s.optionInset, offset, s.icon, m.t.icon)
        caption = label(fill, action.label, s.optionInset + s.icon + s.actionSpace, offset, s.side - s.gutter - s.icon - s.actionSpace, m.t.label)
        view.buttons.push({background:fill, glyph:glyph, caption:caption, key:action.key})
    end for
    refreshSeason()
end sub

sub refreshSeason()
    view = m.detailsView
    page = m.details
    for i = 0 to view.buttons.count() - 1
        action = view.buttons[i]
        active = not page.inList and i = page.action
        highlight(action, active)
        action.glyph.color = action.caption.color
        if not active then action.background.color = m.c.clear
    end for
    row = page.episodes
    first = row.column - view.slots.count() + 2
    if first + view.slots.count() > row.items.count() then first = row.items.count() - view.slots.count()
    if first < 0 then first = 0
    for i = 0 to view.slots.count() - 1
        slot = view.slots[i]
        slot.focus.color = m.c.clear
        if page.inList and row.column = first + i and m.menu = invalid then slot.focus.color = m.c.focus
        item = row.items[first + i]
        slot.tick.visible = isMap(item.userData) and item.userData.played = true
        if slot.id <> item.id
            slot.id = item.id
            loadPicture(slot.photo, pictureOf(item, true))
            write(slot.title, item.name)
            if item.indexNumber <> invalid then write(slot.title, item.indexNumber.toStr() + ". " + item.name)
            slot.info.text = ""
            if item.runTimeTicks <> invalid then slot.info.text = durationText(item.runTimeTicks, m.words)
            if item.premiereDate <> invalid then slot.info.text += " · " + releaseDate(item.premiereDate, m.words)
            write(slot.story, "")
            if item.overview <> invalid then write(slot.story, item.overview)
        end if
    end for
end sub

function seasonKey(key as string) as boolean
    page = m.details
    row = page.episodes
    if key = "left"
        page.inList = false
    else if key = "right"
        page.inList = row.items.count() > 0
    else if key = "OK" or key = "play"
        if page.inList
            openRelated(row.items[row.column], key = "play")
        else if key = "play"
            if page.target <> invalid then startFilm(false, page.target)
        else
            runAction(m.detailsView.buttons[page.action].key)
        end if
        return true
    else if key = "up" or key = "down"
        if page.inList
            if key = "up" and row.column > 0 then row.column--
            if key = "down" and row.column + 1 < row.items.count() then row.column++
        else
            if key = "up" and page.action > 0 then page.action--
            if key = "down" and page.action + 1 < m.detailsView.buttons.count() then page.action++
        end if
    else
        return false
    end if
    refreshSeason()
    return true
end function
