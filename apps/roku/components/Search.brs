sub openSearch(library = invalid as dynamic)
    m.turn++
    focus = "bar"
    if library <> invalid then focus = "keys"
    m.find = {
        library:library, scope:library, scopeIndex:0, focus:focus, pad:m.current.pad = true
        row:0, col:0, selected:0, rows:[], history:itemsOf(m.current.searches), recent:0
        term:"", mask:"", reading:"", choices:[], choice:0, loaded:false, hints:false
    }
    if m.find.pad
        m.find.row = 1
        m.find.col = 1
    end if
    showSearch()
end sub

sub showSearch()
    newPage("search")
    s = m.s
    f = m.find
    top = s.topBar
    if f.library = invalid
        drawNavigation()
    else
        top = s.titleTop
    end if
    window = place(m.page,"Group",s.searchSide,top)
    width = s.canvas.w - s.searchSide
    window.clippingRect = [0,0,width*m.scale,(s.canvas.h-top)*m.scale]
    stack = window.createChild("Group")
    stack.id = "matches"
    note = label(stack,"",s.gutter,0,width - 2*s.gutter,m.t.heading,2)
    view = {top:top,stack:stack,shelves:[],scroll:motion(stack.id),note:note,delay:m.page.createChild("Timer")}
    m.keyboardView = view
    view.delay.duration = m.look.durations.searchDelay / 1000
    view.delay.observeField("fire","findAfterRest")
    drawKeys(top)
    paintSearchLine()
    keyHints()
    layoutResults()
    if not f.loaded then startSearch()
end sub

sub startSearch()
    f = m.find
    m.turn++
    f.asked = m.turn
    if f.focus = "words" then f.focus = "keys"
    f.parts = []
    f.lost = invalid
    f.lostDial = false
    f.waiting = 0
    f.failed = false
    f.started = true
    f.choices = []
    f.choice = 0
    if m.keyboardView <> invalid and m.keyboardView.choices <> invalid then drawReadings()
    f.reading = f.term
    if instr(1,f.mask,"d") > 0
        f.numbers = []
        askNumbers(0)
    else
        askMatches()
    end if
end sub

sub askNumbers(start as integer)
    f = m.find
    ask("numbers",searchPath("numbers",f.scope,m.user,start),invalid,start,{dial:{term:lcase(f.term),mask:f.mask}})
end sub

sub askMatches()
    f = m.find
    term = f.reading.trim()
    if term <> "" then ask("hints","/Users/Me")
    kinds = searchKinds(f.scope,term = "")
    f.waiting = kinds.count()
    f.nextPart = f.parts.count()
    for each kind in kinds
        f.parts.push({kind:kind})
    end for
    for i = 1 to 3
        nextKind()
    end for
end sub

sub nextKind()
    f = m.find
    if f.nextPart >= f.parts.count() then return
    kind = f.parts[f.nextPart].kind
    ask("find",searchPath(kind,f.scope,m.user),invalid,f.nextPart,{tag:f.reading.trim()})
    f.nextPart++
end sub

' Only the kinds that did not come. The others stay in sight.
sub askSearchAgain()
    f = m.find
    if (f.lost = invalid and f.lostDial <> true) or f.asked = m.turn then return
    f.asked = m.turn
    f.parts = []
    f.waiting = 0
    if f.lostDial = true
        f.numbers = []
        askNumbers(0)
        return
    end if
    f.parts = f.lost
    f.nextPart = f.parts.count()
    for i = 0 to f.parts.count() - 1
        part = f.parts[i]
        if part.status = invalid or not isAway(part.status) then continue for
        part.done = false
        f.waiting++
        ask("find",searchPath(part.kind,f.scope,m.user),invalid,i,{tag:f.reading.trim()})
    end for
end sub

