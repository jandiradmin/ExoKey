# ExoKey — notes for Claude Code

ExoKey is a macOS menu-bar app (macOS 13+, Apple Silicon): it fixes text typed in the wrong keyboard layout (EN/UK/RU),
corrects typos, and shows local-LLM ghost-text autocomplete (Cotypist-style). Open source, MIT:
github.com/jandiradmin/ExoKey. Site: https://exokey.top (served from `docs/`).

## Working with Yan (the owner)
- Answer in **Russian**, short, numbered steps. No long explanations.
- Shell commands in plain unindented code blocks (no indentation inside lists — it gets copied).
- **Ask when in doubt** instead of guessing. Don't guess about results: check logs/tests.
- **Never hardcode specific words** to fix a case — find the general rule.
- **Do not release** (`scripts/release.sh`, GitHub releases, version bumps) without explicit approval.
  Current release: v1.0.0 (2026-12-24, the first notarized one); older releases deleted (tags kept). Release = `scripts/release.sh <ver>`: pushes
  origin (git.exokey.top) and `github`, GitHub release marked latest (GitHub = main download place), deletes older
  releases, backup release on git.exokey.top if `~/.config/exokey-gitea-token` exists. Before it: notes
  `docs/release-notes/<ver>.md` (EN/UK/RU), the site's version is updated by `release.sh` itself (`tools/site/release.json`). After it: Homebrew cask (both taps).
- No Russian services/products anywhere (code, site, docs, keywords).
- Yan tests by typing; Claude writes all the code. After a change: build, install, tell him what to test.

## One session per project
- Only one Claude Code session works on ExoKey at a time (other projects — ExoCommander, ExoCalc — have their own).
  Two sessions editing the same repo collide. Commit at the end of each piece of work, so the next session starts clean.
- If a debugging session goes in circles 2–3 times: write what was learned here, then start a fresh session.

## Build & run
```
scripts/build_app.sh --install     # swift build (release, arm64) → build/ExoKey.app → signs → mv to /Applications → opens
```
- Built with Command Line Tools (no Xcode project). SwiftPM: `Package.swift`, sources in `Sources/ExoKey/`.
- **Releases** (from 1.0.0): Developer ID (team RU5B5M38AJ) + Apple's notary, done by `release.sh`; keychain profile `exokey`, key file in `private/` (not in git).
- **On Yan's Mac build with `SIGN_IDENTITY="Developer ID Application" scripts/build_app.sh --install`** (since 1.0.0): another signature loses the permissions.
- macOS 27.3 split the Accessibility page: ExoKey is under "System & App Protection Override". `Permissions.swift` reads the names from System Settings
  and removes the old records (tccutil) after a change of signature.
- Without it local builds are signed with the self-signed identity **"ExoKey Dev"** (keeps macOS permissions between builds), hardened runtime,
  `Resources/ExoKey.entitlements` (addressbook). Build number = git commit count; `VERSION_OVERRIDE=0.0.9` to test the updater.
- Dictionaries `data/dict/*.exd` are not in git: `scripts/fetch_dicts.sh` / `tools/build_dicts.py`.
- Only one instance runs (single-instance guard). Restart: `pkill -x ExoKey; open /Applications/ExoKey.app`.

## Logs & debugging
- Log: `~/Library/Logs/ExoKey.log` (no typed text). Useful greps: `mid fix`, `final fix`, `layout ->`, `mixed scripts`,
  `word continues`, `spell:`, `ai: shown|answer|skip`, `convert:`.
- Context dump: `~/Library/Logs/ExoKey-context-<bundle>.txt`, triggered by the distributed notification `app.exokey.dumpContext`.
  Also `app.exokey.checkUpdates`, `app.exokey.installUpdate`.
- Electron apps (Claude desktop, Codex, Slack…) report the caret/AX text 1–2 chars off — never trust `textBeforeCaret`
  without verifying it ends with what was just typed.

- Chromium browsers give no caret box on web pages (Gmail: `ai: skip no-caret`) unless **Text metrics** is on in `chrome://accessibility`
  (per page "Inline text: true"); it was off again after a Vivaldi restart (2026-12-10). `CaretEstimate` + `CaretLocator.estimatedCaret`
  work the caret out from text node frames (log: `ai: shown … at estimate`). Accuracy test: `tools/test/caret/run.sh`.
  Not covered: several-line paragraphs with no longer one-line text seen in the field, plain `<textarea>`/`<input>` (no text nodes expected).

