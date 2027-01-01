; Built by Saiful Pantho
; Web requests that keep one connection per server for a short while, so it can be reused.

; The kept requests, one per server.
HttpKept() {
    static kept := Map()
    return kept
}

; The server part of an address, such as https://example.com
HttpOrigin(url) {
    return RegExMatch(url, "i)^https?://[^/?#]+", &found) ? StrLower(found[0]) : ""
}

; Use the proxy set in Windows, when one is switched on; addresses on this PC never go through it.
HttpUseProxy(request) {
    try {
        settings := "HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
        if (!RegRead(settings, "ProxyEnable", 0))
            return
        server := RegRead(settings, "ProxyServer", "")
        if (server == "")
            return
        skip := RegRead(settings, "ProxyOverride", "")
        request.SetProxy(2, server, (skip == "" ? "" : skip ";") "localhost;127.0.0.1;<local>")
    }
}

; Open the connection ahead of time with an empty question that carries no key and no data.
HttpWarm(url) {
    kept := HttpKept()
    origin := HttpOrigin(url)
    if (origin == "" || (kept.Has(origin) && A_TickCount - kept[origin].used < 240000))
        return
    try {
        request := ComObject("WinHttp.WinHttpRequest.5.1")
        HttpUseProxy(request)
        ; It must not be a HEAD request: after one, Windows hands back empty replies on the same object.
        request.Open("GET", origin "/", true)
        request.Option[6] := false
        request.SetTimeouts(5000, 5000, 5000, 5000)
        request.Send()
        kept[origin] := {request: request, warming: true, busy: false, used: A_TickCount}
        ; A recording lasts five minutes at most, so an unused connection goes after that.
        SetTimer(HttpDrop, -310000)
    }
}

; Hand out the kept request of a server, or a new one.
HttpTake(url) {
    kept := HttpKept()
    origin := HttpOrigin(url)
    if (kept.Has(origin)) {
        entry := kept[origin]
        ; A second request at the same time gets its own connection and is not kept.
        if (entry.busy)
        {
            spare := ComObject("WinHttp.WinHttpRequest.5.1")
            HttpUseProxy(spare)
            return {request: spare, origin: "", reused: false, busy: true}
        }
        if (A_TickCount - entry.used < 240000) {
            entry.busy := true
            try {
                ; Let the early question finish first, or the connection would be thrown away.
                if (entry.warming)
                    WebWaitForResponse(entry.request, 6000)
                entry.warming := false
                entry.origin := origin
                entry.reused := true
                return entry
            } catch as err {
                kept.Delete(origin)
                if (err.Message == "Cancelled")
                    throw err
            }
        }
    }
    fresh := ComObject("WinHttp.WinHttpRequest.5.1")
    HttpUseProxy(fresh)
    entry := {request: fresh, origin: origin, warming: false, busy: true, reused: false, used: A_TickCount}
    kept[origin] := entry
    return entry
}

; Send a POST and wait for the reply; returns the finished request.
HttpPost(url, headers, body, waitMs, sendMs := 60000) {
    Loop {
        entry := HttpTake(url)
        try {
            request := entry.request
            ; Send in the background so hotkeys and timers keep running while waiting.
            request.Open("POST", url, true)
            ; Refuse redirects so the key and audio are never sent to another address.
            request.Option[6] := false
            request.SetTimeouts(10000, 10000, sendMs, 300000)
            for name, value in headers
                request.SetRequestHeader(name, value)
            sentAt := A_TickCount
            request.Send(body)
            WebWaitForResponse(request, waitMs)
            entry.busy := false
            entry.used := A_TickCount
            ; Let the connection go after a minute and a half without use.
            SetTimer(HttpDrop, -90000)
            return request
        } catch as err {
            ; A request that failed is never used again.
            kept := HttpKept()
            if (entry.origin != "" && kept.Has(entry.origin))
                kept.Delete(entry.origin)
            ; The server may have closed a kept connection, which shows at once; only then is it worth one
            ; more try. A later failure may mean the service already has the request.
            if (entry.reused && A_Index == 1 && A_TickCount - sentAt < 3000 && RegExMatch(err.Message, "i)0x80072(EFE|EFD|F78)"))
                continue
            throw err
        }
    }
}

; Close the connections that are not in use.
HttpDrop() {
    kept := HttpKept()
    idle := []
    for origin, entry in kept
        if (!entry.busy)
            idle.Push(origin)
    for origin in idle
        kept.Delete(origin)
}
