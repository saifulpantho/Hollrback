; Built by Saiful Pantho

; Start recording from the default microphone using the MCI waveaudio device.
VoiceStart() {
    ; Use one fixed alias so the other voice functions control the same device.
    alias := "ahk_voice_rec"
    ; Close any old device with this alias so the new recording starts clean.
    DllCall("winmm\mciSendStringW", "WStr", "close " . alias, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt")
    openCmd := "open new type waveaudio alias " . alias
    openResult := DllCall("winmm\mciSendStringW", "WStr", openCmd, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt")
    if (openResult != 0)
        return {ok: false, error: "MCI open failed with code " . openResult}
    ; Build the command for 16 kHz, 16-bit, mono PCM with explicit byte settings.
    setCmd := "set " . alias . " samplespersec 16000 bitspersample 16 channels 1 bytespersec 32000 alignment 2"
    setResult := DllCall("winmm\mciSendStringW", "WStr", setCmd, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt")
    if (setResult != 0) {
        ; Release the device because the format could not be set.
        DllCall("winmm\mciSendStringW", "WStr", "close " . alias, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt")
        return {ok: false, error: "MCI set failed with code " . setResult}
    }
    recordCmd := "record " . alias
    recordResult := DllCall("winmm\mciSendStringW", "WStr", recordCmd, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt")
    if (recordResult != 0) {
        ; Release the device because recording did not start.
        DllCall("winmm\mciSendStringW", "WStr", "close " . alias, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt")
        return {ok: false, error: "MCI record failed with code " . recordResult}
    }
    return {ok: true, error: ""}
}

; Stop recording, save the audio to a WAV file, and close the device.
VoiceStop(wavPath) {
    ; Use the same fixed alias as VoiceStart so the recording is found.
    alias := "ahk_voice_rec"
    if (wavPath == "")
        return {ok: false, error: "No WAV path was provided."}
    stopResult := DllCall("winmm\mciSendStringW", "WStr", "stop " . alias, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt")
    if (stopResult != 0) {
        DllCall("winmm\mciSendStringW", "WStr", "close " . alias, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt")
        return {ok: false, error: "MCI stop failed with code " . stopResult}
    }
    ; Quote the path so spaces are kept inside the MCI save command.
    saveCmd := 'save ' . alias . ' "' . wavPath . '"'
    saveResult := DllCall("winmm\mciSendStringW", "WStr", saveCmd, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt")
    if (saveResult != 0) {
        ; Release the device because the file was not saved.
        DllCall("winmm\mciSendStringW", "WStr", "close " . alias, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt")
        return {ok: false, error: "MCI save failed with code " . saveResult}
    }
    closeResult := DllCall("winmm\mciSendStringW", "WStr", "close " . alias, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt")
    ; Report a failed close because cleanup did not finish cleanly.
    if (closeResult != 0)
        return {ok: false, error: "MCI close failed with code " . closeResult}
    return {ok: true, error: ""}
}

; Close the recording device without saving any audio.
VoiceCancel() {
    alias := "ahk_voice_rec"
    ; Close the device and ignore the result so cancellation is always safe.
    DllCall("winmm\mciSendStringW", "WStr", "close " . alias, "Ptr", 0, "UInt", 0, "Ptr", 0, "UInt")
}

; Transcribe a WAV file with the Gemini generateContent REST API.
VoiceTranscribe(wavPath, url := "https://generativelanguage.googleapis.com/v1beta/models/", model := "", apiKey := "", instruction := "") {
    if (url == "")
        url := "https://generativelanguage.googleapis.com/v1beta/models/"
    fullUrl := url . model . ":generateContent"
    ; Keep all failures inside one try block so the key is redacted once.
    try {
        if (wavPath == "")
            throw Error("No WAV path was provided.")
        if (model == "")
            throw Error("No model name was provided.")
        if (apiKey == "")
            throw Error("No API key was provided.")
        fh := FileOpen(wavPath, "r")
        try {
            wavSize := fh.Length
            if (wavSize <= 0)
                throw Error("The WAV file is empty.")
            raw := Buffer(wavSize)
            bytesRead := fh.RawRead(raw)
        } finally {
            fh.Close()
        }
        if (bytesRead != wavSize)
            throw Error("The WAV file could not be read completely.")
        isFlac := SubStr(wavPath, -5) = ".flac"
        head := '{"contents":[{"parts":[{"text":"' . AiJsonEscape(instruction) . '"},{"inline_data":{"mime_type":"' . (isFlac ? "audio/flac" : "audio/wav") . '","data":"'
        tail := '"}}]}]}'
        headSize := StrPut(head, "UTF-8") - 1
        tailSize := StrPut(tail, "UTF-8") - 1
        b64Size := 0
        if !DllCall("crypt32\CryptBinaryToStringA", "Ptr", raw, "UInt", wavSize, "UInt", 0x40000001, "Ptr", 0, "UInt*", &b64Size, "Int")
            throw Error("Could not measure the base64 audio data.")
        bodyBytes := ComObjArray(0x11, headSize + b64Size - 1 + tailSize)
        DllCall("oleaut32\SafeArrayAccessData", "Ptr", ComObjValue(bodyBytes), "Ptr*", &data := 0)
        StrPut(head, data, headSize, "UTF-8")
        encoded := DllCall("crypt32\CryptBinaryToStringA", "Ptr", raw, "UInt", wavSize, "UInt", 0x40000001, "Ptr", data + headSize, "UInt*", &b64Size, "Int")
        StrPut(tail, data + headSize + b64Size, tailSize, "UTF-8")
        DllCall("oleaut32\SafeArrayUnaccessData", "Ptr", ComObjValue(bodyBytes))
        if (!encoded)
            throw Error("Could not encode the WAV file as base64.")
        raw := ""
        headers := Map("x-goog-api-key", apiKey, "Content-Type", "application/json; charset=utf-8", "Accept", "application/json")
        ; Longer recordings are given longer for the reply; FLAC is about half the size for the same length.
        request := HttpPost(fullUrl, headers, bodyBytes, 60000 + wavSize // (isFlac ? 24 : 64))
        responseText := Utf8ResponseBody(request)
        status := request.Status
        if (status < 200 || status >= 300) {
            message := Trim(responseText, " `t`r`n")
            if (message == "")
                message := "(empty response)"
            message := "HTTP " . status . ": " . message
            if (StrLen(message) > 600)
                message := SubStr(message, 1, 600) . "..."
            ; Throw the message so the shared catch block can redact the key.
            throw Error(message)
        }
        if (SubStr(responseText, 1, 1) == Chr(0xFEFF))
            responseText := SubStr(responseText, 2)
        parsed := JpParse(responseText)
        if (!(parsed is Map))
            throw Error("Invalid response: top level is not a JSON object.")
        ; Report a blocked recording as a failure, not as an empty success.
        if (parsed.Has("promptFeedback") && (parsed["promptFeedback"] is Map) && parsed["promptFeedback"].Has("blockReason")) {
            blockReason := parsed["promptFeedback"]["blockReason"]
            if (blockReason != "")
                return {ok: false, text: "", error: "The speech service blocked this recording (" blockReason ")."}
        }
        ; Return empty text when the response has no candidates field.
        if (!parsed.Has("candidates"))
            return {ok: true, text: "", error: ""}
        candidates := parsed["candidates"]
        if (!(candidates is Array))
            throw Error("Invalid response: candidates is not an array.")
        ; Return empty text when there are no candidates.
        if (candidates.Length < 1)
            return {ok: true, text: "", error: ""}
        ; Read the first candidate because only its parts are used.
        first := candidates[1]
        if (!(first is Map))
            throw Error("Invalid response: candidates[0] is not an object.")
        ; A reply that was blocked or stopped early is a failure, even when it holds no words.
        if (first.Has("finishReason") && first["finishReason"] != "STOP")
            return {ok: false, text: "", error: "The speech service stopped early (" first["finishReason"] ")."}
        ; Return empty text when the first candidate has no content.
        if (!first.Has("content"))
            return {ok: true, text: "", error: ""}
        content := first["content"]
        if (!(content is Map))
            throw Error("Invalid response: candidates[0].content is not an object.")
        ; Return empty text when the content object has no parts.
        if (!content.Has("parts"))
            return {ok: true, text: "", error: ""}
        parts := content["parts"]
        if (!(parts is Array))
            throw Error("Invalid response: candidates[0].content.parts is not an array.")
        outText := ""
        for part in parts {
            ; Ignore parts that are not JSON objects.
            if (!(part is Map))
                continue
            if (part.Has("thought") && part["thought"])
                continue
            if (!part.Has("text"))
                continue
            textPart := part["text"]
            ; Reject text fields that are not strings.
            if (!(textPart is String))
                throw Error("Invalid response: a part text is not a string.")
            outText .= textPart
        }
        return {ok: true, text: outText, error: ""}
    } catch as err {
        message := err.Message
        return {ok: false, text: "", error: AiRedact(message, apiKey)}
    }
}
