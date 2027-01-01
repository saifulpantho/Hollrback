; Built by Saiful Pantho
; Makes a smaller FLAC copy of a recording with the encoder built into Windows.

; Write wavPath as FLAC to flacPath; false when this Windows cannot do it, so the WAV is sent instead.
WavToFlac(wavPath, flacPath) {
    ; The two media libraries are loaded only for this moment, to keep memory low.
    platform := DllCall("LoadLibrary", "Str", "mfplat.dll", "Ptr")
    helper := DllCall("LoadLibrary", "Str", "mfreadwrite.dll", "Ptr")
    started := false, reader := 0, writer := 0, inType := 0, outType := 0, options := 0, done := false
    try {
        DllCall("mfplat\MFStartup", "UInt", 0x20070, "UInt", 1, "HRESULT")
        started := true
        ; Open the recording and ask what kind of sound it holds.
        DllCall("mfreadwrite\MFCreateSourceReaderFromURL", "Str", wavPath, "Ptr", 0, "Ptr*", &reader, "HRESULT")
        ComCall(6, reader, "UInt", 0xFFFFFFFD, "Ptr*", &inType)
        ; Describe the FLAC output with the same channels, rate and depth.
        DllCall("mfplat\MFCreateMediaType", "Ptr*", &outType, "HRESULT")
        ComCall(24, outType, "Ptr", FlacGuid("{48eba18e-f8c9-4687-bf11-0a74c9f96a8f}"), "Ptr", FlacGuid("{73647561-0000-0010-8000-00AA00389B71}"))
        ComCall(24, outType, "Ptr", FlacGuid("{f7e34c9a-42e8-4714-b74b-cb29d72c35e5}"), "Ptr", FlacGuid("{0000F1AC-0000-0010-8000-00AA00389B71}"))
        for key in ["{37e48bf5-645e-4c5b-89de-ada9e29b696a}", "{5faeeae7-0290-4c31-9e8a-c534f68d9dba}", "{f2deb57f-40fa-4764-aa33-ed4f2d1ff669}"] {
            name := FlacGuid(key)
            ComCall(7, inType, "Ptr", name, "UInt*", &number := 0)
            ComCall(21, outType, "Ptr", name, "UInt", number)
        }
        ; Encode as fast as possible; without this Windows slows the writer down.
        DllCall("mfplat\MFCreateAttributes", "Ptr*", &options, "UInt", 1, "HRESULT")
        ComCall(21, options, "Ptr", FlacGuid("{08b845d8-2b74-4afe-9d53-be16d2d5ae4f}"), "UInt", 1)
        DllCall("mfreadwrite\MFCreateSinkWriterFromURL", "Str", flacPath, "Ptr", 0, "Ptr", options, "Ptr*", &writer, "HRESULT")
        ComCall(3, writer, "Ptr", outType, "UInt*", &stream := 0)
        ComCall(4, writer, "UInt", stream, "Ptr", inType, "Ptr", 0)
        ComCall(5, writer)
        ; Pass the sound across piece by piece until the end.
        Loop {
            ComCall(9, reader, "UInt", 0xFFFFFFFD, "UInt", 0, "UInt*", &index := 0, "UInt*", &flags := 0, "Int64*", &time := 0, "Ptr*", &sample := 0)
            if (sample) {
                try
                    ComCall(6, writer, "UInt", stream, "Ptr", sample)
                finally
                    ObjRelease(sample)
            }
            if (flags & 0x2)
                break
            if (flags & 0x1)
                throw Error("The recording could not be read.")
        }
        ComCall(11, writer)
        done := true
    } catch {
        done := false
    } finally {
        for object in [writer, reader, inType, outType, options]
            if (object)
                ObjRelease(object)
        if (started)
            DllCall("mfplat\MFShutdown")
        if (helper)
            DllCall("FreeLibrary", "Ptr", helper)
        if (platform)
            DllCall("FreeLibrary", "Ptr", platform)
    }
    if (!done)
        try FileDelete(flacPath)
    return done && FileExist(flacPath) != ""
}

; Turn a written identifier into the 16 bytes Windows expects.
FlacGuid(text) {
    bytes := Buffer(16)
    DllCall("ole32\CLSIDFromString", "Str", text, "Ptr", bytes, "HRESULT")
    return bytes
}

; Run the encoder in a helper program that exits straight away, so this app's memory does not grow.
MakeFlac(wavPath, flacPath) {
    try FileDelete(flacPath)
    ; The helper is the dashboard program; when the dashboard itself asks (setup mic test), it is in this very folder.
    folder := DirExist(A_ScriptDir "\dashboard") ? A_ScriptDir "\dashboard" : A_ScriptDir
    command := A_IsCompiled ? '"' folder '\HollrbackDashboard.exe"' : '"' A_AhkPath '" "' folder '\dashboard.ahk"'
    command .= ' --flac "' wavPath '" "' flacPath '"'
    ; Start it without the "working" mouse pointer.
    startup := Buffer(104, 0), process := Buffer(24, 0)
    NumPut("UInt", 104, startup, 0)
    NumPut("UInt", 0x80, startup, 60)
    line := Buffer(StrPut(command, "UTF-16") * 2)
    StrPut(command, line, "UTF-16")
    if (!DllCall("CreateProcessW", "Ptr", 0, "Ptr", line, "Ptr", 0, "Ptr", 0, "Int", 0, "UInt", 0, "Ptr", 0, "Ptr", 0, "Ptr", startup, "Ptr", process))
        return false
    handle := NumGet(process, 0, "Ptr")
    DllCall("CloseHandle", "Ptr", NumGet(process, 8, "Ptr"))
    ; Wait up to ten seconds, keeping the app responsive.
    deadline := A_TickCount + 10000
    while (DllCall("WaitForSingleObject", "Ptr", handle, "UInt", 0) == 258 && A_TickCount < deadline)
        Sleep(20)
    code := 1
    if (DllCall("WaitForSingleObject", "Ptr", handle, "UInt", 0) == 258) {
        DllCall("TerminateProcess", "Ptr", handle, "UInt", 1)
        DllCall("WaitForSingleObject", "Ptr", handle, "UInt", 2000)
    } else
        DllCall("GetExitCodeProcess", "Ptr", handle, "UInt*", &code)
    DllCall("CloseHandle", "Ptr", handle)
    if (code != 0)
        try FileDelete(flacPath)
    return code == 0 && FileExist(flacPath) != ""
}

; Send a recording to a speech service: FLAC when it helps, WAV when it does not or is refused.
SendRecording(send, wavPath, url) {
    static refused := Map()
    global gCancelRequest
    origin := HttpOrigin(url)
    flacPath := RegExReplace(wavPath, "i)\.wav$", ".flac")
    ; A model on this PC gets WAV, and so does a clip too short to be worth shrinking.
    worthIt := !IsLocalUrl(url) && !refused.Has(origin) && flacPath != wavPath && FileExist(wavPath) && FileGetSize(wavPath) > 65536
    made := worthIt && MakeFlac(wavPath, flacPath)
    ; Esc pressed while shrinking means nothing is sent.
    if (IsSet(gCancelRequest) && gCancelRequest) {
        try FileDelete(flacPath)
        return {ok: false, text: "", error: "Cancelled"}
    }
    if (!made)
        return send(wavPath)
    try {
        result := send(flacPath)
        if (result.ok || !RegExMatch(result.error, "^HTTP (400|415|422|500)"))
            return result
        plain := send(wavPath)
        ; Remember a service that takes WAV but not FLAC until the app restarts.
        if (plain.ok)
            refused[origin] := true
        return plain
    } finally {
        try FileDelete(flacPath)
    }
}
