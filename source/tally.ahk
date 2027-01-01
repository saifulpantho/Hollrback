; Built by Saiful Pantho
; Running totals for the Home page: numbers only, never any dictated text, kept on this PC.

; Where the totals file lives.
TallyPath(userDir) {
    return DataPath(userDir, "data\tally.json")
}

; Read the totals, hand them to change, and save them again, all under the shared file lock.
TallyEdit(userDir, change) {
    FileLock(TallyEditLocked.Bind(userDir, change))
}

; The body of TallyEdit.
TallyEditLocked(userDir, change) {
    tally := TallyLoad(userDir)
    change(tally)
    path := TallyPath(userDir)
    SplitPath(path, , &folder)
    DirCreate(folder)
    SafeWriteUtf8(path, TallyJson(tally))
}

; The totals as saved; the first time they are built from the history that is already there.
TallyLoad(userDir) {
    path := TallyPath(userDir)
    RecoverTemp(path)
    if FileExist(path) {
        try {
            saved := JpParse(ReadUtf8(path))
            if (saved is Map) {
                for key, value in TallyEmpty()
                    if !saved.Has(key)
                        saved[key] := value
                return saved
            }
        }
    }
    tally := TallyEmpty()
    history := DataPath(userDir, "data\history.jsonl")
    if FileExist(history) {
        Loop Parse, ReadUtf8(history), "`n", "`r" {
            try {
                line := JpParse(A_LoopField)
                when := RegExReplace(line["time"], "\D")
                ; Lines marked as typed were never spoken.
                if (StrLen(when) = 14 && !line.Has("typed"))
                    TallyAdd(tally, when, line["before"], line["after"], line.Has("app") ? line["app"] : "", "", "")
            }
        }
    }
    return tally
}

; Every counter at zero.
TallyEmpty() {
    return Map("words", 0, "hollers", 0, "ums", 0, "first", "", "last", "", "streak", 0, "best", 0,
        "day", "", "dayWords", 0, "dayHollers", 0, "dayApps", Map(), "recent", [], "week", Map(), "apps", Map(),
        "styles", Map(), "kinds", Map(), "flags", Map(), "hours", Map(), "mornings", 0, "morningDay", "",
        "mondays", 0, "mondayDay", "", "fridays", 0, "fridayDay", "", "saturday", "", "lastText", "", "earned", Map())
}

; Add one holler to the totals. Only called while history is being saved.
TallyAdd(t, when, before, after, app, title, style) {
    day := SubStr(when, 1, 4) "-" SubStr(when, 5, 2) "-" SubStr(when, 7, 2)
    hour := Integer(SubStr(when, 9, 2))
    words := CountWords(after)
    if (!words)
        return
    rawUms := JpCountFillers(before)
    zapped := Max(rawUms - JpCountFillers(after), 0)
    gap := t["last"] = "" ? 0 : DateDiff(SubStr(when, 1, 8), StrReplace(t["last"], "-"), "Days")
    t["words"] += words, t["hollers"] += 1, t["ums"] += zapped
    if (t["first"] = "")
        t["first"] := day
    ; Days in a row.
    if (t["last"] != day) {
        t["streak"] := gap = 1 ? t["streak"] + 1 : 1
        t["best"] := Max(t["best"], t["streak"])
        t["last"] := day
    }
    if (t["day"] != day)
        t["day"] := day, t["dayWords"] := 0, t["dayHollers"] := 0, t["dayApps"] := Map()
    t["dayWords"] += words, t["dayHollers"] += 1
    t["hours"][String(hour)] := 1
    ; The last five times, for quick runs.
    t["recent"].Push(when)
    while (t["recent"].Length > 5)
        t["recent"].RemoveAt(1)
    ; The last seven days, for the weekly numbers on Home.
    week := t["week"]
    if !week.Has(day)
        week[day] := Map("w", 0, "h", 0, "hours", Map(), "apps", Map())
    today := week[day]
    today["w"] += words, today["h"] += 1
    TallyCount(today["hours"], String(hour))
    ; Delete days that have left the week.
    old := []
    for key in week
        if (DateDiff(SubStr(when, 1, 8), StrReplace(key, "-"), "Days") > 6)
            old.Push(key)
    for key in old
        week.Delete(key)
    ; Where the words went. Private mode keeps program names out.
    name := StrLower(RegExReplace(app, "i)\.exe$"))
    if (name != "") {
        TallyCount(today["apps"], name)
        TallyCount(t["apps"], name)
        t["dayApps"][name] := 1
        ; Remember the day the name was last seen, so Keep for can expire it.
        if (!t.Has("appDay"))
            t["appDay"] := Map()
        t["appDay"][name] := SubStr(when, 1, 8)
        kind := TallyKind(name, title)
        if (kind != "")
            TallyCount(t["kinds"], kind)
    }
    if (style != "")
        t["styles"][style] := 1
    ; Mornings, Mondays, Fridays and weekends.
    weekday := Integer(FormatTime(when, "WDay"))
    if (hour >= 4 && hour < 12 && t["morningDay"] != day)
        t["mornings"] += 1, t["morningDay"] := day
    if (weekday = 2 && t["mondayDay"] != day)
        t["mondays"] += 1, t["mondayDay"] := day
    if (weekday = 6 && t["fridayDay"] != day)
        t["fridays"] += 1, t["fridayDay"] := day
    if (weekday = 7)
        t["saturday"] := day
    ; A short fingerprint of the words, only to notice the same thing said twice.
    print := TallyPrint(after)
    again := print = t["lastText"]
    t["lastText"] := print
    TallyAward(t, {day: day, when: when, hour: hour, weekday: weekday, words: words, rawUms: rawUms, rawWords: CountWords(before), gap: gap, again: again})
}

