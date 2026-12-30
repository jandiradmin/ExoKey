// What the program needs, stores and sends: checked against the source of 1.1.0. Recheck on every release.
// TRUST: block under the download button. PRIVACY: /privacy/, /en/privacy/, /ru/privacy/ ({v} = version, {sha} = SHA-256).
export const NETCHECK = "lsof -nP -i -a -p $(pgrep -x ExoKey)";

export const TRUST = {
  uk: {
    title: "Перед завантаженням: вимоги, дозволи, контрольна сума",
    rows: [
      ["Вимоги", "macOS 13 або новіша, Apple Silicon (M1 і новіші). Mac з Intel не підтримуються."],
      ["Потрібні дозволи", "«Доступність» (macOS 27.3+: «Обхід захисту системи та програм») — щоб прочитати слово біля курсора й виправити його. «Моніторинг введення» — щоб бачити натискання клавіш."],
      ["За бажанням", "«Контакти» — для вставки через @ім’я. «Запис екрана» — щоб підказки ШІ враховували текст програм, які не віддають його інакше. «Сповіщення» — щоб повідомити про нову версію."],
      ["Це не кейлогер?", "Ні. ExoKey бачить клавіші, але не веде журналу набраного й нікуди його не надсилає (єдиний виняток — переклад через Google, якщо ви самі його оберете). На Mac лишаються лічильники слів та історія буфера обміну. <a href=\"/privacy/\">Що саме зберігається і коли потрібна мережа</a>"],
      ["Автор", "Yan Hordashevskyy, <a href=\"https://github.com/jandiradmin/ExoKey\">код на GitHub</a>, ліцензія MIT"],
      ["Версія {v}, SHA-256", "<code>{sha}</code>"],
      ["Перевірити файл", "<code>shasum -a 256 ~/Downloads/ExoKey-{v}.zip</code>"],
    ],
  },
  en: {
    title: "Before you download: requirements, permissions, checksum",
    rows: [
      ["Requirements", "macOS 13 or later on Apple Silicon (M1 and newer). Intel Macs are not supported."],
      ["Required permissions", "Accessibility (macOS 27.3+: System &amp; App Protection Override), to read the word at the cursor and rewrite it. Input Monitoring, to see key presses."],
      ["Optional", "Contacts, for inserting one with @name. Screen Recording, so AI suggestions can take in text from apps that don't share it any other way. Notifications, to tell you about a new version."],
      ["Is it a keylogger?", "No. ExoKey sees key presses, but it keeps no record of what you type and sends it nowhere (the one exception: translation by Google, if you choose it yourself). Word counts and the clipboard history stay on your Mac. <a href=\"/en/privacy/\">Exactly what is stored and when it goes online</a>"],
      ["Author", "Yan Hordashevskyy, <a href=\"https://github.com/jandiradmin/ExoKey\">code on GitHub</a>, MIT license"],
      ["Version {v}, SHA-256", "<code>{sha}</code>"],
      ["Check the file", "<code>shasum -a 256 ~/Downloads/ExoKey-{v}.zip</code>"],
    ],
  },
  ru: {
    title: "Перед скачиванием: требования, разрешения, контрольная сумма",
    rows: [
      ["Требования", "macOS 13 или новее, Apple Silicon (M1 и новее). Mac с Intel не поддерживаются."],
      ["Нужные разрешения", "«Универсальный доступ» (macOS 27.3+: «Обход защиты системы и приложений») — чтобы прочитать слово у курсора и исправить его. «Мониторинг ввода» — чтобы видеть нажатия клавиш."],
      ["По желанию", "«Контакты» — для вставки через @имя. «Запись экрана» — чтобы подсказки ИИ учитывали текст программ, которые не отдают его иначе. «Уведомления» — чтобы сообщить о новой версии."],
      ["Это не кейлоггер?", "Нет. ExoKey видит клавиши, но не ведёт журнала набранного и никуда его не отправляет (единственное исключение — перевод через Google, если вы сами его выберете). На Mac остаются счётчики слов и история буфера обмена. <a href=\"/ru/privacy/\">Что именно хранится и когда нужна сеть</a>"],
      ["Автор", "Yan Hordashevskyy, <a href=\"https://github.com/jandiradmin/ExoKey\">код на GitHub</a>, лицензия MIT"],
      ["Версия {v}, SHA-256", "<code>{sha}</code>"],
      ["Проверить файл", "<code>shasum -a 256 ~/Downloads/ExoKey-{v}.zip</code>"],
    ],
  },
};

