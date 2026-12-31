' The grid stays Everyfin's. Only the text field on a voice remote belongs to Roku.
sub drawKeys(top as integer)
    s = m.s
    view = m.keyboardView
    w = s.searchSide - s.gutter
    line = place(m.page,"Group",s.gutter,top)
    picture(line,0,0,w,s.searchLine,"search-outline-" + m.density)
    picture(line,s.overlap,s.overlap,w-2*s.overlap,s.searchLine-2*s.overlap,"search-line-" + m.density)
    y = (s.searchLine - m.t.heading.fontSize * m.t.heading.height) / 2
    view.line = label(line,"",s.searchInset + s.overlap,y,w - 2*s.searchInset,m.t.heading)
    view.caret = panel(line,0,(s.searchLine - s.caret) / 2,s.overlap,s.caret)
    view.caret.color = m.c.accent
    view.voice = voiceField(line,w)
    if view.voice <> invalid
        view.line.visible = false
        view.caret.visible = false
        view.voice.font = view.line.font
        view.voice.observeField("text","dictated")
    end if
    view.keys = place(m.page,"Group",s.gutter,top + s.searchLine + s.searchSpace)
    if m.find.library <> invalid
        view.scopes = []
        x = s.gutter
        for each caption in [m.find.library.name,m.words.search_everywhere]
            while len(caption) > 1 and textWidth(caption,m.t.label) > w / 2 - 2*s.actionInset - s.quietGap
                caption = left(caption,len(caption)-1)
            end while
            b = actionButton(m.page,{label:caption,key:"scope"},x,top + s.searchLine + 2*s.searchSpace + (s.keyHeight+s.keyGap)*7,true)
            x += b.width + s.quietGap
            view.scopes.push(b)
        end for
    end if
    buildKeys()
end sub

sub dictated(event as object)
    if m.keyboardView = invalid or m.keyboardView.voice = invalid or not event.getRoSGNode().isSameNode(m.keyboardView.voice) then return
    text = m.keyboardView.voice.text
    if text = m.find.reading then return
    typeSearch(text,string(len(text),"l"))
end sub

sub buildKeys()
    s = m.s
    view = m.keyboardView
    root = view.keys
    view.choices = invalid
    if root.getChildCount() > 0 then root.removeChildrenIndex(root.getChildCount(),0)
    view.caps = []
    drawReadings()
    pad = m.find.pad
    position = {pad:pad}
    last = 6
    height = s.keyHeight
    y = 0
    if pad
        last = 3
        height = s.padHeight
        y = s.wordHeight
    end if
    for row = 0 to last
        position.row = row
        keys = []
        cols = keyColumns(position)
        w = (s.searchSide - s.gutter + s.keyGap) / cols - s.keyGap
        shape = "key"
        if cols = 3 then shape = "long"
        if pad then shape = "pad"
        for col = 0 to cols - 1
            position.col = col
            value = searchKeyValue(position)
            caption = value
            style = m.t.key
            below = ""
            if value = "turn"
                caption = m.words.letters
                if not pad
                    caption = chr(m.icons.numberKeys)
                    style = m.t.numberIcon
                end if
            else if value = "erase"
                caption = m.words.delete
            else if value = " "
                caption = m.words.space
            else if pad
                style = m.t.digit
                below = dialLetters(value)
            end if
            cap = picture(root,col * (w + s.keyGap),y,w,height,shape + "-surfaceRaised-" + m.density)
            top = (height - style.fontSize * style.height) / 2
            if below <> "" then top -= m.t.alphabet.fontSize * m.t.alphabet.height / 2
            text = label(cap,caption,0,top,w,style)
            text.horizAlign = "center"
            key = {cap:cap,shape:shape,text:text,value:value}
            if below <> ""
                key.below = label(cap,below,0,top + style.fontSize * style.height,w,m.t.alphabet)
                key.below.horizAlign = "center"
            end if
            keys.push(key)
        end for
        view.caps.push(keys)
        y += height + s.keyGap
    end for