sub searchReply(reply as object, ok as boolean)
    f = m.find
    if reply.kind = "hints"
        f.hints = ok and canHint(reply.data)
        keyHints()
        return
    end if
    if reply.kind = "numbers"
        f.lostDial = isAway(reply.status)
        if ok and isMap(reply.data)
            for each hit in itemsOf(reply.data)
                if not libraryTitle(hit) or not usableText(hit.reading) or not usableText(hit.word) then continue for
                f.numbers.push(hit)
                if f.numbers.count() = 40 then exit for
            end for
            if reply.data.more = true and f.numbers.count() < 40
                askNumbers(reply.index + 150)
                return
            end if
            if f.numbers.count() > 0
                f.numbers = rankedNumbers(f.numbers)
                f.choices = dialWords(f.numbers)
                f.reading = f.numbers[0].reading
                drawReadings()
                f.parts.push({kind:"numbers",items:f.numbers})
                paintSearchLine()
            end if
        else
            f.failed = true
            f.status = reply.status
            tryLater(reply.status)
        end if
        askMatches()
        return
    end if
    part = f.parts[reply.index]
    if part = invalid or part.done = true then return
    part.done = true
    part.items = itemsOf(reply.data)
    part.status = invalid
    if not ok
        part.status = reply.status
        tryLater(reply.status)
    else if not isMap(reply.data) or type(reply.data.items) <> "roArray"
        part.status = 500
    end if
    f.waiting--
    nextKind()
    if f.waiting > 0 then return
    f.asked = 0
    f.lost = invalid
    f.failed = f.lostDial = true
    for each part in f.parts
        if part.status = invalid then continue for
        f.failed = true
        f.status = part.status
        if isAway(part.status) then f.lost = f.parts
    end for
    before = f.rows
    selected = f.selected
    collectSearch(f,m.words,CreateObject("roDateTime").asSeconds())
    f.selected = keepSelection(before,selected,f.rows)
    keyHints()
    if f.focus = "failure"
        f.focus = "keys"
        f.enter = true
    end if
    if f.enter = true and (f.rows.count() > 0 or f.failed) then enterResults()
    layoutResults()
end sub

sub findAfterRest(event as object)
    if m.pageName <> "search" or not event.getRoSGNode().isSameNode(m.keyboardView.delay) then return
    if not m.find.started then startSearch()
end sub

sub typeSearch(term as string, mask as string)
    f = m.find
    m.turn++
    f.term = left(term,96)
    f.mask = left(mask,96)
    f.reading = f.term
    f.loaded = false
    f.started = false
    f.choices = []
    f.choice = 0
    drawReadings()
    f.parts = []
    f.numbers = invalid
    f.hints = false
    f.enter = false
    f.failed = false
    f.lost = invalid
    f.lostDial = false
    f.rows = []
    f.selected = 0
    if f.focus = "results" or f.focus = "history" or f.focus = "words" then f.focus = "keys"
    m.keyboardView.delay.control = "stop"
    paintSearchLine()
    keyHints()
    layoutResults()
    if f.term.trim() = "" then startSearch() else m.keyboardView.delay.control = "start"
end sub

function showsHistory() as boolean
    return m.find.term.trim() = "" and m.find.history.count() > 0
end function

sub saveSearch()
    f = m.find
    m.current.searches = f.history
    m.current.pad = f.pad
    cacheChoices()
end sub

sub layoutHistory(view as object)
    f = m.find
    s = m.s
    if view.history <> invalid then view.stack.removeChild(view.history)
    view.history = view.stack.createChild("Group")
    title = label(view.history,m.words.search_history,s.gutter,0,s.titleWidth,m.t.heading)
    if f.focus <> "history" then title.color = m.c.textMuted
    strip = view.history.createChild("Group")
    x = s.gutter
    limit = s.canvas.w - s.searchSide - s.gutter
    for i = 0 to f.history.count()
        action = {label:m.words.search_forget,icon:"delete",key:"forget"}
        if i < f.history.count()
            caption = f.history[i]
            while len(caption) > 1 and textWidth(caption,m.t.label) > s.buttonWidth
                caption = left(caption,len(caption)-1)
            end while
            action = {label:caption,key:"history"}
        end if
        b = actionButton(strip,action,x,s.cardTop)
        focusAction(b,f.focus = "history" and f.recent = i)
        x += b.width + s.actionSpace
        if i = f.recent and x > limit then strip.translation = [(limit-x)*m.scale,0]
    end for