- **ExoKey "does nothing" (no full stops, suggestions, layout fixes) and the log has no key lines:** secure input is stuck on
  (2026-12-23). `IsSecureEventInputEnabled()` is true; `kCGSSessionSecureInputPID` only names the app in front, not the culprit.
  Locking the screen and logging in again did not clear it; **restarting Vivaldi did** (it had
  kept it on after a password field). `AppDelegate.checkSecureInput` warns (log: `secure input: stuck on`).

## Architecture (Sources/ExoKey)
- `KeyTap` — CGEventTap (HID level). Synthetic events are tagged (`Injector.tag`) and ignored by the tap.
- `Engine` — the core: word state (`keys` = physical keystrokes), mid-word and end-of-word layout decisions, undo,
  hold logic (`holdUntilSpace`, `disabled`, `continuation`, `startedAfterErase`, mixed-script restore), calculator trigger,
  hotkeys (⌃⌥Z undo, ⌃⌥X convert, ⌃⌥C spell, ⌃⌥R case, ⌃⌥P pause, ⌃⌥E on/off in the frontmost app, ⌃⌥T translation line now), learning (`learnUnknown`).
- `Layouts` (LayoutManager) — TIS input sources; `select()` marks expected switches; external switches go to `Engine` via `onChange`.
- `KeyLayout` — UCKeyTranslate key→char per layout.
- `WordDictionary` — EXD2 binary dictionaries (mmap, prefix frequencies, `topK`). `SpellIndex` + `SpellFix` — typo hints (plaque, Tab/Esc), revisit-word check.
- `SpellChoice` — typos by meaning: `SpellIndex.candidates` (up to 8, keyboard distance) → the model picks a number (`AIModel.choose`, ~0.1 s) →
  keep / offer (Tab) / replace. `spellMode` 2 (replace) is the default for new installs; without the model (`aiEnabled` is off until the user
  downloads it), in `aiExcludedApps` and for a capital inside a sentence it only offers. Backspace right after = the typed word returns and is
  left alone (`keep:` counter). Test on 101 sentences with the running app: `tools/test/typo/run.sh`.
