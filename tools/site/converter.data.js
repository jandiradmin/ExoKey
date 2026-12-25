// Page "text typed in the wrong layout": online converter. Its code: docs/js/layouts.js, converter.js. Test: tools/test/site/layouts.mjs
const form = L => `
<noscript><p><b>${L.nojs}</b></p></noscript>
<form id="conv" class="conv" data-cyr="${L.cyr}" onsubmit="return false" autocomplete="off">
  <fieldset><legend>${L.dir}</legend>${L.dirs.map(([v, t], i) => `<label><input type="radio" name="dir" value="${v}"${i ? "" : " checked"}> ${t}</label>`).join("")}</fieldset>
  <div class="two">
    <label>${L.from}<textarea id="src" rows="6" spellcheck="false" autocapitalize="off" autocorrect="off" placeholder="${L.ph}"></textarea></label>
    <label>${L.to}<textarea id="out" rows="6" readonly></textarea></label>
  </div>
  <div class="cta"><button class="btn btn-primary" type="button" id="copyout" data-done="${L.done}">${L.copy}</button><button class="btn btn-ghost" type="button" id="clear">${L.clear}</button></div>
  <p class="local">${L.local}</p>
</form>`;
export const CONVERTER_CSS = `.conv { margin-top: 28px; }
.conv fieldset { border: 0; padding: 0; margin: 0 0 14px; display: flex; flex-wrap: wrap; gap: 8px; }
.conv legend { color: var(--muted); font-size: 14px; margin-bottom: 8px; padding: 0; }
.conv fieldset label { border: 1px solid var(--line); border-radius: 999px; background: var(--card); padding: 8px 14px; font-size: 15px; cursor: pointer; }
.conv fieldset label:has(:checked) { border-color: var(--accent); }
.conv input { accent-color: var(--accent); }
.conv .two { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 14px; }
.conv .two label { color: var(--muted); font-size: 14px; }
.conv textarea { display: block; width: 100%; margin-top: 6px; border: 1px solid var(--line); border-radius: 12px; background: var(--card); color: var(--fg); padding: 12px 14px; font: 18px/1.5 var(--font-body); resize: vertical; }
.conv .cta { margin-top: 16px; }
.conv .local { color: var(--muted); font-size: 15px; margin-top: 14px; }
@media (max-width: 640px) { .conv .two { grid-template-columns: minmax(0, 1fr); } }`;
export const CONVERTER_SCRIPT = `<script src="/js/layouts.js" defer></script>\n<script src="/js/converter.js" defer></script>\n`;
const cta = (t, b) => `<p>${t}</p><div class="cta"><a class="btn btn-primary" href="{zip}" data-dl="converter">${b}</a></div>`;

