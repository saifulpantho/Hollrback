# Hollrback

Dictate and get clean text, on Windows. Add your language in Settings; how well it works depends on the AI you choose. Author: Saiful Pantho
(Project folder: HollrBack.)

## Why Hollrback exists

You want fast, clean dictation on Windows without paying a subscription, or handing a chunk of your RAM to an app that spends most of its day waiting.

### Why RAM matters so much

If you run AI models on your own computer, you know the feeling. A local model has to fit itself into memory, so every MB another app takes is one your model can't use. When memory runs out, parts of the model get pushed onto slower memory or the disk, and answers slow to a crawl, if the model loads at all.

On a 16 GB machine, an always-on app that stays loaded is a real cost. That's room for more of the model on the fast side, or a longer conversation it can keep in mind. Add a browser, an editor and a chat app, and those "small" background apps start deciding which model you can run.

Hollrback stays out of the way. It waits at about 23 MB with the dashboard closed, and its dashboard only exists while it's open. Close it, and that memory goes straight back to your model.


**What else you get:**
- **No account, no sign-up.** Unzip it and talk.
- **Your choice of AI.** Any provider with an API key, including free allowances, or Windows voice typing with no key at all.
- **Your keys stay safe.** They're stored in Windows Credential Manager, not in a text file.
- **Your words stay yours.** Audio goes only to the service you pick, and you can turn history off.
- **Light by design.** The dashboard runs only while it's open and closes completely, leaving nothing behind in memory.
- **Make it yours.** Your own spellings, word swaps and writing styles per app.

How the figure was measured: the working set of `Hollrback.exe` from the release zip (2.0), run from a temporary folder on one Windows 10 PC, 1 January 2027, dashboard never opened: 22.9 MB after about 95 seconds (private memory 9.8 MB). It is the only Hollrback process; the WebView2 processes that appeared belonged to another app. Check yours: open Task Manager and look for Hollrback.

## Install, update, remove

**For people who just want to use it:** unzip the downloaded zip (right-click, Extract All), open the new folder (it has the same name as the zip) and double-click `Hollrback.exe`.

Windows will probably show "Windows protected your PC", because the app is not code-signed. Click **More info**, then **Run anyway**. It may ask once more for the safe copy.

The first screen asks three things:

- **Start when I turn on the computer** (off until you switch it on)
- **Put icons on the desktop and Start menu**
- **Keep Hollrback safe** - copies the app to `%LOCALAPPDATA%\Programs\Hollrback` (your account only, no administrator prompt), so clearing Downloads does not break it. Press **Browse** to pick another place; a `Hollrback` folder is made inside your choice. Folders that need an administrator are refused. Updates and the startup entry follow your choice, and removing deletes only the files Hollrback put there. Untick it to keep running from the folder you unzipped.

**Next** starts a short walkthrough: how Hollrback should hear you (Windows voice typing or an online AI service), which service and key, how to tidy your words (a model on this PC, an online service, or no cleanup), and a practice box. Everything can be changed later in the dashboard. Closing the walkthrough early leaves the app running.

**Updating:** once a week Hollrback asks GitHub whether there is a newer version (switch: Settings > General > About > **Check every week**). If there is one, a small notice appears once for that version. **Update now** downloads it, checks it against GitHub's fingerprint, installs it over the running copy and starts it; your settings stay. **What's new** opens the release page. **Check for updates** looks at once, and when there is a newer version it shows **Update now** on the same card. To update by hand with **Keep Hollrback safe** on, unzip the new version and open it, then press Finish on the first screen; the running app and an open dashboard are closed for you. With it off, choose Exit from the menu and close the dashboard first, then open the new version; desktop and Start menu icons you already have still open the old folder.

**Removing:** open the dashboard > Settings > Remove Hollrback. Your settings, words, history and saved keys are kept unless you switch on **Also delete my data**.

The `dist` folder holds only `hollrback-v2.0.zip`. The app in it does not need AutoHotkey or Python. The dashboard needs Microsoft's WebView2 runtime, which most up-to-date Windows PCs already have. To build it again by hand, follow `docs\BUILD.md`.

Your settings, spellings and prompts are kept in `%APPDATA%\Hollrback`; history, saved fixes, recordings and the Home totals are kept in `%LOCALAPPDATA%\Hollrback` (this PC only). Both are apart from the program, so updating keeps them. An older version's files are copied there on the first run; nothing is deleted.

