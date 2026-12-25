// Comparison page. Every fact about another program comes from its official page; recheck and change CHECKED.
const CHECKED = { uk: "24 грудня 2026", en: "24 December 2026", ru: "24 декабря 2026" };
const B = "https://boomkey.pro", L = "https://apps.apple.com/us/app/smart-language-switcher/id1597566195";
const src = (u, t) => ` <a class="src" href="${u}" rel="noopener">${t}</a>`;
const table = (head, rows, s) => `<div class="scroll" tabindex="0"><table class="cmp"><thead><tr>${["", ...head].map(h => `<th scope="col">${h}</th>`).join("")}</tr></thead><tbody>${rows.map(([n, exo, [b, bu], [l, lu]]) =>
  `<tr><th scope="row">${n}</th><td>${exo}</td><td>${b}${bu ? src(bu, s) : ""}</td><td>${l}${lu ? src(lu, s) : ""}</td></tr>`).join("")}</tbody></table></div>`;
export const COMPARE_CSS = `.cmp { min-width: 760px; }
.cmp th[scope=row] { width: 17%; font-weight: 600; }
.cmp .src { font-size: 13px; white-space: nowrap; }`;
const HEAD = ["ExoKey", "Boomkey", "Lang Switcher"];

export const COMPARE = {
  uk: {
    path: "/porivniannia/", crumb: "Порівняння",
    title: "Перемикачі розкладки для Mac: порівняння 3 програм",
    desc: "ExoKey, Boomkey і Lang Switcher: системи, мови, ціна, відкритий код, робота без інтернету й автовиправлення. Факти з офіційних сторінок і чесні мінуси ExoKey.",
    h1: "Який перемикач розкладки для Mac обрати",
    lead: "Порівняння ExoKey, Boomkey і Lang Switcher. Це сторінка розробника ExoKey, тому біля кожного факту про інші програми стоїть посилання на їхнє офіційне джерело.",
    body: table(HEAD, [
      ["Система", "macOS 13+, лише Apple Silicon", ["macOS 14+, Apple Silicon та Intel", B + "/faq"], ["macOS 10.15+; процесор: немає даних", L]],
      ["Мови", "Англійська, українська, російська", ["Автовиправлення (бета): англійська з українською, арабською, білоруською, івритом, російською. Гарячою клавішею: більшість абеткових розкладок", B + "/"], ["Повного переліку немає; в описі згадано іспанську, французьку, німецьку", L]],
      ["Ціна", "Безкоштовно", ["$14.99 одноразово, 7 днів безкоштовно", B + "/pricing"], ["Завантаження безкоштовне, є вбудовані покупки: рік $7.99–11.99, назавжди $23.99–29.99 (App Store США)", L]],
      ["Відкритий код", 'Так, MIT, <a href="https://github.com/jandiradmin/ExoKey">GitHub</a>', ["Ні: за умовами код належить розробнику", B + "/terms"], ["Немає даних"]],
      ["Без інтернету", 'Виправлення працює без мережі. Мережа потрібна для оновлень, курсів валют і завантаження моделі ШІ. <a href="/privacy/">Докладно</a>', ["Текст обробляється на Mac; мережа для перевірки ліцензії та оновлень", B + "/faq"], ["Немає даних"]],
      ["Автовиправлення", "Під час набору, приблизно з третьої літери, і ще раз наприкінці слова", ["Після пробілу (бета) або подвійним Shift", B + "/faq"], ["Розкладка перемикається автоматично; чи переписується вже набране слово — немає даних", L]],
    ], "джерело") + `
<p>Усі дані перевірено ${CHECKED.uk}. «Немає даних» означає, що ми не знайшли цього на офіційній сторінці.</p>
<h2>Чого ExoKey не вміє</h2>
<ul>
<li>Не працює на Mac з Intel і на macOS 12 чи старішій.</li>
<li>Знає лише три мови: англійську, українську й російську.</li>
<li>Поки не нотаризований Apple, тому перший запуск треба дозволити вручну. Boomkey <a href="${B}/terms">заявляє про нотаризацію</a>, а Lang Switcher розповсюджується через App Store.</li>
<li>Немає готової версії для Windows, а версії для Mac немає в App Store.</li>
<li>Не виправляє слова з цифрами й не чіпає поля паролів. У терміналі вимкнений за замовчуванням.</li>
<li>Підказки ШІ потребують окремої моделі на 2,5 ГБ.</li>
</ul>
<h2>Кому що підійде</h2>
<ul>
<li><b>ExoKey</b> — якщо у вас Mac з Apple Silicon, ви пишете англійською, українською чи російською і вам важливі відкритий код та безкоштовність.</li>
<li><b>Boomkey</b> — якщо у вас Mac з Intel або потрібні арабська, іврит, грецька чи інші розкладки.</li>
<li><b>Lang Switcher</b> — якщо у вас старіша macOS або ви хочете ставити програму з App Store.</li>
</ul>
<div class="cta"><a class="btn btn-primary" href="{zip}" data-dl="compare">Завантажити ExoKey для Mac</a></div>`,
  },
  en: {
    path: "/en/compare/", crumb: "Comparison",
    title: "Mac Keyboard Layout Switchers: 3 Apps Compared",
    desc: "ExoKey, Boomkey and Lang Switcher side by side: systems, languages, price, source code, offline use and auto-correction, with sources and ExoKey's limits.",
    h1: "Which keyboard layout switcher for Mac to choose",
    lead: "ExoKey, Boomkey and Lang Switcher compared. This page is written by the developer of ExoKey, so every fact about the other apps links to their official source.",
    body: table(HEAD, [
      ["System", "macOS 13+, Apple Silicon only", ["macOS 14+, Apple Silicon and Intel", B + "/faq"], ["macOS 10.15+; processor: no data", L]],
      ["Languages", "English, Ukrainian, Russian", ["Auto-fix (beta): English with Ukrainian, Arabic, Belarusian, Hebrew, Russian. By hotkey: most alphabetic layouts", B + "/"], ["No full list; the description mentions Spanish, French and German", L]],
      ["Price", "Free", ["$14.99 once, 7-day free trial", B + "/pricing"], ["Free download with in-app purchases: $7.99–11.99 a year, $23.99–29.99 lifetime (US App Store)", L]],
      ["Open source", 'Yes, MIT, <a href="https://github.com/jandiradmin/ExoKey">GitHub</a>', ["No: under the terms the code belongs to the developer", B + "/terms"], ["No data"]],
      ["Offline", 'Fixing works offline. The network is used for updates, currency rates and downloading the AI model. <a href="/en/privacy/">Details</a>', ["Text is processed on the Mac; goes online for the license and updates", B + "/faq"], ["No data"]],
      ["Auto-correction", "As you type, from about the third letter, and once more at the end of the word", ["After Space (beta) or with a double Shift", B + "/faq"], ["Switches the layout automatically; whether it rewrites the word already typed: no data", L]],
    ], "source") + `
<p>All data checked on ${CHECKED.en}. “No data” means we did not find it on the official page.</p>
<h2>What ExoKey can't do</h2>
<ul>
<li>It doesn't run on Intel Macs or on macOS 12 and earlier.</li>
<li>It knows three languages only: English, Ukrainian and Russian.</li>
<li>It isn't notarized by Apple yet, so you have to allow the first launch by hand. Boomkey <a href="${B}/terms">says it is notarized</a>, and Lang Switcher comes from the App Store.</li>
<li>There is no finished Windows version, and the Mac app isn't in the App Store.</li>
<li>It doesn't fix words with digits and leaves password fields alone. In Terminal it is off by default.</li>
<li>AI suggestions need a separate 2.5 GB model.</li>
</ul>
<h2>Which one suits you</h2>
<ul>
<li><b>ExoKey</b> if you have an Apple Silicon Mac, write in English, Ukrainian or Russian, and want something free and open source.</li>
<li><b>Boomkey</b> if you have an Intel Mac or need Arabic, Hebrew, Greek or other layouts.</li>
<li><b>Lang Switcher</b> if you run an older macOS or prefer installing from the App Store.</li>
</ul>
<div class="cta"><a class="btn btn-primary" href="{zip}" data-dl="compare">Download ExoKey for Mac</a></div>`,
  },
  ru: {
    path: "/ru/sravnenie/", crumb: "Сравнение",
    title: "Переключатели раскладки для Mac: сравнение 3 программ",
    desc: "ExoKey, Boomkey и Lang Switcher: системы, языки, цена, открытый код, работа без интернета и автоисправление. Факты с официальных страниц и минусы ExoKey.",
    h1: "Какой переключатель раскладки для Mac выбрать",
    lead: "Сравнение ExoKey, Boomkey и Lang Switcher. Это страница разработчика ExoKey, поэтому у каждого факта о других программах стоит ссылка на их официальный источник.",
    body: table(HEAD, [
      ["Система", "macOS 13+, только Apple Silicon", ["macOS 14+, Apple Silicon и Intel", B + "/faq"], ["macOS 10.15+; процессор: нет данных", L]],
      ["Языки", "Английский, украинский, русский", ["Автоисправление (бета): английский с украинским, арабским, белорусским, ивритом, русским. Горячей клавишей: большинство алфавитных раскладок", B + "/"], ["Полного списка нет; в описании упомянуты испанский, французский, немецкий", L]],
      ["Цена", "Бесплатно", ["$14.99 один раз, 7 дней бесплатно", B + "/pricing"], ["Скачивание бесплатное, есть встроенные покупки: год $7.99–11.99, навсегда $23.99–29.99 (App Store США)", L]],
      ["Открытый код", 'Да, MIT, <a href="https://github.com/jandiradmin/ExoKey">GitHub</a>', ["Нет: по условиям код принадлежит разработчику", B + "/terms"], ["Нет данных"]],
      ["Без интернета", 'Исправление работает без сети. Сеть нужна для обновлений, курсов валют и загрузки модели ИИ. <a href="/ru/privacy/">Подробно</a>', ["Текст обрабатывается на Mac; сеть для проверки лицензии и обновлений", B + "/faq"], ["Нет данных"]],
      ["Автоисправление", "Во время набора, примерно с третьей буквы, и ещё раз в конце слова", ["После пробела (бета) или двойным Shift", B + "/faq"], ["Раскладка переключается автоматически; переписывается ли уже набранное слово — нет данных", L]],
    ], "источник") + `
<p>Все данные проверены ${CHECKED.ru}. «Нет данных» значит, что мы не нашли этого на официальной странице.</p>
<h2>Чего ExoKey не умеет</h2>
<ul>
<li>Не работает на Mac с Intel и на macOS 12 и старше.</li>
<li>Знает только три языка: английский, украинский и русский.</li>
<li>Пока не нотаризован Apple, поэтому первый запуск нужно разрешить вручную. Boomkey <a href="${B}/terms">заявляет о нотаризации</a>, а Lang Switcher распространяется через App Store.</li>
<li>Нет готовой версии для Windows, а версии для Mac нет в App Store.</li>
<li>Не исправляет слова с цифрами и не трогает поля паролей. В терминале выключен по умолчанию.</li>
<li>Подсказкам ИИ нужна отдельная модель на 2,5 ГБ.</li>
</ul>
<h2>Кому что подойдёт</h2>
<ul>
<li><b>ExoKey</b> — если у вас Mac с Apple Silicon, вы пишете на английском, украинском или русском и вам важны открытый код и бесплатность.</li>
<li><b>Boomkey</b> — если у вас Mac с Intel или нужны арабский, иврит, греческий и другие раскладки.</li>
<li><b>Lang Switcher</b> — если у вас старая macOS или вы хотите ставить программу из App Store.</li>
</ul>
<div class="cta"><a class="btn btn-primary" href="{zip}" data-dl="compare">Скачать ExoKey для Mac</a></div>`,
  },
};
