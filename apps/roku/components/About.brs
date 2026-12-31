' What a title is about and who is in it, beside the video that goes on: about_panel.dart in the client.
sub tellAbout(index = -1 as integer)
    s = m.s
    item = shownItem()
    openMenu(item.name, [])
    menu = m.menu
    room = menuRoom()
    window = place(menu.root, "Group", s.canvas.w - s.channelPanel + s.panelInset, menu.top)
    window.clippingRect = [0, 0, s.panelRow * m.scale, room * m.scale]
    strip = place(window, "Group", 0, 0)
    strip.id = "about"
    content = place(strip, "Group", 0, 0)
    view = {strip:strip, content:content, slide:motion(strip.id), room:room, index:index, offset:0, rows:creditRows(item.people, m.words)}
    view.ends = drawStory(content, item)
    view.list = newOptions(content, 0, view.ends, "aboutRow", s.panelRow, s.aboutRow)
    view.list.append({picture:"aboutPicture", sign:"person", beside:s.optionGap, apart:0, above:true, room:int(room / s.aboutRow) + 2})
    menu.about = view
    moveInStory(view, "", s)
    paintStory()
end sub

' Says how high it is.
function drawStory(parent as object, item as object) as float
    s = m.s
    x = s.optionInset
    width = s.panelRow - 2 * x
    y = 0
    for each line in storyLines(item.seriesName, width, 3, m.t.heading)
        label(parent, line, x, y, width, m.t.heading)
        y += m.t.heading.fontSize * m.t.heading.height
    end for
    if y > 0 then y += s.aboutGap
    facts = cardFacts(item, m.words)
    if facts.count() > 0
        tellFacts(factsLine(parent, x, y, width, m.t.small), facts)
        y += m.t.small.fontSize * m.t.small.height + s.aboutGap
    end if
    if usableText(item.overview)
        for each paragraph in item.overview.split(chr(10))
            for each line in storyLines(paragraph, width, len(paragraph) + 1)
                label(parent, line, x, y, width + s.gap, m.t.body)
                y += s.summaryLeading
            end for
            if paragraph.trim() = "" then y += s.summaryLeading
        end for
        y += s.aboutGap
    end if
    if y > 0 then y -= s.aboutGap
    return y + s.aboutFoot
end function

sub paintStory()
    s = m.s
    view = m.menu.about
    list = view.list
    list.first = intAtLeast(lesser(int((view.offset - view.ends) / s.aboutRow), view.rows.count() - list.room), 0)
    list.root.translation = [0, (view.ends + list.first * s.aboutRow) * m.scale]
    paintOptions(list, view.rows, view.index)
    view.content.translation = [0, -view.offset * m.scale]
    if view.shown <> invalid then glide(view.strip, view.slide, 0, view.offset - view.shown)
    view.shown = view.offset
end sub

function storyKey(key as string) as boolean
    view = m.menu.about
    if key = "OK"
        if view.index >= 0 then openPersonOver(view.rows[view.index].id)
        return true
    end if
    moveInStory(view, key, m.s)
    paintStory()
    return true
end function

' Covers the video, which waits and goes on afterwards: _showPerson in player_menu.dart.
sub openPersonOver(id as string)
    index = m.menu.about.index
    closeMenu()
    if stationOn() then behind = leaveSong() else behind = stepOutOfVideo()
    behind.index = index
    openOver(id, behind)
end sub

function stepOutOfVideo() as object
    behind = {page:"video", film:{}}
    for each key in ["playItem", "ofPage", "queue", "earlier", "earliest", "film"]
        behind.film[key] = m[key]
    end for
    if sleepsAfterThis() then behind.film.sleep = m.sleep
    putVideoAway()
    forgetQueue()
    dropWaiting()
    behind.serial = m.waits
    return behind
end function

' Something else plays now, so no video waits for anybody to come back.
sub dropWaiting()
    m.waits = nextSerial(m.waits)
end sub

sub backToVideo(behind as object)
    if m.waits <> behind.serial
        returnToTitle()
        return
    end if
    m.append(behind.film)
    m.storyAt = behind.index
    openAgain()
end sub
