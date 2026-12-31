' The pages about the libraries: all of them with a picture, hidden ones too, and one page for each.
sub askViews()
    m.options.views = invalid
    ask("arrangement","/UserViews?includeHidden=true&userId="+m.user)
end sub

sub askFolders()
    m.options.folders = invalid
    ask("folders","/UserViews/GroupingOptions?userId="+m.user)
end sub

sub arrangementReply(reply as object, ok as boolean)
    o = m.options
    if m.pageName <> "settings" or o = invalid then return
    if not ok
        tryLater(reply.status)
        if o.failed = true and isStillAway(o.status,reply.status) then return
        o.failed = true
        o.status = reply.status
    else if reply.kind = "folders"
        o.folders = reply.data
    else
        o.views = []
        for each view in itemsOf(reply.data)
            if validCard(view) then o.views.push(view)
        end for
        numberViews(o)
    end if
    renewSettings()
end sub

' What was drawn is known by its number.
sub numberViews(o as object)
    for each view in itemsOf(o.views)
        numberEntry(view)
    end for
end sub

function librariesThere(o as object) as boolean
    return o.page = "libraries" and o.views <> invalid and o.configuration <> invalid and not o.failed
end function

sub drawLibraries(x as float, y as float)
    o = m.options
    s = m.s
    if o.views.count() = 0
        label(m.page,m.words.library_empty,x,y,s.optionWidth,m.t.heading)
        return
    end if
    numberViews(o)
    o.agenda = newAgenda(m.page,"libraryList",y,s.titleTop,o.views)
    o.agenda.index = lesser(intAtLeast(o.index,0),o.views.count()-1)
    o.agenda.carried = o.carried
    paintLibraries()
end sub

sub paintLibraries()
    list = m.options.agenda
    lifted = ""
    if list.carried <> invalid then lifted = "-lifted"
    list.edges.uri = "pkg:/images/"+list.shape+lifted+"-"+m.density+".png"
    paintAgenda(list,true)
end sub

sub bindLibrary(slot as object, view as object)
    s = m.s
    o = m.options
    detail = libraryDetail(view,o.configuration,o.kept,m.words)
    if slot.carried = true then detail = m.words.move_help_on_tv
    path = pictureOf(view,"wide")
    showRow(slot,{name:view.name,detail:detail,length:""},path,s.libraryList.h)
    slot.glyph.text = ""
    if path = "" then slot.glyph.text = chr(m.icons[viewIcon(view)])
    slot.bar.visible = false
    slot.done.visible = false
    slot.tick.visible = false
end sub

' Whether it used the key. While one is being moved, the rest of the page is out of reach.
function librariesKey(key as string) as boolean
    o = m.options
    list = o.agenda
    if list = invalid or m.menu <> invalid then return false
    if list.carried <> invalid
        if key = "back"
            list.index = list.carried.first
            putDown(list)
        else if key = "OK"
            carried = list.carried
            putDown(list)
            if carried.first <> carried.last then placeLibrary(carried)
        else if moveAgenda(list,key)
            list.carried.last = list.index
            paintLibraries()
        end if
        return true
    end if
    if key = "OK"
        o.index = list.index
        settingsPage({key:"library",name:o.views[list.index].name,view:o.views[list.index]})
        return true
    end if
    if not moveAgenda(list,key) then return key <> "back"
    o.index = list.index
    paintLibraries()
    return true
end function

sub putDown(list as object)
    list.carried = invalid
    m.options.carried = invalid
    m.options.index = list.index
    paintLibraries()
end sub

' It stands in its new place while the server hears of it.
sub placeLibrary(carried as object)
    o = m.options
    ids = orderedIds(o.views,carried)
    lifted = o.views[carried.first]
    o.views.delete(carried.first)
    views = []
    for i = 0 to o.views.count()-1
        if i = carried.last then views.push(lifted)
        views.push(o.views[i])
    end for
    if carried.last >= o.views.count() then views.push(lifted)
    o.views = views
    drawSettings()
    saveOption({field:"OrderedViews",ids:ids},"")
end sub
