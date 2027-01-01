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