end sub

sub layoutResults(move = 0 as integer)
    f = m.find
    view = m.keyboardView
    s = m.s
    if f.library = invalid
        active = -1
        if f.focus = "bar" then active = -2
        if f.focus = "avatar" then active = 0
        focusNavigation(active)
    end if
    focusKeys()
    y = 0
    if view.history <> invalid then view.history.visible = false
    if showsHistory() and f.focus <> "results"
        layoutHistory(view)
        y = s.rowExtra
    end if
    view.note.translation = [s.gutter*m.scale,y*m.scale]
    view.note.text = ""
    if view.said <> invalid then view.stack.removeChild(view.said.root)
    view.said = invalid
    if f.loaded and f.rows.count() = 0 and f.failed = true
        room = {x:0,y:y,w:s.canvas.w - s.searchSide,h:s.canvas.h - view.top - y}
        view.said = drawMessage(view.stack,room,loadWords(f.status,m.words),"error",[{key:"again",label:m.words.try_again}])
        index = -1
        if f.focus = "failure" then index = 0
        paintButtons(view.said.buttons,index)
    else if f.loaded and f.rows.count() = 0
        view.note.text = m.words.search_empty.replace("{term}",f.term)
        if f.term.trim() = "" then view.note.text = m.words.search_hint
    end if
    if f.focus <> "results" then f.selected = 0
    i = 0
    while y < s.canvas.h - s.topBar and f.selected + i < f.rows.count()
        if view.shelves.count() <= i
            shelf = newShelf(view.stack,i)
            shelf.left = s.searchSide
            view.shelves.push(shelf)
        end if
        shelf = view.shelves[i]
        shelf.area.visible = true
        row = f.rows[f.selected+i]
        layoutShelf(shelf,row,f.selected+i,y,i=0 and f.focus="results")
        y += s[row.shape].h + s.rowExtra
        i++
    end while
    for j = i to view.shelves.count()-1
        shelf = view.shelves[j]
        shelf.area.visible = false
        clearShelf(shelf)
    end for
    glide(view.stack,view.scroll,0,move)
end sub

sub enterResults()
    f = m.find
    f.enter = false
    if showsHistory()
        if f.focus <> "history" then f.recent = 0
        f.focus = "history"
    else if f.rows.count() > 0
        f.focus = "results"
    else if f.loaded and f.failed
        f.focus = "failure"
    else if not f.loaded
        f.enter = true
        if not f.started
            m.keyboardView.delay.control = "stop"
            startSearch()
        end if
    end if
end sub

sub leaveSearch()
    m.turn++
    scoped = m.find.library <> invalid
    m.find = invalid
    if scoped
        showLibrary()
    else
        m.bar = 1
        drawHome()
    end if
end sub

sub chooseSearchKey(value as string, number = false as boolean)
    f = m.find
    if value = "turn"
        f.pad = not f.pad
        f.row = 0
        f.col = 0
        if f.pad
            f.row = 1
            f.col = 1
        end if
        buildKeys()
        keyHints()
        focusKeys()
        saveSearch()
    else if value = "erase"
        if f.term <> "" then typeSearch(left(f.term,len(f.term)-1),left(f.mask,len(f.term)-1))
    else
        code = "l"
        if number then code = "d"
        typeSearch(f.term + value,f.mask + code)
    end if
end sub

