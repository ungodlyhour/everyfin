function place(parent as object, kind as string, x as float, y as float) as object
    node = parent.createChild(kind)
    node.translation = [x * m.scale, y * m.scale]
    return node
end function

function label(parent as object, words as string, x as float, y as float, width as float, style as object, lines = 1 as integer, slanted = false as boolean) as object
    node = place(parent, "Label", x, y)
    node.width = width * m.scale
    node.height = int(style.fontSize * style.height * lines * m.scale + 1)
    node.vertAlign = "center"
    node.wrap = lines > 1
    node.maxLines = lines
    node.color = style.color
    key = style.fontWeight.toStr() + "-" + style.fontSize.toStr()
    if slanted then key += "-slanted"
    if m.fonts[key] = invalid
        font = CreateObject("roSGNode", "Font")
        font.uri = "pkg:/fonts/figtree-" + style.fontWeight.toStr() + ".ttf"
        if slanted then font.uri = "pkg:/fonts/figtree-slanted.ttf"
        if style.fontWeight = 0 then font.uri = "pkg:/fonts/icons.otf"
        font.size = int(style.fontSize * m.scale + 0.5)
        m.fonts[key] = font
    end if
    node.font = m.fonts[key]
    node.text = words
    return node
end function

function centred(words as string, y as integer, style as object, lines = 1 as integer) as object
    node = label(m.page, words, m.s.gutter, y, m.s.canvas.w - 2 * m.s.gutter, style, lines)
    node.horizAlign = "center"
    return node
end function

function picture(parent as object, x as float, y as float, w as float, h as float, path = "" as string) as object
    poster = place(parent, "Poster", x, y)
    poster.width = int(w * m.scale + 0.5)
    poster.height = int(h * m.scale + 0.5)
    if path <> ""
        poster.uri = "pkg:/images/" + path + ".png"
    else
        useServer(poster)
    end if
    return poster
end function

sub loadPicture(poster as object, path as string, transparent = false as boolean)
    poster.loadWidth = poster.width
    poster.loadHeight = poster.height
    poster.loadDisplayMode = "scaleToZoom"
    format = "Jpg"
    if transparent then format = "Png"
    url = m.server + path + "format=" + format + "&fillWidth=" + int(poster.width).toStr() + "&fillHeight=" + int(poster.height).toStr() + "&quality=86"
    if poster.uri <> url then poster.uri = url
end sub

function panel(parent as object, x as float, y as float, w as integer, h as integer) as object
    node = place(parent, "Rectangle", x, y)
    node.width = w * m.scale
    node.height = h * m.scale
    node.color = m.c.surface
    return node
end function

function button(words as string, x as float, y as float) as object
    background = panel(m.page, x, y, m.s.buttonWidth, m.s.buttonHeight)
    caption = label(background, words, 0, m.s.gap, m.s.buttonWidth, m.t.label)
    caption.horizAlign = "center"
    edge = picture(background,0,0,m.s.buttonWidth,m.s.navHeight,"button-" + m.s.buttonWidth.toStr())
    return {background: background, caption: caption, edge: edge}
end function

sub highlight(action as object, selected as boolean)
    if selected
        action.background.color = m.c.focus
        action.caption.color = m.c.onFocus
    else
        action.background.color = m.c.surfaceRaised
        action.caption.color = m.c.text
    end if
end sub

sub newPage(name as string)
    jot("Page " + name)
    if m.pageName = "servers" and name <> "servers" then m.top.request = {kind:"lookEnd"}
    m.top.setFocus(true)
    if m.keyboardView <> invalid
        m.keyboardView.delay.control = "stop"
        m.keyboardView = invalid
    end if
    m.poll.control = "stop"
    if m.page.getChildCount() > 0 then m.page.removeChildrenIndex(m.page.getChildCount(), 0)
    if m.launched then m.posters = []
    m.shelves = invalid
    m.stack = invalid
    m.scroll = invalid
    m.nextWall = invalid
    m.overlay = invalid
    m.fade = invalid
    m.blend = invalid
    m.faces = invalid
    m.actions = invalid
    m.avatar = invalid
    m.avatarEdge = invalid
    m.nav = invalid
    m.navRoot = m.page
    m.catalog = invalid
    m.backdrop = invalid
    m.delay = invalid
    m.focus = invalid
    m.heading = invalid
    m.subheading = invalid
    m.facts = invalid
    m.time = invalid
    m.summary = invalid
    m.connect = invalid
    m.selection = invalid
    m.counter = invalid
    m.menu = invalid
    m.lit = invalid
    m.pageName = name
    m.detailsView = invalid
    m.keyboard = invalid
    m.buttons = []
end sub

sub addressPage(message = "" as string)
    newPage("address")
    heading = label(m.page, m.words.server_address, m.s.gutter, m.s.titleTop, m.s.widestText, m.t.title)
    heading.color = m.c.accent
    if message <> "" then label(m.page, message, m.s.gutter, m.s.topBar, m.s.widestText, m.t.body)
    m.keyboard = place(m.page, "Keyboard", m.s.keyboardLeft, m.s.keyboardTop)
    m.keyboard.text = m.address
    m.connect = button(m.words.connect, m.s.keyboardLeft, m.s.connectTop)
    m.keyboard.setFocus(true)
