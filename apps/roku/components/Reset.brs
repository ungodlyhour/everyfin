' Starts over for somebody without their password, as resetPassword in the client.
sub askForReset(name as string)
    m.turn++
    m.door.username = name
    waiting()
    ask("forgot","/Users/ForgotPassword",{EnteredUsername:name})
end sub

sub redeemPin(text as string)
    m.turn++
    ' The server compares capitals, and keeps the password the way it was sent.
    m.door.pin = ucase(CreateObject("roRegex","[\s-]","").replaceAll(text,""))
    waiting()
    ask("redeem","/Users/ForgotPassword/Pin",{Pin:m.door.pin})
end sub

sub resetReply(reply as object, ok as boolean)
    door = m.door
    if door = invalid then return
    pin = door.pin
    door.pin = invalid
    if reply.kind = "redeem"
        if ok
            showDoor()
            askQuestion(m.words.reset_done.replace("{password}",pin),m.words.reset_done_detail,[m.words.ok],"reset",{password:pin})
        else if reply.status = 404
            askForPin(m.words.reset_pin_wrong)
        else
            resetFailed(reply.status)
        end if
    else if ok and reply.data.action = "PinCode"
        door.file = ""
        if usableText(reply.data.pinFile) then door.file = reply.data.pinFile
        askForPin(m.words.reset_pin_detail)
    else if ok and reply.data.action = "InNetworkRequired"
        tellAtDoor(m.words.reset_at_home,"")
    else if ok
        tellAtDoor(m.words.reset_ask,m.words.reset_ask_detail)
    else if reply.status = 403
        ' Beside the lines for a password it would read as if nobody could sign in with one.
        tellAtDoor(m.words.error_server_forbids,m.words.reset_ask)
    else
        resetFailed(reply.status)
    end if
end sub

sub askForPin(detail as string)
    askFor({key:"pin", title:m.words.reset_pin, detail:detail.replace("{file}",m.door.file)})
end sub

sub resetFailed(status as integer)
    m.door.message = loadWords(status,m.words)
    resumeDoor()
end sub

sub tellAtDoor(title as string, detail as string)
    showDoor()
    askQuestion(title,detail,[m.words.ok])
end sub

' Whoever has read it goes on, however they close it.
sub doorMenuKey(key as string)
    menu = m.menu
    if key <> "back" and questionKey(key) then return
    closeMenu()
    if menu.action = "reset"
        submitLogin(menu.cell.password)
    else
        resumeDoor()
    end if
end sub
