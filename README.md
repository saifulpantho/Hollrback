# Hollrback

Click the button or hold your talk key, speak, and clean text appears where you're typing.

Dictate in English and get clean text, on Windows. Free, open source (GPL-3.0). Made by Saiful Pantho.

## What it does

- Hold your talk key, speak, and let go. Your words are cleaned up and typed into the window you were using.
- Works in any Windows app. No account or sign-up.
- Bring your own AI key (some services have free allowances), or use Windows voice typing with no key at all.
- Light on memory: it uses about 23 MB while it waits (dashboard closed).

## Why Hollrback

- Tiny: a 1.3 MB download, 23 MB of memory while waiting (dashboard closed).
- Free and open source. No account, no subscription.
- Your choice: your own AI key, a local AI model, or Windows voice typing with no key.
- Keeps your recording for Try again if speech fails.
- History, writing styles and your own words in one dashboard.

## Good to know

- Windows only.
- If you connect a paid AI service, it may charge you.

## Download and run

1. Open the Releases page of this repository and download `hollrback-v2.0.zip`.
2. Right-click the zip file and choose **Extract All**.
3. Open the `Hollrback` folder and double-click **Hollrback.exe**.
4. Windows may say "Windows protected your PC", because the app is not code-signed. Click **More info**, then **Run anyway**.
5. The first screen asks a few questions: start with Windows, desktop icons, and where to keep the app. The short walkthrough then asks how you want to dictate and which key to use. You can change everything later in the dashboard.

## Which folder is what

| Folder or file | What it is |
|---|---|
| `Hollrback.exe` | The app. It sits in the tray and shows a small button on screen. |
| `dashboard\` | The settings window. Open it from the tray menu. |
| `defaults\` | Clean default settings and writing styles that ship with the app. |

## Where your things are

- Settings, spellings and writing styles: `%APPDATA%\Hollrback` (paste this into File Explorer's address bar).
- History, recordings and totals: `%LOCALAPPDATA%\Hollrback` (this PC only).
- Your AI keys: Windows Credential Manager, not a text file.

Do not share these folders. They can hold your words.

## For developers

- The code is in `source\`. Run `source\Hollrback.ahk` with AutoHotkey v2.
- To build the zip by hand, follow `docs\BUILD.md`.
- `docs\GUIDE.md` has the full guide: every feature, the settings, the folder layout and how to test a change.

## Licence and credit

Free software under the GNU General Public License, version 3 (see `LICENSE`). Under section 7(b) of that licence, every copy and changed version must keep the notice "Made by Saiful Pantho, https://github.com/Saifulpantho" visible, in `NOTICE.md` and in the app's About screen. Other people's parts are listed in `THIRD-PARTY-NOTICES.txt`.