end sub

sub waiting()
    newPage("loading")
    heading = centred(m.words.connecting + "…", m.s.canvas.h / 2 - m.s.titleTop, m.t.title)
    heading.color = m.c.accent
end sub

sub trouble(message as string)
    '@trial trialError(m.pageName)
    newPage("error")
    centred(message, m.s.rowsTop - m.s.topBar - m.s.cardGap, m.t.title, 2)
    if m.change = invalid and m.grid = invalid and canForget(m.token, m.item, m.rows) then centred("*  " + m.words.people_title, m.s.titleLine, m.t.label)
    highlight(button(m.words.try_again, (m.s.canvas.w - m.s.buttonWidth) / 2, m.s.rowsTop + m.s.navHeight), true)
end sub

sub selectButton(index as integer)
    m.selected = index
    for i = 0 to m.buttons.count() - 1
        highlight(m.buttons[i], i = index)
    end for
end sub

function textWidth(words as string, style as object) as integer
    widths = m.look.advances[style.fontWeight.toStr()]
    total = 0
    for i = 1 to len(words)
        code = asc(mid(words,i,1))
        if code < 32 or code > 126 then code = 110
        total += widths[code - 32]
    end for
    return int(total * style.fontSize / 1000 + 0.5)
end function

function capsule(parent as object, x as float, y as float, width as float, height as float, radius as float, tone as string) as object
    group = place(parent, "Group", x, y)
    group.translation = [int(x * m.scale + .5), int(y * m.scale + .5)]
    middle = panel(group, radius, 0, width - 2 * radius, height)
    pixels = int(width * m.scale + .5)
    inset = int(radius * m.scale + .5)
    middle.translation = [inset, 0]
    middle.width = pixels - 2 * inset
    middle.height = int(height * m.scale + .5)
    cap = {group:group, middle:middle, first:picture(group,0,0,radius,height), last:picture(group,width-radius,0,radius,height)}
    cap.last.translation = [pixels - inset, 0]
    paintCapsule(cap, tone)
    return cap
end function

sub paintCapsule(cap as object, tone as string)
    if cap.tone = tone then return
    cap.tone = tone
    cap.middle.color = m.c[tone]
    cap.first.uri = "pkg:/images/" + tone + "-left-" + m.density + ".png"
    cap.last.uri = "pkg:/images/" + tone + "-right-" + m.density + ".png"
end sub

function actionButton(parent as object, action as object, x as integer, y as integer, quiet = false as boolean) as object
    s = m.s
    offset = s.actionInset
    if action.label = "" then offset = s.iconInset
    width = textWidth(action.label, m.t.label) + offset * 2
    if action.icon <> invalid then width += s.icon
    if action.icon <> invalid and action.label <> "" then width += s.iconGap
    result = capsule(parent, x, y, width, s.buttonHeight, s.radius, "surfaceRaised")
    if action.icon <> invalid
        result.glyph = label(result.group, chr(m.icons[action.icon]), offset, (s.buttonHeight - s.icon) / 2, s.icon, m.t.icon)
        offset += s.icon + s.iconGap
    end if
    result.quiet = quiet
    if action.label <> "" then result.caption = label(result.group, action.label, offset, s.gap, width - offset, m.t.label)
    result.width = width
    result.key = action.key
    return result
end function

function storyLabels(parent as object, width as integer, count as integer) as object
    lines = []
    for i = 1 to count
        ' The width of a line is worked out. Drawn, it can be a little wider.
        lines.push(label(parent, "", m.s.gutter, 0, width + m.s.gap, m.t.body))
    end for
    return lines
end function

function storyLines(text as dynamic, width as integer, limit as integer, style = invalid as dynamic) as object
    if style = invalid then style = m.t.body
    lines = []
    if text = invalid then return lines
    line = ""
    used = 0
    space = textWidth(" ", style)
    for each word in text.replace(chr(10)," ").split(" ")
        if word = "" then continue for
        advance = textWidth(word, style)
        if used > 0 and used + space + advance > width
            lines.push(line)
            line = ""
            used = 0
            if lines.count() = limit then exit for
        end if
        if used > 0
            line += " "
            used += space
        end if
        used += advance
        line += word
    end for
    if line <> "" then lines.push(line)
    return lines
end function

sub putStory(labels as object, lines as object, y as integer)
    for i = 0 to labels.count() - 1
        node = labels[i]
        node.translation = [m.s.gutter * m.scale, (y + i * m.s.summaryLeading) * m.scale]
        node.visible = i < lines.count()
        if node.visible then node.text = lines[i]
    end for
end sub

' Quieter than a story, with an empty line between the paragraphs. Says how high it is.
function drawParagraphs(parent as object, paragraphs as object, x as float, y as float, width as integer, style = invalid as dynamic) as float
    if style = invalid then style = m.t.body
    leading = style.height * style.fontSize
    top = y
    for each paragraph in paragraphs
        if y > top then y += leading
        for each line in storyLines(paragraph, width, 100, style)
            node = label(parent, line, x, y, width + m.s.gap, style)
            node.color = m.c.textMuted
            y += leading
        end for
    end for
    return y - top
end function
