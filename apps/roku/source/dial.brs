function dialLetters(digit as string) as string
    return ["","","abc","def","ghi","jkl","mno","pqrs","tuv","wxyz"][val(digit)]
end function

function dialPatterns() as object
    return {accent:CreateObject("roRegex","[^ -~]",""),space:CreateObject("roRegex","[^a-z0-9]+","")}
end function

' A literal digit on the alphabet keyboard differs from a telephone key.
function dialReading(name as string, typed as string, mask as string, hit = invalid as dynamic, patterns = invalid as dynamic) as string
    if patterns = invalid then patterns = dialPatterns()
    folded = lcase(name)
    if patterns.accent.isMatch(folded)
        for each accents in ["aàáâãäå","cç","eèéêë","iìíîï","nñ","oòóôõöø","uùúûü","yýÿ"]
            for n = 2 to len(accents)
                folded = folded.replace(mid(accents,n,1),left(accents,1))
            end for
        end for
    end if
    folded = patterns.space.replaceAll(folded," ").trim()
    for i = 1 to len(folded)
        if i > 1 and mid(folded,i-1,1) <> " " then continue for
        j = i
        for k = 1 to len(typed)
            letter = mid(typed,k,1)
            choices = letter
            if mid(mask,k,1) = "d"
                choices += dialLetters(letter)
                if letter = "0" and k > 1 then choices += " "
            end if
            if mid(folded,j,1) = " " and instr(1,choices," ") = 0 then j++
            if j > len(folded) or instr(1,choices,mid(folded,j,1)) = 0 then exit for
            if k = len(typed)
                if hit <> invalid
                    before = left(folded,i-1)
                    hit.prefix = i = 1 or before = "the " or before = "an " or before = "a "
                    hit.exact = hit.prefix and j = len(folded)
                    hit.following = mid(folded,j+1,1)
                    hit.word = mid(folded,i,instr(j+1,folded + " "," ")-i)
                end if
                return mid(folded,i,j-i+1)
            end if
            j++
        end for
    end for
    return ""
end function

' Only matching cards cross from the network thread to the screen.
function dialPage(answer as dynamic, dial as object) as object
    items = []
    if type(answer) = "roAssociativeArray" and type(answer.items) = "roArray" then items = answer.items
    patterns = dialPatterns()
    hits = []
    for each item in items
        if type(item) <> "roAssociativeArray" or getInterface(item.name,"ifString") = invalid then continue for
        reading = dialReading(item.name,dial.term,dial.mask,item,patterns)
        if reading <> ""
            item.reading = reading
            hits.push(item)
            if hits.count() = 40 then exit for
        end if
    end for
    return {items:hits,more:items.count() = 150}
end function
