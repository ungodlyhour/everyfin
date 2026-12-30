' The page of a playlist: what it is and what can be done with it at the left, everything in it at the right.
sub prepareEntries()
    page = {section:0,action:0,rows:[],book:entryBook(),side:false,canEdit:false}
    m.details = page
    askEntries(page)
    ask("entryRight","/Playlists/"+m.item.id+"/Users/"+m.user)
end sub

sub askEntries(page as object)
    if page.agenda <> invalid then page.book.index = page.agenda.index
    for each start in pageWindow(page.book)
        key = pageKey(page.book,start)
        if page.book.pages[key] <> invalid then continue for
        page.book.pages[key] = {}
        askPart(start,page.book.size)
    end for
end sub

sub askPart(start as integer, limit as integer)
    ask("entries",partOf(entriesPath(m.item.id,m.user),start,limit),invalid,start)
end sub

sub entriesReply(reply as object, ok as boolean)
    page = m.details
    if page = invalid or page.book = invalid then return
    if reply.kind = "entryRight"
        page.canEdit = ok and reply.data.canEdit = true
        if m.pageName = "title" and page.book.total = 0 then paintEntries()
    else if reply.kind = "lineup"
        lineupReply(page,reply,ok)
    else if reply.kind = "entryChange"
        entryChanged(page,ok)
    else
        entriesArrived(page,reply,ok)
    end if
end sub

sub entriesArrived(page as object, reply as object, ok as boolean)
    book = page.book
    key = pageKey(book,reply.index)
    if page.renewing = true
        ' The old order stays in sight until the new one is here.
        if not ok
            page.renewing = false
            endCarry(page)
            paintEntries()
            return
        end if
        if itemsOf(reply.data).count() = 0 and reply.data.totalRecordCount > 0
            page.agenda.index = reply.data.totalRecordCount-1
            renewEntries(page)
            return
        end if
        page.renewing = false
        endCarry(page)
        book.pages = {}
    else if book.pages[key] = invalid
        return
    end if
    if ok
        for each entry in reply.data.items
            numberEntry(entry)
        end for
        book.pages[key] = {items:reply.data.items}
        book.total = reply.data.totalRecordCount
    else
        book.pages[key] = {failed:true}
    end if
    if m.pageName = "title"
        askEntries(page)
        paintEntries()
    else if not ok
        m.details = invalid
        trouble(m.words.page_failed)
    else if m.autoPlay
        m.autoPlay = false
        showTitle()
        playEntries(0)
    else
        page.side = book.total = 0
        showTitle()
    end if
end sub

sub drawEntries()
    s = m.s
    page = m.details
    book = page.book
    for each key in book.pages.keys()
        if book.pages[key].items = invalid then book.pages.delete(key)
    end for
    page.lining = false
    m.detailsView = {}
    titleFace(m.page)
    square = s.square
    ground = panel(m.page,s.gutter,s.titleTop,square.w,square.h)
    glyph = label(ground,chr(m.icons.playlist),0,(square.h-m.t.person.fontSize)/2,square.w,m.t.person)
    glyph.horizAlign = "center"
    if not isMap(m.item.imageTags) or usableText(m.item.imageTags.primary)
        loadPicture(picture(m.page,s.gutter,s.titleTop,square.w,square.h),pictureOf(m.item,false))
    end if
    picture(m.page,s.gutter,s.titleTop,square.w,square.h,"square-"+m.density)
    small = m.t.small.height*m.t.small.fontSize
    y = s.titleTop+square.h+s.splitPicture
    label(m.page,m.words.playlist,s.gutter,y,s.side-s.optionInset,m.t.small)
    y += small
    for each line in storyLines(m.item.name,s.side-s.optionInset,2,m.t.title)
        label(m.page,line,s.gutter,y,s.side-s.optionInset,m.t.title)
        y += m.t.title.height*m.t.title.fontSize
    end for
    y += s.splitFacts
    page.facts = label(m.page,"",s.gutter,y,s.side-s.optionInset,m.t.small)
    page.options = newOptions(m.page,s.gutter-s.optionInset,y+small+s.splitActions,"sideRow",s.sideRow,s.optionHeight)
    shape = "filmList"
    if heardList(m.item) then shape = "songList"
    page.agenda = newAgenda(m.page,shape,s.cornerSpace,s.titleTop,[])
    page.agenda.book = book
    page.agenda.index = book.index
    page.empty = label(m.page,"",page.agenda.area.x,s.canvas.h/2-m.t.heading.fontSize,page.agenda.area.w,m.t.heading,2)
    page.empty.horizAlign = "center"
    askEntries(page)
    paintEntries()
