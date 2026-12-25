(function () {
  var $ = function (id) { return document.getElementById(id); };
  var src = $("src"), out = $("out"), cyr = $("conv").dataset.cyr, dirs = document.querySelectorAll("[name=dir]"), picked = false, counted = false;
  function dir(v) { dirs.forEach(function (r) { if (v) r.checked = r.value === v; else if (r.checked) v = r.value; }); return v; }
  function run() {
    if (!picked && src.value) dir(ExoLayouts.guess(src.value, cyr));
    out.value = ExoLayouts.convert(src.value, dir());
    if (src.value && !counted) { counted = true; exoEvent("converter_use"); }      // the fact only, never the text
  }
  src.addEventListener("input", function () { if (!src.value) picked = false; run(); });
  dirs.forEach(function (r) { r.addEventListener("change", function () { picked = true; run(); }); });
  $("copyout").addEventListener("click", function () {
    var b = this, t = b.textContent;
    navigator.clipboard.writeText(out.value).then(function () { b.textContent = b.dataset.done; setTimeout(function () { b.textContent = t; }, 1500); });
  });
  $("clear").addEventListener("click", function () { src.value = ""; picked = false; run(); src.focus(); });
  if (src.value) run();
})();
