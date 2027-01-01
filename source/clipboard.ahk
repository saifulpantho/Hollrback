; Built by Saiful Pantho
; Clipboard writing that stays out of clipboard history, shared by the app and the dashboard.

; Put text on the clipboard and mark it so clipboard history and cloud sync skip it.
SetPrivateClipboard(text) {
    opened := false
    ; Another program may hold the clipboard for a moment, so retry.
    Loop 10 {
        if (DllCall("OpenClipboard", "Ptr", A_ScriptHwnd, "Int")) {
            opened := true
            break
        }
        Sleep(20)
    }
    if (!opened)
        throw Error("Could not open the clipboard.")
    ; Write the text and the privacy marks in one go, so history never sees the text unmarked.
    try {
        DllCall("EmptyClipboard")
        ClipboardAddZeroFormat("ExcludeClipboardContentFromMonitorProcessing")
        ClipboardAddZeroFormat("CanIncludeInClipboardHistory")
        ClipboardAddZeroFormat("CanUploadToCloudClipboard")
        textMem := DllCall("GlobalAlloc", "UInt", 0x0042, "UPtr", (StrLen(text) + 1) * 2, "Ptr")
        if (!textMem)
            throw Error("Could not allocate clipboard memory.")
        StrPut(text, DllCall("GlobalLock", "Ptr", textMem, "Ptr"), "UTF-16")
        DllCall("GlobalUnlock", "Ptr", textMem)
        if (!DllCall("SetClipboardData", "UInt", 13, "Ptr", textMem, "Ptr")) {
            DllCall("GlobalFree", "Ptr", textMem, "Ptr")
            throw Error("Could not copy the text.")
        }
    } finally {
        DllCall("CloseClipboard")
    }
}

; Add one clipboard format whose data is a zero number; the clipboard must already be open.
ClipboardAddZeroFormat(formatName) {
    formatId := DllCall("RegisterClipboardFormatW", "WStr", formatName, "UInt")
    if (formatId = 0)
        throw Error("Could not register clipboard format " formatName ".")
    mem := DllCall("GlobalAlloc", "UInt", 0x0042, "UPtr", 4, "Ptr")
    if (!mem)
        throw Error("Could not allocate clipboard memory.")
    ; Windows owns the memory after success, so only free it on failure.
    if (!DllCall("SetClipboardData", "UInt", formatId, "Ptr", mem, "Ptr")) {
        DllCall("GlobalFree", "Ptr", mem, "Ptr")
        throw Error("Could not set clipboard format " formatName ".")
    }
}
