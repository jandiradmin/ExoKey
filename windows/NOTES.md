# ExoKey for Windows (prototype)

C# / .NET 10 WinForms, built on the Mac (`brew install dotnet`), run in the Parallels VM "Windows 11" (ARM64).

```
DOTNET_ROOT=/opt/homebrew/opt/dotnet/libexec windows/build.sh --run   # build win-arm64 → ~/Downloads/ExoKeyWin (Z:\Downloads in the VM) → restart there
windows/test/run.sh "ghbdtn vbh " en 60                                 # types US-position keys in Notepad inside the VM, prints the text
```
- `RID=win-x64` for Intel/AMD PCs. Not signed yet (SmartScreen warns).
- Test tokens: `{UNDO}` Ctrl+Alt+Z, `{CONV}` Ctrl+Alt+X, `{BS}` Backspace, `{TAB}` Tab.
- Log: `%LOCALAPPDATA%\ExoKey\ExoKey.log` (no typed text), exceptions: `%LOCALAPPDATA%\ExoKey\user.json`.

## What is ported
Layout fix EN/UK/RU (same rules and thresholds as the Mac `Engine`: mid-word, end of word, hold after a manual switch
or erase, Ctrl+Alt+Z undo + exceptions after 2 undos, Ctrl+Alt+X convert cycle, Ctrl+Alt+P pause), EXD2 dictionaries,
password fields (UI Automation, in the background), tray icon with the current layout.
Not yet: typos, AI autocomplete, clipboard history, calculator, contacts, settings window, autostart, installer.

## Learned (don't repeat)
- **Never type a fixed word as Unicode text** (KEYEVENTF_UNICODE): several characters in a row come out as the last one
  repeated in Windows 11 Notepad ("два" → "ааа") — reproduced without ExoKey. Instead: switch the layout, wait until
  the window confirms it (`GetKeyboardLayout(thread)`), then send the word's own scan codes again (`Injector.TypeKeys`).
  Unicode only as a fallback, one character at a time with a WM_NULL round trip.
- Nothing is sent from inside the keyboard hook: a sender thread does it; real keys that come meanwhile are queued
  behind (`Injector.Busy` → `Replay`), so the order stays.
- The first UI Automation call to a new window takes tens of ms: the hook waits ≤40 ms for the password-field answer.
- `prlctl exec ... cmd /c start` keeps prlctl waiting forever — start apps with `explorer.exe <path>`.
- The test clears Notepad with Ctrl+A + Delete (not Backspace: an erase + layout switch puts the next word on hold, by design).
- Shift in replayed keys: VK_LSHIFT with a VK, not a bare scan code (scan-code Shift was ignored → "маша").

- Windows 11 Notepad runs each tab in its own thread: the layout must be read from the thread of the focused window
  (GetGUIThreadInfo → hwndFocus), not of the top-level window — that one kept the old layout and nothing was fixed.
