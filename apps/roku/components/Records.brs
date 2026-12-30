' The page of an album or an artist: what it is and what can be done with it, its songs in rows, and
' related music below.
sub prepareRecord()
    parts = recordPaths(m.item,m.user,m.words)
    m.details = {section:0,action:0,rows:[],songs:[],at:0,inSongs:false,parts:parts,remaining:parts.count()-1}
    ask("songs",parts[0].path)
    for i = 1 to parts.count()-1
        ask("recordPart",parts[i].path,invalid,i)
    end for
end sub

sub recordReply(reply as object, ok as boolean)
    page = m.details
    if page = invalid or page.parts = invalid then return
    if reply.kind = "recordPart"
        part = page.parts[reply.index]
        part.items = musicCards(reply.data)
        if part.kind = "clips"
            part.items = []
            for each item in itemsOf(reply.data)
                if playable(item) then part.items.push(item)
            end for
        end if
        page.remaining--
        if m.pageName = "title" then fillRecord()
        return
    end if
    if not ok and m.item.type = "MusicAlbum"
        m.details = invalid
        trouble(m.words.page_failed)
        return
    end if
    page.songs = musicCards(reply.data,true)
    for i = 0 to page.songs.count()-1
        page.songs[i] = editableTitle(page.songs[i])
        if m.song <> invalid and m.song.item.id = page.songs[i].id then page.at = i
    end for
    if m.item.type = "MusicArtist"
        shown = []
        for each song in page.songs
            if shown.count() < m.s.artistSongs then shown.push(song)
        end for
        if page.at >= shown.count() then page.at = 0
        if shown.count() > 0 then page.rows.push(titleRow("songs",m.words.songs,"songRows",shown))
    end if
    showTitle()
    if m.autoPlay
        m.autoPlay = false
        recordAction("play")
    end if
end sub

' The rows come all at once, in the order of the client.
sub fillRecord()
    page = m.details
    if page.remaining > 0 or page.filled = true then return
    page.filled = true
    for each part in page.parts
        if part.items <> invalid and part.items.count() > 0 then page.rows.push(titleRow(part.kind,part.title,part.shape,part.items))
    end for
    layoutTitle()
end sub

sub drawRecord()
    s = m.s
    page = m.details
    album = m.item.type = "MusicAlbum"
    if album
        coverGlow(m.page,m.item)
    else if itemsOf(m.item.backdropImageTags).count() > 0
        titleWall()
    end if
    stack = place(m.page,"Group",0,0)
    stack.id = "details"
    content = place(stack,"Group",0,0)
    m.detailsView = {stack:stack,content:content,scroll:motion(stack.id),shelves:[],hasStory:false,peek:s.recordPeek}
    view = m.detailsView
    if album
        view.head = s.albumHeight
        drawAlbum(content)
        if page.songs.count() > 0
            view.list = newSongs(content,"albumSongs",0,s.albumTop,page.songs,{height:s.albumHeight,below:s.albumEnd,numbered:true,artists:hasGuests(m.item,page.songs),albums:false,headings:discHeadings(page.songs,m.words)})
        else
            empty = label(content,m.words.library_empty,s.albumSongs.x,(s.albumHeight-m.t.heading.fontSize*m.t.heading.height)/2,s.canvas.w-s.albumSongs.x,m.t.heading)
            empty.horizAlign = "center"
        end if
    else
        view.head = s.artistHeight
        drawArtist(content)
        if page.songs.count() > 0
            songs = page.rows[0].items
            view.songsTitle = label(content,m.words.songs,s.gutter,view.head,s.titleWidth,m.t.heading)
            view.list = newSongs(content,"songRows",view.head+s.shelfTitle,0,songs,{height:songs.count()*s.songRow,below:0,numbered:false,artists:false,albums:true,headings:[]})
        end if
    end if
    if view.list <> invalid then view.list.index = page.at
    titleFace(content)
    drawActions()
    if page.filled = true then layoutTitle() else fillRecord()
end sub

function recordPicture(parent as object, x as float, y as float, width as float, mask as string, glyph as integer, style as object) as object
    frame = place(parent,"Group",x,y)
    if m.smooth
        frame = place(parent,"MaskGroup",x,y)
        frame.maskUri = "pkg:/images/mask-"+mask+"-"+m.density+".png"
    end if
    ground = panel(frame,0,0,width,width)
    ground.color = m.c.surfaceRaised
    symbol = label(ground,chr(glyph),0,(width-style.fontSize)/2,width,style)
    symbol.horizAlign = "center"
    if isMap(m.item.imageTags) and usableText(m.item.imageTags.primary) then loadPicture(picture(frame,0,0,width,width),pictureOf(m.item,false))
    return frame
end function

sub drawAlbum(content as object)
    s = m.s
    page = m.details
    recordPicture(content,s.gutter,s.albumTop,s.albumCover,"albumCover",m.icons.album,m.t.cover)
    y = s.albumTop+s.albumCover+s.albumPicture
    for each line in storyLines(m.item.name,s.albumSide,2,m.t.title)
        label(content,line,s.gutter,y,s.albumSide,m.t.title)
        y += m.t.title.height*m.t.title.fontSize
    end for
    y += s.albumArtist
    artist = label(content,artistLine(m.item),s.gutter,y,s.albumSide,m.t.heading)
    artist.color = m.c.textMuted
    y += m.t.heading.height*m.t.heading.fontSize+s.albumFacts
    label(content,recordFacts(m.item,page.songs,m.words),s.gutter,y,s.albumSide,m.t.small)
    y += m.t.small.height*m.t.small.fontSize
    badges = songBadges(page.songs)
    if badges.count() > 0 and setting(m.current,"file_badges") = "on"
        tones = []
        for each badge in badges
            tone = "surface"
            if badge.special then tone = "behindCinemaSound"
            tones.push({text:badge.text,tone:tone})
        end for
        drawBadges(content,tones,s.gutter,y+s.albumBadges,s.gutter+s.albumSide)
        y += s.albumBadges+s.badgeHeight
    end if
    m.detailsView.actionsTop = y+s.albumActions
