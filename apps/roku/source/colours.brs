' A row of films with all their tracks is long. Only what says how each is coloured goes on to the screen.
function coloursIn(answer as dynamic) as object
    colours = {}
    for each item in itemsOf(answer)
        if not isMap(item) or not usableText(item.id) then continue for
        colours[item.id] = {}
        for each track in itemsOf(item.mediaStreams)
            if isMap(track) and track.type = "Video"
                colours[item.id] = {videoRange:track.videoRange,videoRangeType:track.videoRangeType}
                exit for
            end if
        end for
    end for
    return colours
end function
