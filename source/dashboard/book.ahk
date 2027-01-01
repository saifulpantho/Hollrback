; Built by Saiful Pantho
; Library for the History and Word book pages (no auto-run code); route one page message to its case.
BookMessage(text) {
    try {
        parts := BookCut(text)
        action := BookCut(parts[2])
        name := parts[1] '.' action[1]
        ; Only the short writes that re-read a file take the shared lock; history reads and deletes lock just their rewrite.
        if (name = 'hist.unfix' || name = 'words.save')
            FileLock(BookRun.Bind(name, action[2]))
        else
            BookRun(name, action[2])
    } catch
        SendToast('Could not finish that.')
}
; Run one History or Word book action.
BookRun(name, rest) {
    switch name {
        case "hist.list": BookHistList(rest)
        case "hist.copy": BookHistCopy(BookCut(rest))
        case "hist.delete": BookHistDelete(BookCut(rest))
        case "hist.clear": BookHistClear(rest)
        case "hist.fix": BookFixSave(BookCut(rest))
        case "hist.unfix": BookFixDelete(rest)
        case "words.list": BookWordsList()
        case "words.save": BookWordsSave(rest)
    }
}
; Split text at its first bar into [before, after]; after is "" when there is no bar.
BookCut(text) {
    return (pos := InStr(text, "|")) ? [SubStr(text, 1, pos - 1), SubStr(text, pos + 1)] : [text, ""]
}
; Read a file of the app folder as lines; a missing file gives no lines.
BookLines(rel) {
    if !FileExist(DataPath(appDir, rel))
        return []
    text := RTrim(StrReplace(StrReplace(ReadUtf8(DataPath(appDir, rel)), "`r`n", "`n"), "`r", "`n"), "`n")
    if (text = '')
        return []
    return StrSplit(text, "`n")
}
; Write lines to a file of the app folder, each line followed by a line end.
BookWriteLines(rel, lines) {
    out := ''
    for line in lines {
        out .= line "`r`n"
    }
    SplitPath(DataPath(appDir, rel), , &folder)
    DirCreate(folder)
    SafeWriteUtf8(DataPath(appDir, rel), out)
}
; Read one line as a JSON object whose keys all hold text; returns the Map, or "" for a broken line.
BookParse(line, keys) {
    try value := JpParse(line)
    catch
        return ''
    if !(value is Map)
        return ''
    for key in keys
        if !value.Has(key) || !(value[key] is String)
            return ''
    ; A line whose time is not yyyy-MM-dd HH:mm:ss is treated as broken, the same as the home numbers do.
    if !RegExMatch(value['time'], '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}')
        return ''
    return value
}
; Return the valid records of the lines in file order; each Map also holds its line number as n.
BookRecs(lines, keys) {
    out := []
    for index, line in lines {
        if ((rec := BookParse(line, keys)) is Map) {
            rec['n'] := index
            out.Push(rec)
        }
    }
    return out
}
; How many bytes to read at a time when a file is read from its newest end.
BookChunkSize() => 65536
; Turn a piece of raw bytes into text: copy it with a closing zero, then read it as UTF-8.
BookTextOf(buf, start, len) {
    tmp := Buffer(len + 1, 0)
    DllCall('RtlMoveMemory', 'Ptr', tmp.Ptr, 'Ptr', buf.Ptr + start, 'UPtr', len)
    return StrGet(tmp.Ptr, 'UTF-8')
}
; Feed the lines of a file of the app folder to visit, from the newest line to the oldest; visit returns true to stop.
BookScanNewest(rel, visit) {
    path := DataPath(appDir, rel)
    if !FileExist(path)
        return
    f := FileOpen(path, 'r')
    try {
        left := f.Length
        carry := 0
        carryLen := 0
        while (left > 0) {
            ; Read one more piece from the end, in front of the unfinished line kept from before.
            n := Min(BookChunkSize(), left)
            left -= n
            total := n + carryLen
            buf := Buffer(total)
            f.Pos := left
            f.RawRead(buf, n)
            if (carryLen > 0)
                DllCall('RtlMoveMemory', 'Ptr', buf.Ptr + n, 'Ptr', carry.Ptr, 'UPtr', carryLen)
            ; A line break is byte 10, which never appears inside a UTF-8 character, so cutting at it is safe.
            tail := total
            i := total - 1
            while (i >= 0) {
                if (NumGet(buf, i, 'UChar') = 10) {
                    if (tail > i + 1 && visit(BookTextOf(buf, i + 1, tail - i - 1)))
                        return
                    tail := i
                }
                i -= 1
            }
            ; Keep the start of the line that is not finished yet for the next, older piece.
            carry := 0
            carryLen := tail
            if (tail > 0) {
                carry := Buffer(tail)
                DllCall('RtlMoveMemory', 'Ptr', carry.Ptr, 'Ptr', buf.Ptr, 'UPtr', tail)
            }
        }
        ; The first line of the file has no line break before it, so it is handled last.
        if (carryLen > 0)
            visit(BookTextOf(carry, 0, carryLen))
    } finally {
        f.Close()
    }
}
; Check one raw line: keep it when it parses and passes KEEP, and report true once the list holds LIMIT records.
BookPickLine(out, keys, limit, pre, keep, text) {
    text := Trim(StrReplace(text, Chr(0xFEFF)), " `t`r`n")
    ; PRE is a quick text test: a line without it cannot match, so it is not parsed.
    if (text != '' && (pre = '' || InStr(StrLower(text), pre))) {
        if ((rec := BookParse(text, keys)) is Map) {
            if keep(rec)
                out.Push(rec)
        }
    }
    return out.Length >= limit
}
; Return up to LIMIT valid records of a file of the app folder that pass KEEP, newest first; reading stops once the list is full.
BookPickRecs(rel, keys, limit, pre, keep) {
    out := []
    if (limit > 0)
        BookScanNewest(rel, BookPickLine.Bind(out, keys, limit, pre, keep))
    return out
}
; True when a history record holds the search text in its before or after text; an empty search keeps all (q is lower case).
BookKeepText(q, rec) => q = '' || InStr(StrLower(rec['before']), q) || InStr(StrLower(rec['after']), q)
; True when a history record has this time and before text.
BookKeepSame(time, before, rec) => rec['time'] == time && rec['before'] == before
; Find the newest history record with this time and before text, reading from the newest end; returns the Map, or "".
BookFindRec(time, before) {
    found := BookPickRecs('data\history.jsonl', ['time', 'before', 'after'], 1, time, BookKeepSame.Bind(time, before))
    return found.Length ? found[1] : ''
}
; Find the search text in each record, with the search in lower case, and send the list: newest first, at most 200 matches.
BookHistList(query) {
    global gBookQuery := query
    q := StrLower(query)
    ; The quick text test is only safe when the search has no characters that JSON escapes.
    needsEscape := InStr(query, '"') || InStr(query, '\') || InStr(query, "`t") || InStr(query, "`n") || InStr(query, "`r")
    pre := needsEscape ? '' : q
    items := BookPickRecs('data\history.jsonl', ['time', 'before', 'after'], 200, pre, BookKeepText.Bind(q))
    list := []
    for rec in items
        list.Push('{"time":' BookStr(rec['time']) ',"before":' BookStr(rec['before']) ',"after":' BookStr(rec['after']) '}')
    fixRecs := BookRecs(BookLines('data\fixes.jsonl'), ['time', 'correct'])
    fixes := []
    Loop fixRecs.Length {
        rec := fixRecs[fixRecs.Length - A_Index + 1]
        if (fixes.Length < 100)
            fixes.Push('{"id":' rec['n'] ',"time":' BookStr(rec['time']) ',"heard":' BookStr(BookField(rec, 'heard')) ',"wrote":' BookStr(BookField(rec, 'wrote')) ',"correct":' BookStr(rec['correct']) ',"note":' BookStr(BookField(rec, 'note')) '}')
    }
    ; "capped" is true when the list stopped at 200, so older matches may exist.
    core.PostWebMessageAsJson('{"type":"history","capped":' (items.Length >= 200 ? 'true' : 'false') ',"shown":' items.Length ',"items":[' BookJoin(list) '],"fixes":[' BookJoin(fixes) ']}')
}
; Copy the cleaned text of the dictation named by TIME|BEFORE to the clipboard.
BookHistCopy(pair) {
    rec := BookFindRec(pair[1], pair[2])
    if !(rec is Map)
        return SendToast('That dictation was not found.')
    try SetPrivateClipboard(rec['after'])
    catch
        return SendToast('Could not copy.')
    SendToast('Copied to your clipboard')
}
; Remove the newest history line with this TIME and BEFORE; the file is re-read under the lock, so lines added since are kept.
BookRemoveRec(time, before) {
    lines := BookLines('data\history.jsonl')
    index := 0
    for line in lines {
        if (InStr(line, time)) {
            if ((rec := BookParse(line, ['time', 'before', 'after'])) is Map) {
                if (rec['time'] == time && rec['before'] == before)
                    index := A_Index
            }
        }
    }
    if (index = 0)
        return false
    newest := index = lines.Length
    lines.RemoveAt(index)
    BookWriteLines('data\history.jsonl', lines)
    ; Deleting the newest dictation also makes the running app forget it, so Copy last cannot bring it back.
    if newest
        NotifyApp(3)
    return true
}
; Remove the dictation named by TIME|BEFORE: only the rewrite holds the lock, then send the list again.
BookHistDelete(pair) {
    if !(BookFindRec(pair[1], pair[2]) is Map)
        return SendToast('That dictation was not found.')
    removed := FileLock(BookRemoveRec.Bind(pair[1], pair[2]))
    if !removed
        return SendToast('That dictation was not found.')
    BookHistList(IsSet(gBookQuery) ? gBookQuery : '')
}
; Empty the history file, and the saved corrections too when FLAG is "1"; the writes take the lock themselves.
BookClearFiles(withFixes) {
    BookWriteLines('data\history.jsonl', [])
    try TallyEdit(appDir, TallyForgetNames)
    if (withFixes)
        BookWriteLines('data\fixes.jsonl', [])
    ; Tell the running app to forget its last dictation too, so Copy last cannot bring a deleted one back.
    NotifyApp(3)
}
; Empty the history, and the saved corrections when FLAG is "1", then send the list again.
BookHistClear(flag) {
    FileLock(BookClearFiles.Bind(flag = '1'))
    BookHistList(IsSet(gBookQuery) ? gBookQuery : '')
}
; Add one line to the saved corrections, re-reading that file under the lock first.
BookAddFix(line) {
    fixLines := BookLines('data\fixes.jsonl')
    fixLines.Push(line)
    BookWriteLines('data\fixes.jsonl', fixLines)
}
; Save a correction for TIME|JSON as one new line of the fixes file; the line breaks in the correction are kept, escaped.
BookFixSave(pair) {
    obj := ''
    try obj := JpParse(pair[2])
    if !(obj is Map)
        return SendToast('Could not save the fix.')
    if (BookField(obj, 'correct', 'm') = '')
        return SendToast('Type the correct text first.')
    rec := BookFindRec(pair[1], BookField(obj, 'before'))
    if !(rec is Map)
        return SendToast('That dictation was not found.')
    line := '{"time":' BookStr(FormatTime(A_Now, 'yyyy-MM-dd HH:mm:ss')) ',"heard":' BookStr(rec['before']) ',"wrote":' BookStr(rec['after']) ',"correct":' BookStr(BookField(obj, 'correct', 'm')) ',"note":' BookStr(BookField(obj, 'note', 'c')) '}'
    FileLock(BookAddFix.Bind(line))
    SendToast('Fix saved')
}
; Delete one saved correction by its line number; a broken line is never removed.
BookFixDelete(idText) {
    lines := BookLines('data\fixes.jsonl')
    id := IsInteger(idText) ? Integer(idText) : 0
    if (id < 1 || id > lines.Length || !(BookParse(lines[id], ['time', 'correct']) is Map))
        return SendToast('Could not remove that fix.')
    lines.RemoveAt(id)
    BookWriteLines('data\fixes.jsonl', lines)
}
; Read the word book into lead comments, spell words, pairs, and other lines that are kept as they are.
BookWordsParse() {
    parsed := Map('lead', [], 'spell', [], 'pairs', [], 'kept', [])
    leading := true
    for line in BookLines('words.txt') {
        text := Trim(line, " `t")
        if (text = '')
            continue
        if (SubStr(text, 1, 1) = '#') {
            parsed[leading ? 'lead' : 'kept'].Push(line)
            continue
        }
        leading := false
        ; "\#" stands for a word that really starts with #.
        if (SubStr(text, 1, 2) = '\#')
            text := SubStr(text, 2)
        pos := InStr(text, '=>')
        if !pos {
            parsed['spell'].Push(text)
            continue
        }
        from := Trim(SubStr(text, 1, pos - 1), " `t")
        to := Trim(SubStr(text, pos + 2), " `t")
        if (from = '' || to = '') {
            parsed['kept'].Push(line)
            continue
        }
        parsed['pairs'].Push(Map('from', from, 'to', to))
    }
    return parsed
}
; Send the spell words and the pairs of the word book to the page.
BookWordsList() {
    parsed := BookWordsParse()
    spell := []
    for word in parsed['spell']
        spell.Push(BookStr(word))
    pairs := []
    for pair in parsed['pairs']
        pairs.Push('{"from":' BookStr(pair['from']) ',"to":' BookStr(pair['to']) '}')
    core.PostWebMessageAsJson('{"type":"words","spell":[' BookJoin(spell) '],"pairs":[' BookJoin(pairs) ']}')
}
; A word that starts with # is written as \# so it is not read as a comment.
BookWord(word) => SubStr(word, 1, 1) = '#' ? '\' word : word
; Save the spell words and pairs from the page; lead comments and kept lines stay as they were.
BookWordsSave(payload) {
    obj := ''
    try obj := JpParse(payload)
    if !(obj is Map)
        return SendToast('Could not save.')
    old := BookWordsParse()
    out := []
    for line in old['lead']
        out.Push(line)
    for item in BookField(obj, 'spell', 'l')
        if (BookClean(item) != '')
            out.Push(BookWord(BookClean(item)))
    for item in BookField(obj, 'pairs', 'l') {
        if !(item is Map)
            continue
        from := BookField(item, 'from', 'c')
        to := BookField(item, 'to', 'c')
        if (from != '' && to != '')
            out.Push(BookWord(from) ' => ' to)
    }
    for line in old['kept']
        out.Push(line)
    BookWriteLines('words.txt', out)
    try TallyFlag(appDir, 'dict', BookField(obj, 'spell', 'l').Length + BookField(obj, 'pairs', 'l').Length)
    SendToast('Saved')
}
; Make text one clean line: no line breaks and no spaces at the ends; other values give "".
BookClean(value) => (value is String) ? Trim(StrReplace(StrReplace(value, "`r", ''), "`n", ''), " `t") : ''
; Make text keep its line breaks, with the carriage returns removed and no spaces or line ends at the ends; other values give "".
BookCleanLines(value) => (value is String) ? Trim(StrReplace(value, "`r", ''), " `t`n") : ''
; Read a field of a Map: text, clean text ("c"), text with its line breaks kept ("m") or a list ("l"); empty when it is missing.
BookField(obj, key, kind := 's') {
    if (kind = 'l')
        return (obj.Has(key) && (obj[key] is Array)) ? obj[key] : []
    if (kind = 'c')
        return BookClean(obj.Has(key) ? obj[key] : '')
    if (kind = 'm')
        return BookCleanLines(obj.Has(key) ? obj[key] : '')
    return (obj.Has(key) && (obj[key] is String)) ? obj[key] : ''
}
; Wrap text as a JSON string with its characters escaped.
BookStr(text) => '"' AiJsonEscape(text) '"'
; Join text pieces with commas.
BookJoin(pieces) {
    out := ''
    for piece in pieces {
        out .= ',' piece
    }
    return SubStr(out, 2)
}
