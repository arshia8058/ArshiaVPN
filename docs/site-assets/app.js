// Keeps the download buttons current: reads the latest release from the GitHub API.
// If the API is unreachable, the static links in the page (which point to /releases/latest) stay as they are.
(function () {
  var API = 'https://api.github.com/repos/arshia8058/ArshiaVPN/releases/latest';
  var fa = function (s) { return String(s).replace(/\d/g, function (d) { return '۰۱۲۳۴۵۶۷۸۹'[d]; }).replace(/\./g, '٫'); };
  var mb = function (b) { return fa((b / 1e6).toFixed(b >= 1e8 ? 0 : 1)) + ' مگابایت'; };
  var KINDS = [
    { re: /arm64-v8a\.apk$/i, t: 'arm64-v8a', d: 'برای بیشتر گوشی‌ها (۶۴ بیتی)', rec: true },
    { re: /universal\.apk$/i, t: 'Universal', d: 'همه‌ی گوشی‌ها؛ وقتی مطمئن نیستید' },
    { re: /armeabi-v7a\.apk$/i, t: 'armeabi-v7a', d: 'گوشی‌های قدیمی ۳۲ بیتی' },
    { re: /x86_64\.apk$/i, t: 'x86_64', d: 'شبیه‌سازها و دستگاه‌های x86' }
  ];
  function esc(s) { return String(s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }

  fetch(API, { headers: { Accept: 'application/vnd.github+json' } })
    .then(function (r) { if (!r.ok) throw new Error(r.status); return r.json(); })
    .then(function (rel) {
      var tag = rel.tag_name || '';
      var ver = tag.replace(/^v/, '');
      if (!ver) return;
      var items = [];
      KINDS.forEach(function (k) {
        var a = (rel.assets || []).filter(function (x) { return k.re.test(x.name); })[0];
        if (a) items.push({ k: k, a: a });
      });
      if (!items.length) return;

      document.querySelectorAll('[data-ver]').forEach(function (el) { el.textContent = fa(ver); });
      document.querySelectorAll('[data-ver-latin]').forEach(function (el) { el.textContent = 'v' + ver; });

      var rec = items.filter(function (i) { return i.k.rec; })[0] || items[0];
      var main = document.getElementById('dl-main');
      if (main) main.href = rec.a.browser_download_url;
      var sub = document.getElementById('dl-main-size');
      if (sub) sub.textContent = mb(rec.a.size);

      var grid = document.getElementById('dl-grid');
      if (grid) {
        grid.innerHTML = items.map(function (i) {
          return '<a class="card dl-item' + (i.k.rec ? ' rec' : '') + '" href="' + esc(i.a.browser_download_url) + '">' +
            '<div><div class="t"><span class="ltr">' + esc(i.k.t) + '</span>' + (i.k.rec ? '<span class="tag">پیشنهادی</span>' : '') + '</div>' +
            '<div class="d">' + esc(i.k.d) + '</div></div>' +
            '<div class="meta"><span class="ltr">v' + esc(ver) + '</span><br>' + mb(i.a.size) + '</div></a>';
        }).join('');
      }
      var sums = (rel.assets || []).filter(function (x) { return /SHA256SUMS/i.test(x.name); })[0];
      var sl = document.getElementById('dl-sums');
      if (sl && sums) sl.href = sums.browser_download_url;
      var rl = document.getElementById('dl-notes');
      if (rl && rel.html_url) rl.href = rel.html_url;
    })
    .catch(function () { /* keep the static fallback links */ });
})();
