; Built by Saiful Pantho
; The one place the version number is written; both exe files take it from here.

; Name, version and author written into the built exe files.
;@Ahk2Exe-SetFileVersion 2.0.0.0
;@Ahk2Exe-SetProductVersion 2.0.0.0
;@Ahk2Exe-SetProductName Hollrback
;@Ahk2Exe-SetDescription Hollrback
;@Ahk2Exe-SetCompanyName Saiful Pantho
;@Ahk2Exe-SetCopyright Saiful Pantho

; The GitHub project that "Check for updates" asks; change it here only.
AppRepo() {
    return "Saifulpantho/Hollrback"
}

; The version shown on the About card; keep it the same as the two version lines above.
AppVersionText() {
    return "2.0"
}

; True when this copy can install the release itself: the built app, with a download it can check.
ReleaseInstallable(release) {
    return A_IsCompiled && release.zipUrl != "" && release.digest != ""
}

; Ask GitHub for the newest release: status 200 = found, 404 = none published, 0 = not reached; version and zip details.
LatestRelease() {
    found := ReleaseFromService()
    if (found.status = 404 || (found.status = 200 && found.version != ""))
        return found
    ; The release service refuses a connection that asked too often, so ask the releases web page instead.
    page := ReleaseFromPage()
    if (page.status = 404 || (page.status = 200 && page.version != ""))
        return page
    ; Neither gave a version: a refusal is reported ahead of silence, so it never reads as "not reached".
    return found.status != 0 ? found : page
}

; The empty answer both ways of asking start from.
ReleaseNone() {
    return {status: 0, version: "", zipUrl: "", size: 0, digest: ""}
}

; Send one GET request to GitHub; returns the finished request, or "" when no answer came in time.
ReleaseGet(address, follow := true) {
    request := ComObject("WinHttp.WinHttpRequest.5.1")
    request.SetTimeouts(5000, 5000, 5000, 5000)
    HttpUseProxy(request)
    request.Open("GET", address, true)
    ; Option 6 is "follow redirects".
    if (!follow)
        request.Option[6] := false
    request.SetRequestHeader("User-Agent", "Hollrback")
    request.Send()
    ; Waiting in small steps keeps the talk key and the button working meanwhile.
    deadline := A_TickCount + 8000
    while (!request.WaitForResponse(0)) {
        if (A_TickCount > deadline)
            return ""
        Sleep(50)
    }
    return request
}

; First way: GitHub's release service, which also gives the download's exact size and fingerprint.
ReleaseFromService() {
    found := ReleaseNone()
    try {
        request := ReleaseGet("https://api.github.com/repos/" AppRepo() "/releases/latest")
        if !IsObject(request)
            return found
        found.status := request.Status
        if (found.status != 200)
            return found
        reply := JpParse(request.ResponseText)
        if RegExMatch(reply["tag_name"], "^[^0-9]*(\d+(?:\.\d+)*)", &tag)
            found.version := tag[1]
        ; The program's zip among the files of the release.
        for asset in reply["assets"]
            if RegExMatch(asset["name"], "i)^hollrback-v[0-9.]+\.zip$") {
                found.zipUrl := asset["browser_download_url"]
                found.size := asset["size"]
                found.digest := asset.Has("digest") && (asset["digest"] is String) ? asset["digest"] : ""
            }
    }
    return found
}

; Second way: the releases web page, which names the newest tag and lists its files with their fingerprints.
ReleaseFromPage() {
    found := ReleaseNone()
    site := "https://github.com/" AppRepo() "/releases"
    try {
        ; Asking for "latest" answers with the newest release's address, without sending a whole page.
        request := ReleaseGet(site "/latest", false)
        if !IsObject(request)
            return found
        found.status := request.Status
        if (found.status != 302)
            return found
        address := request.GetResponseHeader("Location")
        ; With no release published, GitHub points back to the list of releases.
        if (address = site) {
            found.status := 404
            return found
        }
        ; Only a tag of this project counts.
        if (InStr(address, site "/tag/") != 1 || !RegExMatch(SubStr(address, StrLen(site "/tag/") + 1), "^[A-Za-z-]*(\d+(?:\.\d+)*)$", &tag))
            return found
        found.status := 200
        found.version := tag[1]
        ; Update now needs the zip and its fingerprint; without both, the notice points to the page instead.
        list := ReleaseGet(site "/expanded_assets/" tag[0])
        if (!IsObject(list) || list.Status != 200)
            return found
        text := list.ResponseText
        ; The zip's link, accepted only under this project's downloads for this tag.
        prefix := "/" AppRepo() "/releases/download/" tag[0] "/"
        at := RegExMatch(text, 'i)href="(\Q' prefix '\Ehollrback-v[0-9.]+\.zip)"', &link)
        if (!at)
            return found
        ; The fingerprint must come from the same row of the list as the link.
        row := SubStr(text, at)
        if (end := InStr(row, "</li>"))
            row := SubStr(row, 1, end)
        if RegExMatch(row, "i)sha256:[0-9a-f]{64}", &digest) {
            found.zipUrl := "https://github.com" link[1]
            found.digest := digest[0]
        }
    }
    return found
}
