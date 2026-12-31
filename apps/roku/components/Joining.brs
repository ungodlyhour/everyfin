' Puts a title in one of somebody's lists, or in a new one. As addToPlaylist and addToCollection in the client.
sub offerLists(card as object, kind as string)
    title = m.words.add_to_playlist
    path = "/Items?userId=" + m.user + "&recursive=true&sortBy=SortName&includeItemTypes=" + kind
    if kind = "BoxSet" then title = m.words.add_to_collection
    openMenu(title,listChoices([],kind,m.words))
    m.menu.card = card
    m.joining = {card:card,kind:kind,serial:m.menu.serial,lists:[],next:0,waiting:0}
    ask("joinLists",path,invalid,m.menu.serial)
end sub

' Which of the playlists somebody may add to is said only of one at a time.
sub joinReply(reply as object, ok as boolean)
    joining = m.joining
    if joining = invalid then return
    if reply.kind = "joinLists"
        if reply.index <> joining.serial then return
        if not ok then sayRefused(reply.status)
        for each list in itemsOf(reply.data)
            if validCard(list) and list.id <> joining.card.id then joining.lists.push({id:list.id,name:list.name,open:joining.kind = "BoxSet"})
        end for
    else
        if int(reply.index / 1000) <> joining.serial then return
        joining.waiting--
        if ok then joining.lists[reply.index mod 1000].open = reply.data.canEdit = true
    end if
    if joining.kind = "Playlist"
        while joining.waiting < 10 and joining.next < joining.lists.count() and joining.next < 1000
            ask("joinRight","/Playlists/" + joining.lists[joining.next].id + "/Users/" + m.user,invalid,joining.serial * 1000 + joining.next)
            joining.next++
            joining.waiting++
        end while
        if joining.waiting > 0 then return
    end if
    if m.menu = invalid or m.menu.serial <> joining.serial then return
    m.menu.choices = listChoices(joining.lists,joining.kind,m.words)
    paintMenu()
end sub

sub joinList(choice as object, card as object)
    path = "/Playlists/" + choice.id + "/Items?userId=" + m.user + "&ids=" + card.id
    if choice.kind = "BoxSet" then path = "/Collections/" + choice.id + "/Items?ids=" + card.id
    changeCard("cardJoin",path,invalid,{name:choice.name,list:choice.id},{method:"POST"})
end sub

' Of a whole [queue] it is said later which songs are in it, because the rest may be on its way.
sub askListName(kind as string, ids as object, queue = invalid as dynamic)
    title = m.words.playlist_name
    if kind = "BoxSet" then title = m.words.collection_name
    naming = {kind:kind,ids:ids,queue:queue,behind:{page:m.pageName},ofSong:m.nowPlaying <> invalid}
    ' As with every page that somebody leaves, what is on its way for a title is asked for anew once they are back.
    if m.pageName = "title" then m.turn++
    if naming.ofSong then naming.behind = leaveSong()
    if m.tv <> invalid then naming.behind = leaveLive()
    m.naming = naming
    askFor({key:"list",title:title,text:"",shortcuts:[]})
end sub

sub listNamed(text as string)
    naming = m.naming
    m.naming = invalid
    if naming.ofSong then backToSong(naming.behind) else showAgain(naming.behind)
    name = text.trim()
    if name = "" then return
    if naming.queue <> invalid
        naming.queue.savedAs = name
        keepQueue(naming.queue)
    else if naming.kind = "BoxSet"
        changeCard("cardJoin","/Collections?name=" + name.encodeUriComponent() + "&ids=" + naming.ids[0],invalid,{name:name},{method:"POST"})
    else
        createPlaylist(name,naming.ids)
    end if
end sub

sub createPlaylist(name as string, ids as object)
    changeCard("cardJoin","/Playlists",{Name:name,Ids:ids,UserId:m.user,IsPublic:false},{name:name},{method:"POST"})
end sub

' The page that was there before somebody typed, or before a song led elsewhere.
sub showAgain(behind as object)
    name = behind.page
    if behind.live <> invalid
        enterLive(behind.live.place,behind.live.card,false,behind.live.tab)
        m.tv.origin = behind.live.origin
        if behind.live.hasList or behind.live.pages.count() > 0 or behind.live.player <> invalid then m.tv.left = behind.live
    else if name = "video"
        backToVideo(behind)
    else if name = "title"
        showTitle()
        renewContents()
    else if name = "search"
        showSearch()
    else if name = "library" or name = "favorites"
        showLibrary()
    else if name = "settings"
        if behind.options <> invalid
            m.options = behind.options
            askForPage()
        end if
        drawSettings()
    else if name = "approve"
        m.options = behind.options
        m.guest = behind.guest
        approvePage()
    else if name = "loading" or name = "error"
        if m.rows.count() > 0 then leaveTitle() else loadHome()
    else
        drawHome()
    end if
end sub