- Learning: a new word joins the dictionary after `repeatCount` (3) uses, typos too (`seen:` counters; a corrected use doesn't count).
  Habits (`uw:`, `ub:`, `p:`) count only known words (`SpellFix.isKnown`): typos used to come back as suggestions.
- `Predictor` — AI ghost text: `readContext`, prompt, stream from `AIModel`, filters (`extract`, `knownWordsOnly`, `repeatsTyped`…), `fallback()`.
  Current behaviour = the early "model leads" logic (Yan rejected dictionary-led suggestions and partial-word ghosts).
- `Subtitle` — translation line under the text after a 1 s pause: ru/uk → en, en → corrected en + meaning in the user's
  Cyrillic language (ChatML prompt via `AIModel.chat`, 2nd server slot). Tab (no ghost on screen) or a click replaces the paragraph;
  the paragraph is re-read before erasing. iTerm2 reports empty cells as NUL — replaced with spaces in `readContext`.
- `Translate` — window for the selected text (icon after a mouse selection, ⌥D, menu): original, translation, translated back;
  Apple Translation (macOS 15+) or Google (unofficial endpoint, off by default; it answers 429 from time to time, then Apple translates and Google rests 5 min); ⌘↩ replaces the selection (`Selection.paste`).
  Scripted check: distributed notification `app.exokey.translate` (object = text).
- `Snippets` + `SnippetForm` — ready texts: ";name" + space (same keys in any layout) → the text; fields `{name}`, `{name:default}` asked in a small window,
  `{date}`, `{date+7}`, `{time}`; texts with line breaks or over 200 characters are pasted. Short forms with Tab are `Abbreviations` (shared with iOS).
  Test: `xcrun swiftc -o /tmp/sn tools/test/snippets/main.swift Sources/ExoKey/Snippets.swift && /tmp/sn`. Window without inserting: `app.exokey.snippetForm` (object = text).
- `SettingsView` — pages in a list on the left (`SettingsPage`); `app.exokey.settingsPage` (object = page) opens one behind the other windows.
- `AIModel` — llama.cpp `llama-server` (b11840) on port 8737, streaming `/completion` with `n_probs`; watchdog restart.
  Models in `~/Library/Application Support/ExoKey/`: `model-fast.gguf` (Qwen3-4B-Instruct-2507 Q4_K_M, default), `model-base.gguf` (experimental).
- `WindowContext` — conversation text around the field (AX tree, pruned; per-pid cache), `ScreenText` — OCR fallback (ScreenCaptureKit + Vision).
- `UserStore` — SQLite: words, exceptions, rules, candidates, phrases, banned, n-gram counts (`NSRecursiveLock`!).
  The data folder was deleted three times by AppCleaner's SmartDelete (deleting a second ExoKey.app takes the data along). SQLite can read
  nothing from a deleted file on macOS (error 6922), so `checkFile` rewrites the database from memory; daily copies (7) are in
  `~/Library/Application Support/top.exo.dictionary-copies`, `restoreIfLost` brings the newest back. Test: `tools/test/store/main.swift` (command inside).
- `SmartCalc` — inline calculator on the ExoCalc engine (SwiftPM dependency `ExoCalcCore` from github.com/jandiradmin/ExoCalc, branch main;
  `swift package update ExoCalc` pulls engine changes): finds the longest expression at the end of the line before "="
  ("купим 1 btc in usd ="), rates (open.er-api, NBU, CoinGecko) cached in App Support `rates.json`, refreshed on "=" when >4 h.
  Test: `tools/test/calc/run.sh` (`EXOCALC=~/exocalc` for a local checkout).
- `Calculator` (AX line read), `ContactPicker` (@Name), `Selection` (selection read / convert / case),
  `LayoutBadge`, `CaretLocator`, `FieldGuard` (password fields), `Updater` (GitHub releases, SHA-256, replace + relaunch),
  `Settings`/`SettingsView`/`L10n` (UI strings RU/UK/EN — add every new string in all three).

## Tests / tools
- `tools/.venv/bin/python tools/record_clips.py [ids|hero|all] [langs]` — records the clips of all features (`docs/media/clips/`, cards on the landing page, English GIFs in README)
  and the main demo from `docs/demo/index.html` (about a minute for everything). Scenes, texts and their order: `docs/demo/texts.js`; the landing page takes the card texts from there.
- `tools/test/typing_sim.py` — typing simulation of autocomplete (`--no-model`, `--lora`, `--lang`, `--dict`…). Don't `pkill` the app's server in sims.
- `tools/test/spellcheck/main.swift` — standalone SpellIndex check:
  `xcrun swiftc -O -o /tmp/sc tools/test/spellcheck/main.swift Sources/ExoKey/SpellIndex.swift Sources/ExoKey/WordDictionary.swift Sources/ExoKey/Log.swift && /tmp/sc data/dict`
- `tools/.venv/bin/python tools/icon/exo_icons.py OUT` — icons of all Exo apps (iPhone and Mac): the white frame repeats the shape of the tile, dark edge 3.5 %.
  Copies for the other apps: `design/icon-2027/` in each project (2026-12-27). `tools/icon/make_icon.swift` draws the old amber icon. The site has the new one since 2026-12-28: `tools/icon/site_icons.py` (favicons and the logo in all headers), then `build.mjs`.
- `tools/dict_rules/{ru,uk,en}.{ban,keep}` — short-word dictionary cleanup; `tools/dump_short.py`.
- LoRA fine-tuning (MLX) was tried and made suggestions worse; removed 2026-12-04 (see git history).

## Site (docs/)
- **Generated pages** (never edit them in `docs/`): landing `/`, `/en/`, `/ru/`; converter `/konverter-rozkladky/`, `/en/wrong-keyboard-layout/`, `/ru/konverter-raskladki/`;
  comparison `/porivniannia/`, `/en/compare/`, `/ru/sravnenie/`; `/privacy/`, `/en/privacy/`, `/ru/privacy/`. Sources in `tools/site/`: `home.html` + `home.data.js`, `page.html` +
  `{converter,compare,trust}.data.js`, version and SHA-256 in `release.json`. Then `node tools/site/build.mjs` (also the sitemap); social pictures: `tools/site/og.py`.
  No redirect by browser language on `/` (it would hide the page from Google), only a hint line.
- Checks: `tools/.venv/bin/python tools/test/site/check.py [folder]` (all pages in Chrome, statistics blocked), `node tools/test/site/layouts.mjs` (converter).
- Statistics on the ExoKey pages: only our Matomo without cookies, `docs/js/site.js` (events `download_github`, `download_site`, `brew_copy`, `github_open`, `converter_use`,
  `donate_open`, `other_app_open`). No Google Analytics, no Impact there. Other projects' pages still have their own scripts.
- Next release: merge the branch `site-next` (guide and `/privacy/` for automatic correction and the dictionary copies; the badge "1.1" is provisional: put the real number) just before `release.sh`, not earlier: a push to main publishes the site.
- `/privacy/` and the trust block describe what the code does: recheck them on every release (0.3.2 has no Google translator, the next one does).
- `exokey.top/download/`: copies of releases, outside git, `server/site/fetch-release.sh` (called by `release.sh`); nginx rules: `server/site/nginx.conf`.
- `docs/guide/{,uk/,ru/}index.html` user guide.
- **Bar with links to all Exo projects** (sticky): one source `tools/site/exo-bar.html`, `build.mjs` puts it on every page incl. exocalc, exotools, mediagrabber,
  exomailtracker. Copies: `~/exogenerator/site/exo-bar.html`, `~/exocommander/site/exo-bar.html` — change all three.
- `docs/exocalc/` ExoCalc page (UA/EN/RU in JS, live calculator on `docs/exocalc/js/*.js` = copies of ExoCalc `windows/src/{engine,data,datetime}.js`),
  media in `docs/media/exocalc/`. On an ExoCalc release: recopy the engine, update version and the Windows .exe link.
- Server `root@2.31.6.223` (nginx, `/var/www/exokey`, cron `git pull` from main) — a push to main deploys the site in up to 5 min.
  DNS on Hetzner. Also hosts exocommander.top.
- Promote sister apps: ExoCalc (github.com/jandiradmin/ExoCalc), ExoCommander (https://exocommander.top).

## iPhone keyboard (ios/)
- Prototype of ExoKey for iPhone/iPad as a keyboard extension (UIInputViewController). xcodegen: `ios/project.yml`,
  team RU5B5M38AJ, app group `group.com.jandiradmin.exokeymobile`. Not on the App Store yet (TestFlight only).
- Build & install on Yan's iPhone (connected by cable or Wi-Fi):
```
cd ios && xcodebuild -project ExoKeyMobile.xcodeproj -scheme ExoKeyMobile -configuration Release -destination 'id=00008150-000054D23CF0401C' -derivedDataPath build -allowProvisioningUpdates CURRENT_PROJECT_VERSION=1000 build
xcrun devicectl device install app --device 00008150-000054D23CF0401C build/Build/Products/Release-iphoneos/ExoKeyMobile.app
```
- **Build numbers:** a build from the Mac gets 1000 (`CURRENT_PROJECT_VERSION=1000`), so TestFlight does not take it for an
  old one: on 2026-12-10 the phone had TestFlight build 4 instead of the newer Mac build 1, and the number pad was gone.
  Never pass 1000 to the archive: there the number stays 1 and Apple gives the next one (5 was uploaded 2026-12-10).
  **It does not help:** on 2026-12-13 TestFlight put build 5 over the Mac build 1000 again (fractions, translation gone).
  Before testing a Mac build: TestFlight → ExoKey → Automatic Updates off; or upload the build to TestFlight.
  Build 6 (emoji, shortcuts, translation, the new number pad, ExoCalc calculator) uploaded 2026-12-13.
  Check what is on the phone: `xcrun devicectl device info apps --device <id> --bundle-id com.jandiradmin.exokeymobile`.
- TestFlight (paid team RU5B5M38AJ, app record exists; first build uploaded 2026-11-28): archive + upload, build number set by Apple:
```
cd ios && xcodebuild -project ExoKeyMobile.xcodeproj -scheme ExoKeyMobile -configuration Release -destination 'generic/platform=iOS' -archivePath build/ExoKey.xcarchive -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath build/ExoKey.xcarchive -exportOptionsPlist build/ExportOptions.plist -exportPath build/export -allowProvisioningUpdates
```
  `build/ExportOptions.plist`: method app-store-connect, destination upload, manageAppVersionAndBuildNumber.
  Once Apple has approved a version, its number takes no more builds (1.0.2, 2026-12-29): ask Yan, raise it in `ios/project.yml` (two places), `xcodegen generate`. 1.0.3 (pt, fr) uploaded 2026-12-29.
- Log: `ios/pull_log.sh` copies the keyboard log from the phone to `ios/keyboard.log` (has typed text — not in git).
- **Lost light taps (solved 2026-11-09):** iOS drops a touch on a fully transparent point of a keyboard extension
  before any view sees it (no hitTest at all). The gaps between keys were `.clear`, so light taps at key edges vanished
  (SwiftKey had none). Fix: `KeyboardView.applyGapFill()` — 2% black fill. **Never make the keyboard background clear.**
  Not the cause (checked): main-thread stalls, the "repeat of the same touch" filter, vibration.
- Space held 0.45 s → cursor mode (slide moves the cursor, 9 pt per character); a quick swipe on space switches the language.
- Automatic correction (`Suggester.look`, on by default): at a space, `, ! ? ;`, a full stop + space and a new line (not "Send"); ⌫ right after
  brings the typed word back, the mark stays, the word is never fixed again (`keepAsTyped`). No model here: quick rules, then a search for two slips
  with the Mac's slip costs (`SpellChoice.cost` rules). Test on the Mac, no phone: `tools/test/ios-typo/run.sh` (`OLD=1` = quick rules only); robot:
  `testE_autocorrect`. In the simulator `testD_more` needs the languages ru + en only.
- `Decency` (Sources/ExoKey, only the iPhone uses it so far): obscene and sexual words are never suggested or put in by a fix; typed ones stay. What it hides: `tools/test/decency/main.swift`.
- Word files are read per language in the background at the start (`PerLanguage`). A keyboard off the screen drops its keys and timer (`disappeared`): iOS kept 20 of them alive.
  Log: "paused by iOS" is not a freeze, "MAIN STALL" is (before 2026-12-27 both were called MAIN STALL).
- Settings (`SettingsPanel`): inside the keyboard, almost the whole screen high; ✕ or closing the keyboard drops the changes (a new setting must be added to `keys`), "Save" keeps them.
  `Stats`: numbers per day and presses per letter, never words, only on the device; described in `/ios/privacy/` (2026-12-27).
- Emoji page (`EmojiPanel`, `EmojiNames`): the search field always on top, first the emoji for the typed text (`fitting`: CLDR names, word forms, the commonest words
  left out by dictionary frequency), then the recent ones. What a text or a search gives: `tools/test/emoji/main.swift`. Short robot test of the settings: `testF_settings`.
- Spanish (2026-12-27): a downloaded language (`Shared/LanguagePack.swift`: size + SHA-256 in the code; the app downloads `exokey.top/download/languages/es-1.exolang` into the
  app group, `KeyboardLang.file` finds it). Make a pack: `tools/build_dicts.py es`, `tools/pack_language.py es <version>` → `build/languages/`. Words without marks ("cancion") are
  merged into the right ones at build time; `Suggester.markTwins` fixes them. No next words (needs a corpus) and no Spanish emoji names (CLDR) yet. Robot: `testG_spanish`.
  A new language: `KeyboardLang` (+ `marks`), `Layouts.letters`, `keyNeighbors`, `alphabet`, `Greeting`, `SentenceEnd`, `Decency`, `LanguagePack.all`, `ACCENTS`/`HUN` in build_dicts, licenses.txt.
  On the server since 2026-12-27: `/var/www/exokey-download/languages/` (outside git; a published file is never changed: new dictionary = new version number).
- Portuguese and French (2026-12-29), made like Spanish. One Portuguese for Brazil and Portugal (`FREQ`, both spellings right; "idéia", "acção" → the new spelling). Forms: `tools/expand_hunspell.py`
  (unmunch can't read their flags). French: AZERTY with "'" next to "n"; `Suggester.elided` takes "l'homme" apart (the dictionary has "homme"), `missedApostrophe` ("jai" → "j'ai"), "soeur" → "sœur";
  two spaces put a no-break space before "?" and "!" (not in Canada). A rare word 20 times rarer than the same word with its mark is fixed too ("voila", "anos"), also in Spanish.
  Tests: `tools/test/ios-typo/{es,pt,fr}.tsv`, robots `testH_portuguese`, `testI_french` (first delete `Library/Languages/*` in the simulator's app group).
- Haptics (`Haptics.swift`): weak 0.45, medium 0.83 (light generator), strong = medium generator 0.8.
- Next (Yan, 2026-11-28): Ukrainian layout + dictionary; gender rules for uk differ (masc past -в: пішов/зробив, fem -ла).
- No Chinese, Japanese (Yan, 2026-12-27).
- Next (Yan, 2026-11-10): after "name@" also offer the domain — the most frequent domains among the contacts'
  e-mails ("@gmail.com" …), not a fixed list.

## Windows (windows/)
- Prototype of ExoKey for Windows (C#/.NET, tray app), tested in Parallels "Windows 11". Build, test, and what was learned:
  `windows/NOTES.md` (read it before changing the Windows code).

## Homebrew
- Tap `jandiradmin/homebrew-tap` (main; backup copy git.exokey.top/yan/homebrew-tap, same file) (`brew tap jandiradmin/tap`, `brew trust jandiradmin/tap`, `brew install --cask exokey`).
  After a release: clone it, set `version` and `sha256` in `Casks/exokey.rb`, push. ExoKey is arm64-only (`depends_on arch: :arm64`).

## Git
- Work on `main`; commit only what was asked. Snapshot branch `ai-experiments-2026-11-06`.
- Commit message trailer: `Co-Authored-By: Claude <noreply@anthropic.com>`.
