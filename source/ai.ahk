#Requires AutoHotkey v2.0

; Turn a string into JSON text content without the surrounding quotes.
AiJsonEscape(text) {
    ; Start with an empty result.
    out := ""
    ; Walk through the string one character at a time.
    Loop Parse, text {
        ch := A_LoopField
        code := Ord(ch)
        ; Escape the two characters that delimit JSON strings.
        if (ch == '"')
            out .= '\"'
        else if (ch == "\")
            out .= '\\'
        ; Use short forms for common control characters.
        else if (code == 8)
            out .= '\b'
        else if (code == 9)
            out .= '\t'
        else if (code == 10)
            out .= '\n'
        else if (code == 12)
            out .= '\f'
        else if (code == 13)
            out .= '\r'
        ; Encode any other control character as a four-digit escape.
        else if (code < 32)
            out .= Format('\u{:04x}', code)
        else
            out .= ch
    }
    return out
}

; Remove the API key from any text that may be shown or logged.
AiRedact(text, secret) {
    ; Return the text unchanged when there is no key or message.
    if (secret == "" || text == "")
        return text
    ; Replace every exact key occurrence with a safe marker.
    return StrReplace(text, secret, "[redacted]")
}

; Send one chat request and return an object with content or an error.
AiChat(url, model, apiKey, systemText, userText, disableThinking := false, noTemperature := false) {
    ; Build the request body with properly escaped JSON strings.
    payload := '{"model":"' AiJsonEscape(model) '","messages":[{"role":"system","content":"' AiJsonEscape(systemText) '"},{"role":"user","content":"' AiJsonEscape(userText) '"}]'
    ; Ask for the most repeatable answer by setting the temperature to zero.
    if (!noTemperature)
        payload .= ',"temperature":0'
    ; Add the optional chat template switch for disabling thinking.
    if (disableThinking)
        payload .= ',"chat_template_kwargs":{"enable_thinking":false}'
    ; Close the top-level JSON object.
    payload .= '}'
    ; Keep all network and parsing failures inside this result object.
    try {
        headers := Map("Content-Type", "application/json; charset=utf-8", "Accept", "application/json")
        ; Add the key as a bearer token only when one was supplied.
        if (apiKey != "")
            headers["Authorization"] := "Bearer " apiKey
        ; Send the body as UTF-8 bytes; longer dictations are given longer for the reply.
        request := HttpPost(url, headers, Utf8ByteArray(payload), 60000 + StrLen(userText) * 30, 30000)
        ; Treat every status outside the successful range as an error.
        status := request.Status
        if (status < 200 || status >= 300) {
            ; Use the response body for a clear message, or a short fallback.
            body := Utf8ResponseBody(request)
            ; Some models refuse a set temperature, so ask once more without it.
            if (status == 400 && !noTemperature && InStr(body, "temperature"))
                return AiChat(url, model, apiKey, systemText, userText, disableThinking, true)
            if (body == "")
                body := "(empty response)"
            message := "HTTP " status ": " Trim(body, " `t`r`n")
            ; Remove the key before shortening the message for display.
            message := AiRedact(message, apiKey)
            if (StrLen(message) > 600)
                message := SubStr(message, 1, 600) "..."
            return {ok: false, error: message}
        }
        ; Decode the response body as UTF-8 and read the content field.
        responseText := Utf8ResponseBody(request)
        parsed := AiExtractContent(responseText)
        if (!parsed.ok)
            return {ok: false, error: AiRedact(parsed.error, apiKey)}
        ; Strip any think block from the assistant content.
        cleaned := AiStripThink(parsed.content)
        return {ok: true, content: cleaned, error: ""}
    } catch as err {
        ; Return a scrubbed error without exposing request details.
        return {ok: false, error: AiRedact("Request failed: " err.Message, apiKey)}
    }
}

; Wait for an asynchronous web request, stopping early on Esc cancel or after the time limit.
WebWaitForResponse(request, limitMs := 60000) {
    ; Read the global cancel flag that Esc sets while dictation is processing.
    global gCancelRequest
    ; Work out the moment the time limit ends.
    deadlineTick := A_TickCount + limitMs
    ; Check the reply every 100 ms so hotkeys and timers keep running.
    while (!request.WaitForResponse(0)) {
        ; The wait takes whole seconds only, so pause here to keep the processor idle.
        Sleep(50)
        ; Abort the request when the user pressed Esc.
        if (gCancelRequest) {
            try request.Abort()
            throw Error("Cancelled")
        }
        ; Abort the request when it runs past the limit.
        if (A_TickCount >= deadlineTick) {
            try request.Abort()
            throw Error("The request took longer than " Round(limitMs / 1000) " seconds.")
        }
    }
}

; Convert text into a COM byte array of UTF-8, written straight into the array.
Utf8ByteArray(text) {
    size := StrPut(text, "UTF-8") - 1
    bytes := ComObjArray(0x11, size)
    DllCall("oleaut32\SafeArrayAccessData", "Ptr", ComObjValue(bytes), "Ptr*", &data := 0)
    StrPut(text, data, size, "UTF-8")
    DllCall("oleaut32\SafeArrayUnaccessData", "Ptr", ComObjValue(bytes))
    return bytes
}

; Decode a WinHTTP response body as UTF-8, reading straight from the array.
Utf8ResponseBody(request) {
    raw := request.ResponseBody
    if (!IsObject(raw))
        return ""
    count := raw.MaxIndex() + 1
    if (count <= 0)
        return ""
    DllCall("oleaut32\SafeArrayAccessData", "Ptr", ComObjValue(raw), "Ptr*", &data := 0)
    text := StrGet(data, count, "UTF-8")
    DllCall("oleaut32\SafeArrayUnaccessData", "Ptr", ComObjValue(raw))
    return text
}

; Read choices[0].message.content from a JSON response by parsing it.
AiExtractContent(json) {
    ; Remove a leading UTF-8 byte order mark if it survived decoding.
    if (SubStr(json, 1, 1) == Chr(0xFEFF))
        json := SubStr(json, 2)
    ; Parse the whole document so stray key names cannot confuse the lookup.
    try {
        parsed := JpParse(json)
    } catch as err {
        return {ok: false, error: "Invalid JSON response: " err.Message}
    }
    ; The top level must be an object with a choices array.
    if (!(parsed is Map))
        return {ok: false, error: "Invalid response: top level is not a JSON object."}
    if (!parsed.Has("choices"))
        return {ok: false, error: "Invalid response: missing choices."}
    choices := parsed["choices"]
    if (!(choices is Array) || choices.Length < 1)
        return {ok: false, error: "Invalid response: choices is not a non-empty array."}
    ; The first choice must hold a message object.
    first := choices[1]
    if (!(first is Map))
        return {ok: false, error: "Invalid response: choices[0] is not an object."}
    ; A reply that ran out of room must not be pasted as if it were complete.
    if (first.Has("finish_reason") && (first["finish_reason"] = "length" || first["finish_reason"] = "content_filter"))
        return {ok: false, error: "The reply was cut off."}
    if (!first.Has("message"))
        return {ok: false, error: "Invalid response: missing message."}
    message := first["message"]
    if (!(message is Map))
        return {ok: false, error: "Invalid response: choices[0].message is not an object."}
    ; Read content only from the parsed message object, never from strings.
    if (!message.Has("content"))
        return {ok: false, error: "Invalid response: missing content."}
    content := message["content"]
    if (!(content is String))
        return {ok: false, error: "Invalid response: choices[0].message.content is not a string."}
    return {ok: true, content: content}
}

; Remove every complete think block and trim leftover whitespace.
AiStripThink(text) {
    ; Remove all paired think blocks, including multiline ones.
    result := RegExReplace(text, "is)<think>.*?</think>", "")
    ; Remove text before a lone closing think tag, when its opening tag was cut off.
    lastClose := InStr(result, "</think>", , -1)
    if (lastClose > 0)
        result := SubStr(result, lastClose + 8)
    ; Remove spaces and newlines left around the removed blocks.
    return Trim(result, " `t`r`n")
}

; Parse a complete JSON document and reject trailing text.
JpParse(text) {
    ; Start reading at the first character.
    pos := 1
    JpSkipSpace(&text, &pos)
    ; Read the single top-level value.
    value := JpReadValue(&text, &pos)
    JpSkipSpace(&text, &pos)
    ; Nothing except whitespace may follow the top-level value.
    if (pos <= StrLen(text))
        throw Error("Trailing data after JSON value.")
    return value
}

; Move past JSON whitespace without consuming anything else.
JpSkipSpace(&text, &pos) {
    ; Cache the length so the loop does not recount the string.
    length := StrLen(text)
    ; Advance while the current character is JSON whitespace.
    while (pos <= length) {
        ch := SubStr(text, pos, 1)
        ; Stop at the first character that is not whitespace.
        if (ch != " " && ch != "`t" && ch != "`r" && ch != "`n")
            break
        pos++
    }
}

; Return true when the character is a single ASCII digit.
JpIsDigit(ch) {
    ; Compare the single character against the digit range.
    return (StrLen(ch) == 1 && InStr("0123456789", ch) > 0)
}

; Read one JSON value from the current position.
JpReadValue(&text, &pos) {
    ; A file nested thousands deep would crash the program, so depth is limited.
    static depth := 0
    if (depth >= 64)
        throw Error("JSON is nested too deeply.")
    depth += 1
    try
        return JpReadInner(&text, &pos)
    finally
        depth -= 1
}

; Read the value itself, whatever kind it is.
JpReadInner(&text, &pos) {
    ; Skip leading whitespace before choosing the value type.
    JpSkipSpace(&text, &pos)
    ch := SubStr(text, pos, 1)
    ; Objects, arrays and strings have their own readers.
    if (ch == "{")
        return JpReadObject(&text, &pos)
    if (ch == "[")
        return JpReadArray(&text, &pos)
    if (ch == '"')
        return JpReadString(&text, &pos)
    ; Read the literal true when it appears exactly.
    if (ch == "t") {
        if (SubStr(text, pos, 4) == "true") {
            pos += 4
            return true
        }
        throw Error("Invalid true literal in JSON.")
    }
    ; Read the literal false when it appears exactly.
    if (ch == "f") {
        if (SubStr(text, pos, 5) == "false") {
            pos += 5
            return false
        }
        throw Error("Invalid false literal in JSON.")
    }
    ; Turn the literal null into an empty string after consuming it.
    if (ch == "n") {
        if (SubStr(text, pos, 4) == "null") {
            pos += 4
            return ""
        }
        throw Error("Invalid null literal in JSON.")
    }
    ; Read a number when its first character allows one.
    if (ch == "-" || JpIsDigit(ch))
        return JpReadNumber(&text, &pos)
    ; Reject any other character, including an unexpected end of input.
    throw Error("Unexpected character in JSON.")
}

; Read a JSON string and decode all escape sequences.
JpReadString(&text, &pos) {
    ; Require and skip the opening double quote.
    if (SubStr(text, pos, 1) != '"')
        throw Error("Expected a JSON string.")
    pos++
    length := StrLen(text)
    out := ""
    ; Read characters until the closing quote.
    while (pos <= length) {
        ch := SubStr(text, pos, 1)
        ; A closing quote finishes the string.
        if (ch == '"') {
            pos++
            return out
        }
        ; A backslash begins an escape sequence.
        if (ch == "\") {
            pos++
            ; A backslash at the end of input is invalid.
            if (pos > length)
                throw Error("Unfinished escape in JSON string.")
            esc := SubStr(text, pos, 1)
            pos++
            ; Decode the simple one-character escapes.
            if (esc == '"')
                out .= '"'
            else if (esc == "\")
                out .= "\"
            else if (esc == "/")
                out .= "/"
            else if (esc == "b")
                out .= Chr(8)
            else if (esc == "f")
                out .= Chr(12)
            else if (esc == "n")
                out .= "`n"
            else if (esc == "r")
                out .= "`r"
            else if (esc == "t")
                out .= "`t"
            ; Decode a four-digit Unicode escape.
            else if (esc == "u") {
                code := JpReadHex4(&text, &pos)
                ; A hidden zero character would cut text short later, so it is dropped.
                if (code = 0)
                    continue
                ; Join a high surrogate with a following low surrogate.
                if (code >= 0xD800 && code <= 0xDBFF) {
                    ; Look ahead for the second escape of a surrogate pair.
                    if (SubStr(text, pos, 2) == "\u") {
                        pairPos := pos
                        pos += 2
                        low := JpReadHex4(&text, &pos)
                        ; Build the full character when both halves are valid.
                        if (low >= 0xDC00 && low <= 0xDFFF) {
                            out .= Chr(0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00))
                        } else {
                            ; Keep the high half and re-read the other escape.
                            pos := pairPos
                            out .= Chr(code)
                        }
                    } else {
                        ; Keep an unpaired high surrogate as its own unit.
                        out .= Chr(code)
                    }
                } else {
                    out .= Chr(code)
                }
            } else
                throw Error("Invalid escape in JSON string.")
        } else {
            ; Raw control characters are not allowed in JSON strings.
            if (Ord(ch) < 0x20)
                throw Error("Control character in JSON string.")
            out .= ch
            pos++
        }
    }
    ; Running out of input before the closing quote is an error.
    throw Error("Unterminated JSON string.")
}

; Read exactly four hexadecimal digits and advance past them.
JpReadHex4(&text, &pos) {
    ; Make sure four characters are available.
    if (pos + 3 > StrLen(text))
        throw Error("Short Unicode escape in JSON string.")
    value := 0
    ; Convert each digit into its numeric value.
    Loop 4 {
        ch := StrLower(SubStr(text, pos, 1))
        digit := InStr("0123456789abcdef", ch) - 1
        ; Reject any character outside the hexadecimal alphabet.
        if (digit < 0)
            throw Error("Invalid Unicode escape in JSON string.")
        value := value * 16 + digit
        pos++
    }
    return value
}

; Read a JSON number and convert it to an AHK number.
JpReadNumber(&text, &pos) {
    ; Remember where the number starts for the final conversion.
    start := pos
    ; Consume an optional minus sign.
    if (SubStr(text, pos, 1) == "-")
        pos++
    ; Read a zero or a non-zero digit followed by more digits.
    if (SubStr(text, pos, 1) == "0") {
        pos++
    } else if (JpIsDigit(SubStr(text, pos, 1))) {
        ; Consume the remaining integer digits.
        while (JpIsDigit(SubStr(text, pos, 1)))
            pos++
    } else {
        throw Error("Invalid number in JSON.")
    }
    ; Read an optional fractional part with at least one digit.
    if (SubStr(text, pos, 1) == ".") {
        pos++
        ; A decimal point must be followed by a digit.
        if (!JpIsDigit(SubStr(text, pos, 1)))
            throw Error("Invalid fraction in JSON number.")
        ; Consume the fractional digits.
        while (JpIsDigit(SubStr(text, pos, 1)))
            pos++
    }
    ; Read an optional exponent with at least one digit.
    ch := SubStr(text, pos, 1)
    if (ch == "e" || ch == "E") {
        pos++
        ; Consume the optional exponent sign.
        if (SubStr(text, pos, 1) == "+" || SubStr(text, pos, 1) == "-")
            pos++
        ; An exponent must contain at least one digit.
        if (!JpIsDigit(SubStr(text, pos, 1)))
            throw Error("Invalid exponent in JSON number.")
        ; Consume the exponent digits.
        while (JpIsDigit(SubStr(text, pos, 1)))
            pos++
    }
    ; Convert the validated number text into a number.
    return SubStr(text, start, pos - start) + 0
}

; Read a JSON object into a Map.
JpReadObject(&text, &pos) {
    ; Consume the opening brace and start an empty map.
    pos++
    obj := Map()
    JpSkipSpace(&text, &pos)
    ; Return immediately for an empty object.
    if (SubStr(text, pos, 1) == "}") {
        pos++
        return obj
    }
    ; Read comma-separated key and value pairs.
    while (true) {
        JpSkipSpace(&text, &pos)
        ; JSON object keys must be quoted strings.
        key := JpReadString(&text, &pos)
        JpSkipSpace(&text, &pos)
        ; A colon must follow every key.
        if (SubStr(text, pos, 1) != ":")
            throw Error("Expected colon in JSON object.")
        pos++
        JpSkipSpace(&text, &pos)
        ; Read the value and store it under the key.
        value := JpReadValue(&text, &pos)
        obj[key] := value
        JpSkipSpace(&text, &pos)
        ch := SubStr(text, pos, 1)
        ; A closing brace finishes the object.
        if (ch == "}") {
            pos++
            return obj
        }
        ; Otherwise a comma must separate this pair from the next.
        if (ch != ",")
            throw Error("Expected comma or closing brace in JSON object.")
        pos++
    }
}

; Read a JSON array into an Array.
JpReadArray(&text, &pos) {
    ; Consume the opening bracket and start an empty array.
    pos++
    arr := []
    JpSkipSpace(&text, &pos)
    ; Return immediately for an empty array.
    if (SubStr(text, pos, 1) == "]") {
        pos++
        return arr
    }
    ; Read comma-separated values until the closing bracket.
    while (true) {
        JpSkipSpace(&text, &pos)
        ; Read and append the next value.
        arr.Push(JpReadValue(&text, &pos))
        JpSkipSpace(&text, &pos)
        ch := SubStr(text, pos, 1)
        ; A closing bracket finishes the array.
        if (ch == "]") {
            pos++
            return arr
        }
        ; Otherwise a comma must separate this value from the next.
        if (ch != ",")
            throw Error("Expected comma or closing bracket in JSON array.")
        pos++
    }
}
