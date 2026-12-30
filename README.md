# ExoKey

**English** · [Українська](#українська) · [Русский](#русский)

ExoKey fixes text typed in the wrong keyboard layout on macOS (English, Russian, Ukrainian) and suggests the next words with a local AI model. Everything runs on your Mac; nothing you type leaves your computer unless you choose Google for translation.

**[⬇ Download the latest release](https://github.com/jandiradmin/ExoKey/releases/latest)** · **[🌐 exokey.top](https://exokey.top)** · macOS 13+ · Apple Silicon

<p align="center"><a href="https://buymeacoffee.com/exokey"><img src="https://img.shields.io/badge/Buy%20me%20a%20coffee-exokey-FFDD00?logo=buymeacoffee&logoColor=black" alt="Buy Me a Coffee"></a></p>

![ExoKey demo: layout fix, typos, AI autocomplete, translation, ready texts, calculator](docs/media/demo-en.gif)

| ![Ready texts: ;thx and a space](docs/media/clips/snippets-en.gif)<br>Ready texts: `;thx` and a space | ![Translate a selection: ⌥D](docs/media/clips/translate-en.gif)<br>Translate a selection: ⌥D | ![Calculator in any text](docs/media/clips/calc-en.gif)<br>Calculator in any text |
|---|---|---|
| ![AI autocomplete](docs/media/clips/ai-en.gif)<br>AI autocomplete | ![Another suggestion: ⌥Tab](docs/media/clips/variant-en.gif)<br>Another suggestion: ⌥Tab | ![Typos: Tab](docs/media/clips/typos-en.gif)<br>Typos: Tab |
| ![Shortcuts](docs/media/clips/short-en.gif)<br>Shortcuts | ![Translation line](docs/media/clips/line-en.gif)<br>Translation line | ![Clipboard history: ⌃⌥V](docs/media/clips/clipboard-en.gif)<br>Clipboard history: ⌃⌥V |

All 19 features in short clips: [exokey.top](https://exokey.top/en/#features).

## Features

- **Layout correction:** `ghbdtn` becomes `привет` as you type, with the layout switched to match. ExoKey checks words from the 2nd or 3rd letter against dictionaries of ~4.8M word forms, and checks the whole word again when you finish it.
- **Typo correction:** when a word isn't in the dictionary, ExoKey finds the closest one (a missing, extra, wrong or swapped letter): `хорактестиски` → `характеристики`, `teh` → `the`. With the AI model downloaded, the word that fits the meaning is put in by itself, and Backspace right after it brings yours back. Without the model, or when it isn’t sure, the fix appears under the word and Tab applies it. ⌃⌥C fixes the last word on demand; auto-replace can be turned off in Settings. A word that is no word in any layout gets its fix from the layout where it makes sense (`vt;levbh` → `между мир`), and Tab also switches the layout.
- **Names:** suggestions capitalize names and places (`мар` + Tab → `Марина`). ExoKey also learns how you write them; capitalizing names while typing is an option.
- **Layout label at the cursor:** a small colored label (EN blue, UK yellow, RU purple) appears under the cursor when the layout changes.
- **Any layouts:** ABC, US, Russian, Russian – PC, Ukrainian and others. ExoKey reads the key mapping from macOS and stays idle in other layouts, such as German.
- **Learning:**
  - Corrections you undo become exceptions.
  - New words, names and abbreviations you type repeatedly go to your dictionary.
  - Words in ALL CAPS are never changed.
- **AI autocomplete (optional):**
  - Gray inline suggestions after the cursor.
  - Uses the text of the current window (chat, email, page) as context.
  - Only confident parts of a suggestion are shown.
  - Runs a local Qwen3-4B model through llama.cpp. You download it from Settings: 2.5 GB fast or 4.3 GB accurate.
  - A light mode completes words from the dictionaries only, without the model.
- **Translation line:** pause for a second, and a line under the text shows your paragraph in English (from Ukrainian or Russian), or your English corrected, with its meaning in your language. Tab or a click replaces the text, Esc hides the line, ⌃⌥T shows it at once. Runs on the local model.
- **Translate a selection:** click the icon by the selected text or press ⌥D. The window shows the original, the translation and the text translated back; ⌘↩ replaces the selection. Apple translates on your Mac (macOS 15+), Google is an option.
- **Ready texts:** `;thx` and a space puts in a whole letter. Fields such as `{name}` are asked in a small window; `{date}`, `{date+7}` and `{time}` are filled in.
- **Shortcuts:** your own short forms, `btw` + Tab → `by the way`, with several variants.
- **Another suggestion:** ⌥Tab replaces the gray text with a different one.
- **Double space ends the sentence:** `. `, or `? ` after a question, or `! ` after a greeting or thanks.
- **Clipboard history:** ⌃⌥V opens recent copies; arrows and Return, a digit or a click paste one. Kept only on this Mac for 7 days; passwords are never saved.
- **Phrases:** saved phrases and banned suggestions. ExoKey also learns from suggestions you accept or reject.
- **Per-app layouts:** pick an app, and ExoKey switches to its layout when you switch to the app. You can set it quickly from the menu bar. ⌃⌥E turns ExoKey off or on in the current app.
- **Calculator** (the [ExoCalc](https://github.com/jandiradmin/ExoCalc) engine): type `2+2=` and ExoKey appends `4`. Percentages, parentheses, functions, units (`5 miles in km =`), times (`18:45-9:30=`), currencies with National Bank of Ukraine rates and crypto (`1 btc in usd =`), also at the end of ordinary text.
- **Contacts:** type `@` and a name to insert a contact's phone, e-mail or address (optional).
- **Case change:** select text and press ⌃⌥R: lower case → UPPER CASE → Sentence case.
- **Dictionary editor:** words, exceptions, rules, candidates, phrases and banned suggestions, with import, export and backup.
- **Passwords are never touched:** ExoKey skips password fields, both the protected ones and fields labeled password, PIN or code. Words with digits are never corrected, so `ghbdtn123` stays as typed. For a one-off case, pause ExoKey with ⌃⌥P.
- **Exclusions:** per-app exclusions, separately for layout correction and for autocomplete. Terminals and code editors are excluded by default.
- **Interface:** English, Ukrainian, Russian, dark theme.

## Hotkeys

All hotkeys can be changed in Settings.

| Action | Default |
|---|---|
| Undo last correction | ⌃⌥Z |
| Fix typo in last word | ⌃⌥C |
| Convert last word to another layout | ⌃⌥X |
| Change case of the selection | ⌃⌥R |
| Pause / resume ExoKey | ⌃⌥P |
| ExoKey off / on in the current app | ⌃⌥E |
| Show the translation line now | ⌃⌥T |
| Clipboard history | ⌃⌥V |
| Accept next word of a suggestion | Tab |
| Accept whole suggestion | ⇧Tab |
| Another suggestion | ⌥Tab |
| Translate the selection | ⌥D |
| Hide suggestion | Esc |
| Undo inserted suggestion | ⌃⌥⌫ |
| Autocomplete on / off | ⌃⌥A |

## Install

1. Download `ExoKey-x.y.z.zip` from [Releases](https://github.com/jandiradmin/ExoKey/releases), unzip it and move `ExoKey.app` to **Applications**. Or with Homebrew: `brew tap jandiradmin/tap && brew trust jandiradmin/tap && brew install --cask exokey`.
2. First launch: macOS asks once whether to open an app downloaded from the internet. Click **Open**. ExoKey is notarized by Apple.
3. Allow ExoKey in **Accessibility** (macOS 27.3 and later: **System & App Protection Override**) and **Input Monitoring**. ExoKey opens the page and shows its name in your macOS.
4. ExoKey lives in the menu bar (`EN` / `RU` / `UK`). Settings and the dictionary editor are in its menu. Launching ExoKey again also opens Settings.
5. Chrome, Vivaldi and other Chromium browsers: if gray suggestions don't appear on web pages (Gmail), open `chrome://accessibility` (`vivaldi://accessibility`) and turn on the global accessibility modes, including **Inline text boxes**.

**iPhone and iPad:** [ExoKey keyboard on the App Store](https://apps.apple.com/app/exokey-en-uk-ru-keyboard/id6840514600).

Full guide: [exokey.top/guide](https://exokey.top/guide/).

## Support

ExoKey is free and open source. If it saves you time, you can support development via [Buy Me a Coffee ☕](https://buymeacoffee.com/exokey).

## Privacy

- ExoKey keeps no log of what you type and sends it nowhere. The one exception: text you translate with Google, if you choose Google yourself (Apple on your Mac is the default).
- Window text used as context for suggestions is processed in memory only.
- Saved on this Mac only, in `~/Library/Application Support/ExoKey/`: the words, phrases and rules you add or ExoKey learns, counts of words and word pairs, and the clipboard history (7 days). Daily copies of the dictionary and counters (the last 7) are in `~/Library/Application Support/top.exo.dictionary-copies`.
- The network is used for update checks, currency rates and downloading the AI model. Details: [exokey.top/en/privacy](https://exokey.top/en/privacy/).
- The diagnostic log (`~/Library/Logs/ExoKey.log`) contains no typed text.

## Build from source

```
xcode-select --install
git clone https://github.com/jandiradmin/ExoKey.git && cd ExoKey
scripts/fetch_dicts.sh          # downloads word lists, builds data/dict/*.exd
scripts/make_dev_cert.sh        # stable local signing, so permissions survive rebuilds
scripts/build_app.sh --install  # builds ExoKey.app and installs it to /Applications
```

The build uses Swift Package Manager with the Command Line Tools, so Xcode is not required. A release is published with `scripts/release.sh <version>`.

## Credits & licenses

- ExoKey code: MIT.
- Word frequencies: [hermitdave/FrequencyWords](https://github.com/hermitdave/FrequencyWords), CC BY-SA 4.0.
- Word forms: [LibreOffice dictionaries](https://github.com/LibreOffice/dictionaries) (en_US, ru_RU, uk_UA), under their respective licenses.
- AI: [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT) and [Qwen3-4B-Instruct-2507](https://huggingface.co/Qwen/Qwen3-4B-Instruct-2507) (Apache 2.0). The model is downloaded on demand and is not bundled.

If ExoKey is useful to you, a donation or a ⭐ is appreciated.

---

## Українська

ExoKey виправляє текст, набраний не в тій розкладці на macOS (англійська, російська, українська), і підказує наступні слова за допомогою локальної моделі ШІ. Усе працює на вашому Mac, текст нікуди не надсилається.

**[⬇ Завантажити останню версію](https://github.com/jandiradmin/ExoKey/releases/latest)** · **[🌐 exokey.top](https://exokey.top)** · macOS 13+ · Apple Silicon

![Демо ExoKey: розкладка, помилки, автодоповнення ШІ, переклад, готові тексти, калькулятор](docs/media/demo-uk.gif)

Усі 19 можливостей у коротких роликах: [exokey.top](https://exokey.top/#features).

### Можливості

- **Виправлення розкладки:** `ghbdsn` перетворюється на `привіт` прямо під час набору, і розкладка перемикається. ExoKey перевіряє слово з 2–3-ї літери за словниками на ~4,8 млн словоформ і ще раз, коли слово завершено.
- **Виправлення помилок:** якщо слова немає в словнику, ExoKey шукає найближче (пропущена, зайва, хибна чи переставлена літера): `хорактестиски` → `характеристики`, `teh` → `the`. Якщо модель ШІ завантажено, слово, яке підходить за змістом, вставляється саме, а Backspace одразу після заміни повертає ваше. Без моделі або коли вона не впевнена, підказка з’являється під словом, Tab застосовує. ⌃⌥C виправляє останнє слово на вимогу; автозаміну можна вимкнути в Налаштуваннях. Слово, якого немає в жодній розкладці, отримує виправлення з тієї, де воно має сенс (`vt;levbh` → `между мир`), і Tab ще й перемикає розкладку.
- **Імена:** у підказках імена й назви пишуться з великої літери (`мар` + Tab → `Марина`). ExoKey також запам’ятовує, як пишете їх ви; виправлення регістру під час набору вмикається окремо.
- **Ярлик розкладки біля курсора:** невеликий кольоровий ярлик (EN синій, UK жовтий, RU фіолетовий) з’являється під курсором, коли змінюється розкладка.
- **Будь-які розкладки:** ABC, US, російська, українська та інші. ExoKey бере відповідність клавіш із macOS і нічого не робить в інших розкладках, наприклад у німецькій.
- **Навчання:**
  - Скасовані виправлення стають винятками.
  - Нові слова, імена й скорочення, які ви повторюєте, потрапляють до словника.
  - Слова ВЕЛИКИМИ літерами ніколи не змінюються.
- **Автодоповнення ШІ (за бажанням):**
  - Сірі підказки одразу після курсора.
  - Враховують текст вікна: листування, лист, сторінку.
  - Показується лише та частина підказки, у якій модель упевнена.
  - Працює локальна модель Qwen3-4B через llama.cpp. Її завантажують із Налаштувань: 2,5 ГБ швидка або 4,3 ГБ точна.
  - Полегшений режим доповнює слова лише за словником, без моделі.
- **Підрядник:** зупиніться на секунду, і під текстом з’явиться рядок з вашим абзацом англійською (з української чи російської), або ваша англійська, виправлена, з перекладом вашою мовою. Tab або клік замінює текст, Esc ховає рядок, ⌃⌥T показує одразу. Працює на локальній моделі.
- **Переклад виділеного:** клацніть на значок біля виділеного або натисніть ⌥D. У вікні — оригінал, переклад і зворотний переклад, ⌘↩ замінює виділене. Перекладає Apple на вашому Mac (macOS 15+), Google — за вибором.
- **Готові тексти:** `;thx` і пробіл вставляє цілий лист. Поля на кшталт `{ім’я}` запитуються у віконці, `{дата}`, `{дата+7}` і `{час}` підставляються самі.
- **Скорочення:** ваші короткі форми, `тб` + Tab → `тобто`, з кількома варіантами.
- **Інша підказка:** ⌥Tab замінює сірий текст іншим.
- **Два пробіли завершують речення:** `. `, або `? ` після питання, або `! ` після привітання чи подяки.
- **Історія буфера обміну:** ⌃⌥V відкриває нещодавно скопійоване; стрілки й Return, цифра або клік вставляють. Зберігається лише на цьому Mac 7 днів, паролі не зберігаються.
- **Фрази:** збережені фрази та заборонені підказки. ExoKey також навчається на підказках, які ви прийняли або відхилили.
- **Розкладка для програм:** оберіть програму, і під час переходу в неї ExoKey вмикає її розкладку. Швидко налаштовується з меню. ⌃⌥E вимикає або вмикає ExoKey у поточній програмі.
- **Калькулятор** (рушій [ExoCalc](https://github.com/jandiradmin/ExoCalc)): наберіть `2+2=`, і ExoKey допише `4`. Відсотки, дужки, функції, одиниці (`5 miles in km =`), час (`18:45-9:30=`), валюти за курсом НБУ і криптовалюти (`1 btc in usd =`), також у кінці звичайного тексту.
- **Контакти:** наберіть `@` та ім’я, щоб вставити телефон, пошту чи адресу контакту (за бажанням).
- **Зміна регістру:** виділіть текст і натисніть ⌃⌥R: малі → ВЕЛИКІ → Як у реченні.
- **Редактор словника:** слова, винятки, правила, кандидати, фрази й заборонені підказки, з імпортом, експортом і резервною копією.
- **Паролі не чіпаються:** ExoKey пропускає поля паролів, і захищені, і ті, що підписані як пароль, PIN чи код. Слова з цифрами не виправляються, тож `ghbdtn123` лишиться як є. Для разового випадку призупиніть ExoKey через ⌃⌥P.
- **Винятки:** окремо для виправлення розкладки й для автодоповнення. Термінали й редактори коду вимкнено за замовчуванням.
- **Інтерфейс:** українська, англійська, російська, темна тема.

### Гарячі клавіші

Усі гарячі клавіші можна змінити в Налаштуваннях.

| Дія | За замовчуванням |
|---|---|
| Скасувати останнє виправлення | ⌃⌥Z |
| Виправити помилку в останньому слові | ⌃⌥C |
| Перетворити останнє слово в іншу розкладку | ⌃⌥X |
| Змінити регістр виділеного | ⌃⌥R |
| Призупинити / увімкнути ExoKey | ⌃⌥P |
| ExoKey вимк. / увімк. у поточній програмі | ⌃⌥E |
| Показати підрядник зараз | ⌃⌥T |
| Історія буфера обміну | ⌃⌥V |
| Прийняти наступне слово підказки | Tab |
| Прийняти всю підказку | ⇧Tab |
| Інша підказка | ⌥Tab |
| Перекласти виділене | ⌥D |
| Сховати підказку | Esc |
| Скасувати вставлену підказку | ⌃⌥⌫ |
| Увімкнути / вимкнути автодоповнення | ⌃⌥A |

### Встановлення

1. Завантажте `ExoKey-x.y.z.zip` з [Releases](https://github.com/jandiradmin/ExoKey/releases), розпакуйте й перенесіть `ExoKey.app` до **Програм**. Або через Homebrew: `brew tap jandiradmin/tap && brew trust jandiradmin/tap && brew install --cask exokey`.
2. Перший запуск: macOS один раз спитає, чи відкрити програму, завантажену з інтернету. Натисніть **Відкрити**. ExoKey нотаризований Apple.
3. Дозвольте ExoKey доступ у розділах **Доступність** (macOS 27.3 і новіші: **Обхід захисту системи та програм**) і **Моніторинг введення** (**Контроль вводу**). ExoKey відкриє сторінку й покаже її назву у вашій macOS.
4. ExoKey живе в рядку меню (`EN` / `RU` / `UK`). Налаштування й словник відкриваються з його меню, а також при повторному запуску програми.
5. Chrome, Vivaldi та інші браузери на Chromium: якщо на сторінках (Gmail) немає сірих підказок, відкрийте `chrome://accessibility` (`vivaldi://accessibility`) і ввімкніть глобальні режими доступності, зокрема **Inline text boxes**.

**iPhone та iPad:** [клавіатура ExoKey в App Store](https://apps.apple.com/app/exokey-en-uk-ru-keyboard/id6840514600).

Повний посібник: [exokey.top/guide/uk](https://exokey.top/guide/uk/).

### Підтримка

ExoKey безкоштовний і з відкритим кодом. Якщо він заощаджує вам час, можна підтримати розробку через [Buy Me a Coffee ☕](https://buymeacoffee.com/exokey).

### Приватність

- ExoKey не веде журналу набраного тексту й нікуди його не надсилає. Єдиний виняток — текст, який ви перекладаєте через Google, якщо самі його обрали (типово перекладає Apple на вашому Mac).
- Текст вікна для підказок обробляється лише в пам’яті.
- Лише на цьому Mac, у `~/Library/Application Support/ExoKey/`, зберігаються слова, фрази й правила, які ви додали або яких ExoKey навчився, лічильники слів і пар слів та історія буфера обміну (7 днів). Щоденні копії словника й лічильників (7 останніх) — у `~/Library/Application Support/top.exo.dictionary-copies`.
- Мережа потрібна для перевірки оновлень, курсів валют і завантаження моделі ШІ. Докладніше: [exokey.top/privacy](https://exokey.top/privacy/).

### Збирання з коду

Інструкцію наведено вище, у розділі [Build from source](#build-from-source).

### Ліцензії

Код ExoKey поширюється під ліцензією MIT. Ліцензії словників, llama.cpp і моделі Qwen3 наведено вище, у розділі [Credits & licenses](#credits--licenses).

---

## Русский

ExoKey исправляет текст, набранный не в той раскладке на macOS (английская, русская, украинская), и подсказывает следующие слова с помощью локальной модели ИИ. Всё работает на вашем Mac, текст никуда не отправляется.

**[⬇ Скачать последнюю версию](https://github.com/jandiradmin/ExoKey/releases/latest)** · **[🌐 exokey.top](https://exokey.top)** · macOS 13+ · Apple Silicon

![Демо ExoKey: раскладка, опечатки, автодополнение ИИ, перевод, готовые тексты, калькулятор](docs/media/demo-ru.gif)

Все 19 возможностей в коротких роликах: [exokey.top](https://exokey.top/ru/#features).

### Возможности

- **Исправление раскладки:** `ghbdtn` превращается в `привет` прямо во время набора, и раскладка переключается. ExoKey проверяет слово со 2–3-й буквы по словарям на ~4,8 млн словоформ и ещё раз, когда слово закончено.
- **Исправление опечаток:** если слова нет в словаре, ExoKey ищет ближайшее (пропущенная, лишняя, неверная или переставленная буква): `харктеристики` → `характеристики`, `teh` → `the`. Если модель ИИ скачана, слово, подходящее по смыслу, вставляется само, а Backspace сразу после замены возвращает ваше. Без модели или когда она не уверена, подсказка появляется под словом, Tab применяет. ⌃⌥C исправляет последнее слово по запросу; автозамену можно выключить в Настройках. Слово, которого нет ни в одной раскладке, получает исправление из той, где оно имеет смысл (`vt;levbh` → `между мир`), и Tab ещё и переключает раскладку.
- **Имена:** в подсказках имена и названия пишутся с заглавной буквы (`мар` + Tab → `Марина`). ExoKey также запоминает, как пишете их вы; исправление регистра во время набора включается отдельно.
- **Ярлык раскладки у курсора:** небольшой цветной ярлык (EN синий, UK жёлтый, RU фиолетовый) появляется под курсором, когда меняется раскладка.
- **Любые раскладки:** ABC, US, русская, украинская и другие. ExoKey берёт соответствие клавиш из macOS и ничего не делает в других раскладках, например в немецкой.
- **Обучение:**
  - Отменённые исправления становятся исключениями.
  - Новые слова, имена и сокращения, которые вы повторяете, попадают в словарь.
  - Слова ЗАГЛАВНЫМИ буквами никогда не меняются.
- **Автодополнение ИИ (по желанию):**
  - Серые подсказки сразу после курсора.
  - Учитывают текст окна: переписку, письмо, страницу.
  - Показывается только та часть подсказки, в которой модель уверена.
  - Работает локальная модель Qwen3-4B через llama.cpp. Её скачивают из Настроек: 2,5 ГБ быстрая или 4,3 ГБ точная.
  - Облегчённый режим дополняет слова только по словарю, без модели.
- **Подстрочник:** остановитесь на секунду, и под текстом появится строка с вашим абзацем на английском (с украинского или русского), или ваш английский, исправленный, с переводом на ваш язык. Tab или клик заменяет текст, Esc скрывает строку, ⌃⌥T показывает сразу. Работает на локальной модели.
- **Перевод выделенного:** нажмите на значок у выделенного или ⌥D. В окне — оригинал, перевод и обратный перевод, ⌘↩ заменяет выделенное. Переводит Apple на вашем Mac (macOS 15+), Google — по выбору.
- **Готовые тексты:** `;thx` и пробел вставляет целое письмо. Поля вроде `{имя}` спрашиваются в окошке, `{дата}`, `{дата+7}` и `{время}` подставляются сами.
- **Сокращения:** ваши короткие формы, `те` + Tab → `т.е.`, с несколькими вариантами.
- **Другая подсказка:** ⌥Tab заменяет серый текст другим.
- **Два пробела завершают предложение:** `. `, или `? ` после вопроса, или `! ` после приветствия или благодарности.
- **История буфера обмена:** ⌃⌥V открывает недавно скопированное; стрелки и Return, цифра или клик вставляют. Хранится только на этом Mac 7 дней, пароли не сохраняются.
- **Фразы:** сохранённые фразы и запрещённые подсказки. ExoKey также учится на подсказках, которые вы приняли или отклонили.
- **Раскладка для программ:** выберите программу, и при переходе в неё ExoKey включает её раскладку. Быстро настраивается из меню. ⌃⌥E выключает или включает ExoKey в текущей программе.
- **Калькулятор** (движок [ExoCalc](https://github.com/jandiradmin/ExoCalc)): наберите `2+2=`, и ExoKey допишет `4`. Проценты, скобки, функции, единицы (`5 miles in km =`), время (`18:45-9:30=`), валюты по курсу НБУ и криптовалюты (`1 btc in usd =`), также в конце обычного текста.
- **Контакты:** наберите `@` и имя, чтобы вставить телефон, почту или адрес контакта (по желанию).
- **Смена регистра:** выделите текст и нажмите ⌃⌥R: строчные → ЗАГЛАВНЫЕ → Как в предложении.
- **Редактор словаря:** слова, исключения, правила, кандидаты, фразы и запрещённые подсказки, с импортом, экспортом и резервной копией.
- **Пароли не трогаются:** ExoKey пропускает поля паролей, и защищённые, и те, что подписаны как пароль, PIN или код. Слова с цифрами не исправляются, так что `ghbdtn123` останется как есть. Для разового случая приостановите ExoKey через ⌃⌥P.
- **Исключения:** отдельно для исправления раскладки и для автодополнения. Терминалы и редакторы кода выключены по умолчанию.
- **Интерфейс:** русский, украинский, английский, тёмная тема.

### Горячие клавиши

Все горячие клавиши можно изменить в Настройках.

| Действие | По умолчанию |
|---|---|
| Отменить последнее исправление | ⌃⌥Z |
| Исправить опечатку в последнем слове | ⌃⌥C |
| Перевести последнее слово в другую раскладку | ⌃⌥X |
| Сменить регистр выделенного | ⌃⌥R |
| Приостановить / включить ExoKey | ⌃⌥P |
| ExoKey выкл. / вкл. в текущей программе | ⌃⌥E |
| Показать подстрочник сейчас | ⌃⌥T |
| История буфера обмена | ⌃⌥V |
| Принять следующее слово подсказки | Tab |
| Принять всю подсказку | ⇧Tab |
| Другая подсказка | ⌥Tab |
| Перевести выделенное | ⌥D |
| Скрыть подсказку | Esc |
| Отменить вставленную подсказку | ⌃⌥⌫ |
| Включить / выключить автодополнение | ⌃⌥A |

### Установка

1. Скачайте `ExoKey-x.y.z.zip` из [Releases](https://github.com/jandiradmin/ExoKey/releases), распакуйте и перенесите `ExoKey.app` в **Программы**. Или через Homebrew: `brew tap jandiradmin/tap && brew trust jandiradmin/tap && brew install --cask exokey`.
2. Первый запуск: macOS один раз спросит, открыть ли программу, скачанную из интернета. Нажмите **Открыть**. ExoKey нотаризован Apple.
3. Разрешите ExoKey доступ в разделах **Универсальный доступ** (macOS 27.3 и новее: **Обход защиты системы и приложений**) и **Мониторинг ввода**. ExoKey откроет страницу и покажет её название в вашей macOS.
4. ExoKey живёт в строке меню (`EN` / `RU` / `UK`). Настройки и словарь открываются из его меню, а также при повторном запуске программы.
5. Chrome, Vivaldi и другие браузеры на Chromium: если на страницах (Gmail) нет серых подсказок, откройте `chrome://accessibility` (`vivaldi://accessibility`) и включите глобальные режимы доступности, в том числе **Inline text boxes**.

**iPhone и iPad:** [клавиатура ExoKey в App Store](https://apps.apple.com/app/exokey-en-uk-ru-keyboard/id6840514600).

Полное руководство: [exokey.top/guide/ru](https://exokey.top/guide/ru/).

### Поддержка

ExoKey бесплатный и с открытым кодом. Если он экономит вам время, можно поддержать разработку через [Buy Me a Coffee ☕](https://buymeacoffee.com/exokey).

### Конфиденциальность

- ExoKey не ведёт журнала набранного текста и никуда его не отправляет. Единственное исключение — текст, который вы переводите через Google, если сами его выбрали (по умолчанию переводит Apple на вашем Mac).
- Текст окна для подсказок обрабатывается только в памяти.
- Только на этом Mac, в `~/Library/Application Support/ExoKey/`, хранятся слова, фразы и правила, которые вы добавили или которым ExoKey научился, счётчики слов и пар слов и история буфера обмена (7 дней). Ежедневные копии словаря и счётчиков (7 последних) — в `~/Library/Application Support/top.exo.dictionary-copies`.
- Сеть нужна для проверки обновлений, курсов валют и загрузки модели ИИ. Подробнее: [exokey.top/ru/privacy](https://exokey.top/ru/privacy/).

### Сборка из исходников

Инструкция приведена выше, в разделе [Build from source](#build-from-source).

### Лицензии

Код ExoKey распространяется по лицензии MIT. Лицензии словарей, llama.cpp и модели Qwen3 приведены выше, в разделе [Credits & licenses](#credits--licenses).