function searchKey(key as string) as boolean
    if m.menu <> invalid then return menuKey(key)
    f = m.find
    f.enter = false
    if key = "back"
        if f.focus = "dial" and f.term <> ""
            chooseSearchKey("erase")
            if f.term = "" then f.focus = "keys"
        else if f.focus = "bar" or f.focus = "avatar" or f.library <> invalid
            leaveSearch()
            return true
        else
            f.focus = "bar"
        end if
    else if left(key,4) = "Lit_" and len(key) = 5
        value = mid(key,5)
        number = instr(1,"0123456789",value) > 0
        f.focus = "keys"
        if number
            if not f.pad then chooseSearchKey("turn")
            f.focus = "dial"
        end if
        chooseSearchKey(value,number)
        return true
    else if key = "backspace"
        chooseSearchKey("erase")
        return true
    else if f.focus = "bar" or f.focus = "avatar"
        if f.focus = "avatar"
            if key = "OK"
                openPersonMenu()
                return true
            end if
            if key = "right" then f.focus = "bar"
        else if key = "left"
            f.focus = "avatar"
        else if key = "right"
            leaveSearch()
            return true
        else if key = "down" or key = "OK"
            f.focus = "keys"
        end if
    else if f.focus = "scope"
        if key = "up"
            f.focus = "keys"
        else if key = "right" and f.scopeIndex = 1
            enterResults()
        else if key = "left" or key = "right"
            f.scopeIndex = 0
            f.scope = f.library
            if key = "right"
                f.scopeIndex = 1
                f.scope = invalid
            end if
            typeSearch(f.term,f.mask)
            return true
        end if
    else if f.focus = "dial"
        if key = "OK" or key = "right" then enterResults() else f.focus = "keys"
    else if f.focus = "words"
        if key = "down" then f.focus = "keys"
        if key = "up" and f.library = invalid then f.focus = "bar"
        if key = "left" and f.choice > 0 then f.choice--
        if key = "right"
            if f.choice + 1 < f.choices.count() then f.choice++ else enterResults()
        end if
        if key = "OK"
            word = f.choices[f.choice]
            if not usableText(word)
                f.focus = "keys"
                return true
            end if
            typeSearch(word,string(len(word),"l"))
            return true
        end if
    else if f.focus = "keys"
        if key = "up" and f.row = 0 and f.pad and f.choices.count() > 1
            f.focus = "words"
        else if key = "up" and f.row = 0 and f.library = invalid
            f.focus = "bar"
        else if key = "right" and f.col = keyColumns(f)-1
            enterResults()
        else if key = "OK"
            chooseSearchKey(searchKeyValue(f),f.pad)
            return true
        else if key = "down" and f.library <> invalid and ((f.pad and f.row = 3) or f.row = 6)
            f.focus = "scope"
        else
            moveSearchKey(f,key)
            focusKeys()
            return true
        end if
    else if f.focus = "history"
        if key = "right" and f.recent < f.history.count() then f.recent++
        if key = "left"
            if f.recent > 0 then f.recent-- else f.focus = "keys"
        end if
        if key = "up" then f.focus = "keys"
        if key = "down" and f.rows.count() > 0 then f.focus = "results"
        if key = "OK"
            if f.recent = f.history.count()
                f.history = []
                f.focus = "keys"
                saveSearch()
            else
                f.focus = "keys"
                term = f.history[f.recent]
                typeSearch(term,string(len(term),"l"))
                return true
            end if
        end if
    else if f.focus = "failure"
        if key = "left" or key = "up" then f.focus = "keys"
        if key = "OK"
            f.loaded = false
            f.focus = "keys"
            f.enter = true
            startSearch()
        end if
    else if f.focus = "results"
        row = f.rows[f.selected]
        if key = "OK" or key = "play"
            card = row.items[row.column]
            if f.term.trim() <> ""
                term = f.reading
                if card.word <> invalid then term = card.word
                f.history = searchHistory(f.history,term)
                saveSearch()
            end if
            openRelated(card,key = "play")
            return true
        else if key = "left" and row.column = 0
            f.focus = "keys"
        else if key = "up" and f.selected = 0
            if showsHistory() then f.focus = "history" else f.focus = "keys"
        else
            previous = row.column
            before = f.selected
            f.selected = moveFocus(f.rows,before,key)
            if f.selected = before
                along(row,previous,m.keyboardView.shelves[0])
            else
                change = m.s[row.shape].h + m.s.rowExtra
                if f.selected < before then change = -(m.s[f.rows[f.selected].shape].h + m.s.rowExtra)
                layoutResults(change)
            end if
            return true
        end if
    end if
    layoutResults()
    return true
end function
