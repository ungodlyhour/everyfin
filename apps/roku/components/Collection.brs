' The page of a collection: the heading of a title, and below its buttons what it holds.
sub prepareContents()
    m.details = {section:0,action:0,rows:[],castReady:true,complete:true}
    askContents()
end sub

' As much at once as can be sorted into rows.
sub askContents()
    ask("contents",contentsPath(m.item.id,m.user,0,500),invalid,-1)
end sub

sub contentsReply(reply as object, ok as boolean)
    page = m.details
    if page = invalid then return
    if reply.kind = "inside"
        insideReply(page,reply,ok)
    else if reply.index >= 0
        pageArrived(page.book,reply,ok)
    else if ok
        takeContents(page,reply.data)
    else if page.order = invalid
        m.details = invalid
        pageFailed(reply.status)
    end if
end sub

sub takeContents(page as object, data as object)
    first = page.order = invalid
    before = page.rows
    page.order = data.items
    page.target = data.items[0]
    readyCards(page.order)
    for each item in page.order
        item.count = unwatchedIn(item)
    end for
    rows = contentRows(page.order,m.words)
    page.book = invalid
    if rows.count() = 1 or data.totalRecordCount > page.order.count()
        if rows.count() > 0 then rows = [posterRow(rows[0],page.order,data.totalRecordCount,gridColumns(rows[0].shape))]
        if rows.count() > 0 then page.book = rows[0].book
    end if
    keepPlaces(rows,before)
    page.rows = rows
    if page.section > rows.count() then page.section = rows.count()
    if not first and m.item.childCount <> invalid then m.item.childCount = data.totalRecordCount
    if first
        play = m.autoPlay
        m.autoPlay = false
        showTitle()
        if play then playContents(m.playWay = "shuffle")
    else if sameRows(rows,before)
        bindAgain(m.detailsView.shelves)
        layoutTitle()
        updateEnding()
    else
        showTitle()
    end if
end sub

' After something in it was watched or marked. The server has to know about that first.
sub renewContents()
    if m.pageName <> "title" or not collectionPage(m.item) or m.details.stale <> true or m.lastStop <> invalid then return
    m.details.stale = false
    askContents()
end sub

sub pageArrived(book as dynamic, reply as object, ok as boolean)
    if book = invalid then return
    key = pageKey(book,reply.index)
    if book.pages[key] = invalid then return
    if ok
        readyCards(reply.data.items)
        book.pages[key] = {items:reply.data.items}
        book.total = reply.data.totalRecordCount
        book.index = lesser(book.index,intAtLeast(book.total-1,0))
    else
        if book.pages[key].asking <> true then sayRefused(reply.status)
        book.pages[key] = {failed:true,status:reply.status}
        tryLater(reply.status)
    end if
    layoutTitle()
end sub

function postersHeight(row as object) as integer
    s = m.s
    lines = int((row.book.total+row.book.columns-1)/row.book.columns)
    return lesser(s.gridTop+lines*posterStep(row.shape,true)+s.gridBottom,s.canvas.h-s.peek)
end function

' They scroll in a window of their own, below the lower edge of the buttons.
sub layoutPosters(row as object, index as integer, y as integer, active as boolean)
    view = m.detailsView
    if view.shelves.count() <= index
        area = place(view.content,"Group",0,0)
        shelf = {area:area,stack:area.createChild("Group"),tiles:[],first:0}
        m.tileSerial++
        shelf.stack.id = "posters"+m.tileSerial.toStr()
        shelf.scroll = motion(shelf.stack.id)
        view.shelves.push(shelf)
    end if
    shelf = view.shelves[index]
    shelf.height = postersHeight(row)
    shelf.area.clippingRect = [0,0,m.s.canvas.w*m.scale,shelf.height*m.scale]
    shelf.area.translation = [0,y*m.scale]
    for each start in pageWindow(row.book)
        key = pageKey(row.book,start)
        if row.book.pages[key] = invalid
            row.book.pages[key] = {pending:true}
            ask("contents",contentsPath(m.item.id,m.user,start,row.book.size),invalid,start)
        end if
    end for
    paintPosters(shelf,row.book,{kind:row.kind,shape:row.shape,names:true,active:active})
end sub

function collectionKey(key as string) as boolean
    page = m.details
    chosen = key = "OK" or key = "play"
    if page.section <= 0
        if key <> "play" then return false
        playContents(false)
        return true
    end if
    row = page.rows[page.section-1]
    if row.book = invalid
        if chosen then openLibraryCard(row.items[row.column],key = "play")
        return chosen
    end if
    if chosen
        card = gridCard(row.book,row.book.index)
        if card <> invalid
            openLibraryCard(card,key = "play")
            return true
        end if
        row.book.pages.delete(pageKey(row.book,row.book.index))
    else if key = "left" or key = "right" or key = "down" or key = "channelup" or key = "channeldown" or (key = "up" and row.book.index >= row.book.columns)
        row.book.index = nextCard(row.book,key)
    else
        return false
    end if
    layoutTitle()
    return true
end function

' What it holds plays in its order, a series from its first episode. Songs only when there is nothing to watch.
sub playContents(mixed as boolean)
    page = m.details
    if page.shuffling = true or page.target = invalid then return
    page.shuffling = true
    page.line = {items:[],at:0,heard:false,mixed:mixed}
    if mixed
        ask("inside",insidePath(m.item,m.user,false,true))
    else
        gatherContents(page)
    end if
end sub

sub gatherContents(page as object)
    line = page.line
    while line.items.count() < 300 and line.at < page.order.count()
        item = page.order[line.at]
        line.at++
        if holdsOthers(item,line.heard)
            ask("inside",insidePath(item,m.user,line.heard))
            return
        end if
        line.items.append(insideCards([item],line.heard))
    end while
    if line.items.count() = 0 and not line.heard
        line.heard = true
        line.at = 0
        gatherContents(page)
        return
    end if
    page.shuffling = false
    if line.items.count() = 0
        openMenu(m.item.name,[{name:m.words.nothing_to_play}])
    else if line.heard
        startQueue(musicCards(line.items,true),0,true)
    else
        startFilm(true,line.items.shift(),line.items)
    end if
end sub

sub insideReply(page as object, reply as object, ok as boolean)
    line = page.line
    if not ok
        page.shuffling = false
        sayRefused(reply.status)
        return
    end if
    cards = insideCards(itemsOf(reply.data),line.heard)
    if not line.mixed
        line.items.append(cards)
        gatherContents(page)
        return
    end if
    page.shuffling = false
    if cards.count() = 0
        gather(holderPath(m.item,m.user,true),"mixed")
    else
        startFilm(true,cards.shift(),cards)
    end if
end sub
