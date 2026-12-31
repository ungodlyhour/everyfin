' An address for phones to read off the screen, as QrView in the client. The place stays empty for one that is too long.
sub drawQr(parent as object, x as float, y as float, size as string, address as string)
    grid = qrCode(address)
    if grid = invalid then return
    plate = picture(parent, x, y, m.s[size], m.s[size], size + "-" + m.density)
    ' Without whole pixels there would be light lines between the squares.
    side = int(m.s[size] * m.scale + .5)
    edges = []
    for i = 0 to grid.size
        edges.push(int((i + 4) * side / (grid.size + 8) + .5))
    end for
    for i = 0 to grid.size - 1
        for each stretch in darkRuns(grid, i)
            square = plate.createChild("Rectangle")
            square.color = m.c.black
            square.translation = [edges[stretch[0]], edges[i]]
            square.width = edges[stretch[0] + stretch[1]] - edges[stretch[0]]
            square.height = edges[i + 1] - edges[i]
        end for
    end for
end sub
