/* ArshiaVPN site — plain JS, no dependencies.
   1. Download links from the latest GitHub release (static /releases/latest links stay if the API fails)
   2. Mobile menu + active-section highlight
   3. Reveal on scroll
   4. Screenshot carousel + accessible lightbox
   5. Decorative globe canvas (paused offscreen / hidden tab, static under reduced motion) */
(function () {
  'use strict';
  var doc = document, root = doc.documentElement;
  var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var $ = function (s, c) { return (c || doc).querySelector(s); };
  var $$ = function (s, c) { return Array.prototype.slice.call((c || doc).querySelectorAll(s)); };

  doc.addEventListener('visibilitychange', function () { root.classList.toggle('is-hidden', doc.hidden); });

  /* ---------- 1. downloads ---------- */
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
    var esc = function (s) { return String(s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); };
    if (!window.fetch) return;
    fetch(API, { headers: { Accept: 'application/vnd.github+json' } })
      .then(function (r) { if (!r.ok) throw new Error(r.status); return r.json(); })
      .then(function (rel) {
        var ver = (rel.tag_name || '').replace(/^v/, '');
        if (!ver) return;
        var items = [];
        KINDS.forEach(function (k) {
          var a = (rel.assets || []).filter(function (x) { return k.re.test(x.name); })[0];
          if (a) items.push({ k: k, a: a });
        });
        if (!items.length) return;
        $$('[data-ver]').forEach(function (el) { el.textContent = fa(ver); });
        $$('[data-ver-latin]').forEach(function (el) { el.textContent = 'v' + ver; });
        var rec = items.filter(function (i) { return i.k.rec; })[0] || items[0];
        var main = $('#dl-main');
        if (main) { main.href = rec.a.browser_download_url; main.setAttribute('data-resolved', rec.a.name); }
        $$('[data-dl-latest]').forEach(function (el) { el.href = rec.a.browser_download_url; });
        var sub = $('#dl-main-size');
        if (sub) sub.textContent = mb(rec.a.size);
        var grid = $('#dl-grid');
        if (grid) {
          grid.innerHTML = items.map(function (i) {
            return '<a class="card dl-item' + (i.k.rec ? ' rec' : '') + '" href="' + esc(i.a.browser_download_url) + '">' +
              '<span class="dl-k"><b dir="ltr">' + esc(i.k.t) + '</b>' + (i.k.rec ? '<span class="tag">پیشنهادی</span>' : '') + '</span>' +
              '<span class="dl-d">' + esc(i.k.d) + '</span>' +
              '<span class="dl-m"><span dir="ltr">v' + esc(ver) + '</span> · ' + mb(i.a.size) + '</span></a>';
          }).join('');
        }
        var sums = (rel.assets || []).filter(function (x) { return /SHA256SUMS/i.test(x.name); })[0];
        var sl = $('#dl-sums');
        if (sl && sums) sl.href = sums.browser_download_url;
        var rl = $('#dl-notes');
        if (rl && rel.html_url) rl.href = rel.html_url;
      })
      .catch(function () { /* keep the static fallback links */ });
  })();

  /* ---------- 2. mobile menu + scrollspy ---------- */
  (function () {
    var btn = $('.nav-toggle'), menu = $('#nav-menu');
    if (!btn || !menu) return;
    var mq = window.matchMedia('(min-width: 900px)');
    function setOpen(open, focusBack) {
      btn.setAttribute('aria-expanded', open ? 'true' : 'false');
      menu.classList.toggle('open', open);
      if (open) { var first = $('a', menu); if (first) first.focus(); }
      else if (focusBack) btn.focus();
    }
    function syncInert() { if (mq.matches) { menu.removeAttribute('inert'); setOpen(false); } else if (!menu.classList.contains('open')) menu.setAttribute('inert', ''); }
    btn.addEventListener('click', function () {
      var open = btn.getAttribute('aria-expanded') !== 'true';
      if (open) menu.removeAttribute('inert');
      setOpen(open);
      if (!open) menu.setAttribute('inert', '');
    });
    menu.addEventListener('click', function (e) { if (e.target.closest('a') && !mq.matches) { setOpen(false); menu.setAttribute('inert', ''); } });
    doc.addEventListener('keydown', function (e) { if (e.key === 'Escape' && menu.classList.contains('open')) { setOpen(false, true); menu.setAttribute('inert', ''); } });
    doc.addEventListener('click', function (e) { if (menu.classList.contains('open') && !e.target.closest('.nav')) { setOpen(false); menu.setAttribute('inert', ''); } });
    (mq.addEventListener ? mq.addEventListener('change', syncInert) : mq.addListener(syncInert));
    syncInert();

    if (!('IntersectionObserver' in window)) return;
    var links = $$('[data-spy]');
    var map = {};
    links.forEach(function (a) { map[a.getAttribute('data-spy')] = a; });
    var sections = ['home', 'features', 'downloads', 'screenshots', 'security', 'faq'].map(function (id) { return doc.getElementById(id); }).filter(Boolean);
    var spyOf = { home: 'home', features: 'features', downloads: 'features', screenshots: 'screenshots', security: 'screenshots', faq: 'faq' };
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (en) {
        if (!en.isIntersecting) return;
        var key = spyOf[en.target.id];
        links.forEach(function (a) { var on = a === map[key]; a.classList.toggle('active', on); if (on) a.setAttribute('aria-current', 'true'); else a.removeAttribute('aria-current'); });
      });
    }, { rootMargin: '-45% 0px -50% 0px' });
    sections.forEach(function (s) { io.observe(s); });
  })();

  /* ---------- 3. reveal on scroll ---------- */
  (function () {
    var els = $$('.rv');
    if (reduce || !('IntersectionObserver' in window)) { els.forEach(function (el) { el.classList.add('in'); }); return; }
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (en) { if (en.isIntersecting) { en.target.classList.add('in'); io.unobserve(en.target); } });
    }, { rootMargin: '0px 0px -8% 0px', threshold: 0.08 });
    els.forEach(function (el) { io.observe(el); });
  })();

  /* ---------- 4. carousel + lightbox ---------- */
  (function () {
    var track = $('#g-track');
    if (!track) return;
    var prev = $('.g-prev'), next = $('.g-next');
    var step = function () { var li = $('li', track); return li ? li.getBoundingClientRect().width + 18 : 240; };
    // RTL: the start is at scrollLeft 0 and moving forward makes scrollLeft negative.
    function update() {
      var max = track.scrollWidth - track.clientWidth;
      var pos = Math.abs(track.scrollLeft);
      if (prev) prev.disabled = pos <= 2;
      if (next) next.disabled = pos >= max - 2;
    }
    var beh = reduce ? 'auto' : 'smooth';
    if (prev) prev.addEventListener('click', function () { track.scrollBy({ left: step(), behavior: beh }); });
    if (next) next.addEventListener('click', function () { track.scrollBy({ left: -step(), behavior: beh }); });
    track.addEventListener('scroll', function () { window.requestAnimationFrame(update); }, { passive: true });
    window.addEventListener('resize', update);
    update();

    var shots = $$('.shot', track);
    var lb = $('#lb'), img = $('.lb-img', lb), title = $('.lb-title', lb), count = $('.lb-count', lb);
    var lbPrev = $('.lb-prev', lb), lbNext = $('.lb-next', lb);
    var idx = 0, opener = null;
    var faNum = function (n) { return String(n).replace(/\d/g, function (d) { return '۰۱۲۳۴۵۶۷۸۹'[d]; }); };
    function show(i) {
      idx = (i + shots.length) % shots.length;
      var s = shots[idx], thumb = $('img', s);
      img.classList.add('loading');
      img.onload = function () { img.classList.remove('loading'); };
      img.src = s.getAttribute('data-full');
      img.alt = thumb.alt;
      title.textContent = $('.cap', s).textContent;
      count.textContent = faNum(idx + 1) + ' از ' + faNum(shots.length);
      // preload the neighbour
      var n = new Image(); n.src = shots[(idx + 1) % shots.length].getAttribute('data-full');
    }
    function open(i) {
      opener = doc.activeElement;
      lb.hidden = false;
      doc.body.style.overflow = 'hidden';
      show(i);
      $('.lb-close', lb).focus();
    }
    function close() {
      lb.hidden = true;
      doc.body.style.overflow = '';
      img.removeAttribute('src');
      if (opener) opener.focus();
    }
    shots.forEach(function (s, i) { s.addEventListener('click', function () { open(i); }); });
    $$('[data-close]', lb).forEach(function (el) { el.addEventListener('click', close); });
    lbPrev.addEventListener('click', function () { show(idx - 1); });
    lbNext.addEventListener('click', function () { show(idx + 1); });
    lb.addEventListener('keydown', function (e) {
      if (e.key === 'Escape') { e.preventDefault(); close(); }
      else if (e.key === 'ArrowLeft') { e.preventDefault(); show(idx + 1); }   // RTL: left = next
      else if (e.key === 'ArrowRight') { e.preventDefault(); show(idx - 1); }
      else if (e.key === 'Tab') {
        var f = $$('button', lb), first = f[0], last = f[f.length - 1];
        if (e.shiftKey && doc.activeElement === first) { e.preventDefault(); last.focus(); }
        else if (!e.shiftKey && doc.activeElement === last) { e.preventDefault(); first.focus(); }
      }
    });
    var x0 = null, y0 = null;
    lb.addEventListener('touchstart', function (e) { var t = e.changedTouches[0]; x0 = t.clientX; y0 = t.clientY; }, { passive: true });
    lb.addEventListener('touchend', function (e) {
      if (x0 === null) return;
      var t = e.changedTouches[0], dx = t.clientX - x0, dy = t.clientY - y0;
      x0 = null;
      if (Math.abs(dx) > 50 && Math.abs(dx) > Math.abs(dy)) show(dx > 0 ? idx + 1 : idx - 1); // RTL: swipe right = next
      else if (dy > 90 && Math.abs(dy) > Math.abs(dx)) close();                                 // swipe down closes
    }, { passive: true });
  })();

  /* ---------- 5. decorative globe ---------- */
  (function () {
    var cv = $('#globe');
    if (!cv || !cv.getContext) return;
    var ctx = cv.getContext('2d');
    var N = 620, pts = [], golden = Math.PI * (3 - Math.sqrt(5));
    for (var i = 0; i < N; i++) {
      var y = 1 - (i / (N - 1)) * 2, r = Math.sqrt(1 - y * y), th = golden * i;
      pts.push([Math.cos(th) * r, y, Math.sin(th) * r]);
    }
    var arcs = [[0.15, 1.1, 0.5], [2.2, 3.4, -0.4], [4.0, 5.3, 0.25]];
    var W = 0, H = 0, dpr = 1, rot = 0.6, running = false, visible = false, last = 0, raf = 0;
    function size() {
      var b = cv.getBoundingClientRect();
      dpr = Math.min(window.devicePixelRatio || 1, 2);
      W = b.width; H = b.height;
      cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      draw();
    }
    function proj(p, R, cx, cy) {
      var c = Math.cos(rot), s = Math.sin(rot);
      var x = p[0] * c + p[2] * s, z = -p[0] * s + p[2] * c, y = p[1];
      var t = -0.38, ct = Math.cos(t), st = Math.sin(t);
      var y2 = y * ct - z * st, z2 = y * st + z * ct;
      return [cx + x * R, cy + y2 * R, z2];
    }
    function sph(lon, lat) { return [Math.cos(lat) * Math.cos(lon), Math.sin(lat), Math.cos(lat) * Math.sin(lon)]; }
    function draw() {
      if (!W || !H) return;
      ctx.clearRect(0, 0, W, H);
      var R = Math.min(W, H) * 0.42, cx = W * 0.5, cy = H * 0.46;
      var g = ctx.createRadialGradient(cx, cy, R * 0.2, cx, cy, R * 1.25);
      g.addColorStop(0, 'rgba(61,123,255,0.20)'); g.addColorStop(0.75, 'rgba(61,123,255,0.06)'); g.addColorStop(1, 'rgba(61,123,255,0)');
      ctx.fillStyle = g; ctx.beginPath(); ctx.arc(cx, cy, R * 1.25, 0, 6.2832); ctx.fill();
      ctx.strokeStyle = 'rgba(46,230,255,0.35)'; ctx.lineWidth = 1.2;
      ctx.beginPath(); ctx.arc(cx, cy, R, 0, 6.2832); ctx.stroke();
      for (var i = 0; i < N; i++) {
        var q = proj(pts[i], R, cx, cy), z = q[2];
        if (z < -0.15) continue;
        var a = 0.12 + 0.7 * Math.max(0, z);
        ctx.fillStyle = z > 0.2 ? 'rgba(120,235,255,' + a + ')' : 'rgba(150,120,255,' + (a * 0.9) + ')';
        ctx.fillRect(q[0], q[1], 1.6, 1.6);
      }
      // a few glowing arcs between points on the front face
      ctx.lineWidth = 1.3;
      for (var k = 0; k < arcs.length; k++) {
        var A = arcs[k], steps = 28, started = false;
        ctx.beginPath();
        for (var j = 0; j <= steps; j++) {
          var f = j / steps, lon = A[0] + (A[1] - A[0]) * f, lat = A[2] + Math.sin(f * Math.PI) * 0.35;
          var p = sph(lon, lat), h = 1 + Math.sin(f * Math.PI) * 0.12;
          var q2 = proj([p[0] * h, p[1] * h, p[2] * h], R, cx, cy);
          if (q2[2] < 0) { started = false; continue; }
          if (!started) { ctx.moveTo(q2[0], q2[1]); started = true; } else ctx.lineTo(q2[0], q2[1]);
        }
        ctx.strokeStyle = k === 1 ? 'rgba(167,139,250,0.75)' : 'rgba(46,230,255,0.7)';
        ctx.stroke();
      }
    }
    function loop(t) {
      if (!running) return;
      raf = window.requestAnimationFrame(loop);
      if (t - last < 33) return; // ~30 fps is plenty for a slow spin
      var dt = last ? Math.min(t - last, 100) : 33;
      last = t;
      rot += dt * 0.00008;
      draw();
    }
    function sync() {
      var want = visible && !doc.hidden && !reduce;
      if (want && !running) { running = true; last = 0; raf = window.requestAnimationFrame(loop); }
      else if (!want && running) { running = false; window.cancelAnimationFrame(raf); }
    }
    if ('IntersectionObserver' in window) {
      new IntersectionObserver(function (en) { visible = en[0].isIntersecting; sync(); }).observe(cv);
    } else { visible = true; }
    doc.addEventListener('visibilitychange', sync);
    var rt; window.addEventListener('resize', function () { clearTimeout(rt); rt = setTimeout(size, 150); });
    size(); sync();
  })();
})();