end sub

sub paintEntries()
    page = m.details
    total = page.book.total
    if total = invalid then total = 0
    page.facts.text = entryFacts(total,m.item,m.words)
    page.choices = []
    if total > 0
        page.choices.push({entry:"start",name:m.words.play,icon:"play"})
        page.choices.push({entry:"shuffle",name:m.words.shuffle,icon:"shuffle"})
    else
        page.side = true
    end if
    page.choices.push({entry:"more",name:m.words.more,icon:"more"})
    if page.action >= page.choices.count() then page.action = page.choices.count()-1
    page.empty.text = ""
    if total = 0
        page.empty.text = m.words.nothing_in_it
        if page.canEdit then page.empty.text = m.words.playlist_empty
    end if
    index = -1
    if page.side then index = page.action
    paintOptions(page.options,page.choices,index)
    carried = page.agenda.carried
    page.agenda.edges.uri = "pkg:/images/"+page.agenda.shape+"-"+m.density+".png"
    if carried <> invalid and page.placing <> true then page.agenda.edges.uri = "pkg:/images/"+page.agenda.shape+"-lifted-"+m.density+".png"
    paintAgenda(page.agenda,not page.side)
end sub

function entriesKey(key as string) as boolean
    page = m.details
    list = page.agenda
    if m.menu <> invalid
        choice = m.menu.choices[m.menu.index]
        if (key = "OK" or key = "play") and choice <> invalid and choice.entry <> invalid
            closeMenu()
            useEntry(page,choice.entry)
            return true
        end if
        return menuKey(key)
    end if
    if list.carried <> invalid and page.placing <> true
        if key = "back"
            list.index = list.carried.first
            endCarry(page)
        else if key = "OK"
            placeEntry(page,list.carried.first,list.carried.last)
        else if moveAgenda(list,key)
            list.carried.last = list.index
        else
            return true
        end if
    else if key = "back"
        page.book.index = list.index
        leaveTitle()
        return true
    else if page.side
        if key = "right" and agendaCount(list) > 0
            page.side = false
        else if key = "up" and page.action > 0
            page.action--
        else if key = "down" and page.action+1 < page.choices.count()
            page.action++
        else if key = "OK"
            useEntry(page,page.choices[page.action].entry)
            return true
        else if key = "play" and agendaCount(list) > 0
            playEntries(0)
            return true
        end if
    else if key = "left"
        page.side = true
    else if key = "OK"
        holdOK()
        return true
    else if key = "options"
        entryHeld()
        return true
    else if key = "play"
        playEntries(list.index)
        return true
    else if not moveAgenda(list,key)
        return false
    end if
    askEntries(page)
    paintEntries()
    return true
end function

' OK was let go on an entry.
sub entryChosen()
    page = m.details
    if songsHere()
        songChosen()
        return
    end if
    if m.pageName <> "title" or page = invalid or page.book = invalid or m.menu <> invalid then return
    part = page.book.pages[pageKey(page.book,page.agenda.index)]
    if part <> invalid and part.failed = true
        page.book.pages.delete(pageKey(page.book,page.agenda.index))
        askEntries(page)
        paintEntries()
    else
        playEntries(page.agenda.index)
    end if
end sub

function songsHere() as boolean
    if m.pageName = "library" then return m.catalog.list <> invalid
    return m.pageName = "title" and recordPage(m.item)
end function

