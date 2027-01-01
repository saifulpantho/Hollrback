; Built by Saiful Pantho
; Checks whether there is a text box to paste into, using Windows accessibility (UI Automation).

; Says what the keyboard is on: "box" paste as usual, "none" nowhere to type, "page" a web page with no box picked.
TextBoxState(windowHandle) {
    ; The desktop and the taskbar never take dictated text, unless an icon is being renamed.
    shellWindow := false
    try shellWindow := RegExMatch(WinGetClass("ahk_id " windowHandle), "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd)$") > 0
    element := 0
    try {
        ; Ask Windows which control has the keyboard right now.
        automation := ComObject("{ff48dba4-60ef-4201-aa87-54103eef594e}", "{30cbe57d-d9d0-452a-ab13-7ac5ac4825ee}")
        ComCall(8, automation, "Ptr*", &element)
        if (!element)
            return shellWindow ? "none" : "box"
        ; Read what kind of control it is.
        ComCall(21, element, "Int*", &kind := 0)
        ; Edit boxes and documents take text unless they say they are read-only (a plain web page does).
        if (kind = 50004 || kind = 50030) {
            if !(textbox_Flag(element, 30043) && textbox_Flag(element, 30046))
                return "box"
            return textbox_IsWeb(element) ? "page" : "none"
        }
        ; Drop-down boxes can usually be typed in.
        if (kind = 50003)
            return "box"
        ; Buttons, links, pictures, lists, menus, tabs, trees and toolbars take no text.
        static noText := Map(50000, 1, 50002, 1, 50005, 1, 50006, 1, 50007, 1, 50008, 1, 50009, 1, 50011, 1
            , 50013, 1, 50018, 1, 50019, 1, 50021, 1, 50023, 1, 50024, 1, 50031, 1, 50035, 1)
        ; On a web page an editable area offers text reading; a plain panel (group) or button does not.
        if ((kind = 50026 || noText.Has(kind)) && textbox_IsWeb(element))
            return textbox_Flag(element, 30040) ? "box" : "page"
        if (noText.Has(kind))
            return "none"
        ; Anything else (terminals, spreadsheets, apps that report little) gets the paste.
        return shellWindow ? "none" : "box"
    } catch {
        ; A window that refuses to answer, such as an administrator one, gets the paste.
        return "box"
    } finally {
        ; Let go of the control so nothing is held between dictations.
        if (element)
            ObjRelease(element)
    }
}

; After a paste on a web page with no box picked, tells whether the words arrived somewhere.
TextBoxLanded(windowHandle, words) {
    ; A page that catches the paste usually moves the cursor into its box, so watch for that first.
    Loop 4 {
        Sleep(150)
        if (TextBoxState(windowHandle) = "box")
            return true
    }
    ; It may fill a box and leave the cursor where it was, so look through the window's text boxes once.
    return textbox_AnyHolds(windowHandle, words)
}

