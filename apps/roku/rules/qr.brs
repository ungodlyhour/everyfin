' A text of up to 180 bytes as a pattern of dark and light squares that a phone reads off the screen, as QrCode in packages/core.
' A phone reads any of the eight masks, so this takes the first instead of looking for the best one.
function qrCode(text as string) as dynamic
    bytes = CreateObject("roByteArray")
    bytes.fromAsciiString(text)
    checks = [10, 16, 26, 18, 24, 16, 18, 22, 22]
    blocks = [1, 1, 1, 2, 2, 4, 4, 4, 5]
    for version = 1 to checks.count()
        spots = qrMarks(version)
        taken = 0
        if spots.count() > 0 then taken = 25 * spots.count() * spots.count() - 10 * spots.count() - 55
        if version > 6 then taken += 36
        room = int(((16 * version + 128) * version + 64 - taken) / 8) - checks[version - 1] * blocks[version - 1]
        if bytes.count() + 2 <= room
            grid = {size:version * 4 + 17, dark:[]}
            drawMarks(grid, version, spots)
            drawText(grid, dealtOut(qrBytes(bytes, room), blocks[version - 1], checks[version - 1]))
            return grid
        end if
    end for
    return invalid
end function

function eitherBit(a as integer, b as integer) as integer
    return a + b - 2 * (a and b)
end function

' Where the small marks stand, across and down alike.
function qrMarks(version as integer) as object
    if version = 1 then return []
    if version < 7 then return [6, version * 4 + 10]
    return [6, version * 2 + 8, version * 4 + 10]
end function

' Half a byte says that bytes follow, so each of them lies across two.
function qrBytes(bytes as object, room as integer) as object
    data = [64 + (bytes.count() >> 4)]
    rest = bytes.count() and 15
    for each byte in bytes
        data.push((rest << 4) + (byte >> 4))
        rest = byte and 15
    end for
    data.push(rest << 4)
    filling = 236
    while data.count() < room
        data.push(filling)
        filling = 253 - filling
    end while
    return data
end function

' Cuts the bytes into blocks with checks of their own and deals them out in turn, so that a stain hits a little of each.
function dealtOut(data as object, count as integer, checks as integer) as object
    powers = []
    logs = []
    value = 1
    for i = 0 to 254
        powers[i] = value
        logs[value] = i
        value *= 2
        if value > 255 then value = eitherBit(value, 285)
    end for
    generator = [1]
    for i = 0 to checks - 1
        generator.push(0)
        for j = i + 1 to 1 step -1
            generator[j] = eitherBit(generator[j], powers[(logs[generator[j - 1]] + i) mod 255])
        end for
    end for
    short = int(data.count() / count)
    parts = []
    start = 0
    for i = 0 to count - 1
        length = short
        if i >= count - data.count() mod count then length++
        part = {data:[], rest:[]}
        for j = 0 to checks - 1
            part.rest.push(0)
        end for
        for j = start to start + length - 1
            part.data.push(data[j])
            factor = eitherBit(data[j], part.rest.shift())
            part.rest.push(0)
            if factor > 0
                for k = 0 to checks - 1
                    part.rest[k] = eitherBit(part.rest[k], powers[(logs[generator[k + 1]] + logs[factor]) mod 255])
                end for
            end if
        end for
        start += length
        parts.push(part)
    end for
    result = []
    for i = 0 to short
        for each part in parts
            if i < part.data.count() then result.push(part.data[i])
        end for
    end for
    for i = 0 to checks - 1
        for each part in parts
            result.push(part.rest[i])
        end for
    end for
    return result
end function

sub putSquare(grid as object, x as integer, y as integer, dark as boolean)
    if x < 0 or y < 0 or x >= grid.size or y >= grid.size then return
    grid.dark[y * grid.size + x] = dark
end sub

sub drawMarks(grid as object, version as integer, spots as object)
    size = grid.size
    for i = 0 to size * size - 1
        grid.dark[i] = invalid
    end for
    for i = 0 to size - 1
        putSquare(grid, i, 6, i mod 2 = 0)
        putSquare(grid, 6, i, i mod 2 = 0)
    end for
    for each corner in [[3, 3], [size - 4, 3], [3, size - 4]]
        drawRings(grid, corner[0], corner[1], 4)
    end for
    for i = 0 to spots.count() * spots.count() - 1
        x = spots[int(i / spots.count())]
        y = spots[i mod spots.count()]
        if not ((x = 6 and (y = 6 or y = size - 7)) or (x = size - 7 and y = 6)) then drawRings(grid, x, y, 2)
    end for
    ' This says correction M with the first mask, once beside the mark at the top left and once at the other two.
    for i = 0 to 14
        dark = (21522 >> i and 1) = 1
        if i < 8
            spot = i
            if i > 5 then spot++
            putSquare(grid, 8, spot, dark)
            putSquare(grid, size - 1 - i, 8, dark)
        else
            spot = 14 - i
            if i = 8 then spot = 7
            putSquare(grid, spot, 8, dark)
            putSquare(grid, 8, size - 15 + i, dark)
        end if
    end for
    putSquare(grid, 8, size - 8, true)
    if version < 7 then return
    bits = [31892, 34236, 39577][version - 7]
    for i = 0 to 17
        dark = (bits >> i and 1) = 1
        putSquare(grid, int(i / 3), size - 11 + i mod 3, dark)
        putSquare(grid, size - 11 + i mod 3, int(i / 3), dark)
    end for
end sub

' Dark in the middle, then a light ring and a dark one, and a light one again around those in the corners.
sub drawRings(grid as object, x as integer, y as integer, radius as integer)
    for dy = -radius to radius
        for dx = -radius to radius
            far = abs(dx)
            if abs(dy) > far then far = abs(dy)
            putSquare(grid, x + dx, y + dy, (radius = 2 and far <> 1) or (radius = 4 and far <> 2 and far <> 4))
        end for
    end for
end sub

' Up and down again in strips two wide, from the right. The column with the timing does not count.
sub drawText(grid as object, bytes as object)
    size = grid.size
    at = 0
    upward = true
    strip = size - 1
    while strip > 0
        if strip = 6 then strip--
        for i = 0 to size - 1
            y = i
            if upward then y = size - 1 - i
            for x = strip to strip - 1 step -1
                if grid.dark[y * size + x] = invalid
                    bit = 0
                    if at < bytes.count() * 8 then bit = bytes[int(at / 8)] >> (7 - at mod 8) and 1
                    at++
                    grid.dark[y * size + x] = (bit + x + y) mod 2 = 0
                end if
            end for
        end for
        upward = not upward
        strip -= 2
    end while
end sub

' The dark squares of a row that lie beside each other, as [first, count].
function darkRuns(grid as object, y as integer) as object
    runs = []
    stretch = invalid
    for x = 0 to grid.size - 1
        if grid.dark[y * grid.size + x]
            if stretch = invalid
                stretch = [x, 0]
                runs.push(stretch)
            end if
            stretch[1]++
        else
            stretch = invalid
        end if
    end for
    return runs
end function