end sub

sub drawArtist(content as object)
    s = m.s
    recordPicture(content,s.gutter,s.artistTop,s.artistPhoto,"artistPhoto",m.icons.person,m.t.missing)
    if not m.smooth then picture(content,s.gutter,s.artistTop,s.artistPhoto,s.artistPhoto,"artistPhoto-"+m.density)
    x = s.gutter+s.artistPhoto+s.artistGap
    story = storyLines(m.item.overview,s.artistWords,3)
    most = 2
    if story.count() > 0 then most = 1
    names = storyLines(m.item.name,s.artistWords,most,m.t.display)
    genres = []
    for each genre in itemsOf(m.item.genres)
        if genres.count() < 3 then genres.push(genre)
    end for
    advance = m.t.display.height*m.t.display.fontSize
    small = m.t.small.height*m.t.small.fontSize
    height = names.count()*advance
    if genres.count() > 0 then height += s.artistGenres+small
    if story.count() > 0 then height += s.artistStory+story.count()*s.summaryLeading
    y = s.artistTop+(s.artistPhoto-height)/2
    for each line in names
        label(content,line,x,y,s.artistWords,m.t.display)
        y += advance
    end for
    if genres.count() > 0
        label(content,genres.join(", "),x,y+s.artistGenres,s.artistWords,m.t.small)
        y += s.artistGenres+small
    end if
    y += s.artistStory
    for each line in story
        label(content,line,x,y,s.artistWords,m.t.body)
        y += s.summaryLeading
    end for
    m.detailsView.actionsTop = s.artistTop+s.artistPhoto+s.artistActions
end sub

function inSongs(page as object) as boolean
    if page.section < 1 then return page.inSongs = true
    return page.rows[page.section-1].kind = "songs"
end function

sub paintSongs()
    if m.pageName = "library"
        if m.catalog.list <> invalid then paintAgenda(m.catalog.list,m.grid.focus = "cards")
        return
    end if
    if m.pageName <> "title" or m.detailsView = invalid or m.detailsView.list = invalid then return
    view = m.detailsView
    active = inSongs(m.details)
    if view.songsTitle <> invalid
        view.songsTitle.color = m.c.textMuted
        if active then view.songsTitle.color = m.c.text
    end if
    paintAgenda(view.list,active)
end sub

' What the page of a film does as well is left to that.
function recordKey(key as string) as boolean
    page = m.details
    album = m.item.type = "MusicAlbum"
    if inSongs(page)
        if moveAgenda(m.detailsView.list,key)
            page.at = m.detailsView.list.index
            paintSongs()
        else if key = "left"
            if not album then return true
            page.inSongs = false
            highlightTitle()
        else if key = "OK"
            holdOK()
        else if key = "options"
            entryHeld()
        else if key = "play"
            songChosen()
        else
            return key = "right" or (album and key = "up")
        end if
        return true
    end if
    if page.section > 0 then return false
    if key = "play"
        recordAction("play")
        return true
    end if
    if key = "right" and album and page.songs.count() > 0 and page.action+1 >= m.detailsView.buttons.count()
        page.inSongs = true
        highlightTitle()
        return true
    end if
    return false
end function

sub songChosen()
    if m.menu <> invalid then return
    if m.pageName = "library"
        playSongs(m.grid.index)
    else if inSongs(m.details)
        startQueue(m.details.songs,m.details.at,true)
    end if
end sub

sub songHeld()
    if m.menu <> invalid then return
    page = ""
    if m.pageName = "library"
        song = gridCard(m.grid,m.grid.index)
        if isMap(m.grid.whole) then page = m.grid.whole.id
    else
        if not inSongs(m.details) then return
        song = m.details.songs[m.details.at]
        page = m.item.id
    end if
    if song = invalid then return
    openMenu(song.name,songChoices(song,m.song <> invalid,page,m.words))
    m.menu.about = song
end sub

function recordChoices() as object
    choices = queueChoices(m.song <> invalid,m.words)
    if m.item.type = "MusicAlbum" then choices.append(artistChoices(m.item,m.item.id,m.words))
    return choices
end function

sub recordAction(key as string)
    songs = m.details.songs
    if key = "more"
        openMenu(m.item.name,recordChoices())
        m.menu.about = m.item
    else if songs.count() = 0
        return
    else if key = "mix"
        gather(mixPath(m.item,m.user),"")
    else if key = "songs"
        page = listPage(m.grid,{name:m.item.name},songSection(m.words),{})
        page.whole = m.item
        openList(page,"artistIds="+m.item.id)
    else if m.item.type = "MusicArtist"
        way = ""
        if key = "shuffle" then way = "mixed"
        gather(holderPath(m.item,m.user,key = "shuffle"),way)
    else if key = "shuffle"
        startMixed(songs)
    else
        startQueue(songs,0,true)
    end if
end sub

' What was chosen in the menu of a song, an album or an artist.
sub useSong(choice as object, item as object)
    if choice.entry = "open"
        openTitle(choice.id,false)
    else if choice.entry = "play"
        startQueue([item],0,true)
    else if choice.entry = "mix"
        gather(mixPath(item,m.user),"")
    else if choice.entry = "favorite"
        markTitle(item,"favorite")
    else if item.type = "Audio"
        joinSongs([item],choice.entry)
    else
        gather(holderPath(item,m.user),choice.entry)
    end if
end sub