; Add one to a named count.
TallyCount(counts, name) {
    counts[name] := (counts.Has(name) ? counts[name] : 0) + 1
}

; Email, chat or document program, judged by the program name and the window title; "" for anything else.
TallyKind(name, title) {
    if (RegExMatch(name, "^(outlook|olk|thunderbird|mailspring|hxoutlook)$") || RegExMatch(title, "i)\b(Gmail|Outlook|Proton Mail|Yahoo Mail)\b"))
        return "email"
    if (RegExMatch(name, "^(slack|ms-teams|teams|discord|whatsapp|telegram|signal|messenger)$") || RegExMatch(title, "i)\b(Slack|Teams|Discord|WhatsApp|Messenger|Telegram)\b"))
        return "chat"
    if (RegExMatch(name, "^(winword|wordpad|notepad|notepad\+\+|obsidian|notion|soffice\.bin)$") || RegExMatch(title, "i)Google Docs"))
        return "doc"
    return ""
}

; A number made from the words; the words themselves cannot be read back from it.
TallyPrint(text) {
    print := 5381
    Loop Parse, StrLower(Trim(text))
        print := (print * 33 + Ord(A_LoopField)) & 0x7FFFFFFF
    return String(print)
}

; Mark every badge that is now deserved. The order is the order of the badge list in art.js.
TallyAward(t, e) {
    for index, done in TallyRules(t, e)
        if (done && !t["earned"].Has(String(index - 1)))
            t["earned"][String(index - 1)] := e.day
}

; One true or false for each of the 100 badges.
TallyRules(t, e) {
    words := t["words"], hollers := t["hollers"], best := t["best"], flags := t["flags"], kinds := t["kinds"]
    month := SubStr(e.when, 5, 4)
    saved := words / 40 - words / 140
    most := 0
    for name, count in t["apps"]
        most := Max(most, count)
    Flag(name) => flags.Has(name) ? flags[name] : 0
    Kind(name) => kinds.Has(name) ? kinds[name] : 0
    reversed := ""
    Loop Parse, SubStr(e.when, 1, 8)
        reversed := A_LoopField reversed
    recent := t["recent"]
    rules := []
    ; Words.
    for goal in [100, 500, 1000, 2500, 5000, 10000, 25000, 50000, 100000, 250000, 500000, 1000000]
        rules.Push(words >= goal)
    ; Hollers.
    for goal in [1, 10, 50, 100, 250, 500, 1000, 2500, 5000, 10000]
        rules.Push(hollers >= goal)
    ; Streaks.
    for goal in [2, 3, 5, 7, 14, 21, 30, 60, 100, 365]
        rules.Push(best >= goal)
    ; One big holler.
    rules.Push(e.words = 1, e.words = 7, e.words >= 50, e.words >= 150, e.words >= 300, e.words >= 500, e.words >= 1000)
    ; Busy days.
    rules.Push(t["dayWords"] >= 500, t["dayWords"] >= 2000, t["dayWords"] >= 5000, t["dayHollers"] >= 20, t["dayHollers"] >= 50, t["dayHollers"] >= 100,
        recent.Length = 5 && DateDiff(e.when, recent[1], "Seconds") <= 300)
    ; Time of day.
    rules.Push(e.hour >= 4 && e.hour < 6, e.hour = 6, t["mornings"] >= 10, e.hour = 12 || e.hour = 13, e.hour = 16,
        e.hour = 19 || e.hour = 20, e.hour < 4, e.hour = 3, t["hours"].Count >= 24, SubStr(e.when, 11, 2) = "00")
    ; Calendar.
    rules.Push(e.weekday = 1 && t["saturday"] != "" && DateDiff(SubStr(e.when, 1, 8), StrReplace(t["saturday"], "-"), "Days") = 1,
        t["mondays"] >= 10, t["fridays"] >= 10, month = "0101", month = "1231", month = "0229",
        e.weekday = 6 && SubStr(e.when, 7, 2) = "13", month = "0314", month = "0501", month = "1031", month = "0621", month = "1221",
        DateDiff(SubStr(e.when, 1, 8), StrReplace(t["first"], "-"), "Days") >= 365)
    ; Clean talk.
    rules.Push(t["ums"] >= 50, t["ums"] >= 500, t["ums"] >= 5000, e.rawWords >= 100 && !e.rawUms, e.rawWords >= 300 && !e.rawUms, e.rawUms >= 20)
    ; Time saved, in minutes.
    for goal in [15, 120, 480, 960, 1440, 2400]
        rules.Push(saved >= goal)
    ; Places.
    rules.Push(t["apps"].Count >= 2, t["dayApps"].Count >= 5, t["apps"].Count >= 15, Kind("email") >= 100, Kind("chat") >= 100, Kind("doc") >= 100, most >= 500)
    ; Styles and words.
    rules.Push(t["styles"].Count >= 5, t["styles"].Count >= 15, Flag("own") >= 1, Flag("own") >= 5, Flag("export") >= 1,
        Flag("dict") >= 1, Flag("dict") >= 50, Flag("switch") >= 10)
    ; Surprises.
    rules.Push(e.gap >= 7, e.gap >= 30, SubStr(e.when, 1, 8) = reversed, e.again)
    return rules
}