## Use
- Cloud mode: hold your talk key (Right Ctrl to begin with), talk, let go. Or choose "Tap once": tap to start, tap to stop. It warns you half a minute before it stops itself at 5 minutes.
- Talk key: Right Ctrl, Right Alt, F8, F9, Pause, Scroll Lock, Caps Lock or the Menu key (Settings > General > Dictation). Pause works with Tap once only. With Windows voice typing, any press of the talk key starts typing.
- Pressing another key while you hold the talk key cancels, so keyboard shortcuts are never sent as speech.
- Esc cancels, both while it listens and while it writes.
- You can click elsewhere while it listens; the text goes back to the window you started in. If that window or its title changed, or there is nowhere to type, the text stays on the clipboard and a bubble tells you. In Chrome, Edge and apps built like them, with no text box picked, the paste is still tried; only if no text box then shows your words do they stay on the clipboard with the same bubble.
- Floating button: click to start or stop, drag to move, right-click for the menu.
- Lost the button? Click the tray icon once: the button comes to the front with two rings around it, even if it was hidden or off the screen.
- Menu (right-click the button or the tray icon): start dictation, copy last dictation, try again, Listen with, Tidy with, Writing style (your starred styles), Private mode, open dashboard, start with Windows, exit.
- Windows mode: hold your talk key (or click the button to start, click again to stop) and talk. Windows shows its voice typing bar; when you let go, it keeps listening for 1 second so your last words are not lost, then your words are tidied and pasted back into your window. If you click to another window while talking, the dictation ends there: the words so far are tidied, then pasted back or left on your clipboard. If tidying fails, your words are pasted as they are and a message says why. Esc cancels. If you press Win+H yourself, Windows types straight into the app and nothing is tidied.

## Dashboard
Open it from the menu or by double-clicking the tray icon. In the tray menu, the arrow keys move and Enter chooses. Closing the window ends it.

- **Home:** your voice rank, holler of the week, weekly words, time saved (with how it is counted and what you could do with it), streak, a nine-item bookshelf, 100 secret badges (only earned ones and the count are shown) and when and where you holler most. Counted only while history is on, apart from the badges for your own styles, exporting, My words and quick switching. The totals are numbers only, kept in `data\tally.json`; clearing history forgets the program names but keeps your numbers and badges.
- **Look:** dark unless you press **Light**; hand-drawn marker drawings; Segoe UI Variable text (plain Segoe UI on Windows 10).
- **History:** search, copy, fix a wrong word, delete. It lists the newest 200; search to find older ones. **Delete all** keeps your saved corrections unless you tick the box.
- **My words:** your spellings and word swaps.
- **Writing styles:** 16 ready styles in tabs (Everyday, Work, Writing, Study, AI and code), plus Favorites and Mine. Search them, star the ones you like and add your own categories; open one of yours to rename or remove it (its styles move to Mine). Move a saved style with "Show it under" in Edit a style. Drag a card to reorder it (or press Alt and an arrow key), and drag one of your own onto a tab to move it there. **Export my styles** and **Import styles** (at the top of Styles) keep your own styles in a file, never keys or history; import never replaces a style you have. **Compare with**, under Try it, shows two styles side by side and asks the AI twice. Below: **Try it**, and three parts that open when clicked: **Style builder** (make your own and choose where it shows), **Edit a style** (change, reset or delete, restore an older version) and **Styles per app** (choose from the open apps, or type a name such as `chrome`).
- **Settings > General:** how it listens, the talk key, sounds, the floating button, history, about (with Check for updates) and Remove Hollrback.
- **Settings > AI and keys:** which service listens and which one tidies, a backup service, keys, and adding a service. Only services that can listen are offered for listening. A saved key shows its last four characters, with Show (it hides again after 30 seconds), Replace and Remove. Keys in use are listed first. The page shows only services you have added; Remove takes away a service and its key. Click a name to change it. With no service added, Windows voice typing still pastes your words as you said them. The backup service has its own model box, and it can be the same service with a different model. To use a model on your own PC, pick "Local model on this PC" under Add a service; if one is already running, the page offers to add it. Removing the Google key also stops Google listening.

## Limits
- Languages are chosen in Settings. How well they work depends on the AI you choose.
- Only one copy of Hollrback runs at a time.
- A company proxy set in Windows is used; a proxy set up by a script (PAC file) is not.
- The tray menu is drawn by Hollrback, so screen readers do not read it. The dashboard is an ordinary web page.

## Button colours
White: ready. Orange with moving bars: listening. Three lines: writing. Teal tick: done. Red shake: something went wrong.

## Message bubbles
The main ones are "Add your AI key to start talking" (with Add key), "On your clipboard. Press Ctrl+V", "Didn't catch that" and "That key didn't work" (with Fix it). When speech could not be turned into text, the bubble has a Try again button. Short notes also say when a service can't listen, when no words arrived, or why text was pasted without tidying.
`Bubbles=problems` (default) shows them only when something went wrong, `all` shows every one, `off` shows none.

## When something goes wrong
- A bubble says what went wrong; the technical details are in `%APPDATA%\Hollrback\data\errors.log`.
- If speech could not be turned into text, your recording is kept for 10 minutes, or until you exit: menu, "Try again (last recording)". The text goes to the clipboard. A cancelled or silent recording is deleted at once.
- "That key didn't work": press Fix it, then press Test on the AI and keys tab.

## Speed
The connection to your services opens while you talk. Recordings longer than about two seconds go to an online service as FLAC, about half the size; if a service refuses FLAC, the same recording is sent again as WAV. A model on your own PC always gets WAV.

