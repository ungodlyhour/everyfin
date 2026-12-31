function place(parent as object, kind as string, x as float, y as float) as object
    node = parent.createChild(kind)
    ' Between two pixels the parts of a box would show their seams.
    node.translation = [int(x * m.scale + 0.5), int(y * m.scale + 0.5)]
    return node
end function

function label(parent as object, words as string, x as float, y as float, width as float, style as object, lines = 1 as integer, slanted = false as boolean) as object
    node = place(parent, "Label", x, y)
    ' A sign as wide as its letters would become dots with half a pixel less.
    node.width = int(width * m.scale + 0.99)
    node.height = int(style.fontSize * style.height * lines * m.scale + 1)
    node.vertAlign = "center"
    node.wrap = lines > 1
    node.maxLines = lines
    node.color = style.color
    node.font = lettering(style, slanted)
    write(node, words)
    return node
end function

function lettering(style as object, slanted = false as boolean) as object
    key = style.fontWeight.toStr() + "-" + style.fontSize.toStr()
    if slanted then key += "-slanted"
    if m.fonts[key] = invalid
        face = "figtree"
        if m.readable = true then face = "atkinson"
        m.fonts[key] = letteringOf(key, face, int(style.fontSize * m.scale + 0.5))
    end if
    return m.fonts[key]
end function

function letteringOf(key as string, face as string, size as integer) as object
    font = CreateObject("roSGNode", "Font")
    font.id = key
    font.size = size
    weight = val(key)
    name = face + "-" + weight.toStr()
    if key.instr("slanted") > 0 then name = face + "-slanted"
    if key.instr("slanted") > 0 and weight > 400 then name += "-600"
    font.uri = "pkg:/fonts/" + name + ".ttf"
    if weight = 0 then font.uri = "pkg:/fonts/icons.otf"
    return font
end function

' What others have named. For letters that are not in our font the Roku has some of its own. A few are only in the usual one.
sub write(node as object, words as string)
    node.text = words
    font = node.font
    own = font.id.replace("*","").replace("+","")
    key = own
    if left(own,2) <> "0-"
        if isForeign(words)
            key += "*"
        else if m.readable = true and isOrdinary(words)
            key += "+"
        end if
    end if
    if key = font.id then return
    if m.fonts[key] = invalid and right(key,1) = "+"
        m.fonts[key] = letteringOf(key,"figtree",font.size)
    else if m.fonts[key] = invalid
        name = "font:MediumSystemFont"
        if val(own) > 500 then name = "font:MediumBoldSystemFont"
        node.font = name
        node.font.size = font.size
        node.font.id = key
        m.fonts[key] = node.font
    end if
    node.font = m.fonts[key]
end sub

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
    if path = ""
        poster.uri = ""
        return
    end if
    poster.loadWidth = poster.width
    poster.loadHeight = poster.height
    poster.loadDisplayMode = "scaleToZoom"
    format = "Jpg"
    if transparent then format = "Png"
    url = m.server + path + "format=" + format + "&fillWidth=" + int(poster.width).toStr() + "&fillHeight=" + int(poster.height).toStr() + "&quality=86"
    if poster.uri <> url then poster.uri = url
end sub

' For what has the corners of a shape. Where the Roku knows no masks they stay square.
function cutOut(parent as object, x as float, y as float, w as float, h as float, shape as string) as object
    if not m.smooth then return place(parent, "Group", x, y)
    frame = place(parent, "MaskGroup", x, y)
    cutAs(frame, w, h, shape)
    return frame
end function

' Unlike a poster, a mask keeps the size of its picture unless it is given another.
sub cutAs(frame as object, w as float, h as float, shape as string)
    frame.maskSize = [int(w * m.scale + 0.5), int(h * m.scale + 0.5)]
    frame.maskUri = "pkg:/images/mask-" + shape + "-" + m.density + ".png"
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
    fitSize()
    if m.pageName = "servers" and name <> "servers" then m.top.request = {kind:"lookEnd"}
    m.top.setFocus(true)
    if m.keyboardView <> invalid
        m.keyboardView.delay.control = "stop"
        m.keyboardView = invalid
    end if
    m.poll.control = "stop"
    m.fins = invalid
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
    m.signs = []
    ' Whoever goes on from one of these does not come back to the song.
    if name = "home" or name = "library" or name = "search" or name = "live" or name = "settings" or name = "people" then m.fromSong = invalid
    if m.nowPlaying <> invalid then m.signs.push(m.nowPlaying.unnoted)
    m.summary = invalid
    m.selection = invalid
    m.counter = invalid
    if m.menu <> invalid and m.menu.ofSong <> true then m.menu = invalid
    dropHold()
    m.lit = invalid
    m.pageName = name
    m.detailsView = invalid
    m.buttons = []
end sub

sub waiting()
    newPage("loading")
    finsBelow(0)
end sub

sub selectButton(index as integer)
    m.selected = index
    for i = 0 to m.buttons.count() - 1
        highlight(m.buttons[i], i = index)
    end for
end sub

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

' Raised above what is behind it, with round corners at any size.
function raisedBox(parent as object, x as float, y as float, width as float, height as float, tone = "surfaceRaised" as string, radius = -1 as float) as object
    if radius < 0 then radius = m.s.radius
    root = parent.createChild("Group")
    root.translation = [int(x * m.scale + .5),int(y * m.scale + .5)]
    across = int(width * m.scale + .5)
    down = int(height * m.scale + .5)
    edge = int(radius * m.scale + .5)
    for each part in [[edge,0,across - 2 * edge,down],[0,edge,edge,down - 2 * edge],[across - edge,edge,edge,down - 2 * edge]]
        fill = panel(root,0,0,1,1)
        fill.color = m.c[tone]
        fill.translation = [part[0],part[1]]
        fill.width = part[2]
        fill.height = part[3]
    end for
    for each corner in [["tl",0,0],["tr",across - edge,0],["bl",0,down - edge],["br",across - edge,down - edge]]
        bend = picture(root,0,0,radius,radius,"corner-" + corner[0] + "-" + m.density)
        bend.translation = [corner[1],corner[2]]
        bend.blendColor = m.c[tone]
    end for
    return root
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

sub putStory(labels as object, lines as object, y as integer)
    for i = 0 to labels.count() - 1
        node = labels[i]
        node.translation = [m.s.gutter * m.scale, (y + i * m.s.summaryLeading) * m.scale]
        node.visible = i < lines.count()
        if node.visible then write(node, lines[i])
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
