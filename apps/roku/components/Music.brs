sub enterMusic(index as integer)
    m.grid = invalid
    m.music = {place:index,id:m.libraries[index-2].id,focus:"bar",tab:0,columns:gridColumns("square")}
    drawMusicPage()
    loadMusic(0)
end sub

' Back from a page that was opened here.
sub showMusic()
    drawMusicPage()
    drawMusic()
end sub

sub drawMusicPage()
    newPage("music")
    s = m.s
    music = m.music
    music.tabs = []
    music.shelves = []
    drawNavigation()
    x = s.gutter-s.actionInset
    for each name in musicSections(m.words)
        b = actionButton(m.page,{label:name},x,s.topBar,true)
        music.tabs.push(b)
        x += b.width+s.quietGap
    end for
    music.notice = centred("",s.rowsTop,m.t.heading)
    for i = 0 to 2
        music.shelves.push(newShelf(m.page,i))
    end for
end sub

sub loadMusic(offset as integer, returning = false as boolean)
    m.turn++
    music = m.music
    music.offset = offset
    music.returning = returning
    music.rows = []
    music.row = 0
    music.parts = []
    paths = musicQueries(music.id,m.user,music.tab,offset)
    music.remaining = paths.count()
    music.failed = 0
    music.more = false
    for i = 0 to paths.count()-1
        music.parts.push(invalid)
        ask("records",paths[i],invalid,i)
    end for
    drawMusic()
end sub

sub musicReply(reply as object, ok as boolean)
    music = m.music
    if music = invalid or m.pageName <> "music" then return
    if reply.kind = "tracks"
        if m.menu = invalid or m.menu.serial <> reply.index then return
        if not ok
            openMenu(m.words.page_failed,[])
            return
        end if
        album = music.album
        tracks = musicCards(reply.data,true)
        if tracks.count() = 0
            openMenu(m.words.library_empty,[])
            return
        end if
        if album.play
            closeMenu()
            startQueue(tracks,0,true)
            return
        end if
        choices = []
        if album.offset > 0 then choices.push({name:m.words.previous,trackPage:album.offset-50})
        for i = 0 to tracks.count()-1
            choices.push({name:tracks[i].name,songIndex:i})
        end for
        if isMap(reply.data) and reply.data.totalRecordCount <> invalid and reply.data.totalRecordCount > album.offset+itemsOf(reply.data).count()
            choices.push({name:m.words.next,trackPage:album.offset+50})
        end if
        album.tracks = tracks
        openMenu(album.item.name,choices)
        return
    end if
    if ok
        music.parts[reply.index] = musicCards(reply.data)
        if music.tab > 0 and isMap(reply.data) and reply.data.totalRecordCount <> invalid
            music.more = music.parts[0].count() > 0 and reply.data.totalRecordCount > music.offset+itemsOf(reply.data).count()
        end if
    else
        music.failed++
    end if
    music.remaining--
    if music.remaining > 0 then return
    music.rows = musicRows(music.parts,m.words,music.tab,music.columns)
    if music.rows.count() > 0 and music.returning then music.row = music.rows.count()-1
    drawMusic()
end sub

sub drawMusic()
    music = m.music
    active = -1
    if music.focus = "bar" then active = music.place
    focusNavigation(active)
    for i = 0 to music.tabs.count()-1
        focusAction(music.tabs[i],music.focus = "tabs" and music.tab = i)
        if music.tab = i and music.focus <> "tabs" then music.tabs[i].caption.color = m.c.text
    end for
    music.notice.text = ""
    if music.rows.count() = 0
        music.notice.text = m.words.library_empty
        if music.remaining > 0
            music.notice.text = m.words.music_loading
        else if music.failed > 0
            music.notice.text = m.words.page_failed+"   "+m.words.try_again
        end if
    end if
    s = m.s
    y = s.topBar+s.navHeight+s.sectionInset
    height = s.square.h+s.rowExtra
    if music.tab <> 0
        y -= s.cardTop
        height -= s.cardTop
    end if
    first = intAtLeast(music.row-1,0)
    for i = 0 to music.shelves.count()-1
        shelf = music.shelves[i]
        index = first+i
        shelf.area.visible = index < music.rows.count() and y < s.canvas.h
        if shelf.area.visible
            layoutShelf(shelf,music.rows[index],index,y,music.focus = "cards" and index = music.row)
        else if shelf.index <> invalid
            for each tile in shelf.tiles
                tile.poster.uri = ""
                tile.id = invalid
            end for
            shelf.index = invalid
        end if
        y += height
    end for
end sub

sub openRecord(item as object, play as boolean, offset = 0 as integer)
    m.music.album = {item:item,play:play,offset:offset}
    openMenu(item.name,[{name:m.words.music_loading}])
    ask("tracks",genreSongs(item,m.user,offset),invalid,m.menuSerial)
end sub

function musicKey(key as string) as boolean
    music = m.music
    if m.menu <> invalid
        choice = m.menu.choices[m.menu.index]
        if (key = "OK" or key = "play") and choice <> invalid
            if choice.trackPage <> invalid
                openRecord(music.album.item,false,choice.trackPage)
                return true
            else if choice.songIndex <> invalid
                closeMenu()
                startQueue(music.album.tracks,choice.songIndex,true)
                return true
            end if
        end if
        return menuKey(key)
    end if
    if key = "back"
        if music.focus = "bar"
            openLibrary(1)
            return true
        end if
        music.focus = "bar"
    else if music.focus = "bar"
        if key = "left" or key = "right"
            index = music.place-1
            if key = "right" then index = music.place+1
            openLibrary(index)
            return true
        end if
        if key = "down" or key = "OK" then music.focus = "tabs"
    else if music.focus = "tabs"
        before = music.tab
        if key = "up" then music.focus = "bar"
        if key = "left" and before > 0 then music.tab--
        if key = "right" and before+1 < music.tabs.count() then music.tab++
        if music.tab <> before
            loadMusic(0)
            return true
        end if
        if key = "down" or key = "OK" then music.focus = "cards"
    else if music.rows.count() = 0
        if key = "up" then music.focus = "tabs"
        if key = "OK" and music.remaining = 0 then loadMusic(music.offset)
    else
        row = music.rows[music.row]
        if key = "up" and music.row = 0
            if music.offset > 0
                loadMusic(music.offset-48,true)
                return true
            end if
            music.focus = "tabs"
        else if key = "up" or key = "down"
            if key = "up"
                music.row--
            else if music.row+1 < music.rows.count()
                music.row++
            else if music.more
                loadMusic(music.offset+48)
                return true
            end if
            if music.tab <> 0
                target = music.rows[music.row]
                target.column = row.column
                if target.column >= target.items.count() then target.column = target.items.count()-1
            end if
        else if key = "left" and row.column > 0
            row.column--
        else if key = "right" and row.column+1 < row.items.count()
            row.column++
        else if key = "OK" or key = "play"
            item = row.items[row.column]
            if item.type = "MusicGenre" or item.type = "Genre"
                openRecord(item,key = "play")
            else if item.type <> "Audio"
                openTitle(item.id,key = "play")
            else if music.tab = 5
                startQueue(music.parts[0],music.row*music.columns+row.column,true)
            else
                startQueue([item],0,true)
            end if
            return true
        end if
    end if
    drawMusic()
    return true
end function
