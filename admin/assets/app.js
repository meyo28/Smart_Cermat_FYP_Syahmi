// SmartCermat admin: small helpers. No frameworks; the page works without most of this.
(function () {
  'use strict';

  // Ask before doing something that cannot be undone: <form data-confirm="Delete this?">
  document.addEventListener('submit', function (ev) {
    var msg = ev.target.getAttribute && ev.target.getAttribute('data-confirm');
    if (msg && !window.confirm(msg)) {
      ev.preventDefault();
    }
  });

  // Open or close the sidebar on small screens: <button data-toggle="#sidebar">
  document.addEventListener('click', function (ev) {
    var btn = ev.target.closest && ev.target.closest('[data-toggle]');
    if (btn) {
      var target = document.querySelector(btn.getAttribute('data-toggle'));
      if (target) { target.classList.toggle('open'); }
    }
  });

  // Show or hide a secret: <button data-reveal="#token" data-secret="...">
  document.addEventListener('click', function (ev) {
    var btn = ev.target.closest && ev.target.closest('[data-reveal]');
    if (!btn) { return; }
    var box = document.querySelector(btn.getAttribute('data-reveal'));
    if (!box) { return; }
    var shown = box.getAttribute('data-shown') === '1';
    box.textContent = shown ? box.getAttribute('data-mask') : box.getAttribute('data-secret');
    box.setAttribute('data-shown', shown ? '0' : '1');
    btn.textContent = shown ? 'Show' : 'Hide';
  });

  // Copy: <button data-copy="#token">
  document.addEventListener('click', function (ev) {
    var btn = ev.target.closest && ev.target.closest('[data-copy]');
    if (!btn) { return; }
    var box = document.querySelector(btn.getAttribute('data-copy'));
    var text = box ? box.getAttribute('data-secret') : '';
    if (text && navigator.clipboard) {
      navigator.clipboard.writeText(text).then(function () {
        var old = btn.textContent; btn.textContent = 'Copied';
        setTimeout(function () { btn.textContent = old; }, 1400);
      });
    }
  });

  // ---- article preview: same rules as the app --------------------------------
  //   blank line = new paragraph, "## " = heading, "- " = bullet, **bold**
  function esc(s) {
    return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  }
  function inline(s) {
    return esc(s).replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>');
  }
  function render(text) {
    var out = [], list = [], para = [];
    function flushPara() { if (para.length) { out.push('<p>' + inline(para.join(' ')) + '</p>'); para = []; } }
    function flushList() { if (list.length) { out.push('<ul>' + list.map(function (i) { return '<li>' + inline(i) + '</li>'; }).join('') + '</ul>'); list = []; } }
    text.replace(/\r/g, '').split('\n').forEach(function (raw) {
      var line = raw.trim();
      if (line === '') { flushPara(); flushList(); return; }
      if (line.indexOf('## ') === 0) { flushPara(); flushList(); out.push('<h4>' + inline(line.slice(3)) + '</h4>'); return; }
      if (line.indexOf('- ') === 0) { flushPara(); list.push(line.slice(2)); return; }
      flushList(); para.push(line);
    });
    flushPara(); flushList();
    return out.join('');
  }
  var source = document.querySelector('[data-preview-source]');
  var target = document.querySelector('[data-preview-target]');
  if (source && target) {
    var titleBox = document.querySelector('[data-preview-title]');
    var update = function () {
      var html = render(source.value);
      var title = titleBox && titleBox.value ? '<h3>' + esc(titleBox.value) + '</h3>' : '';
      target.innerHTML = html || title ? title + html : '<p class="placeholder">The article will appear here as you type.</p>';
    };
    source.addEventListener('input', update);
    if (titleBox) { titleBox.addEventListener('input', update); }
    update();
  }

  // ---- loan plan rows: add and remove ----------------------------------------
  var addBtn = document.querySelector('[data-add-row]');
  var rows = document.querySelector('[data-rows]');
  var tpl = document.querySelector('#provider-template');
  if (addBtn && rows && tpl) {
    addBtn.addEventListener('click', function () {
      var index = rows.querySelectorAll('.provider-row').length;
      var html = tpl.innerHTML.replace(/__i__/g, String(index + 1000 + Math.floor(Math.random() * 1000)));
      rows.insertAdjacentHTML('beforeend', html);
    });
    rows.addEventListener('click', function (ev) {
      var rm = ev.target.closest('[data-remove-row]');
      if (rm) { rm.closest('.provider-row').remove(); }
    });
  }
})();