; Note something that is not a holler (own styles, an export, My words, a quick switch) and award its badge.
TallyFlag(userDir, name, value, add := false) {
    TallyEdit(userDir, TallyFlagSet.Bind(name, value, add))
}

; The change made by TallyFlag.
TallyFlagSet(name, value, add, t) {
    flags := t["flags"]
    flags[name] := add && flags.Has(name) ? flags[name] + value : value
    day := FormatTime(A_Now, "yyyy-MM-dd")
    ; Places in the badge list, counted from 0: Designer, Workshop, Sharer, Own Dictionary, Lexicon, Switcher.
    goals := Map("own", [[90, 1], [91, 5]], "export", [[92, 1]], "dict", [[93, 1], [94, 50]], "switch", [[95, 10]])
    if goals.Has(name)
        for goal in goals[name]
            if (flags[name] >= goal[2] && !t["earned"].Has(String(goal[1])))
                t["earned"][String(goal[1])] := day
}

; Drop program names not seen within the Keep for days, so they do not outlive the history.
TallyPruneNames(keepDays, t) {
    ; Older tally files have no dates yet; their names start counting from today.
    if (!t.Has("appDay"))
        t["appDay"] := Map()
    today := FormatTime(A_Now, "yyyyMMdd")
    old := []
    for name, count in t["apps"] {
        if (!t["appDay"].Has(name))
            t["appDay"][name] := today
        if (DateDiff(today, t["appDay"][name], "Days") > keepDays)
            old.Push(name)
    }
    ; Remove the expired names from every place that keeps them.
    for name in old {
        t["apps"].Delete(name)
        t["appDay"].Delete(name)
        if (t["dayApps"].Has(name))
            t["dayApps"].Delete(name)
    }
}

; Forget program names and the last words' fingerprint; used when history is cleared. Numbers and badges stay.
TallyForgetNames(t) {
    t["apps"] := Map(), t["dayApps"] := Map(), t["appDay"] := Map(), t["lastText"] := ""
    for day, info in t["week"]
        info["apps"] := Map()
}

; Count the words in a text.
CountWords(text) {
    RegExReplace(text, "\S+", "", &found)
    return found
}

; Count filler words as whole words in any case.
JpCountFillers(text) {
    RegExReplace(text, "i)(*UCP)(?<![\w'-])(um|uh|erm|uhm|hmm|mmm)(?![\w'-])", "", &found)
    return found
}

; Write a map, list, number or text as JSON.
TallyJson(value) {
    if (value is Map) {
        text := ""
        for key, item in value
            text .= (text = "" ? "" : ",") '"' AiJsonEscape(key) '":' TallyJson(item)
        return "{" text "}"
    }
    if (value is Array) {
        text := ""
        for item in value
            text .= (text = "" ? "" : ",") TallyJson(item)
        return "[" text "]"
    }
    return value is Number ? String(value) : '"' AiJsonEscape(value) '"'
}
