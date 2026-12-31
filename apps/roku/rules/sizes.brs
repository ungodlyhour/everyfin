' How large everything is drawn, as DisplayZoom in packages/core and TvCanvas in the client: the larger, the less there is
' room for.

' What somebody has chosen, in percent. An older app, or another device, can have named one that this TV does not offer.
function displayPercent(value as string, levels as object) as integer
    percent = val(value)
    for each level in levels
        if level[0] = value then return level[1]
    end for
    if percent <= 0 then return 100
    nearest = levels[0][1]
    for each level in levels
        if abs(level[1] - percent) < abs(nearest - percent) then nearest = level[1]
    end for
    return nearest
end function

' A cover gives way where the page is low, and takes what there is on a larger one.
function coverSize(usual as float, missing as float, room as float) as float
    size = usual - missing
    if size > usual * 2 then size = usual * 2
    if size > room then return room
    return size
end function

' The sizes on a canvas that is larger or smaller. Large pictures give way where it is lower than usual, so that the words beside them
' still fit. What fills a part of the screen, and not a number of units, grows with it.
function sizesAt(usual as object, percent as integer) as object
    sizes = {}
    sizes.append(usual)
    sizes.canvas = {w:usual.canvas.w * 100 / percent, h:usual.canvas.h * 100 / percent}
    missing = usual.canvas.h - sizes.canvas.h
    if missing > 0
        sizes.keyHeight -= missing / 14
        sizes.albumCover -= missing / 2
        if sizes.albumHeight > sizes.canvas.h then sizes.albumHeight = sizes.canvas.h
        sizes.rowsTop = sizes.canvas.h - usual.poster.h - usual.rowExtra
        if sizes.rowsTop > usual.rowsTop then sizes.rowsTop = usual.rowsTop
    else
        growth = sizes.canvas.w / usual.canvas.w
        sizes.backdrop = {w:usual.backdrop.w * growth, h:usual.backdrop.h * growth}
        ' Subtitles go with the video. Smaller menus leave them as they are.
        for each key in ["subtitleMargin","subtitleGap","subtitleInset","subtitlePad","subtitleRadius"]
            sizes[key] = usual[key] * growth
        end for
    end if
    sizes.subtitleWidth = usual.subtitleWidth * sizes.canvas.w / usual.canvas.w
    ' The page of a song, as in now_playing_screen.dart.
    room = sizes.canvas.w - 2 * usual.gutter
    beside = room - usual.songSpace - usual.songWidth
    if beside < sizes.canvas.w / 4 then beside = sizes.canvas.w / 4
    sizes.songCover = coverSize(usual.songCover, missing, beside)
    sizes.songSide = coverSize(usual.songSide, missing, sizes.canvas.w / 3)
    if sizes.songSide > usual.songBeside then sizes.songBeside = sizes.songSide
    if sizes.songTimeline > room then sizes.songTimeline = room
    ' Lists go on to the right edge, and no further than somebody can follow a line.
    for each key in usual
        area = usual[key]
        if type(area) = "roAssociativeArray" and area.x <> invalid and area.extent <> invalid
            area = {}
            area.append(usual[key])
            if lcase(key) = "librarylist"
                area.x = (sizes.canvas.w - area.w) / 2
            else
                area.w = area.w - missing * usual.canvas.w / usual.canvas.h
                if area.w > usual.widestRow then area.w = usual.widestRow
            end if
            sizes[key] = area
        end if
    end for
    sizes.queueList.x = usual.gutter + sizes.songBeside + usual.lyricSpace
    sizes.queueList.w = sizes.canvas.w - usual.gutter - sizes.queueList.x
    return sizes
end function
