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
        if not ok then notify(failureWords(reply.status,m.words))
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

sub askListName(choice as object, card as object)
    title = m.words.playlist_name
    if choice.kind = "BoxSet" then title = m.words.collection_name
    m.naming = {kind:choice.kind,card:card,page:m.pageName}
    askFor({key:"list",title:title,text:"",shortcuts:[]})
end sub

sub listNamed(text as string)
    naming = m.naming
    m.naming = invalid
    showAgain(naming.page)
    name = text.trim()
    if name = "" then return
    about = {name:name}
    if naming.kind = "BoxSet"
        changeCard("cardJoin","/Collections?name=" + name.encodeUriComponent() + "&ids=" + naming.card.id,invalid,about,{method:"POST"})
    else
        changeCard("cardJoin","/Playlists",{Name:name,Ids:[naming.card.id],UserId:m.user,IsPublic:false},about,{method:"POST"})
    end if
end sub

' The page that was there before somebody typed.
sub showAgain(name as string)
    if name = "title"
        showTitle()
    else if name = "search"
        showSearch()
    else if name = "home"
        drawHome()
    else
        showLibrary()
    end if
end sub