## Privacy
- In cloud mode your voice goes to the listening service you choose (Google unless you change it). On a free tier the provider may use it and people may read it. Do not dictate anything private.
- Text the tool copies is marked to stay out of Windows clipboard history and cloud sync.
- GitHub is contacted once a week to look for a newer version (you can switch this off) and when you press **Check for updates**. Nothing is downloaded until you press **Update now**.
- Saved corrections are sent to the tidying AI with each tidy (the newest 20, at most 4,000 characters).
- Your files are in the roaming part of your Windows account, so on a work or school account they may be copied between PCs.
- History is on in a new install and stays on this PC. Turn it off any time (Private mode in the tray menu, or Settings); while off no dictation is saved or counted (the badges for your own styles, exporting, My words and quick switching can still be earned). When on, it is deleted after the number of days you choose.
- Keys are stored in Windows Credential Manager. If you run from `source` and keep `data\*.key` files, those are plain text: do not share that folder.

## Change things by hand
Your files are in `%APPDATA%\Hollrback` (paste that into File Explorer's address bar); when you run from source they are in `source`.

- Settings: the dashboard, or `config.ini`. Button size: `ButtonSize=small`, `medium` or `large`.
- Services: the AI and keys tab, or the [google], [speech], [cloud] and [svc_name] sections in `config.ini`. `CanListen=1` marks a service that can turn speech into text.
- Writing styles: `prompt.txt` (Clean), `prompt-better.txt` (Better AI prompt) and the `presets` folder. The built-in list is in `source\presets.ahk`; your categories, stars and style names are in `config.ini` under [Categories], [Favorites], [Presets], [PresetCategory] and [StyleOrder]; the languages are Language, OtherLanguages and Writing under [General]. Spellings: `words.txt`.

## Folder layout
- `source\Hollrback.ahk` - the app. Run this when working on the code
- `source\session.ahk` - the talk key, recording, pasting back into your window
- `source\update.ahk` - the weekly check, the notice and Update now
- `source\ring.ahk` - the rings that show where the button is
- `source\textbox.ahk` - checks there is somewhere to type
- `source\winmode.ahk` - the box that catches Windows voice typing
- `source\button.ahk`, `buttonart.ahk`, `buttondraw.ahk`, `buttonmorph.ahk` - the floating button (the last one holds its pictures and how each turns into the next)
- `source\bubble.ahk` - the message bubbles
- `source\traymenu.ahk`, `trayrows.ahk`, `trayglue.ahk` - tray menu and icon
- `source\draw.ahk`, `drawshapes.ahk` - shared drawing helpers
- `source\tally.ahk` - the Home page totals and the rules for the 100 badges (same order as the badge list in `dashboard\web\art.js`)
- `source\dashboard\web\marker.css`, `roomy.css` (spacing and heading sizes, loaded last), `look.js`, `art.js`, `source\trayart.ahk` - the marker look: colours and outlines, the drawings, and the tray copies of the drawings
- `source\voice.ahk`, `voice_openai.ahk` - recording and speech to text
- `source\ai.ahk`, `tidy.ahk` - talks to the tidying AI and cleans up its answer
- `source\net.ahk` - keeps the connection to a service open between requests
- `source\flac.ahk` - shrinks a recording with Windows' own FLAC encoder before it is sent online
- `source\clipboard.ahk` - copying that stays out of clipboard history
- `source\version.ahk` - the version number and author written into the programs
- `source\keys.ahk`, `ini.ahk`, `presets.ahk` - keys, settings files, writing styles
- `source\dashboard\` - the dashboard: `.ahk` files do the work, `web\` is the page
- `source\lib\` - the WebView2 library
- `source\data\` - appears once you run from source and holds your keys, history and logs. Never share or ship it
- `source\welcome.ahk`, `setup.ahk` - the first screen, the safe copy, shortcuts and removing
- `source\dashboard\setup.ahk`, `source\dashboard\web\setup.*` - the setup walkthrough (screens 2 to 7)
- `source\defaults\` - the clean default settings that ship in the zip
- `tools\` - logo maker
- `docs\` - build steps
- `LICENSE`, `NOTICE.md`, `THIRD-PARTY-NOTICES.txt` - GPL-3.0, the author credit and other people's licences

## Work on the code
Needs AutoHotkey v2. Double-click `source\Hollrback.ahk`; its "Open dashboard" runs the dashboard from source. After editing, exit from the menu and start it again.

The logo comes from `tools\make-icon.ps1`: edit it, then run this from the project folder:

```powershell
powershell -ExecutionPolicy Bypass -File tools\make-icon.ps1
```

## Test after a change
1. Start `source\Hollrback.ahk`. An H icon appears in the tray and a white button on screen.
2. Right-click the tray icon. The menu opens; press Esc and it closes.
3. Hold your talk key, say a sentence, let go. The button animates and the text appears.
4. Start again, stay silent, let go. "Didn't catch that" appears.
5. Click into another window while it listens, then let go. The text still lands in the first window.
6. Drag the button, exit, start again. It is where you left it.
7. Press **Light** in the dashboard and open the menu; it turns light too.
8. Open the dashboard from the menu and click through every page.
9. Click the tray icon once: two rings spread from the button.

## How Hollrback writes back

Under Settings, General, pick which AI tidies your words (a local model on this PC or a cloud service) and its model.
