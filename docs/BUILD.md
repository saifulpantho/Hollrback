# Building the Hollrback zip by hand

Needs: AutoHotkey v2 and Ahk2Exe (in AutoHotkey's `Compiler` folder).
Run everything in PowerShell from the project folder.

When you finish, `dist` holds only `hollrback-v2.0.zip` from the latest build. That is what people download.
`dist\Hollrback\` is only a working folder while you build, and you delete it at the end.

1. Delete the old `dist\Hollrback` folder and any older zip in `dist`, then make `dist\Hollrback\dashboard`.
2. Compile the two programs:

```powershell
$ahk = "$env:LOCALAPPDATA\Programs\AutoHotkey"
& "$ahk\Compiler\Ahk2Exe.exe" /in source\Hollrback.ahk /out dist\Hollrback\Hollrback.exe /icon source\hollrback.ico /base "$ahk\v2\AutoHotkey64.exe" | Out-Default
& "$ahk\Compiler\Ahk2Exe.exe" /in source\dashboard\dashboard.ahk /out dist\Hollrback\dashboard\HollrbackDashboard.exe /icon source\hollrback.ico /base "$ahk\v2\AutoHotkey64.exe" | Out-Default
```

3. Copy into `dist\Hollrback`:
   - `source\hollrback.ico`
   - `LICENSE`, `NOTICE.md` and `THIRD-PARTY-NOTICES.txt` from the project folder (they must travel with the app)
   - into a `defaults` folder: `source\prompt.txt`, `source\prompt-better.txt`, `source\defaults\config.ini`
     and `source\defaults\words.txt` (never your own settings or words from `source`)
4. Copy into `dist\Hollrback\dashboard`:
   - the `source\dashboard\web` folder
   - `source\lib\WebView2\64bit\WebView2Loader.dll`
   - `source\lib\LICENSE`
5. Check that `dist\Hollrback` has **no `data` folder**, no `*.key` and no `history.jsonl`.
6. Open `dist\Hollrback`, select everything inside it and zip that as `hollrback-v2.0.zip`. File Explorer makes the zip
   inside this folder, so **move it up into `dist`** before step 7. `Hollrback.exe` must sit at the top of the zip, not
   inside another folder, or **Update now** refuses it. There is no installer: the app's welcome screen does the setting up.
7. Delete the `dist\Hollrback` folder, so only the zip is left.

The version number is in `source\version.ahk`; the two programs take it from there.

For a new release, change the version in all three places in `source\version.ahk` (the two `SetFileVersion` and
`SetProductVersion` lines and `AppVersionText`), use the same number in the zip name, and tag the GitHub release
the same way (for example `v2.1`). "Check for updates" compares that tag with the version in the app.

Attach the zip to the release under the name `hollrback-v2.1.zip` (the pattern `hollrback-v<number>.zip`). **Update now** looks for
that name and refuses the download unless its size and SHA-256 fingerprint match what GitHub reports. Without such a file, the
notice offers only **What's new**. To put the fingerprint in the release notes:

```powershell
Get-FileHash dist\hollrback-v2.0.zip -Algorithm SHA256
```