end sub

sub drawReadings()
    view = m.keyboardView
    s = m.s
    if view.choices <> invalid then view.keys.removeChild(view.choices)
    view.choices = invalid
    if not m.find.pad or m.find.choices.count() < 2 then return
    width = s.searchSide - s.gutter
    view.choices = place(view.keys,"Group",0,-s.searchSpace/2)
    view.choices.clippingRect = [0,0,width*m.scale,s.wordHeight*m.scale]
    view.strip = view.choices.createChild("Group")
    view.buttons = []
    x = 0
    for each word in m.find.choices
        caption = word
        while len(caption) > 1 and textWidth(caption,m.t.label) > width - 2*s.actionInset
            caption = left(caption,len(caption)-1)
        end while
        b = actionButton(view.strip,{label:caption,key:"words"},x,0,true)
        b.right = x + b.width
        x = b.right + s.quietGap
        view.buttons.push(b)
    end for
    focusReadings()
end sub

sub focusReadings()
    view = m.keyboardView
    if view.choices = invalid then return
    for i = 0 to view.buttons.count()-1
        focusAction(view.buttons[i],m.find.focus = "words" and m.find.choice = i)
    end for
    offset = m.s.searchSide - m.s.gutter - view.buttons[m.find.choice].right
    if offset > 0 then offset = 0
    view.strip.translation = [offset*m.scale,0]
end sub

sub paintSearchLine()
    view = m.keyboardView
    value = m.find.reading
    if view.voice <> invalid
        if value <> view.voice.text then view.voice.text = value
        return
    end if
    s = m.s
    w = s.searchSide - s.gutter - 2 * s.searchInset - s.gap
    while textWidth(value,m.t.heading) > w
        value = mid(value,2)
    end while
    x = s.searchInset + s.overlap
    view.caret.translation = [(x + s.overlap + textWidth(value,m.t.heading)) * m.scale, (s.searchLine-s.caret) * m.scale / 2]
    view.line.color = m.c.text
    if value = ""
        x += s.gap
        value = m.words.search
        view.line.color = m.c.textMuted
    end if
    view.line.translation = [x*m.scale,view.line.translation[1]]
    write(view.line, value)
end sub

sub focusKeys()
    focusReadings()
    f = m.find
    view = m.keyboardView
    if view.scopes <> invalid
        for i = 0 to 1
            focusAction(view.scopes[i],f.focus = "scope" and f.scopeIndex = i)
            if f.focus <> "scope" and f.scopeIndex = i then view.scopes[i].caption.color = m.c.text
        end for
    end if
    if view.held <> invalid then lightKey(view.held,false)
    view.held = invalid
    if f.focus = "keys"
        view.held = view.caps[f.row][f.col]
        lightKey(view.held,true)
    end if
end sub

sub lightKey(key as object, active as boolean)
    ink = m.c.text
    tone = "surfaceRaised"
    if active
        ink = m.c.onFocus
        tone = "focus"
    end if
    key.cap.uri = "pkg:/images/" + key.shape + "-" + tone + "-" + m.density + ".png"
    key.text.color = ink
    if key.below <> invalid then key.below.color = ink
end sub

sub keyHints()
    f = m.find
    hints = nextLetters(f.rows,f.reading)
    for each row in m.keyboardView.caps
        for each key in row
            alpha = 1.0
            if f.hints = true and f.loaded and not f.failed and f.reading <> "" and len(key.value) = 1 and key.value <> " "
                if instr(1,hints,key.value) = 0 then alpha = m.s.faint
                if f.pad
                    letters = dialLetters(key.value)
                    for i = 1 to len(letters)
                        if instr(1,hints,mid(letters,i,1)) > 0 then alpha = 1
                    end for
                end if
            end if
            key.text.opacity = alpha
            if key.below <> invalid then key.below.opacity = alpha
        end for
    end for
end sub
