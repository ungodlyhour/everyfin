' What stands at the upper right of a title, a season, a playlist and the pages over live TV: the song that plays and the way to
' other people. Up from the top of the page leads there, and Down back: screen_corner.dart.
sub newCorner(parent as object)
    s = m.s
    width = s.cornerWidth - s.gap
    x = s.canvas.w - s.gutter + s.border - (s.avatar + width) / 2
    y = s.navTop + s.smallGap - (s.corner - s.avatar) / 2
    m.corner = {face:parent, ground:raisedBox(parent, x, y, width, s.corner, "focus"), x:x, y:y, spot:""}
    m.corner.ground.visible = false
    page = topPage()
    if page <> invalid then page.corner = m.corner
    placeSign()
end sub

' Of the page that is open over live TV now. The guide and a channel have none.
sub turnCorner()
    page = topPage()
    m.corner = invalid
    if page <> invalid then m.corner = page.corner
    placeSign()
end sub

function inCorner() as boolean
    return m.corner <> invalid and m.corner.spot <> ""
end function

sub goToCorner(spot as string)
    if m.corner = invalid then return
    m.corner.spot = spot
    m.corner.ground.visible = spot = "person"
    placeSign()
    page = topPage()
    if page <> invalid
        if page.kind = "programme" then lightProgramme(page) else paintSide(page)
    else if entryList(m.item)
        paintEntries()
    else if m.item.type = "Season"
        paintSeason()
    else
        highlightTitle()
    end if
end sub

sub enterCorner()
    if m.song <> invalid then goToCorner("song") else goToCorner("person")
end sub

' Whether it used the key. Nothing on the page has one meanwhile.
function cornerKey(key as string) as boolean
    if not inCorner() then return false
    spot = m.corner.spot
    if key = "OK"
        if spot = "song" then showSong() else openPersonMenu()
    else if key = "right" and spot = "song"
        goToCorner("person")
    else if key = "left" and spot = "person" and m.song <> invalid
        goToCorner("song")
    else if key = "down" or key = "left" or key = "back"
        goToCorner("")
    end if
    return true
end function

' Whether a list of its own has moved up under the corner, while the page stays where it is: UnderTop in under_top.dart.
function isOverList() as boolean
    page = topPage()
    if inCorner() or (page = invalid and m.detailsView = invalid) then return false
    if page <> invalid then list = page.list else list = m.detailsView.list
    if list = invalid and m.details <> invalid then list = m.details.agenda
    return list <> invalid and list.offset <> invalid and list.offset > m.corner.y
end function

' The small picture of what plays. In the corner of a page it goes with the top of that and is not over a panel, and on the others it
' stands below.
sub placeSign()
    if m.corner <> invalid then m.corner.face.visible = not isOverList()
    if m.song = invalid or m.song.sign = invalid then return
    s = m.s
    song = m.song
    x = s.canvas.w - s.songSign - s.gutter
    y = s.canvas.h - s.corner - s.gap
    song.sign.visible = m.nowPlaying = invalid
    lit = false
    if m.corner <> invalid
        x = m.corner.x - s.gap - s.songSign
        if m.unnoted then x -= s.icon + s.gap
        y = m.corner.y
        lit = m.corner.spot = "song"
        view = m.detailsView
        if topPage() <> invalid then view = topPage().view
        isTop = view = invalid or view.offset = invalid or view.offset <= 0
        if m.menu <> invalid or not isTop or not m.corner.face.visible then song.sign.visible = false
    end if
    song.sign.translation = [int(x * m.scale + .5), int(y * m.scale + .5)]
    tones = ["surface", "text", "textMuted"]
    if lit then tones = ["focus", "onFocus", "surfaceRaised"]
    song.sign.blendColor = m.c[tones[0]]
    song.words[0].color = m.c[tones[1]]
    song.words[1].color = m.c[tones[2]]
    song.indicator.color = m.c[tones[2]]
end sub
