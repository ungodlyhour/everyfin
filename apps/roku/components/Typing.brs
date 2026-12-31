' Asks for one line of text, as TextEntryScreen in the client. The options are key, title, detail, text, shortcuts and isSecret.
' What was typed goes to textTyped(key, text), and Back to typingLeft(key).
sub askFor(options as object)
    newPage("typing")
    s = m.s
    typing = {key:options.key, text:"", isSecret:options.isSecret = true, shortcuts:[], shifted:false, symbols:false, row:1, column:0}
    if options.text <> invalid then typing.text = options.text
    if options.shortcuts <> invalid then typing.shortcuts = options.shortcuts
    m.typing = typing
    rows = typingRows(typing,m.words)
    lines = storyLines(options.detail,s.typingWidth,2,m.t.body)
    title = m.t.title.fontSize * m.t.title.height
    detail = m.t.body.fontSize * m.t.body.height
    height = title + s.typingTop + s.searchLine + s.typingGap + rows.count() * (s.keyHeight + s.keyGap) - s.keyGap
    if lines.count() > 0 then height += s.typingDetail + lines.count() * detail
    x = (s.canvas.w - s.typingWidth) / 2
    y = (s.canvas.h - height) / 2
    label(m.page,options.title,x,y,s.typingWidth,m.t.title)
    y += title
    if lines.count() > 0
        y += s.typingDetail
        for each line in lines
            label(m.page,line,x,y,s.typingWidth,m.t.body).color = m.c.textMuted
            y += detail
        end for
    end if
    y += s.typingTop
    drawTypedLine(x,y)
    y += s.searchLine + s.typingGap
    typing.caps = []
    for each row in rows
        width = (s.typingWidth + s.keyGap) / row.count() - s.keyGap
        shape = "typing" + row.count().toStr()
        caps = []
        for i = 0 to row.count() - 1
            cap = picture(m.page,x + i * (width + s.keyGap),y,width,s.keyHeight)
            caption = label(cap,"",0,(s.keyHeight - m.t.key.fontSize * m.t.key.height) / 2,width,m.t.key)
            caption.horizAlign = "center"
            caps.push({cap:cap,text:caption,shape:shape})
        end for
        typing.caps.push(caps)
        y += s.keyHeight + s.keyGap
    end for
    paintTyping()
end sub

sub drawTypedLine(x as float, y as float)
    s = m.s
    line = place(m.page,"Group",x,y)
    picture(line,0,0,s.typingWidth,s.searchLine,"typing-outline-" + m.density)
    picture(line,s.overlap,s.overlap,s.typingWidth - 2*s.overlap,s.searchLine - 2*s.overlap,"typing-line-" + m.density)
    typing = m.typing
    typing.voice = voiceField(line,s.typingWidth)
    if typing.voice <> invalid
        typing.voice.backgroundUri = "pkg:/images/typing-line-" + m.density + ".png"
        typing.voice.hintText = ""
        typing.voice.secureMode = typing.isSecret
        typing.voice.leadingEllipsis = true
        typing.voice.voiceEntryType = "alphanumeric"
        typing.voice.text = typing.text
        typing.voice.observeField("text","spoken")
        return
    end if
    top = (s.searchLine - m.t.heading.fontSize * m.t.heading.height) / 2
    typing.line = label(line,"",s.searchInset + s.overlap,top,s.typingWidth - 2*s.searchInset,m.t.heading)
    typing.caret = panel(line,0,(s.searchLine - s.caret) / 2,s.overlap,s.caret)
    typing.caret.color = m.c.accent
end sub

sub spoken(event as object)
    typing = m.typing
    if m.pageName <> "typing" or typing = invalid or typing.voice = invalid or not event.getRoSGNode().isSameNode(typing.voice) then return
    typing.text = typing.voice.text
end sub

sub paintTyping()
    typing = m.typing
    typing.rows = typingRows(typing,m.words)
    for i = 0 to typing.rows.count() - 1
        for j = 0 to typing.rows[i].count() - 1
            cap = typing.caps[i][j]
            key = typing.rows[i][j]
            if cap.text.text <> key.text then cap.text.text = key.text
            tone = "surfaceRaised"
            if key.key = "shift" and typing.shifted then tone = "accent"
            if i = typing.row and j = typing.column then tone = "focus"
            if cap.tone <> tone
                cap.tone = tone
                cap.cap.uri = "pkg:/images/" + cap.shape + "-" + tone + "-" + m.density + ".png"
                cap.text.color = m.c.onFocus
                if tone = "surfaceRaised" then cap.text.color = m.c.text
            end if
        end for
    end for
    if typing.voice <> invalid
        if typing.voice.text <> typing.text then typing.voice.text = typing.text
        return
    end if
    s = m.s
    text = typing.text
    if typing.isSecret then text = string(len(text),"•")
    text = typedEnd(text,s.typingWidth - 2*s.searchInset - s.gap,m.t.heading)
    write(typing.line, text)
    typing.caret.translation = [(s.searchInset + 2*s.overlap + textWidth(text,m.t.heading)) * m.scale,(s.searchLine - s.caret) * m.scale / 2]
end sub

function typingKey(key as string) as boolean
    typing = m.typing
    count = typing.rows[typing.row].count()
    if key = "back"
        m.typing = invalid
        typingLeft(typing.key)
        return true
    else if key = "play"
        finishTyping()
        return true
    else if left(key,4) = "Lit_"
        addTyped(mid(key,5))
    else if key = "backspace" or key = "replay"
        eraseTyped()
    else if key = "left" and typing.column > 0
        typing.column--
    else if key = "right" and typing.column + 1 < count
        typing.column++
    else if (key = "up" and typing.row > 0) or (key = "down" and typing.row + 1 < typing.rows.count())
        if key = "up" then typing.row-- else typing.row++
        typing.column = nearestKey(typing.column,count,typing.rows[typing.row].count())
    else if key = "OK"
        chosen = typing.rows[typing.row][typing.column]
        if chosen.key = "done"
            finishTyping()
            return true
        else if chosen.key = "type"
            addTyped(chosen.text)
        else if chosen.key = "space"
            addTyped(" ")
        else if chosen.key = "erase"
            eraseTyped()
        else if chosen.key = "shift"
            typing.shifted = not typing.shifted
        else
            typing.symbols = not typing.symbols
        end if
    end if
    paintTyping()
    return true
end function

sub addTyped(text as string)
    m.typing.text += text
    m.typing.shifted = false
end sub

sub eraseTyped()
    m.typing.text = left(m.typing.text,len(m.typing.text) - 1)
end sub

' Nothing that was typed stays behind.
sub finishTyping()
    typing = m.typing
    if typing.voice <> invalid then typing.voice.text = ""
    m.typing = invalid
    textTyped(typing.key,typing.text)
end sub

sub textTyped(key as string, text as string)
    if key = "address"
        showServers()
        m.choose.typed = text
        if text.trim() <> "" then connectTo(text)
    else if key = "list"
        listNamed(text)
    else
        credentialTyped(key,text)
    end if
end sub

sub typingLeft(key as string)
    if key = "address"
        showServers()
    else if key = "list"
        listNamed("")
    else
        resumeDoor()
    end if
end sub
