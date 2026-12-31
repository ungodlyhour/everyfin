' How subtitles are drawn, over a video and on the page of their settings: subtitle_view.dart. What they say comes from
' rules/subtitles.brs.

' All of it over a picture as large as the canvas.
sub drawSubtitles(parent as object, said as object, look as object, room as object)
    s = m.s
    growth = s.canvas.w / m.look.sizes.canvas.w
    if growth > 1
        grown = {}
        grown.append(look)
        grown.style = {}
        grown.style.append(look.style)
        grown.style.fontSize = look.style.fontSize * growth
        look = grown
    end if
    width = s.subtitleWidth
    middle = s.canvas.w / 2
    if room.beside
        width = s.canvas.w - s.channelPanel - 2 * s.subtitleBeside
        middle = (s.canvas.w - s.channelPanel) / 2
    end if
    if said.top.count() > 0 then drawWords(parent, said.top, look, middle, s.subtitleMargin, width)
    foot = s.subtitleMargin
    if room.bottom > foot then foot = room.bottom
    blocks = []
    height = 0
    if said.second <> invalid and said.second.count() > 0
        quiet = {}
        quiet.append(look)
        quiet.colored = false
        quiet.style = {}
        quiet.style.append(look.style)
        quiet.style.fontSize = look.style.fontSize * s.subtitleSecond
        quiet.style.color = m.c.textMuted
        blocks.push({words:said.second, look:quiet})
    end if
    if said.main.count() > 0 then blocks.push({words:said.main, look:look})
    for each block in blocks
        block.root = parent.createChild("Group")
        block.height = drawWords(block.root, block.words, block.look, middle, 0, width)
        if height > 0 then height += s.subtitleGap
        height += block.height
    end for
    y = s.subtitleMargin + (s.canvas.h - s.subtitleMargin - foot - height) * (1 - look.higher)
    for each block in blocks
        block.root.translation = [0, int(y * m.scale + .5)]
        y += block.height + s.subtitleGap
    end for
end sub

' One block of words around the middle. Says how high it is.
function drawWords(parent as object, words_ as object, look as object, middle as float, y as float, width as float) as float
    s = m.s
    style = look.style
    lead = style.fontSize * style.height * m.scale
    most = (width - 2 * s.subtitleInset) * m.scale
    root = parent.createChild("Group")
    lines = []
    widest = 0
    high = 0
    for each pieces in wordLines(words_)
        line = {pieces:pieces, y:high}
        if pieces.count() > 0
            line.node = lettersOf(root, pieces, look)
            size = line.node.boundingRect()
            line.count = 1
            line.tall = size.height
            line.width = size.width
            if size.width > most
                line.width = most
                line.node.width = most
                line.node.wrap = true
                line.count = int(line.node.boundingRect().height / line.tall + .5)
                line.spacing = lead - line.tall
                if line.node.hasField("lineSpacing") then line.node.lineSpacing = line.spacing
            end if
            if line.width > widest then widest = line.width
            high += line.count * lead
        else
            high += lead
        end if
        lines.push(line)
    end for
    x = int(middle * m.scale - widest / 2 + .5)
    top = int((y + s.subtitlePad) * m.scale + .5)
    root.translation = [x, top]
    for each line in lines
        if line.node = invalid then continue for
        ' A line has more room than the letters need, and most of it is above them.
        spot = [(widest - line.width) / 2, line.y + (lead - line.tall) * .79]
        line.node.translation = spot
        for each edge in subtitleEdges(look.edge)
            copy = lettersOf(root, line.pieces, look, edge[2])
            copy.width = line.node.width
            copy.wrap = line.node.wrap
            if line.spacing <> invalid and copy.hasField("lineSpacing") then copy.lineSpacing = line.spacing
            copy.translation = [spot[0] + edge[0] * m.scale, spot[1] + edge[1] * m.scale]
        end for
        ' Behind it are its own copies, and those of the others.
        root.appendChild(line.node)
    end for
    if look.background <> "none"
        back = raisedBox(parent, x / m.scale - s.subtitleInset, y, widest / m.scale + 2 * s.subtitleInset, high / m.scale + 2 * s.subtitlePad, "subtitle-" + look.background, s.subtitleRadius)
        parent.insertChild(back, 0)
    end if
    return high / m.scale + 2 * s.subtitlePad
end function

' Words of one look are a plain label. One that changes within a line has to have names for its looks.
function lettersOf(parent as object, pieces as object, look as object, tone = "" as string) as object
    text = ""
    single = true
    first = pieces[0]
    for each piece in pieces
        text += piece.text
        if piece.italic <> first.italic or piece.bold <> first.bold or (tone = "" and look.colored and piece.color <> first.color) then single = false
    end for
    node = invalid
    if not single then node = parent.createChild("MultiStyleLabel")
    if node = invalid
        node = parent.createChild("Label")
        shape = letterStyle(first, look, tone)
        node.font = lettering(shape, first.italic)
        write(node, text)
        node.color = shape.color
    else
        looks = {}
        marked = ""
        for i = 0 to pieces.count() - 1
            piece = pieces[i]
            shape = letterStyle(piece, look, tone)
            font = lettering(shape, piece.italic)
            name = "look" + i.toStr()
            looks[name] = {fontUri:letterFile(piece.text, font.uri, shape.fontWeight), fontSize:font.size, color:shape.color}
            marked += "<" + name + ">" + piece.text.replace("<", "‹") + "</" + name + ">"
        end for
        node.drawingStyles = looks
        node.text = marked
    end if
    node.horizAlign = "center"
    return node
end function

function letterStyle(piece as object, look as object, tone as string) as object
    shape = {}
    shape.append(look.style)
    if piece.bold then shape.fontWeight = 700
    if tone <> ""
        shape.color = tone
    else if look.colored and piece.color <> invalid
        shape.color = readableColor(piece.color)
    end if
    return shape
end function