const net = (a, b, c) => `<table><thead><tr>${a.map(x => `<th>${x}</th>`).join("")}</tr></thead><tbody>${b.map(r => `<tr>${r.map(x => `<td>${x}</td>`).join("")}</tr>`).join("")}</tbody></table>`;

export const PRIVACY = {
  uk: {
    path: "/privacy/", crumb: "Приватність",
    title: "Приватність ExoKey: що бачить і зберігає програма",
    desc: "ExoKey не кейлогер: що програма бачить на Mac, що зберігає на диску, коли виходить у мережу і як це перевірити самостійно. Звірено з кодом версії {v}.",
    h1: "Приватність: що ExoKey бачить, зберігає і надсилає",
    lead: "Текст, який ви набираєте, не залишає ваш Mac. Нижче все, що програма робить з даними. Описано за кодом версії {v}.",
    body: `
<h2>Це не кейлогер?</h2>
<p>Ні. Щоб виправити слово, набране не в тій розкладці, ExoKey мусить бачити натискання клавіш, тому macOS і просить дозвіл. Клавіші поточного слова тримаються в пам’яті, поки ви його пишете. Журналу набраного тексту немає, і в мережу він не йде. Єдиний виняток — текст, який ви перекладаєте через Google, якщо самі обрали Google.</p>
<h2>Що програма бачить</h2>
<ul>
<li>Натискання клавіш і текст біля курсора.</li>
<li>Якщо ввімкнено підказки ШІ — текст активного вікна, а для виправлення помилок — поточне речення. Він обробляється в пам’яті локальною моделлю.</li>
<li>Скопійований текст, якщо ввімкнено історію буфера обміну.</li>
<li>Захищені поля й поля з підписом «пароль», PIN чи «код підтвердження» пропускаються.</li>
</ul>
<h2>Що зберігається на вашому Mac</h2>
<p>У теці <code>~/Library/Application Support/ExoKey/</code>:</p>
<ul>
<li><b>Словник:</b> слова, винятки, правила й фрази, які ви додали або яких навчилася програма.</li>
<li><b>Лічильники:</b> скільки разів ви набрали слово чи пару сусідніх слів. Слова, яких немає у словнику, рахуються, щоб запам’ятати їх після кількох повторів. Самі речення з них не складаються. Увімкнено за замовчуванням, вимикається разом із «Навчання на моїх діях».</li>
<li><b>Історія буфера обміну:</b> до 50 останніх копій, 7 днів. Увімкнено за замовчуванням. Копії з менеджерів паролів і рядки, схожі на пароль, ключ чи номер картки, не записуються, але розпізнати кожен секрет програма не може.</li>
<li><b>Ваші речення</b> — лише якщо ви самі ввімкнули навчання вашому стилю. За замовчуванням вимкнено.</li>
<li><b>Курси валют і модель ШІ</b>, якщо ви ними користуєтеся.</li>
<li><b>Готові тексти, скорочення й налаштування</b> — окремо, у файлі <code>~/Library/Preferences/app.exokey.ExoKey.plist</code>.</li>
<li><b>Копії словника й лічильників</b> за останні 7 днів — у теці <code>~/Library/Application Support/top.exo.dictionary-copies</code>, щоб вони не зникли, якщо інша програма видалить теку ExoKey. Ваших речень та історії буфера в копіях немає. Вони лишаються після видалення ExoKey.</li>
</ul>
<p>Журнал <code>~/Library/Logs/ExoKey.log</code> не містить набраного тексту, якщо не ввімкнути прихований режим налагодження.</p>
<h2>Коли ExoKey виходить у мережу</h2>
${net(["Навіщо", "Куди", "Коли"], [
  ["Перевірка оновлень", "api.github.com, завантаження з GitHub", "Раз на день, вимикається в Налаштуваннях. Нова версія ставиться лише за вашим натисканням"],
  ["Курси валют і криптовалют", "open.er-api.com, bank.gov.ua, api.coingecko.com, api.coinbase.com", "Коли ви ставите «=» після виразу з літерами чи знаком валюти, не частіше ніж раз на 4 години"],
  ["Програма для ШІ та модель", "github.com, huggingface.co", "Лише коли ви самі завантажуєте модель"],
  ["Переклад виділеного через Google", "translate.googleapis.com", "Лише якщо ви самі обрали Google. Типово перекладає Apple на вашому Mac, мови завантажує macOS"],
])}
<p>Google отримує текст, який ви перекладаєте, і його переклад для зворотної перевірки. В інших запитах набраного тексту немає. Як і будь-який сайт, ці сервіси бачать вашу IP-адресу. Модель ШІ працює на вашому Mac і відповідає лише за адресою 127.0.0.1.</p>
<h2>Як перевірити самостійно</h2>
<ol>
<li>Відкрийте Термінал і виконайте команду. Вона покаже мережеві з’єднання ExoKey саме зараз; порожня відповідь означає, що їх немає.<pre>{netcheck}</pre></li>
<li>З увімкненими підказками ШІ ви побачите з’єднання з 127.0.0.1:8737 — це модель на вашому ж Mac.</li>
<li>Щоб стежити постійно, поставте мережевий монітор, наприклад LuLu з відкритим кодом, і дозволяйте чи блокуйте кожне з’єднання.</li>
<li>Вимкніть інтернет: виправлення розкладки й помилок працюватиме далі.</li>
<li>Прочитайте <a href="https://github.com/jandiradmin/ExoKey">код на GitHub</a>.</li>
</ol>
<h2>Як видалити дані</h2>
<p>У Налаштуваннях є кнопки «Очистити персоналізацію», «Скинути навчання» та «Очистити історію буфера». Щоб стерти все, закрийте ExoKey і видаліть теки <code>~/Library/Application Support/ExoKey</code> та <code>~/Library/Application Support/top.exo.dictionary-copies</code> і файл налаштувань.</p>
<h2>Цей сайт</h2>
<p>Відвідування й натискання кнопок рахує Matomo на нашому сервері, без cookie. Він отримує адресу сторінки, мову, звідки ви прийшли, дані браузера та IP-адресу. Якщо браузер надсилає Do Not Track, відвідування не рахується. Шрифти завантажуються з Google Fonts, тож Google теж бачить вашу IP-адресу.</p>
<h2 id="cookies">Cookies на сторінках інших програм Exo</h2>
<p>Сторінки ExoKey не ставлять cookies, на них немає Google Analytics. На сторінках ExoCalc, ExoTools, ExoGenerator, ExoMediaGrabber та ExoMailTracker відвідування рахує ще й Google Analytics, одразу після відкриття сторінки. Google отримує адресу сторінки, дані браузера та IP-адресу. У країнах ЄЕЗ, у Великій Британії та Швейцарії він працює без cookies, в інших країнах ставить їх. Рекламні функції вимкнено. На сторінці ExoTools є ще Impact (облік партнерських переходів): він ставить cookies і завантажується, лише якщо ви натиснете «Прийняти».</p>
<p>Вимкнути Google Analytics та Impact можна за посиланням Cookies унизу тих сторінок. Відмова зберігається у вашому браузері, доки ви її не зміните або не очистите дані сайту. Якщо браузер надсилає Global Privacy Control, вони не завантажуються.</p>
<p>Політика для iPhone: <a href="/ios/privacy/">ExoKey для iPhone та iPad</a>. Запитання: <a href="/feedback/?product=exokey">напишіть нам</a>.</p>`,
  },
  en: {
    path: "/en/privacy/", crumb: "Privacy",
    title: "ExoKey Privacy: What the Mac App Sees and Stores",
    desc: "ExoKey is not a keylogger. See what the app reads on your Mac, what it keeps on disk, when it goes online and how to check that yourself. Version {v}.",
    h1: "Privacy: what ExoKey sees, stores and sends",
    lead: "The text you type never leaves your Mac. Here is everything the app does with data, written from the code of version {v}.",
    body: `
<h2>Is it a keylogger?</h2>
<p>No. To fix a word typed in the wrong layout, ExoKey has to see key presses, which is why macOS asks for your permission. The keys of the current word are held in memory while you type it. There is no log of what you type, and none of it goes online. The one exception is text you translate with Google, if you chose Google yourself.</p>
<h2>What the app sees</h2>
<ul>
<li>Key presses and the text around the cursor.</li>
<li>With AI suggestions on, the text of the active window, and for typo correction the current sentence. A local model processes it in memory.</li>
<li>Text you copy, while the clipboard history is on.</li>
<li>Protected fields and fields labeled password, PIN or verification code are skipped.</li>
</ul>
<h2>What is stored on your Mac</h2>
<p>In <code>~/Library/Application Support/ExoKey/</code>:</p>
<ul>
<li><b>Dictionary:</b> words, exceptions, rules and phrases you added or the app learned.</li>
<li><b>Counters:</b> how many times you typed a word or a pair of neighboring words. Words missing from the dictionary are counted too, to learn them after a few uses. Your sentences are not kept. On by default; goes off together with “Learn from my actions”.</li>
<li><b>Clipboard history:</b> up to 50 recent copies for 7 days. On by default. Copies from password managers and strings that look like a password, a key or a card number are left out, but the app can't recognize every secret.</li>
<li><b>Your sentences,</b> only if you turn on learning your writing style. Off by default.</li>
<li><b>Currency rates and the AI model,</b> if you use them.</li>
<li><b>Ready texts, shortcuts and settings,</b> separately, in <code>~/Library/Preferences/app.exokey.ExoKey.plist</code>.</li>
<li><b>Copies of the dictionary and counters</b> for the last 7 days, in <code>~/Library/Application Support/top.exo.dictionary-copies</code>, so that they survive if another app deletes the ExoKey folder. They don’t contain your sentences or clipboard history. They stay after you delete ExoKey.</li>
</ul>
<p>The log <code>~/Library/Logs/ExoKey.log</code> has no typed text unless you switch on a hidden debug mode.</p>
<h2>When ExoKey goes online</h2>
${net(["What for", "Where", "When"], [
  ["Update check", "api.github.com, downloads from GitHub", "Once a day; can be turned off in Settings. A new version installs only when you click"],
  ["Currency and crypto rates", "open.er-api.com, bank.gov.ua, api.coingecko.com, api.coinbase.com", "When you type “=” after an expression with letters or a currency sign, at most every 4 hours"],
  ["AI engine and model", "github.com, huggingface.co", "Only when you choose to download the model"],
  ["Translating a selection with Google", "translate.googleapis.com", "Only if you chose Google yourself. By default Apple translates on your Mac, and macOS downloads the languages"],
])}
<p>Google receives the text you translate, and its translation for the back check. The other requests contain nothing you typed. Like any website, these services see your IP address. The AI model runs on your Mac and answers only at 127.0.0.1.</p>
<h2>How to check it yourself</h2>
<ol>
<li>Open Terminal and run this command. It lists the network connections ExoKey has right now; an empty answer means there are none.<pre>{netcheck}</pre></li>
<li>With AI suggestions on, you will see connections to 127.0.0.1:8737. That is the model on your own Mac.</li>
<li>To keep watching, install a network monitor such as the open-source LuLu and allow or block each connection.</li>
<li>Turn the internet off: layout and typo fixes keep working.</li>
<li>Read the <a href="https://github.com/jandiradmin/ExoKey">code on GitHub</a>.</li>
</ol>
<h2>How to delete your data</h2>
<p>Settings has the buttons “Clear personalization”, “Reset learning” and “Clear clipboard history”. To erase everything, quit ExoKey and delete the folders <code>~/Library/Application Support/ExoKey</code> and <code>~/Library/Application Support/top.exo.dictionary-copies</code> and the settings file.</p>
<h2>This website</h2>
<p>Visits and button clicks are counted by Matomo on our own server, without cookies. It receives the page address, the language, the site you came from, browser details and your IP address. If your browser sends Do Not Track, the visit isn't counted. Fonts load from Google Fonts, so Google sees your IP address too.</p>
<h2 id="cookies">Cookies on the pages of other Exo apps</h2>
<p>The ExoKey pages set no cookies and don't use Google Analytics. On the pages of ExoCalc, ExoTools, ExoGenerator, ExoMediaGrabber and ExoMailTracker visits are also counted by Google Analytics, as soon as the page opens. Google receives the page address, browser details and your IP address. In the EEA, the United Kingdom and Switzerland it works without cookies; in other countries it sets them. Advertising features are off. The ExoTools page also has Impact, which counts partner links: it sets cookies and is loaded only if you press “Accept”.</p>
<p>To turn off Google Analytics and Impact, use the Cookies link at the bottom of those pages. A refusal is kept in your browser until you change it or clear the site's data. If your browser sends Global Privacy Control, they aren't loaded.</p>
<p>iPhone policy: <a href="/ios/privacy/">ExoKey for iPhone and iPad</a>. Questions: <a href="/feedback/?product=exokey">write to us</a>.</p>`,
  },
  ru: {
    path: "/ru/privacy/", crumb: "Приватность",
    title: "Приватность ExoKey: что видит и хранит программа",
    desc: "ExoKey не кейлоггер: что программа видит на Mac, что хранит на диске, когда выходит в сеть и как это проверить самостоятельно. Сверено с кодом версии {v}.",
    h1: "Приватность: что ExoKey видит, хранит и отправляет",
    lead: "Текст, который вы набираете, не покидает ваш Mac. Ниже всё, что программа делает с данными. Описано по коду версии {v}.",
    body: `
<h2>Это не кейлоггер?</h2>
<p>Нет. Чтобы исправить слово, набранное не в той раскладке, ExoKey должен видеть нажатия клавиш, поэтому macOS и просит разрешение. Клавиши текущего слова держатся в памяти, пока вы его пишете. Журнала набранного текста нет, и в сеть он не уходит. Единственное исключение — текст, который вы переводите через Google, если сами выбрали Google.</p>
<h2>Что программа видит</h2>
<ul>
<li>Нажатия клавиш и текст рядом с курсором.</li>
<li>Если включены подсказки ИИ — текст активного окна, а для исправления опечаток — текущее предложение. Его обрабатывает в памяти локальная модель.</li>
<li>Скопированный текст, если включена история буфера обмена.</li>
<li>Защищённые поля и поля с подписью «пароль», PIN или «код подтверждения» пропускаются.</li>
</ul>
<h2>Что хранится на вашем Mac</h2>
<p>В папке <code>~/Library/Application Support/ExoKey/</code>:</p>
<ul>
<li><b>Словарь:</b> слова, исключения, правила и фразы, которые вы добавили или которым научилась программа.</li>
<li><b>Счётчики:</b> сколько раз вы набрали слово или пару соседних слов. Слова, которых нет в словаре, тоже считаются, чтобы запомнить их после нескольких повторов. Сами предложения не хранятся. Включено по умолчанию, выключается вместе с «Обучение на моих действиях».</li>
<li><b>История буфера обмена:</b> до 50 последних копий, 7 дней. Включена по умолчанию. Копии из менеджеров паролей и строки, похожие на пароль, ключ или номер карты, не записываются, но распознать каждый секрет программа не может.</li>
<li><b>Ваши предложения</b> — только если вы сами включили обучение вашему стилю. По умолчанию выключено.</li>
<li><b>Курсы валют и модель ИИ</b>, если вы ими пользуетесь.</li>
<li><b>Готовые тексты, сокращения и настройки</b> — отдельно, в файле <code>~/Library/Preferences/app.exokey.ExoKey.plist</code>.</li>
<li><b>Копии словаря и счётчиков</b> за последние 7 дней — в папке <code>~/Library/Application Support/top.exo.dictionary-copies</code>, чтобы они не пропали, если другая программа удалит папку ExoKey. Ваших предложений и истории буфера в копиях нет. Они остаются после удаления ExoKey.</li>
</ul>
<p>В журнале <code>~/Library/Logs/ExoKey.log</code> нет набранного текста, если не включить скрытый режим отладки.</p>
<h2>Когда ExoKey выходит в сеть</h2>
${net(["Зачем", "Куда", "Когда"], [
  ["Проверка обновлений", "api.github.com, загрузка с GitHub", "Раз в день, выключается в Настройках. Новая версия ставится только по вашему нажатию"],
  ["Курсы валют и криптовалют", "open.er-api.com, bank.gov.ua, api.coingecko.com, api.coinbase.com", "Когда вы ставите «=» после выражения с буквами или знаком валюты, не чаще раза в 4 часа"],
  ["Программа для ИИ и модель", "github.com, huggingface.co", "Только когда вы сами скачиваете модель"],
  ["Перевод выделенного через Google", "translate.googleapis.com", "Только если вы сами выбрали Google. По умолчанию переводит Apple на вашем Mac, языки скачивает macOS"],
])}
<p>Google получает текст, который вы переводите, и его перевод для обратной проверки. В остальных запросах набранного текста нет. Как и любой сайт, эти сервисы видят ваш IP-адрес. Модель ИИ работает на вашем Mac и отвечает только по адресу 127.0.0.1.</p>
<h2>Как проверить самому</h2>
<ol>
<li>Откройте Терминал и выполните команду. Она покажет сетевые соединения ExoKey прямо сейчас; пустой ответ значит, что их нет.<pre>{netcheck}</pre></li>
<li>С включёнными подсказками ИИ вы увидите соединения с 127.0.0.1:8737 — это модель на вашем же Mac.</li>
<li>Чтобы следить постоянно, поставьте сетевой монитор, например LuLu с открытым кодом, и разрешайте или блокируйте каждое соединение.</li>
<li>Выключите интернет: исправление раскладки и опечаток продолжит работать.</li>
<li>Прочитайте <a href="https://github.com/jandiradmin/ExoKey">код на GitHub</a>.</li>
</ol>
<h2>Как удалить данные</h2>
<p>В Настройках есть кнопки «Очистить персонализацию», «Сбросить обучение» и «Очистить историю буфера». Чтобы стереть всё, закройте ExoKey и удалите папки <code>~/Library/Application Support/ExoKey</code> и <code>~/Library/Application Support/top.exo.dictionary-copies</code> и файл настроек.</p>
<h2>Этот сайт</h2>
<p>Посещения и нажатия кнопок считает Matomo на нашем сервере, без cookie. Он получает адрес страницы, язык, откуда вы пришли, данные браузера и IP-адрес. Если браузер отправляет Do Not Track, посещение не считается. Шрифты загружаются с Google Fonts, поэтому Google тоже видит ваш IP-адрес.</p>
<h2 id="cookies">Cookies на страницах других программ Exo</h2>
<p>Страницы ExoKey не ставят cookies, на них нет Google Analytics. На страницах ExoCalc, ExoTools, ExoGenerator, ExoMediaGrabber и ExoMailTracker посещения считает ещё и Google Analytics, сразу после открытия страницы. Google получает адрес страницы, данные браузера и IP-адрес. В странах ЕЭЗ, в Великобритании и Швейцарии он работает без cookies, в остальных странах ставит их. Рекламные функции отключены. На странице ExoTools есть ещё Impact (учёт партнёрских переходов): он ставит cookies и загружается, только если вы нажмёте «Принять».</p>
<p>Отключить Google Analytics и Impact можно по ссылке Cookies внизу тех страниц. Отказ хранится в вашем браузере, пока вы его не измените или не очистите данные сайта. Если браузер отправляет Global Privacy Control, они не загружаются.</p>
<p>Политика для iPhone: <a href="/ios/privacy/">ExoKey для iPhone и iPad</a>. Вопросы: <a href="/feedback/?product=exokey">напишите нам</a>.</p>`,
  },
};
