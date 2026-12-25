// Shared by the ExoKey pages. Visits and clicks are counted by our own Matomo without cookies. Nothing typed on a page is sent.
var _paq = window._paq = window._paq || [];
_paq.push(["disableCookies"], ["setDoNotTrack", true], ["trackPageView"], ["enableLinkTracking"]);
(function () {
  var u = "https://dredgers.com.ua/stats/", g = document.createElement("script");
  _paq.push(["setTrackerUrl", u + "matomo.php"], ["setSiteId", "2"]);
  g.async = true; g.src = u + "matomo.js"; document.head.appendChild(g);
})();

// Event: what was done | page language · button · where the visitor came from (the host only)
function exoEvent(action, detail) {
  var from = "direct";
  try { if (document.referrer) from = new URL(document.referrer).hostname; } catch (e) {}
  if (from === location.hostname) from = "exokey.top page";
  _paq.push(["trackEvent", "ExoKey", action, [document.documentElement.lang, detail || location.pathname, from].join(" | ")]);
}
document.addEventListener("click", function (e) {
  var a = e.target.closest("a[href], [data-copy]");
  if (!a) return;
  var href = a.href || "", dl = a.dataset.dl;
  if (a.dataset.copy) {
    var done = function () { var t = a.textContent; a.textContent = a.dataset.done; setTimeout(function () { a.textContent = t; }, 1500); };
    navigator.clipboard.writeText(document.getElementById(a.dataset.copy).textContent).then(done);
    exoEvent(a.dataset.event || "copy");
  } else if (a.dataset.promo) exoEvent("other_app_open", a.dataset.promo);
  else if (href.indexOf("https://exokey.top/download/") === 0 || href.indexOf(location.origin + "/download/") === 0) exoEvent("download_site", dl);
  else if (href.indexOf("https://buymeacoffee.com/") === 0) exoEvent("donate_open", dl);
  else if (dl || /github\.com\/.*\/releases\/download\//.test(href)) exoEvent("download_github", dl);
  else if (href.indexOf("https://github.com/jandiradmin/ExoKey") === 0) exoEvent("github_open");
});
