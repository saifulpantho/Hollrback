; Built by Saiful Pantho
; The Home page numbers: running totals from tally.ahk, plus the longest holler of the week from the history.

; Entry point: handle one dashboard message; only "home|load" produces a reply.
StatsMessage(text) {
    if (text != "home|load")
        return
    core.PostWebMessageAsJson(BuildHomeReply())
}

; Put the reply together as JSON text.
BuildHomeReply() {
    ; The first visit saves the totals built from any older history, so it is not read again.
    if !FileExist(TallyPath(appDir))
        try TallyEdit(appDir, (t) => 0)
    t := TallyLoad(appDir)
    today := FormatTime(A_Now, "yyyy-MM-dd")
    ; Add up the last seven days.
    weekWords := 0, weekDays := [], hours := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], apps := Map()
    loop 7 {
        day := ShiftDay(today, A_Index - 7)
        info := t["week"].Has(day) ? t["week"][day] : ""
        weekDays.Push(info = "" ? 0 : 1)
        if (info = "")
            continue
        weekWords += info["w"]
        ; Two hours to a bar.
        for hour, count in info["hours"]
            hours[Integer(hour) // 2 + 1] += count
        for name, count in info["apps"]
            apps[name] := (apps.Has(name) ? apps[name] : 0) + count
    }
    earned := [], fresh := []
    for index, day in t["earned"] {
        earned.Push(Integer(index))
        if (day = today)
            fresh.Push(Integer(index))
    }
    ; A streak is over once a whole day has been missed.
    streak := (t["last"] = today || t["last"] = ShiftDay(today, -1)) ? t["streak"] : 0
    return TallyJson(Map("type", "home", "on", SavingHistory(), "allWords", t["words"],
        "weekWords", weekWords, "typeMin", Round(weekWords / 40), "sayMin", Round(weekWords / 140),
        "streak", streak, "bestStreak", t["best"], "days", weekDays, "ums", t["ums"],
        "hours", hours, "apps", TopApps(apps), "longest", WeekLongest(today), "earned", earned, "fresh", fresh))
}

; 1 while history, and so counting, is switched on.
SavingHistory() {
    settings := ReadIni(configPath)
    return settings.Has("general") && GetIniValue(settings["general"], "savehistory", "0") = "1" ? 1 : 0
}

; The longest holler of the last seven days; the history is read again only when it has changed.
WeekLongest(today) {
    static stamp := "", best := ""
    path := DataPath(appDir, "data\history.jsonl")
    now := today "/" FileStamp(path)
    if (now = stamp)
        return best
    found := Map("day", "", "words", 0, "text", "")
    if FileExist(path) {
        first := ShiftDay(today, -6)
        for line in StrSplit(ReadUtf8(path), "`n", "`r") {
            ; Only lines from this week are unpacked.
            if (!RegExMatch(line, '^\{"time":"(\d{4}-\d\d-\d\d)', &start) || StrCompare(start[1], first) < 0)
                continue
            try {
                record := JpParse(line)
                words := CountWords(record["after"])
                if (words > found["words"])
                    found := Map("day", start[1], "words", words, "text", SubStr(record["after"], 1, 160))
            }
        }
    }
    best := found, stamp := now
    return best
}

; The five most used programs of the week, with their share in percent.
TopApps(apps) {
    total := 0, list := []
    for name, count in apps
        total += count
    loop Min(apps.Count, 5) {
        top := "", most := 0
        for name, count in apps
            if (count > most)
                top := name, most := count
        apps.Delete(top)
        list.Push(Map("name", AppName(top), "pct", Round(most * 100 / total)))
    }
    return list
}

; Turn a stored program name into a display name.
AppName(name) {
    return StrUpper(SubStr(name, 1, 1)) SubStr(name, 2)
}

; Move a yyyy-MM-dd day forward or back by a number of days.
ShiftDay(day, n) {
    return FormatTime(DateAdd(StrReplace(day, "-"), n, "Days"), "yyyy-MM-dd")
}
