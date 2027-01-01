# Hollrback

Click the button or hold your talk key, speak, and clean text appears where you're typing.

Free and open source (GPL-3.0). Made by Saiful Pantho.

## Why Hollrback

- Tiny: a 1.3 MB download,  ∼20 MB of memory while waiting (dashboard closed).
- Free and open source. No account, no subscription.
- Your choice: your own AI key, a local AI model, or Windows voice typing with no key.
- Keeps your recording for Try again if speech fails.
- History, writing styles and your own words in one dashboard.

## Good to know

- Windows only.
- If you connect a paid AI service, it may charge you.
- Add your language in Settings. How well it works depends on the AI you choose.

## Install

1. Open the releases page: https://github.com/Saifulpantho/Hollrback/releases
2. Download the latest zip (the file whose name starts with hollrback). Do not choose "Source code".
3. Right-click the zip, choose Extract All, and open the new folder (it has the same name as the zip).
4. Double-click Hollrback.exe. Windows may say "Windows protected your PC", because the app is not code-signed: click More info, then Run anyway.

## Three ways to dictate

The short walkthrough on first run offers Windows voice typing or an online AI service. A model on your own PC is added in Settings, under AI and keys.

- **Windows voice typing:** uses the voice typing built into Windows. No AI key is needed. Unless you set up a tidying AI, your words are pasted as you say them.
- **An online AI service:** add a key from a provider you choose. Your voice goes to that service.
- **A model on your own PC:** for example LM Studio. Your voice stays on your PC when it does the listening. If an online AI tidies your words, the text is sent to that service.

## Privacy

Your voice goes only to the listening service you choose. A model on your own PC keeps it on your PC. Windows voice typing is handled by Windows itself. Settings and history are saved in your Windows account on this PC, and your AI keys are kept in Windows Credential Manager, not in a file.

## More

The full guide, with the folders, settings and how to build the app, is in [docs\GUIDE.md](docs/GUIDE.md).

## Licence and credit

Hollrback is free software under the GNU General Public License, version 3 (see LICENSE). Under section 7(b) of that licence, every copy and changed version must keep the notice "Made by Saiful Pantho, https://github.com/Saifulpantho" visible, in NOTICE.md and in the app's About screen. Other people's parts are listed in THIRD-PARTY-NOTICES.txt.
