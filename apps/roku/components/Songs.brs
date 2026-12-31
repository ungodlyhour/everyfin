' Songs under each other, as SongList in the client. The rows are those of an agenda. The highlighted one is white.
function newSongs(parent as object, shape as string, y as float, top as float, songs as object, options as object) as object
    list = newAgenda(parent,shape,y,top,[])
    list.songs = options
    list.height = options.height
    list.root.clippingRect = [0,0,list.area.w*m.scale,list.height*m.scale]
    fillAgenda(list,songs)
    return list
end function

function songSlot(root as object, list as object) as object
    s = m.s
    look = list.songs
    slot = {root:root}
    small = m.t.small.height*m.t.small.fontSize
    slot.small = small
    slot.line = m.t.label.height*m.t.label.fontSize
    if look.headings.count() > 0
        slot.heading = label(root,"",s.songInset,-s.songHeadingEnd-slot.line,s.titleWidth,m.t.label)
        slot.heading.color = m.c.textMuted
    end if
    x = s.songInset
    if look.numbered
        slot.number = label(root,"",x,(s.songRow-m.t.track.height*m.t.track.fontSize)/2,s.songPicture,m.t.track)
        slot.number.horizAlign = "center"
    else
        y = (s.songRow-s.songPicture)/2
        slot.cover = root
        if m.smooth
            slot.cover = cutOut(root,x,y,s.songPicture,s.songPicture,"songPicture")
            slot.ground = panel(slot.cover,0,0,s.songPicture,s.songPicture)
            slot.photo = picture(slot.cover,0,0,s.songPicture,s.songPicture)
        else
            slot.ground = panel(root,x,y,s.songPicture,s.songPicture)
            slot.photo = picture(root,x,y,s.songPicture,s.songPicture)
        end if
        slot.ground.color = m.c.surfaceRaised
        slot.glyph = label(slot.ground,chr(m.icons.music),0,(s.songPicture-m.t.playing.fontSize)/2,s.songPicture,m.t.playing)
        slot.glyph.horizAlign = "center"
        slot.glyph.color = m.c.textMuted
    end if
    slot.sign = label(root,chr(m.icons.playing),x,(s.songRow-m.t.playing.fontSize)/2,s.songPicture,m.t.playing)
    slot.sign.horizAlign = "center"
    slot.x = x+s.songPicture+s.songWords
    slot.name = label(root,"",slot.x,0,1,m.t.label)
    slot.detail = label(root,"",slot.x,0,1,m.t.small)
    x = list.area.w-s.songInset-s.songLength
    slot.length = label(root,"",x,(s.songRow-small)/2,s.songLength,m.t.small)
    slot.length.horizAlign = "right"
    x -= s.songHeart
    slot.heart = label(root,chr(m.icons.favorite),x,(s.songRow-m.t.heart.fontSize)/2,s.songHeart,m.t.heart)
    slot.heart.horizAlign = "center"
    if look.albums
        x -= s.songAlbum
        slot.album = label(root,"",x+s.songAlbumInset,(s.songRow-small)/2,s.songAlbum-s.songAlbumInset,m.t.small)
    end if
    slot.name.width = (x-slot.x)*m.scale
    slot.detail.width = slot.name.width
    return slot
end function

sub bindSong(slot as object, list as object, index as integer, song as object)
    s = m.s
    slot.tone = invalid
    slot.id = song.id
    write(slot.name, song.name)
    write(slot.detail, "")
    if list.songs.artists then write(slot.detail, artistLine(song))
    height = slot.line
    if slot.detail.text <> "" then height += slot.small
    y = (s.songRow-height)/2
    slot.name.translation = [slot.x*m.scale,y*m.scale]
    slot.detail.translation = [slot.x*m.scale,(y+slot.line)*m.scale]
    slot.length.text = ""
    if song.runTimeTicks <> invalid and song.runTimeTicks > 0 then slot.length.text = clockLabel(int(song.runTimeTicks/10000000#))
    slot.heart.visible = slot.carried or (isMap(song.userData) and song.userData.isFavorite = true)
    slot.heart.text = chr(m.icons.favorite)
    if slot.carried then slot.heart.text = chr(m.icons.move)
    if slot.album <> invalid
        write(slot.album, "")
        if usableText(song.album) then write(slot.album, song.album)
    end if
    if slot.number <> invalid
        number = index+1
        if song.indexNumber <> invalid then number = song.indexNumber
        slot.number.text = number.toStr()
    else
        path = pictureOf(song)
        slot.pictured = path <> ""
        loadPicture(slot.photo,path)
    end if
    if slot.heading <> invalid
        write(slot.heading, "")
        for each heading in list.songs.headings
            if heading.index = index then write(slot.heading, heading.name)
        end for
    end if
end sub

' The highlighted row is dark on white. What plays has a sign in place of its number or cover.
sub inkSongs(list as object)
    for each slot in list.slots
        if not slot.root.visible then continue for
        lit = list.lit and m.menu = invalid and slot.index = list.index
        plays = m.song <> invalid and m.song.item.id = slot.id
        if list.playing <> invalid then plays = slot.index = list.playing
        tone = "plain"
        if plays then tone = "plays"
        if lit then tone += "-lit"
        if slot.tone = tone then continue for
        slot.tone = tone
        ink = m.c.text
        faint = m.c.textMuted
        sign = m.c.accent
        heart = faint
        if plays then ink = sign
        if lit
            ink = m.c.onFocus
            faint = m.c.surfaceRaised
            sign = ink
            heart = ink
        end if
        slot.name.color = ink
        slot.detail.color = faint
        slot.length.color = faint
        slot.heart.color = heart
        slot.sign.color = sign
        slot.sign.visible = plays
        if slot.album <> invalid then slot.album.color = faint
        if slot.number <> invalid
            slot.number.color = faint
            slot.number.visible = not plays
        else
            slot.ground.visible = not plays
            slot.photo.visible = slot.pictured and not plays
        end if
    end for
end sub