export const CONVERTER = {
  uk: {
    path: "/konverter-rozkladky/", crumb: "Текст не в тій розкладці",
    title: "Набрали текст не в тій розкладці? Онлайн-конвертер",
    desc: "Вставте ghbdsn і отримайте «привіт». Безкоштовний конвертер розкладки: англійська, українська, російська. Працює у браузері, текст нікуди не надсилається.",
    h1: "Набрали текст не в тій розкладці? Виправте його тут",
    lead: "Вставте текст на кшталт «ghbdsn» або «руддщ» — і одразу побачите те, що хотіли написати.",
    body: form({ cyr: "uk", dir: "Напрямок (визначається сам, але його можна змінити)", dirs: [["en-uk", "EN → UK"], ["uk-en", "UK → EN"], ["en-ru", "EN → RU"], ["ru-en", "RU → EN"]],
      from: "Що набралося", to: "Що мало бути", ph: "ghbdsn", copy: "Копіювати", done: "Скопійовано", clear: "Очистити", nojs: "Для конвертера потрібен JavaScript.",
      local: "Перетворення відбувається у вашому браузері. Введений текст нікуди не надсилається й не зберігається." }) + `
<h2>Чому виходить абракадабра</h2>
<p>На одній клавіші живуть різні літери: там, де в англійській розкладці G, в українській П. Якщо забути перемкнути мову, замість «привіт» вийде «ghbdsn», а замість «hello» — «руддщ». Текст не зіпсовано: досить прочитати ті самі клавіші в потрібній розкладці, і саме це робить конвертер.</p>
<p>Він знає стандартні розкладки для ПК: американську, українську та російську. В інших варіантах, наприклад у російській розкладці Mac, розділові знаки можуть стояти на інших клавішах, тож перевірте їх.</p>
<h2>Щоб не виправляти щоразу</h2>` + cta("ExoKey — безкоштовна утиліта для Mac з відкритим кодом і без хмари. Вона помічає не ту розкладку під час набору, переписує слово й перемикає мову. Потрібні macOS 13+ та Apple Silicon.", "Завантажити ExoKey для Mac"),
  },
  en: {
    path: "/en/wrong-keyboard-layout/", crumb: "Wrong layout converter",
    title: "Typed in the Wrong Keyboard Layout? Convert It Online",
    desc: "Paste руддщ and get “hello”. A free converter for text typed in the wrong keyboard layout: English, Ukrainian, Russian. Runs in your browser, sends nothing.",
    h1: "Typed in the wrong keyboard layout? Fix the text here",
    lead: "Paste something like “руддщ” or “ghbdsn” and see what you meant to type.",
    body: form({ cyr: "uk", dir: "Direction (detected for you; change it if you like)", dirs: [["uk-en", "UK → EN"], ["en-uk", "EN → UK"], ["ru-en", "RU → EN"], ["en-ru", "EN → RU"]],
      from: "What came out", to: "What you meant", ph: "руддщ", copy: "Copy", done: "Copied", clear: "Clear", nojs: "The converter needs JavaScript.",
      local: "The conversion happens in your browser. The text you enter is not sent or stored anywhere." }) + `
<h2>Why it turns into gibberish</h2>
<p>One key holds different letters in different layouts: H on an English keyboard is Р on a Ukrainian or Russian one. Forget to switch, and “hello” becomes “руддщ”. Nothing is lost. The same keys just need to be read in the right layout, and that's what this converter does.</p>
<p>It uses the standard PC layouts: US, Ukrainian and Russian. Other variants, such as the Russian layout on a Mac, keep some punctuation on different keys, so check the marks after converting.</p>
<h2>Stop fixing it by hand</h2>` + cta("ExoKey is a free, open-source Mac utility that works without a cloud. It notices the wrong layout as you type, rewrites the word and switches the language. It needs macOS 13+ and Apple Silicon.", "Download ExoKey for Mac"),
  },
  ru: {
    path: "/ru/konverter-raskladki/", crumb: "Текст не в той раскладке",
    title: "Набрал не в той раскладке? Онлайн-конвертер текста",
    desc: "Вставьте ghbdtn и получите «привет». Бесплатный конвертер раскладки: английская, русская, украинская. Работает в браузере, текст никуда не отправляется.",
    h1: "Набрали текст не в той раскладке? Исправьте его здесь",
    lead: "Вставьте текст вроде «ghbdtn» или «руддщ» — и сразу увидите то, что хотели написать.",
    body: form({ cyr: "ru", dir: "Направление (определяется само, но его можно изменить)", dirs: [["en-ru", "EN → RU"], ["ru-en", "RU → EN"], ["en-uk", "EN → UK"], ["uk-en", "UK → EN"]],
      from: "Что набралось", to: "Что должно быть", ph: "ghbdtn", copy: "Копировать", done: "Скопировано", clear: "Очистить", nojs: "Для конвертера нужен JavaScript.",
      local: "Преобразование идёт в вашем браузере. Введённый текст никуда не отправляется и не сохраняется." }) + `
<h2>Почему получается абракадабра</h2>
<p>На одной клавише живут разные буквы: где в английской раскладке G, в русской П. Забыли переключить язык — и вместо «привет» выходит «ghbdtn», а вместо «hello» — «руддщ». Текст не испорчен: нужно прочитать те же клавиши в правильной раскладке, это и делает конвертер.</p>
<p>Он знает стандартные раскладки для ПК: американскую, русскую и украинскую. В других вариантах, например в русской раскладке Mac, знаки препинания могут стоять на других клавишах, поэтому проверьте их.</p>
<h2>Чтобы не исправлять каждый раз</h2>` + cta("ExoKey — бесплатная утилита для Mac с открытым кодом и без облака. Она замечает не ту раскладку во время набора, переписывает слово и переключает язык. Нужны macOS 13+ и Apple Silicon.", "Скачать ExoKey для Mac"),
  },
};