sub entryHeld()
    page = m.details
    if songsHere()
        songHeld()
        return
    end if
    if m.pageName <> "title" or page = invalid or page.book = invalid or page.side or page.placing = true then return
    entry = gridCard(page.book,page.agenda.index)
    if entry = invalid then return
    choices = entryChoices(page.agenda.index,page.book.total,true,page.canEdit,m.words)
    if playable(entry) then choices.push({entry:"open",name:m.words.open_details,icon:"info"})
    openMenu(entry.name,choices)
end sub

sub useEntry(page as object, action as string)
    index = page.agenda.index
    if action = "start"
        playEntries(0)
    else if action = "shuffle"
        playEntries(-1)
    else if action = "more"
        heart = {entry:"favorite",name:m.words.favorite_add,icon:"favoriteBorder"}
        if m.item.userData.isFavorite = true then heart = {entry:"favorite",name:m.words.favorite_remove,icon:"favorite"}
        openMenu(m.item.name,[heart])
    else if action = "favorite"
        markTitle(m.item,"favorite")
    else if action = "play"
        playEntries(index)
    else if action = "open"
        openTitle(gridCard(page.book,index).id,false)
    else if action = "carry"
        page.agenda.carried = {first:index,last:index}
        paintEntries()
    else if action = "first"
        placeEntry(page,index,0)
    else if action = "last"
        placeEntry(page,index,page.book.total-1)
    else if action = "remove"
        changeEntry(page,{item:gridCard(page.book,index).id,first:index})
    end if
end sub

sub endCarry(page as object)
    page.placing = false
    page.agenda.carried = invalid
end sub

' The entry is shown in its new place while the server hears of it.
sub placeEntry(page as object, first as integer, last as integer)
    if first = last
        endCarry(page)
        return
    end if
    page.agenda.carried = {first:first,last:last}
    page.agenda.index = last
    changeEntry(page,{item:gridCard(page.book,first).id,first:first,last:last})
    paintEntries()
end sub

sub changeEntry(page as object, edit as object)
    page.placing = true
    edit.list = m.item.id
    m.top.request = {kind:"document",document:"playlist",turn:m.turn,index:0,auth:authorization(),server:m.server,user:m.user,edit:edit}
end sub

' Look again after a failure as well. It can come after half of the change.
sub entryChanged(page as object, ok as boolean)
    renewEntries(page)
    if not ok then openMenu(m.words.page_failed,[])
end sub

sub renewEntries(page as object)
    page.renewing = true
    askPart(int(page.agenda.index/page.book.size)*page.book.size,page.book.size)
end sub

' From an entry on, or all of them mixed.
sub playEntries(index as integer)
    page = m.details
    if page.lining = true or page.placing = true then return
    path = entriesPath(m.item.id,m.user)
    start = index
    limit = 100
    if index < 0
        limit = 300
        start = 0
        if page.book.total > limit then start = rnd(page.book.total-limit+1)-1
    else if heardList(m.item)
        songs = loadedSongs(page.book,index)
        if songs.items.count() = 0 then return
        startQueue(songs.items,songs.index,true,{path:path,next:songs.next,total:page.book.total})
        return
    end if
    page.lining = true
    page.mixed = index < 0
    ask("lineup",partOf(path,start,limit),invalid,start)
end sub

sub lineupReply(page as object, reply as object, ok as boolean)
    page.lining = false
    items = []
    songs = heardList(m.item)
    for each item in itemsOf(reply.data)
        if (songs and validCard(item) and item.type = "Audio") or (not songs and playable(item)) then items.push(item)
    end for
    if items.count() = 0
        message = m.words.nothing_to_play
        if not ok then message = m.words.page_failed
        openMenu(m.item.name,[{name:message}])
        return
    end if
    if page.mixed
        if songs
            startMixed(items)
            return
        end if
        queue = songQueue(items,rnd(items.count())-1)
        shuffleSongs(queue)
        items = queue.items
    end if
    startFilm(page.mixed,items.shift(),items)
end sub

