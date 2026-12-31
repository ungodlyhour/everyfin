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
        renewEntries(page)
        ' Look again after a failure as well. It can come after half of the change.
        if not ok then sayRefused(reply.status)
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
        book.pages[key] = {failed:true,status:reply.status}
        tryLater(reply.status)
    end if
    if m.pageName = "title"
        askEntries(page)
        paintEntries()
    else if not ok
        m.details = invalid
        pageFailed(reply.status)
    else if m.autoPlay
        m.autoPlay = false
        showTitle()
        if m.playWay = "shuffle" then playEntries(-1) else playEntries(0)
    else
        page.side = book.total = 0
        showTitle()
    end if
end sub

sub drawEntries()
    s = m.s
    page = m.details
    book = page.book
    dropPending(book)
    page.lining = false
    ' The new order did not get here before somebody left.
    isOld = page.renewing = true or page.placing = true
    page.placing = false
    m.detailsView = {}
    titleFace(m.page)
    head = splitHead(m.words.playlist,s.square,"square",m.icons.playlist)
    page.facts = head.facts
    page.options = newOptions(m.page,s.gutter-s.optionInset,head.below,"sideRow",s.sideRow,s.optionHeight)
    shape = "filmList"
    if heardList(m.item) then shape = "songList"
    page.agenda = newAgenda(m.page,shape,s.cornerSpace,s.titleTop,[])
    page.agenda.book = book
    page.agenda.index = book.index
    page.empty = label(m.page,"",page.agenda.area.x,s.canvas.h/2-m.t.heading.fontSize,page.agenda.area.w,m.t.heading,2)
    page.empty.horizAlign = "center"
    askEntries(page)
    if isOld then renewEntries(page)
    paintEntries()
end sub

' What a long list belongs to, beside it, as in split_page.dart. Says where the actions begin.
function splitHead(kicker as dynamic, size as object, shape as string, sign as integer) as object
    s = m.s
    ground = panel(m.page,s.gutter,s.titleTop,size.w,size.h)
    ground.color = m.c.surfaceRaised
    glyph = label(ground,chr(sign),0,(size.h-m.t.person.fontSize)/2,size.w,m.t.person)
    glyph.horizAlign = "center"
    loadPicture(picture(m.page,s.gutter,s.titleTop,size.w,size.h),pictureOf(m.item))
    picture(m.page,s.gutter,s.titleTop,size.w,size.h,shape+"-"+m.density)
    small = m.t.small.height*m.t.small.fontSize
    width = s.side-s.optionInset
    y = s.titleTop+size.h+s.splitPicture
    if usableText(kicker)
        label(m.page,kicker,s.gutter,y,width,m.t.small)
        y += small
    end if
    for each line in storyLines(m.item.name,width,2,m.t.title)
        label(m.page,line,s.gutter,y,width,m.t.title)
        y += m.t.title.height*m.t.title.fontSize
    end for
    y += s.splitFacts
    return {facts:label(m.page,"",s.gutter,y,width,m.t.small),below:y+small+s.splitActions}
end function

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
        if page.canEdit then page.empty.text = m.words.playlist_empty_on_tv
    end if
    index = -1
    if page.side and not inCorner() then index = page.action
    paintOptions(page.options,page.choices,index)
    carried = page.agenda.carried
    page.agenda.edges.uri = "pkg:/images/"+page.agenda.shape+"-"+m.density+".png"
    if carried <> invalid and page.placing <> true then page.agenda.edges.uri = "pkg:/images/"+page.agenda.shape+"-lifted-"+m.density+".png"
    paintAgenda(page.agenda,not page.side and not inCorner())
end sub

function entriesKey(key as string) as boolean
    page = m.details
    list = page.agenda
    if m.menu <> invalid then return menuKey(key)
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
        else if key = "up"
            enterCorner()
            return true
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
        if key = "up" then enterCorner()
        return key = "up"
    end if
    askEntries(page)
    paintEntries()
    return true
end function

