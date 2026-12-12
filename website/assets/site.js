// GlanceDict website: the panel settings demo, the key presses and the main-window tabs.
(function () {
  'use strict';

  // Entries as the app shows them: the online source's result, copied from the app.
  var ENTRIES = {
    glance: {
      source: 'online', head: 'glance', saved: true,
      ipa: ['英 /ɡlɑːns/', '美 /ɡlæns/'],
      senses: [['v.', '一瞥，看一眼；浏览；击中.......后弹开，擦过；反光， 闪烁；（球类运动用语）轻擦，轻抹（球，以调整其方向）；斜击（球）；提到，影射'],
        ['n.', '一瞥，很快的一看；（光的）闪烁，闪耀；（板球）斜击；（铅、铜或其他金属的）辉矿类，硫化矿类；<文>（光的）闪烁，闪耀'],
        ['', '【名】 （Glance） （美、俄、澳）格兰斯（人名）']],
      related: [['复数', 'glances'], ['第三人称单数', 'glances'], ['现在分词', 'glancing'], ['过去式', 'glanced'], ['过去分词', 'glanced']],
      examples: [['She shot him an angry <em>glance</em>.', '她很生气，瞪了他一眼。'], ['She shot him a sideways <em>glance</em>.', '她从眼角瞥了他一眼。'], ['His angry <em>glance</em> said it all.', '他那愤愤的一瞥就道出了一切。']]
    },
    sentence: {
      source: 'translate', head: 'Reading should feel like a walk, not a series of interruptions.',
      translation: '阅读应该像散步一样，而不是被打断。'
    }
  };
  var SOURCES = [['online', '在线', '英汉'], ['system', '系统', '英英'], ['offline', '离线', 'ECDICT']];

  function esc(s) { return String(s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }
  function posClass(p) { return /^a/.test(p) ? 'adj' : /^v/.test(p) ? 'v' : ''; }

  function renderPanel(el, key, opts) {
    var e = ENTRIES[key];
    opts = opts || {};
    var rail, main;
    if (e.source === 'translate') {
      rail = '<span class="on">在线<small>翻译</small></span>';
      main = '<p class="p-trans">' + esc(e.head) + '</p><p class="p-trans-cn">' + esc(e.translation) + '</p><span class="p-copy">复制译文</span>';
    } else {
      rail = SOURCES.map(function (s) { return '<span' + (s[0] === e.source ? ' class="on"' : '') + '>' + s[1] + '<small>' + s[2] + '</small></span>'; }).join('');
      main = '<div class="p-hw"><b>' + esc(e.head) + '</b><button class="p-save" type="button" aria-pressed="' + !!e.saved + '">' + (e.saved ? '已加入' : '加入生词本') + '</button></div>' +
        e.ipa.map(function (x) { return '<p class="p-ipa">' + esc(x) + '</p>'; }).join('') +
        e.senses.map(function (s) { return '<div class="p-sense"><i class="' + posClass(s[0]) + '">' + esc(s[0]) + '</i><span>' + esc(s[1]) + '</span></div>'; }).join('') +
        (e.en ? '<div class="p-sense"><span class="p-en">' + esc(e.en) + '</span></div>' : '') +
        (e.related ? '<p class="p-label">同根词</p>' + e.related.map(function (r) { return '<div class="p-sense"><span>' + esc(r[0]) + '　' + esc(r[1]) + '</span></div>'; }).join('') : '') +
        (e.examples ? '<p class="p-label">例句</p>' + e.examples.map(function (x) { return '<p class="p-ex">' + x[0] + '</p><p class="p-ex-cn">' + esc(x[1]) + '</p>'; }).join('') : '');
    }
    el.innerHTML =
      '<div class="panel-top"><button class="panel-x" type="button" aria-label="关闭" data-close><svg viewBox="0 0 12 12" width="11" height="11" aria-hidden="true"><path d="M2 2l8 8M10 2l-8 8" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg></button><span class="panel-grip" aria-hidden="true"></span>' +
      '<button class="panel-pin" type="button" aria-pressed="' + !!opts.pinned + '" data-pin>' + (opts.pinned ? '已固定' : '固定') + '</button></div>' +
      '<div class="panel-search"><svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.6" aria-hidden="true"><circle cx="7" cy="7" r="5"/><path d="M11 11l3.5 3.5" stroke-linecap="round"/></svg><span>' + esc(e.head) + '</span></div>' +
      '<div class="panel-body"><div class="panel-rail">' + rail + '</div><div class="panel-main">' + main + '</div></div>' +
      '<div class="panel-foot"><span>查过 5 次</span><span>在主窗口打开 →</span></div>';
    el.querySelectorAll('.p-save').forEach(function (b) {
      b.addEventListener('click', function () {
        var on = b.getAttribute('aria-pressed') !== 'true';
        b.setAttribute('aria-pressed', on); b.textContent = on ? '已加入' : '加入生词本';
        e.saved = on;
      });
    });
  }

  // ---------- Keys on the page press down with the real ones ----------
  var keys = document.querySelectorAll('[data-key]');
  function flash(name) {
    keys.forEach(function (k) { if (k.dataset.key === name) { k.classList.add('is-down'); setTimeout(function () { k.classList.remove('is-down'); }, 160); } });
  }
  document.addEventListener('keydown', function (ev) {
    if (ev.altKey) flash('Alt');
    if (ev.altKey && (ev.code === 'KeyD' || ev.code === 'KeyA')) flash(ev.code);
  });
  document.addEventListener('copy', function () { flash('copy'); });

  // ---------- Showcase: the panel and its settings ----------
  var demo = document.querySelector('[data-panel="demo"]');
  var state = { size: 14, kind: 'word', theme: 'light', pin: 'off' };
  function drawDemo() {
    renderPanel(demo, state.kind === 'word' ? 'glance' : 'sentence', { pinned: state.pin === 'on' });
    demo.style.setProperty('--fs', state.size + 'px');
    demo.style.width = Math.round(330 * state.size / 14) + 'px';
    demo.classList.toggle('dark', state.theme === 'dark');
  }
  if (demo) {
    drawDemo();
    var out = document.querySelector('[data-size-out]');
    document.querySelectorAll('[data-ctl]').forEach(function (c) {
      var name = c.dataset.ctl;
      if (c.type === 'range') {
        c.addEventListener('input', function () { state.size = +c.value; out.textContent = c.value + ' pt'; drawDemo(); });
        return;
      }
      c.addEventListener('click', function () {
        state[name] = c.dataset.v;
        c.parentElement.querySelectorAll('button').forEach(function (b) { b.setAttribute('aria-pressed', b === c); });
        drawDemo();
      });
    });
    demo.addEventListener('click', function (ev) {
      var pin = ev.target.closest('[data-pin]');
      if (!pin) return;
      state.pin = state.pin === 'on' ? 'off' : 'on';
      document.querySelectorAll('[data-ctl="pin"]').forEach(function (b) { b.setAttribute('aria-pressed', b.dataset.v === state.pin); });
      drawDemo();
    });
  }

  // ---------- Main window tabs ----------
  var tabs = document.querySelectorAll('[data-tabs] button');
  var shots = document.querySelectorAll('.stage-tabs .win');
  var caption = document.querySelector('[data-tab-caption]');
  tabs.forEach(function (tab, i) {
    tab.addEventListener('click', function () {
      tabs.forEach(function (t, j) { t.setAttribute('aria-selected', String(i === j)); });
      shots.forEach(function (img, j) { img.classList.toggle('is-active', i === j); img.setAttribute('aria-hidden', String(i !== j)); });
      caption.textContent = tab.dataset.caption;
    });
    tab.addEventListener('keydown', function (e) {
      if (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return;
      var next = tabs[(i + (e.key === 'ArrowRight' ? 1 : tabs.length - 1)) % tabs.length];
      next.focus(); next.click();
    });
  });

  // ---------- Bar hairline once the page scrolls ----------
  var bar = document.querySelector('[data-bar]');
  function onScroll() { bar.classList.toggle('is-scrolled', window.scrollY > 24); }
  window.addEventListener('scroll', onScroll, { passive: true }); onScroll();
})();