function entrySlot(root as object, list as object) as object
    s = m.s
    area = list.area
    inset = s.rowInset+s.border
    size = s.filmEntry
    name = "filmEntry"
    if list.shape = "songList"
        size = {w:s.songEntry,h:s.songEntry}
        name = "songEntry"
    end if
    slot = {root:root,size:size,heard:name = "songEntry"}
    frame = place(root,"Group",inset,inset)
    if m.smooth
        frame = place(root,"MaskGroup",inset,inset)
        frame.maskUri = "pkg:/images/mask-"+name+"-"+m.density+".png"
    end if
    slot.ground = panel(frame,0,0,size.w,size.h)
    slot.glyph = label(frame,"",0,(size.h-m.t.person.fontSize)/2,size.w,m.t.person)
    slot.glyph.horizAlign = "center"
    slot.photo = picture(frame,0,0,size.w,size.h)
    slot.bar = panel(frame,s.lineInset,size.h-s.lineInset-s.barHeight,size.w-2*s.lineInset,s.barHeight)
    slot.bar.color = m.c.ahead
    slot.done = panel(frame,s.lineInset,size.h-s.lineInset-s.barHeight,1,s.barHeight)
    slot.done.color = m.c.accent
    slot.tick = picture(frame,size.w-s.lineInset-s.tick,s.lineInset,s.tick,s.tick,"sign")
    label(slot.tick,chr(m.icons.watched),0,0,s.tick,m.t.watched)
    slot.x = inset+size.w+s.rowSpace
    slot.line = m.t.label.height*m.t.label.fontSize
    slot.small = m.t.small.height*m.t.small.fontSize
    slot.right = area.w-inset
    slot.name = label(root,"",slot.x,0,1,m.t.label)
    slot.detail = label(root,"",slot.x,0,1,m.t.small)
    slot.length = label(root,"",slot.x,(area.h-slot.small)/2,slot.right-slot.x,m.t.small)
    slot.length.horizAlign = "right"
    return slot
end function

sub bindEntry(slot as object, list as object, entry as object)
    s = m.s
    known = entry.id <> invalid
    line = {name:"",detail:"",length:""}
    path = ""
    if known
        line = entryWords(entry,slot.heard,m.words)
        path = pictureOf(entry,not slot.heard)
        if isMap(entry.imageTags) and entry.imageTags.primary = invalid and entry.albumPrimaryImageTag = invalid and (slot.heard or (entry.imageTags.thumb = invalid and itemsOf(entry.backdropImageTags).count() = 0)) then path = ""
    end if
    if slot.carried = true and m.details.placing <> true then line.detail = m.words.move_help
    slot.name.text = line.name
    slot.detail.text = line.detail
    slot.length.text = line.length
    room = slot.right-slot.x
    if line.length <> "" then room -= textWidth(line.length,m.t.small)+s.rowSpace
    slot.name.width = room*m.scale
    slot.detail.width = room*m.scale
    height = slot.line
    if line.detail <> "" then height += s.rowLine+slot.small
    y = (list.area.h-height)/2
    slot.name.translation = [slot.x*m.scale,y*m.scale]
    slot.detail.translation = [slot.x*m.scale,(y+slot.line+s.rowLine)*m.scale]
    slot.photo.visible = path <> ""
    if path = "" then slot.photo.uri = "" else loadPicture(slot.photo,path)
    slot.glyph.text = ""
    if known and path = ""
        glyph = m.icons.movie
        if slot.heard then glyph = m.icons.music
        slot.glyph.text = chr(glyph)
    end if
    share = 0
    played = false
    if known and not slot.heard
        share = elapsedShare(entry)
        played = isMap(entry.userData) and entry.userData.played = true
    end if
    slot.bar.visible = share > 0
    slot.done.visible = share > 0
    slot.done.width = (slot.size.w-2*s.lineInset)*m.scale*share
    slot.tick.visible = played
end sub

' What was watched since shows on the entries that are here.
sub updateBook(book as dynamic, item as object)
    if book = invalid then return
    for each key in book.pages
        part = book.pages[key]
        if part.items = invalid then continue for
        updateCards([part],item)
        for each entry in part.items
            if entry.id = item.id then numberEntry(entry)
        end for
    end for
end sub