' OK was let go on an entry.
sub entryChosen()
    page = m.details
    if m.menu <> invalid and m.menu.base <> invalid
        menuKey("OK")
        return
    else if inSongQueue()
        playSong(m.nowPlaying.queue.list.index,true)
        return
    else if songsHere()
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
    if m.menu <> invalid and m.menu.base <> invalid
        openQueuedVideo()
        return
    else if inSongQueue()
        openQueuedSong()
        return
    else if songsHere()
        songHeld()
        return
    end if
    if m.pageName <> "title" or page = invalid or page.book = invalid or page.side or page.placing = true then return
    entry = gridCard(page.book,page.agenda.index)
    if entry = invalid then return
    openCardMenu(entry,"",entryChoices(page.agenda.index,page.book.total,page.canEdit,m.words))
end sub

sub useEntry(page as object, action as string)
    index = page.agenda.index
    if action = "start"
        playEntries(0)
    else if action = "shuffle"
        playEntries(-1)
    else if action = "more"
        openCardMenu(m.item,m.item.id,[likedChoice(m.item,m.words)])
    else if action = "play"
        playEntries(index)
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

sub renewEntries(page as object)
    page.renewing = true
    page.stale = false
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
        if ok then notify(m.words.nothing_to_play) else sayRefused(reply.status)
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
    else if list.shape = "libraryList"
        size = s.libraryEntry
        name = "libraryEntry"
    else if list.shape = "episodeList"
        size = s.episode
        name = "episode"
    end if
    slot = {root:root,size:size,heard:name = "songEntry"}
    frame = cutOut(root,inset,inset,size.w,size.h,name)
    slot.ground = panel(frame,0,0,size.w,size.h)
    slot.ground.color = m.c.surfaceRaised
    style = m.t.missing
    if slot.heard then style = m.t.missingSmall
    slot.glyph = label(frame,"",0,(size.h-style.fontSize)/2,size.w,style)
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
    slot.story = []
    if name = "episode" then slot.story = [label(root,"",slot.x,0,slot.right-slot.x,m.t.rowStory),label(root,"",slot.x,0,slot.right-slot.x,m.t.rowStory)]
    return slot
end function

sub bindEntry(slot as object, list as object, entry as object)
    s = m.s
    known = entry.id <> invalid
    line = {name:"",detail:"",length:""}
    path = ""
    if known
        line = entryWords(entry,slot.heard,m.words)
        if slot.story.count() > 0 then line = episodeWords(entry,m.words)
        shape = "wide"
        if slot.heard then shape = "poster"
        path = pictureOf(entry,shape)
    end if
    if slot.carried = true and m.details.placing <> true then line.detail = m.words.move_help_on_tv
    showRow(slot,line,path,list.area.h)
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

sub showRow(slot as object, line as object, path as string, high as float)
    s = m.s
    write(slot.name, line.name)
    write(slot.detail, line.detail)
    slot.length.text = line.length
    room = slot.right-slot.x
    if line.length <> "" then room -= textWidth(line.length,m.t.small)+s.rowSpace
    slot.name.width = room*m.scale
    slot.detail.width = room*m.scale
    height = slot.line
    if line.detail <> "" then height += s.rowLine+slot.small
    story = []
    leading = m.t.rowStory.height*m.t.rowStory.fontSize
    if slot.story.count() > 0 then story = storyLines(line.story,room,slot.story.count(),m.t.rowStory)
    if story.count() > 0 then height += s.rowLine+story.count()*leading
    y = (high-height)/2
    slot.name.translation = [slot.x*m.scale,y*m.scale]
    y += slot.line+s.rowLine
    slot.detail.translation = [slot.x*m.scale,y*m.scale]
    if line.detail <> "" then y += slot.small+s.rowLine
    for i = 0 to slot.story.count()-1
        text = ""
        if i < story.count() then text = story[i]
        write(slot.story[i],text)
        slot.story[i].translation = [slot.x*m.scale,(y+i*leading)*m.scale]
    end for
    slot.photo.visible = path <> ""
    loadPicture(slot.photo,path)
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
