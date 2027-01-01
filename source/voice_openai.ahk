; Built by Saiful Pantho
; Library: OpenAI style speech to text over HTTP.

; Make a unique multipart boundary from the clock and random numbers.
VoiceOpenAIRandomBoundary() {
    static letters := "0123456789abcdefghijklmnopqrstuvwxyz"
    tail := ""
    Loop 20 {
        tail .= SubStr(letters, Random(1, 36), 1)
    }
    return "hollrback" tail A_TickCount
}

; Upload the WAV file to the speech service and return {ok, text, error}.
VoiceTranscribeOpenAI(wavPath, url, model, apiKey, language := "") {
    ; Every failure is caught here so this function never throws.
    try {
        ; Open the recording and write the text parts of the upload.
        fileObj := FileOpen(wavPath, "r")
        wavSize := fileObj.Length
        boundary := VoiceOpenAIRandomBoundary()
        kind := SubStr(wavPath, -5) = ".flac" ? "flac" : "wav"
        headText := "--" boundary "`r`nContent-Disposition: form-data; name=`"model`"`r`n`r`n" model "`r`n"
            . "--" boundary "`r`nContent-Disposition: form-data; name=`"response_format`"`r`n`r`njson`r`n"
            . (language != "" ? "--" boundary "`r`nContent-Disposition: form-data; name=`"language`"`r`n`r`n" language "`r`n" : "")
            . "--" boundary "`r`nContent-Disposition: form-data; name=`"file`"; filename=`"speech." kind "`"`r`n"
            . "Content-Type: audio/" kind "`r`n`r`n"
        tailText := "`r`n--" boundary "--`r`n"
        headSize := StrPut(headText, "UTF-8") - 1
        tailSize := StrPut(tailText, "UTF-8") - 1

        ; Build the upload once, in the array that is sent; the audio is read straight into it.
        bodyArr := ComObjArray(0x11, headSize + wavSize + tailSize)
        DllCall("oleaut32\SafeArrayAccessData", "Ptr", ComObjValue(bodyArr), "Ptr*", &data := 0)
        StrPut(headText, data, headSize, "UTF-8")
        fileObj.RawRead(data + headSize, wavSize)
        StrPut(tailText, data + headSize + wavSize, tailSize, "UTF-8")
        DllCall("oleaut32\SafeArrayUnaccessData", "Ptr", ComObjValue(bodyArr))
        fileObj.Close()

        headers := Map("Content-Type", "multipart/form-data; boundary=" boundary)
        if (apiKey != "")
            headers["Authorization"] := "Bearer " apiKey
        ; Send and wait for the reply, then check the status code.
        req := HttpPost(url, headers, bodyArr, 60000 + wavSize // (kind == "flac" ? 24 : 64))
        bodyText := Utf8ResponseBody(req)
        if (req.Status < 200 || req.Status > 299) {
            snippet := SubStr(bodyText, 1, 500)
            return {ok: false, text: "", error: "HTTP " req.Status ": " AiRedact(snippet, apiKey)}
        }

        ; Read the text field out of the JSON answer.
        answer := ""
        try answer := JpParse(bodyText)
        if (!IsObject(answer) || !answer.Has("text"))
            return {ok: false, text: "", error: "The speech service sent an unexpected answer."}
        return {ok: true, text: answer["text"], error: ""}
    } catch as err {
        ; Return the failure with the key hidden.
        ; A network failure gets the same plain words as elsewhere in the app.
        if RegExMatch(err.Message, "0x80072E|0x80072F")
            return {ok: false, text: "", error: "No internet, or the service did not answer."}
        return {ok: false, text: "", error: AiRedact(err.Message, apiKey)}
    }
}
