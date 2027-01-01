; Built by Saiful Pantho
; Keeps API keys in Windows Credential Manager, each tied to the server it was saved for.

; Return the prefix that every credential name starts with.
KeyPrefix() {
    return "Hollrback/"
}
; Turn text into a UTF-16 buffer with a terminator and return the buffer.
KeyUtf16(text) {
    chars := StrPut(text, "UTF-16")
    buf := Buffer(chars * 2)
    StrPut(text, buf, chars, "UTF-16")
    return buf
}
; Read one stored key by its short name; returns {value, host} or "" when missing.
CredRead(name) {
    pcred := 0
    if (!DllCall("advapi32\CredReadW", "Str", KeyPrefix() name, "UInt", 1, "UInt", 0, "Ptr*", &pcred, "Int"))
        return ""
    ; Read the fields, then always free the memory Windows allocated.
    try {
        size := NumGet(pcred, 32, "UInt")
        blob := NumGet(pcred, 40, "Ptr")
        user := NumGet(pcred, 72, "Ptr")
        value := (size > 0 && blob) ? StrGet(blob, size // 2, "UTF-16") : ""
        ; The user name field holds the server name; older entries hold the app name instead.
        host := user ? StrGet(user, "UTF-16") : ""
        return {value: value, host: host == "Hollrback" ? "" : host}
    } finally {
        DllCall("advapi32\CredFree", "Ptr", pcred)
    }
}
; Store one key with its server name and report whether Windows accepted it.
CredWrite(name, value, host := "") {
    target := KeyUtf16(KeyPrefix() name)
    user := KeyUtf16(host == "" ? "Hollrback" : host)
    secret := KeyUtf16(value)
    ; Fill the 64-bit CREDENTIALW structure: type generic, local machine persistence.
    cred := Buffer(80, 0)
    NumPut("UInt", 1, cred, 4)
    NumPut("Ptr", target.Ptr, cred, 8)
    NumPut("UInt", StrLen(value) * 2, cred, 32)
    NumPut("Ptr", secret.Ptr, cred, 40)
    NumPut("UInt", 2, cred, 48)
    NumPut("Ptr", user.Ptr, cred, 72)
    return DllCall("advapi32\CredWriteW", "Ptr", cred, "UInt", 0, "Int") != 0
}
; Remove one credential by its short name and ignore any error.
CredDelete(name) {
    try DllCall("advapi32\CredDeleteW", "Str", KeyPrefix() name, "UInt", 1, "UInt", 0)
}
; Work out the credential name of a section; sections that share a key file share one name.
KeyName(sectionId, section) {
    keyFile := Trim(GetIniValue(section, "keyfile", ""))
    if (keyFile == "")
        return StrLower(sectionId)
    ; Use the file name without folder and without the .key extension.
    SplitPath(keyFile, &fileName)
    if (StrLower(SubStr(fileName, -4)) == ".key")
        fileName := SubStr(fileName, 1, -4)
    return fileName == "" ? StrLower(sectionId) : StrLower(fileName)
}
; The address a section's key is meant for; Google's two sections have a built-in one.
KeyUrl(sectionId, section) {
    url := Trim(GetIniValue(section, "url", ""))
    if (url == "" && (sectionId = "google" || sectionId = "speech"))
        return "https://generativelanguage.googleapis.com/"
    return url
}
; The server name in an address, lower case.
KeyHost(url) {
    return RegExMatch(url, "i)^https?://([^/:?#]+)", &found) ? StrLower(found[1]) : ""
}
; A key may only travel over https, or over plain http to this computer.
KeyAddressSafe(url) {
    if RegExMatch(url, "i)^https?://[^/?#]*@")
        return false
    return RegExMatch(url, "i)^https://[^/]+") > 0 || IsLocalUrl(url)
}
; Return the full path of a section's key file in a folder, or "" when it has none or the path is not allowed.
KeyFilePath(appDir, section) {
    keyFile := Trim(GetIniValue(section, "keyfile", ""))
    ; Only relative paths under data\ or data/ are accepted, and never with "..".
    folder := StrLower(SubStr(keyFile, 1, 5))
    if (keyFile == "" || (folder != "data\" && folder != "data/") || InStr(keyFile, ".."))
        return ""
    return appDir "\" StrReplace(keyFile, "/", "\")
}
; Every place an older version may have left a section's plain-text key file.
KeyFilePaths(appDir, section) {
    folders := [appDir]
    ; Built versions used to keep it beside the program.
    if (A_IsCompiled)
        folders.Push(A_ScriptDir, A_ScriptDir "\..")
    paths := []
    for folder in folders
        if ((path := KeyFilePath(folder, section)) != "" && FileExist(path))
            paths.Push(path)
    return paths
}
; Read the first non-empty line of a key file, trimmed; "" when there is none.
KeyFirstLine(path) {
    for line in StrSplit(ReadUtf8(path), "`n") {
        line := Trim(line, " `t`r")
        if (line != "")
            return line
    }
    return ""
}
; The stored key of a section as {value, host}, or "". A key file is imported only when nothing is stored.
StoredKey(appDir, sectionId, section) {
    name := KeyName(sectionId, section)
    cred := CredRead(name)
    for path in KeyFilePaths(appDir, section) {
        try {
            fileKey := KeyFirstLine(path)
            if (fileKey == "")
                continue
            if (!IsObject(cred) && CredWrite(name, fileKey, KeyHost(KeyUrl(sectionId, section))))
                cred := CredRead(name)
            ; The plain-text file goes once the very same key is safely stored.
            if (IsObject(cred) && cred.value == fileKey)
                FileDelete(path)
        }
    }
    return cred
}
; Return the key that may be sent for this section, or "" when there is none or the address does not match.
GetApiKey(appDir, sectionId, section) {
    url := KeyUrl(sectionId, section)
    ; Never send a key over an unsafe address.
    if (url != "" && !KeyAddressSafe(url))
        return ""
    cred := StoredKey(appDir, sectionId, section)
    if (IsObject(cred)) {
        host := KeyHost(url)
        ; An older entry is tied to the server it is first used with.
        if (cred.host == "" && host != "")
            CredWrite(KeyName(sectionId, section), cred.value, host)
        else if (host != "" && cred.host != host)
            return ""
        return cred.value
    }
    ; Then the environment variable named by the section, only for a service on this PC:
    ; a variable is not tied to a server, so it is never sent out over the internet.
    keyEnv := Trim(GetIniValue(section, "keyenv", ""))
    if (keyEnv != "" && IsLocalUrl(url)) {
        envValue := ""
        try envValue := EnvGet(keyEnv)
        return envValue
    }
    return ""
}
; Words for why a section has no usable key.
KeyProblemText(appDir, sectionId, section) {
    if (IsObject(StoredKey(appDir, sectionId, section)))
        return "The saved key belongs to another address. Add the key again in the dashboard."
    return "No API key saved for " sectionId "."
}
; Store a trimmed API key as the credential of a section, tied to its server.
SetApiKey(sectionId, section, value) {
    return CredWrite(KeyName(sectionId, section), Trim(value), KeyHost(KeyUrl(sectionId, section)))
}

; True when the user has set a service up: added it, gave it a key, or named a model on a keyless one.
ServiceSetUp(appDir, id, section) {
    if (Trim(GetIniValue(section, "url", "")) == "")
        return false
    if (SubStr(id, 1, 4) == "svc_" || IsObject(StoredKey(appDir, id, section)) || GetApiKey(appDir, id, section) != "")
        return true
    return Trim(GetIniValue(section, "keyfile", "")) == "" && Trim(GetIniValue(section, "model", "")) != ""
}
