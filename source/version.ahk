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

; Ask GitHub for the newest release: status is the web answer (0 = not reached); version and zip details when found.
LatestRelease() {
    found := {status: 0, version: "", zipUrl: "", size: 0, digest: ""}
    try {
        request := ComObject("WinHttp.WinHttpRequest.5.1")
        request.SetTimeouts(5000, 5000, 5000, 5000)
        HttpUseProxy(request)
        request.Open("GET", "https://api.github.com/repos/" AppRepo() "/releases/latest", true)
        request.SetRequestHeader("User-Agent", "Hollrback")
        request.Send()
        ; Waiting in small steps keeps the talk key and the button working meanwhile.
        deadline := A_TickCount + 8000
        while (!request.WaitForResponse(0)) {
            if (A_TickCount > deadline)
                return found
            Sleep(50)
        }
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