; True when a box that can be typed in shows the end of the words; page text that cannot be edited never counts.
textbox_AnyHolds(windowHandle, words) {
    held := []
    try {
        ; Compare the last letters and numbers only, so line breaks and curly quotes do not matter.
        tail := SubStr(textbox_Plain(words), -40)
        if (tail = "")
            return true
        ; Start the search from the window that took the paste.
        automation := ComObject("{ff48dba4-60ef-4201-aa87-54103eef594e}", "{30cbe57d-d9d0-452a-ab13-7ac5ac4825ee}")
        ComCall(6, automation, "Ptr", windowHandle, "Ptr*", &window := 0)
        held.Push(window)
        ; Ask only for edit boxes, and for typing areas built from a plain panel (a group that offers text reading).
        held.Push(editKind := textbox_Condition(automation, 30003, 3, 50004))
        held.Push(groupKind := textbox_Condition(automation, 30003, 3, 50026))
        held.Push(readable := textbox_Condition(automation, 30040, 11, -1))
        ComCall(25, automation, "Ptr", groupKind, "Ptr", readable, "Ptr*", &panel := 0)
        held.Push(panel)
        ComCall(28, automation, "Ptr", editKind, "Ptr", panel, "Ptr*", &either := 0)
        held.Push(either)
        ComCall(6, window, "Int", 4, "Ptr", either, "Ptr*", &list := 0)
        held.Push(list)
        ComCall(3, list, "Int*", &count := 0)
        ; Read the boxes one by one, and stop after half a second on a very large page.
        deadline := A_TickCount + 500
        Loop count {
            if (A_TickCount > deadline)
                break
            ComCall(4, list, "Int", A_Index - 1, "Ptr*", &element := 0)
            held.Push(element)
            ; A locked box cannot have taken the paste.
            if (textbox_Flag(element, 30043) && textbox_Flag(element, 30046))
                continue
            if InStr(textbox_Plain(textbox_Read(element)), tail)
                return true
        }
        return false
    } catch {
        ; When the window cannot be searched, stay quiet rather than warn about a paste that may have landed.
        return true
    } finally {
        ; Let go of everything so nothing is held between dictations.
        for pointer in held
            if (pointer)
                ObjRelease(pointer)
    }
}

; Build one "this property equals this value" filter for the search.
textbox_Condition(automation, propertyId, valueType, value) {
    wanted := Buffer(24, 0)
    NumPut("UShort", valueType, wanted, 0)
    NumPut(valueType = 11 ? "Short" : "Int", value, wanted, 8)
    ComCall(23, automation, "Int", propertyId, "Ptr", wanted, "Ptr*", &condition := 0)
    return condition
}

; All the text a box shows, or "" when it does not let its text be read.
textbox_Read(element) {
    ComCall(16, element, "Int", 10014, "Ptr*", &pattern := 0)
    if (!pattern)
        return ""
    ComCall(7, pattern, "Ptr*", &range := 0)
    ComCall(12, range, "Int", -1, "Ptr*", &text := 0)
    shown := text ? StrGet(text, "UTF-16") : ""
    ; Free what Windows handed over.
    DllCall("oleaut32\SysFreeString", "Ptr", text)
    ObjRelease(range)
    ObjRelease(pattern)
    return shown
}

; Keep only letters and numbers, in any language.
textbox_Plain(text) {
    return RegExReplace(text, "[^\p{L}\p{M}\p{N}]+")
}

; Read one yes-or-no property of a control.
textbox_Flag(element, propertyId) {
    value := Buffer(24, 0)
    ComCall(10, element, "Int", propertyId, "Ptr", value)
    return NumGet(value, 0, "UShort") = 11 && NumGet(value, 8, "Short") != 0
}

; True when Chrome, Edge or an app built like them drew the control (they call their toolkit "Chrome").
textbox_IsWeb(element) {
    value := Buffer(24, 0)
    ComCall(10, element, "Int", 30024, "Ptr", value)
    text := NumGet(value, 0, "UShort") = 8 ? NumGet(value, 8, "Ptr") : 0
    name := text ? StrGet(text, "UTF-16") : ""
    ; Free the piece of text Windows handed over.
    DllCall("oleaut32\VariantClear", "Ptr", value)
    return name = "Chrome"
}

; A name for the control that has the keyboard, so a later paste can check it is the same one; "" if unknown.
TextBoxId() {
    element := 0, id := ""
    try {
        automation := ComObject("{ff48dba4-60ef-4201-aa87-54103eef594e}", "{30cbe57d-d9d0-452a-ab13-7ac5ac4825ee}")
        ComCall(8, automation, "Ptr*", &element)
        if (element) {
            ComCall(4, element, "Ptr*", &list := 0)
            if (list)
                for part in ComValue(0x2003, list, 1)
                    id .= part "."
        }
    } catch {
        id := ""
    } finally {
        if (element)
            ObjRelease(element)
    }
    return id
}
