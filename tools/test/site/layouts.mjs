// node tools/test/site/layouts.mjs — the online converter (docs/js/layouts.js)
import { readFileSync } from "node:fs";
const m = { exports: {} }; new Function("module", readFileSync(new URL("../../../docs/js/layouts.js", import.meta.url), "utf8"))(m);
const { convert, guess } = m.exports;
let bad = 0;
const is = (got, want, what) => { if (got !== want) { bad++; console.log(`FAIL ${what}: ${got} ≠ ${want}`); } };
for (const [dir, a, b] of [
  ["en-uk", "ghbdsn", "привіт"], ["en-ru", "ghbdtn", "привет"], ["uk-en", "руддщ", "hello"], ["ru-en", "руддщ", "hello"],
  ["en-ru", "Ghbdtn? rfr ltkf&", "Привет, как дела?"], ["en-ru", "GHBDTN", "ПРИВЕТ"], ["en-uk", "Ghbdsn? zr cghfdb&", "Привіт, як справи?"],
  ["en-uk", "s ] ' \\ S } \" |", "і ї є ґ І Ї Є Ґ"], ["en-ru", "s ' ] ` S \" } ~", "ы э ъ ё Ы Э Ъ Ё"],
  ["uk-en", "і ї є ґ І Ї Є Ґ", "s ] ' \\ S } \" |"], ["ru-en", "ы э ъ ё Ы Э Ъ Ё", "s ' ] ` S \" } ~"],
  ["en-uk", "g`znm", "п'ять"], ["uk-en", "п’ять", "g`znm"], ["en-uk", "b;f/", "иж" + "а."], ["en-ru", "Lf^ @ghbdtn@! 5$", "Да: \"привет\"! 5;"],
  ["ru-en", "Цщкдвб", "World,"], ["en-ru", "a\nb\t1 (2) 🙂", "ф\nи\t1 (2) 🙂"], ["en-uk", "", ""],
]) is(convert(a, dir), b, `${dir} ${a}`);
// every key there and back
const EN = "`qwertyuiop[]asdfghjkl;'\\zxcvbnm,./~QWERTYUIOP{}ASDFGHJKL:\"|ZXCVBNM<>?@#$^&";
for (const l of ["uk", "ru"]) for (const c of EN) is(convert(convert(c, "en-" + l), l + "-en"), c, `there and back ${l} ${c}`);
is(guess("ghbdsn", "uk"), "en-uk", "guess"); is(guess("ghbdtn", "ru"), "en-ru", "guess"); is(guess("руддщ", "uk"), "uk-en", "guess");
is(guess("ыгккщгтв", "uk"), "ru-en", "guess ы"); is(guess("іфьз", "ru"), "uk-en", "guess і"); is(guess("123", "ru"), "en-ru", "guess digits");
console.log(bad ? `${bad} failed` : "layouts: all passed"); process.exit(bad ? 1 : 0);
