(() => {
  'use strict';

  const MODDIR = '/data/adb/modules/enreztweak';
  const TOKEN = new URLSearchParams(location.search).get('token') || '';
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
  const state = { status: null, debMode: 'safe', deb: [], busy: false };

  const shq = (s) => "'" + String(s).replace(/'/g, "'\\''") + "'";

  function parseJSON(out) {
    const base = String(out || '').replace(/\r/g, '').trim();
    if (!base) return null;
    const variants = [
      base,
      base.replace(/\n/g, ' '),
      base.replace(/[\n\t]/g, ' '),
      base.replace(/[\u0000-\u001F\u007F]/g, ' '),
    ];
    for (const text of variants) {
      for (let start = 0; start < text.length; start++) {
        const open = text[start];
        if (open !== '{' && open !== '[') continue;
        const close = open === '{' ? '}' : ']';
        let depth = 0;
        let inString = false;
        let escaped = false;
        for (let i = start; i < text.length; i++) {
          const ch = text[i];
          if (inString) {
            if (escaped) escaped = false;
            else if (ch === '\\') escaped = true;
            else if (ch === '"') inString = false;
            continue;
          }
          if (ch === '"') { inString = true; continue; }
          if (ch === open) depth++;
          else if (ch === close) {
            depth--;
            if (depth === 0) {
              try {
                const parsed = JSON.parse(text.slice(start, i + 1));
                if (parsed && typeof parsed === 'object' && Object.prototype.hasOwnProperty.call(parsed, 'ok')) return parsed;
              } catch (e) { /* try next start */ }
              break;
            }
          }
        }
      }
    }
    const lines = base.split('\n').filter(Boolean);
    for (let i = lines.length - 1; i >= 0; i--) {
      try { return JSON.parse(lines[i]); } catch (e) { /* keep looking */ }
    }
    return null;
  }

  const JNI_BRIDGE_ERROR = 'Failed to connect to the JNI bridge. Open the module from KernelSU/WebUI X, or use Magisk Action -> WebUI.';

  async function bridge(cmd, ...args) {
    if (window.ksu && typeof window.ksu.exec === 'function') {
      const line = `sh ${shq(MODDIR + '/bin/et')} api ${shq(cmd)}` + args.map((a) => ' ' + shq(a)).join('');
      try {
        const r = await window.ksu.exec(line);
        const out = typeof r === 'string' ? r : (r && (r.stdout || r.output)) || '';
        const j = parseJSON(out);
        return j || { ok: false, message: out || 'Failed to connect to the JNI bridge: empty response' };
      } catch (e) {
        return { ok: false, message: 'Failed to connect to the JNI bridge: ' + String(e) };
      }
    }
    if (!TOKEN) {
      return { ok: false, message: JNI_BRIDGE_ERROR };
    }
    const q = new URLSearchParams({ token: TOKEN, cmd, args: args.join('\x1f') });
    const ctl = new AbortController();
    const timer = setTimeout(() => ctl.abort(), 120000);
    try {
      const r = await fetch('/cgi-bin/api?' + q.toString(), {
        method: 'GET',
        headers: { Accept: 'application/json' },
        signal: ctl.signal,
        cache: 'no-store',
      });
      const text = (await r.text()).trim();
      if (!text) {
        return { ok: false, message: `Empty response from the WebUI bridge (HTTP ${r.status}).` };
      }
      const parsed = parseJSON(text);
      if (parsed) return parsed;
      return { ok: false, message: `Invalid JSON from the WebUI bridge (HTTP ${r.status}): ${text.slice(0, 300)}` };
    } catch (e) {
      return { ok: false, message: 'Failed to connect to the WebUI bridge: ' + e.message };
    } finally {
      clearTimeout(timer);
    }
  }

  function fmtKB(kb) {
    const n = Number(kb) || 0;
    if (n >= 1048576) return (n / 1048576).toFixed(1) + ' GB';
    if (n >= 1024) return Math.round(n / 1024) + ' MB';
    return n + ' KB';
  }

  function toast(message, kind = '', ms = 3600) {
    const el = $('#toast');
    el.textContent = message;
    el.className = 'toast ' + kind;
    el.hidden = false;
    clearTimeout(toast._t);
    if (ms > 0) toast._t = setTimeout(() => { el.hidden = true; }, ms);
  }

  function setBusy(on) {
    state.busy = on;
    document.body.style.cursor = on ? 'progress' : '';
    document.body.classList.toggle('busy', on);
    $$('button').forEach((b) => { b.disabled = on; });
  }

  function actionLabel(cmd, args) {
    const labels = {
      optimize: 'Optimize now', 'ram-free': 'Free RAM', 'ram-trim': 'Trim storage',
      'ram-zram': 'ZRAM', 'ram-status': 'RAM details', profile: 'Profile',
      custom: 'Custom caps', 'gpu-mode': 'GPU cap', 'gpu-custom': 'GPU cap',
      demand: 'Demand boost', 'ram-profile': 'RAM profile', 'battery-profile': 'Battery profile',
      'thermal-relax': 'Thermal relax', 'deb-safe': 'Debloat safe', 'deb-selected': 'Debloat selected',
      'deb-restore': 'Debloat restore', 'deb-bgstop': 'Stop background', 'update': 'Update',
      'font-inter': 'Inter font', 'font-restore': 'Remove font', 'emoji-twemoji': 'Twemoji',
      'emoji-off': 'Remove emoji', 'island-install': 'Island install', 'island-open': 'Island open',
      'island-stop': 'Island stop', 'island-uninstall': 'Island uninstall', 'iris-ask': 'Iris',
      'display': 'Display', 'vulkan': 'Vulkan', 'thermal': 'Thermal guard', 'autoswitch': 'Auto switch',
    };
    return labels[cmd] || cmd + (args && args.length ? ' ' + args.join(' ') : '');
  }

  function recordAction(label, r) {
    const el = $('#last-action');
    const when = $('#updated');
    const message = (r && (r.message || r.report)) || (r && r.ok ? 'Done' : 'No response');
    if (el) {
      el.textContent = `${label}: ${String(message).split('\n')[0]}`;
      el.className = 'note last-action';
    }
    if (when) when.textContent = new Date().toLocaleTimeString();
  }

  async function run(cmd, ...args) {
    if (state.busy) return { ok: false, message: 'Another action is still running' };
    const label = actionLabel(cmd, args);
    setBusy(true);
    toast(`Running ${label}…`, 'info', 0);
    let r;
    try {
      r = await bridge(cmd, ...args);
    } finally {
      setBusy(false);
    }
    const ok = !!(r && r.ok);
    const first = (r && (r.message || r.report)) ? String(r.message || r.report).split('\n')[0] : (ok ? 'Done' : 'Action failed');
    toast(`${label}: ${first}`, ok ? 'good' : 'bad', 6000);
    recordAction(label, r);
    await refresh();
    return r;
  }

  function confirmAction(title, text) {
    return new Promise((resolve) => {
      const modal = $('#modal');
      $('#modal-title').textContent = title;
      $('#modal-text').textContent = text;
      modal.hidden = false;
      const done = (v) => {
        modal.hidden = true;
        $('#modal-ok').onclick = null;
        $('#modal-cancel').onclick = null;
        resolve(v);
      };
      $('#modal-ok').onclick = () => done(true);
      $('#modal-cancel').onclick = () => done(false);
    });
  }

  function renderStatus(s) {
    state.status = s;
    const ok = s && s.ok !== false;
    const pill = $('#pill');
    pill.className = 'pill ' + (ok ? 'ok' : 'bad');
    $('#pill-text').textContent = ok ? (s.daemon_running ? 'live' : 'idle') : 'offline';

    $('#device').textContent = ok
      ? `${s.soc} · ${s.rom} · ${s.root} · ${s.gpu}`
      : (s && s.message) || 'backend not reachable';

    $('#stat-cap').textContent = ok ? `${s.cap}%` : '—';
    $('#stat-temp').textContent = ok ? `${s.temp}°` : '—';
    $('#stat-batt').textContent = ok ? `${s.battery}%` : '—';
    $('#stat-ram').textContent = ok ? fmtKB(s.free_kb) : '—';

    $('#effective').textContent = ok ? `${s.profile} / ${s.effective}` : '—';
    $('#daemon').textContent = ok ? (s.daemon_running ? 'daemon running' : 'daemon stopped') : '—';

    const live = $('#live');
    if (live) {
      const rows = ok ? [
        ['Enabled', s.enabled ? 'yes' : 'no'],
        ['Profile', s.profile],
        ['Effective', `${s.effective} · ${s.cap}%`],
        ['CPU cap', `${s.cap}%`],
        ['GPU mode', s.gpu_mode],
        ['Thermal guard', s.thermal_guard ? 'on' : 'off'],
        ['Auto switch', s.auto_switch ? 'on' : 'off'],
        ['Vulkan UI', s.vulkan ? 'on (reboot)' : 'off'],
        ['Font', s.font],
        ['Emoji', s.emoji],
        ['Dynamic Island', s.island],
        ['Screen mode', s.display || 'off'],
        ['Debloat', s.debloat],
        ['Battery', `${s.battery}% · ${s.temp}°C`],
      ] : [['Status', (s && s.message) || 'unavailable']];
      const liveSig = JSON.stringify(rows);
      if (live._sig !== liveSig) {
        live.innerHTML = rows.map(([k, v]) => `<dt>${k}</dt><dd>${escapeHTML(String(v))}</dd>`).join('');
        live._sig = liveSig;
      }
    }

    const clusters = $('#clusters');
    if (clusters) {
      const list = (ok && Array.isArray(s.clusters)) ? s.clusters : [];
      const clusterSig = JSON.stringify(list);
      if (clusters._sig !== clusterSig) {
        clusters.innerHTML = list.length ? list.map((c) => {
          const pct = c.max > 0 ? Math.min(100, Math.round((c.cur / c.max) * 100)) : 0;
          const mhz = (n) => Math.round(Number(n) / 1000);
          return `<div class="cluster"><b>${escapeHTML(c.name)}</b>` +
            `<span class="bar"><i style="width:${pct}%"></i></span>` +
            `<span class="num">${mhz(c.cur)}/${mhz(c.max)} MHz</span></div>`;
        }).join('') : '<span class="hint">no cpufreq nodes found</span>';
        clusters._sig = clusterSig;
      }
    }

    if (ok) {
      $$('.profile').forEach((b) => b.classList.toggle('active', b.dataset.profile === s.profile));
      $('#sw-auto').checked = !!s.auto_switch;
      $('#sw-thermal').checked = !!s.thermal_guard;
      $('#sw-vulkan').checked = !!s.vulkan;
      const gm = $('#gpu-mode');
      if (gm && s.gpu_mode) {
        const has = Array.from(gm.options).some((o) => o.value === String(s.gpu_mode));
        if (!has) {
          const o = document.createElement('option');
          o.value = String(s.gpu_mode); o.textContent = `Custom (${s.gpu_mode})`;
          gm.appendChild(o);
        }
        gm.value = String(s.gpu_mode);
      }
      $('#font-state').textContent = s.font || 'none';
      $('#emoji-state').textContent = s.emoji || 'none';
      $('#island-state').textContent = s.island || 'no';
      $('#display-state').textContent = s.display || 'off';
      const demand = $('#sw-demand'); if (demand) demand.checked = s.demand !== false;
      const relax = $('#sw-thermal-relax'); if (relax) relax.checked = !!s.thermal_relax;
      const rp = $('#ram-profile'); if (rp && s.ram_profile) rp.value = s.ram_profile;
      const bp = $('#battery-profile'); if (bp && s.battery_profile) bp.value = s.battery_profile;
      const ua = $('#sw-update-auto'); if (ua && typeof s.update_auto !== 'undefined') ua.checked = !!s.update_auto;
      const ui = $('#sw-update-install'); if (ui && typeof s.update_install_auto !== 'undefined') ui.checked = !!s.update_install_auto;
    }
  }

  function escapeHTML(s) {
    return s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  }

  async function refresh() {
    const s = await bridge('status');
    if (!s || s.ok === false || !s.version || !s.soc) {
      renderStatus({ ok: false, message: (s && s.message) || 'Unexpected status payload from the WebUI bridge.' });
      return;
    }
    renderStatus(s);
    const when = $('#updated');
    if (when) when.textContent = 'updated ' + new Date().toLocaleTimeString();
  }

  async function loadDebloat() {
    const r = await bridge('debloat-list', state.debMode);
    state.deb = (r && r.ok && Array.isArray(r.packages)) ? r.packages : [];
    renderDebloat();
  }

  function renderDebloat() {
    const q = ($('#deb-search').value || '').toLowerCase();
    const list = state.deb.filter((p) => !q || (p.package + ' ' + p.note + ' ' + p.category).toLowerCase().includes(q));
    const box = $('#deb-list');
    $('#deb-count').textContent = `${list.length} shown · ${state.deb.length} in list`;
    box.innerHTML = list.map((p, i) => `
      <label class="deb-row">
        <input type="checkbox" data-pkg="${escapeHTML(p.package)}">
        <span><span class="pkg">${escapeHTML(p.package)}</span><span class="desc">${escapeHTML(p.note || p.category)}</span></span>
        <span class="badge ${p.risk}">${escapeHTML(p.risk)}</span>
      </label>`).join('') || '<p class="note">No packages in this list.</p>';
  }

  async function loadReport() {
    const r = await bridge('report');
    $('#report').textContent = (r && (r.report || r.message)) || '—';
  }

  async function loadLog() {
    const r = await bridge('log');
    $('#log').textContent = (r && (r.message || r.report)) || '—';
  }

  function showTab(name) {
    $$('.view').forEach((v) => { v.hidden = v.dataset.view !== name; });
    $$('.tab').forEach((t) => t.classList.toggle('active', t.dataset.tab === name));
    location.hash = name;
    if (name === 'debloat') loadDebloat();
    if (name === 'report') { loadReport(); loadLog(); }
    if (name === 'iris') bridge('iris-status').then((r) => { $('#iris-state').textContent = r.ok ? 'ready' : 'not configured'; });
    if (name === 'ram') bridge('ram-status').then((r) => { if (r.ok) $('#ram-detail').textContent = r.message || ''; });
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }

  function selectedPackages() {
    return $$('#deb-list input[type=checkbox]:checked').map((c) => c.dataset.pkg);
  }

  async function onAction(action) {
    switch (action) {
      case 'ram-free': return run('ram-free');
      case 'ram-trim': return run('ram-trim');
      case 'ram-zram': return run('ram-zram');
      case 'ram-status': {
        const r = await bridge('ram-status');
        $('#ram-detail').textContent = (r && (r.message || r.report)) || '—';
        return r;
      }
      case 'optimize': return run('optimize');
      case 'gpu-custom': {
        const v = Number($('#gpu-custom').value);
        if (!Number.isInteger(v) || v < 10 || v > 100) { toast('GPU cap must be 10-100%', 'bad'); return; }
        return run('gpu-mode', String(v));
      }
      case 'update-check': { const r = await run('update', 'check'); showTab('report'); return r; }
      case 'update-install': return run('update', 'install');
      case 'report': await loadReport(); showTab('report'); return;
      case 'log': await loadLog(); showTab('report'); return;
      case 'panic': {
        if (!await confirmAction('Panic restore', 'Restore every stock value and stop the daemon? Your profile choice is kept.')) return;
        return run('panic');
      }
      case 'apply-custom': {
        const idle = $('#cap-idle').value, load = $('#cap-load').value, game = $('#cap-game').value;
        return run('custom', idle, load, game);
      }
      case 'deb-safe': {
        if (!await confirmAction('Disable all safe packages', 'This disables every installed package marked safe. It is reversible.')) return;
        const r = await run('debloat-apply', 'safe');
        await loadDebloat();
        return r;
      }
      case 'deb-selected': {
        const pkgs = selectedPackages();
        if (!pkgs.length) { toast('Select at least one package', 'bad'); return; }
        if (!await confirmAction('Disable selected', `Disable ${pkgs.length} package(s)? This is reversible.`)) return;
        const r = await run('debloat-apply-pkgs', pkgs.join(','));
        await loadDebloat();
        return r;
      }
      case 'deb-restore': {
        if (!await confirmAction('Restore all', 'Re-enable every package this module disabled?')) return;
        const r = await run('debloat-restore');
        await loadDebloat();
        return r;
      }
      case 'deb-bgstop': return run('debloat-bgstop');
      case 'font-inter': {
        if (!await confirmAction('Apply Inter', 'Overlay Inter on the system sans-serif font? Reboot required. Remove it any time.')) return;
        return run('font', 'inter');
      }
      case 'font-restore': return run('font', 'restore');
      case 'font-custom': {
        const p = $('#font-path').value.trim();
        if (!p) { toast('Enter a font path', 'bad'); return; }
        return run('font', 'custom', p);
      }
      case 'emoji-twemoji': {
        if (!await confirmAction('Apply Twemoji', 'Overlay Twemoji on the system emoji font? Reboot required.')) return;
        return run('emoji', 'twemoji');
      }
      case 'emoji-off': return run('emoji', 'off');
      case 'emoji-custom': {
        const p = $('#emoji-path').value.trim();
        if (!p) { toast('Enter an emoji font path', 'bad'); return; }
        return run('emoji', 'custom', p);
      }
      case 'island-install': {
        if (!await confirmAction('Install EnreZ Island', 'Install the bundled EnreZ Island overlay? No download, no network.')) return;
        return run('island', 'enrez');
      }
      case 'island-open': return run('island-open');
      case 'island-stop': return run('island-stop');
      case 'oled-on': return run('display', 'oled', 'on');
      case 'oled-off': return run('display', 'oled', 'off');
      case 'auto-on': return run('display', 'auto', 'on');
      case 'auto-off': return run('display', 'auto', 'off');
      case 'brightness-apply': {
        const v = ($('#brightness-pct').value || '').trim();
        if (!v) { toast('Type 0-100 first', 'bad'); return; }
        return run('display', 'set', 'brightness', v);
      }
      case 'display-status': {
        const r = await bridge('display', 'status');
        $('#display-detail').textContent = (r && (r.message || r.report)) || '—';
        return r;
      }
      case 'device-check': {
        const r = await bridge('device-check');
        $('#device-check').textContent = (r && (r.message || r.report)) || '—';
        return r;
      }
      case 'island-uninstall': {
        if (!await confirmAction('Uninstall EnreZ Island', 'Remove the bundled island app and its overlay permission? Your other apps are not touched.')) return;
        return run('island-uninstall');
      }
      case 'iris-ask': {
        const q = $('#iris-q').value.trim();
        if (!q) { toast('Type a question first', 'bad'); return; }
        $('#iris-a').textContent = 'thinking…';
        const r = await bridge('iris-ask', q);
        $('#iris-a').textContent = (r && (r.message || r.report)) || 'No answer.';
        return r;
      }
      default: return;
    }
  }

  document.addEventListener('click', async (e) => {
    const tab = e.target.closest('.tab');
    if (tab) { showTab(tab.dataset.tab); return; }

    const prof = e.target.closest('.profile');
    if (prof) {
      const name = prof.dataset.profile;
      const r = await run('profile', name);
      if (r && r.ok) {
        const note = name === 'performance' ? 'Full power. Watch the temperature.' :
          name === 'battery' ? 'Capped for battery life.' : 'Smart switching is active.';
        const detail = String(r.message || '').split('\n')[0];
        toast(detail ? `${note} ${detail}` : note, 'good', 6000);
      }
      return;
    }

    const act = e.target.closest('[data-action]');
    if (act) { await onAction(act.dataset.action); return; }

    const chip = e.target.closest('.chip');
    if (chip) {
      $$('.chip').forEach((c) => c.classList.toggle('active', c === chip));
      state.debMode = chip.dataset.mode;
      await loadDebloat();
    }
  });

  document.addEventListener('change', async (e) => {
    const t = e.target;
    if (t.id === 'sw-auto') return run('autoswitch', t.checked ? 'on' : 'off');
    if (t.id === 'sw-thermal') return run('thermal', t.checked ? 'on' : 'off');
    if (t.id === 'sw-demand') return run('demand', t.checked ? 'on' : 'off');
    if (t.id === 'sw-thermal-relax') {
      if (t.checked && !await confirmAction('Thermal relax', 'This raises the module backoff to 85°C and emergency to 92°C. Vendor thermal trips are not changed. Continue?')) { t.checked = false; return; }
      return run('thermal-relax', t.checked ? 'on' : 'off');
    }
    if (t.id === 'ram-profile') return run('ram-profile', t.value);
    if (t.id === 'battery-profile') return run('battery-profile', t.value);
    if (t.id === 'sw-update-auto') return run('update', 'auto', t.checked ? 'on' : 'off');
    if (t.id === 'sw-update-install') return run('update', 'install-auto', t.checked ? 'on' : 'off');
    if (t.id === 'sw-vulkan') {
      if (t.checked && !await confirmAction('Vulkan UI', 'Experimental. If the UI breaks, reboot and hold Volume Down for Safe Mode, or run et vulkan off.')) {
        t.checked = false; return;
      }
      return run('vulkan', t.checked ? 'on' : 'off');
    }
    if (t.id === 'gpu-mode') return run('gpu-mode', t.value);
    if (t.id === 'refresh-mode') return run('display', 'refresh', t.value);
    if (t.id === 'color-mode') return run('display', 'color', t.value);
    if (t.id === 'night-mode') return run('display', 'night', t.value);
    if (t.id === 'temp-mode') return run('display', 'temp', t.value);
  });

  document.addEventListener('input', (e) => {
    if (e.target.id === 'cap-idle') $('#out-idle').textContent = e.target.value + '%';
    if (e.target.id === 'cap-load') $('#out-load').textContent = e.target.value + '%';
    if (e.target.id === 'cap-game') $('#out-game').textContent = e.target.value + '%';
    if (e.target.id === 'deb-search') renderDebloat();
  });

  const initial = (location.hash || '#home').slice(1);
  showTab(['home', 'tune', 'ram', 'debloat', 'look', 'iris', 'advanced', 'report'].includes(initial) ? initial : 'home');
  refresh();
  setInterval(() => { if (!document.hidden && !state.busy) refresh(); }, 2000);
  document.addEventListener('visibilitychange', () => { if (!document.hidden && !state.busy) refresh(); });
})();
