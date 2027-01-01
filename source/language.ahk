; Built by Saiful Pantho
; The dictation language: what is sent to the AI when listening and when tidying.

; True when a language name is safe to save and to put into an instruction.
LanguageNameOk(name) {
    return RegExMatch(name, "^\p{L}[\p{L}\p{M} ()'\-]{0,39}$") > 0
}

; The saved choice: the main language, any others, and how mixed speech is written.
LanguageChoice(general) {
    main := Trim(GetIniValue(general, "language", ""), " `t")
    if !LanguageNameOk(main)
        main := "English (American)"
    others := []
    for name in StrSplit(GetIniValue(general, "otherlanguages", ""), ",", " `t")
        if (LanguageNameOk(name) && name != main && others.Length < 6)
            others.Push(name)
    writing := StrLower(Trim(GetIniValue(general, "writing", "own"), " `t"))
    if (writing != "latin" && writing != "translate")
        writing := "own"
    return {main: main, others: others, writing: writing}
}

; The saved choice, read from the user's folder.
LanguageRead(userDir) {
    sections := ReadIni(userDir "\config.ini")
    return LanguageChoice(sections.Has("general") ? sections["general"] : Map())
}

; True for any kind of English.
LanguageIsEnglish(name) {
    return InStr(name, "English") = 1
}

; True when only one kind of English is chosen, which is how Hollrback started out.
LanguageOnlyEnglish(choice) {
    return choice.others.Length = 0 && LanguageIsEnglish(choice.main)
}

; The other languages as a list in words.
LanguageOthers(choice) {
    text := ""
    for name in choice.others
        text .= (text = "" ? "" : ", ") name
    return text
}

; The two-letter code of the one chosen language, or "" when there are several or it has no code.
LanguageCode(userDir) {
    static codes := "Afrikaans=af,Albanian=sq,Amharic=am,Arabic=ar,Bengali=bn,Bulgarian=bg,Catalan=ca,Chinese=zh,Croatian=hr,Czech=cs,Danish=da,Dutch=nl,Estonian=et,Filipino=tl,Finnish=fi,French=fr,German=de,Greek=el,Gujarati=gu,Hebrew=he,Hindi=hi,Hungarian=hu,Icelandic=is,Indonesian=id,Irish=ga,Italian=it,Japanese=ja,Kannada=kn,Korean=ko,Latvian=lv,Lithuanian=lt,Malay=ms,Marathi=mr,Nepali=ne,Norwegian=no,Persian=fa,Polish=pl,Portuguese=pt,Punjabi=pa,Romanian=ro,Russian=ru,Serbian=sr,Slovak=sk,Slovenian=sl,Spanish=es,Swahili=sw,Swedish=sv,Tamil=ta,Telugu=te,Thai=th,Turkish=tr,Ukrainian=uk,Urdu=ur,Vietnamese=vi,Welsh=cy"
    choice := LanguageRead(userDir)
    if (choice.others.Length)
        return ""
    if LanguageIsEnglish(choice.main)
        return "en"
    return RegExMatch(codes, "(?:^|,)\Q" choice.main "\E=([a-z]{2})", &found) ? found[1] : ""
}

; What the listening AI is told: which languages to expect, and to write what it hears.
LanguageListenInstruction(userDir) {
    choice := LanguageRead(userDir)
    end := " Output only the words spoken. If there is no speech, output nothing."
    if LanguageOnlyEnglish(choice)
        return "Transcribe this English audio." end
    text := "Transcribe this audio. The speaker talks in " choice.main
    if (choice.others.Length)
        text .= ", and may also speak " LanguageOthers(choice) ", sometimes mixing languages in one sentence"
    return text ". Write the words in the language they were spoken, each in its own script. Do not translate." end
}

; What the tidying AI is told after the style's own text; "" keeps today's plain English behaviour.
LanguageRule(userDir, style) {
    choice := LanguageRead(userDir)
    if (LanguageOnlyEnglish(choice) && choice.main = "English (American)")
        return ""
    spelling := RegExMatch(choice.main, "^English \((.+)\)$", &kind) ? " Use " kind[1] " English spelling for English words." : ""
    if LanguageOnlyEnglish(choice)
        return "`n`nLanguage rule:" spelling
    text := "`n`nLanguage rule, which replaces anything above that says the text is English: the speaker's main language is " choice.main "."
    if (choice.others.Length)
        text .= " They also speak " LanguageOthers(choice) " and may mix the languages in one sentence."
    ; A request written for an AI is wanted in English, whatever was spoken.
    if (style = "prompt")
        return text " Write the reply in English, translating whatever was said in another language."
    if (choice.writing = "translate")
        return text " Write the whole reply in " choice.main " only, translating whatever was said in another language." spelling
    if (choice.writing = "latin")
        return text " Write everything in English (Latin) letters, spelling the words of other languages the way they were said. Do not translate." spelling
    return text " Write each language in its own script, and keep English words in English. Do not translate." spelling
}

; True when the reply is meant to use other words than the ones heard.
LanguageRewrites(userDir, style) {
    choice := LanguageRead(userDir)
    return !LanguageOnlyEnglish(choice) && (style = "prompt" || choice.writing != "own")
}
