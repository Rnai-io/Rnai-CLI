/* Scholar WebApp Shared UI Shell — สอดคล้องกับ Mobile App (Material 3 · STOU Green–Gold)
   - แถบเมนูล่าง (SVG icons) สำหรับจอมือถือ
   - ปุ่มตั้งค่า 2 แท็บ (UX/UI + บัญชี/รหัสเข้าใช้) มุมขวาบน
   - ปุ่มสถานะออนไลน์/รหัสเข้าใช้ + Toast Notification + รองรับภาษา TH/EN */
(function () {
  const path = location.pathname.replace(/\/+$/, '') || '/';
  const page = /catalog/.test(path) ? 'catalog' : /guide/.test(path) ? 'guide' : 'scholar';
  document.body.classList.add('page-' + page);

  let meta = document.querySelector('meta[name="theme-color"]');
  if (!meta) { meta = document.createElement('meta'); meta.name = 'theme-color'; document.head.appendChild(meta); }
  meta.content = '#0B4727';
  const vp = document.querySelector('meta[name="viewport"]');
  if (vp && !/viewport-fit/.test(vp.content)) vp.content += ', viewport-fit=cover';

  // ── SVG Icons (Material-style matching Flutter App) ──
  const ICONS = {
    settings: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.6.85 1 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/></svg>',
    chat: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/></svg>',
    catalog: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 3h6a4 4 0 0 1 4 4v14a3 3 0 0 0-3-3H2z"/><path d="M22 3h-6a4 4 0 0 0-4 4v14a3 3 0 0 1 3-3h7z"/></svg>',
    guide: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M22 10v6M2 10l10-5 10 5-10 5z"/><path d="M6 12v5c3 3 9 3 12 0v-5"/></svg>',
    history: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="7"/><line x1="21" y1="21" x2="16.65" y2="16.65"/><path d="M11 8v3l2 1.5"/></svg>'
  };

  // ── Toast Helper ──
  const toastEl = document.createElement('div');
  toastEl.className = 'stou-toast';
  toastEl.setAttribute('role', 'status');
  document.body.appendChild(toastEl);
  let toastTimer = null;
  window.scholarToast = function (msg) {
    toastEl.textContent = msg;
    toastEl.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toastEl.classList.remove('show'), 2200);
  };

  // ── UX/UI Preferences (Single Source of Truth) ──
  const PREFS_KEY = 'scholarUiPrefs';
  const defaultPrefs = { theme: 'system', fontScale: 1.0, compact: false, lang: 'th' };
  function loadPrefs() {
    try {
      const raw = JSON.parse(localStorage.getItem(PREFS_KEY) || '{}');
      return Object.assign({}, defaultPrefs, raw);
    } catch (_) {
      return Object.assign({}, defaultPrefs);
    }
  }
  function savePrefs(p) {
    try {
      localStorage.setItem(PREFS_KEY, JSON.stringify(p));
      if (p.theme === 'light' || p.theme === 'dark') {
        localStorage.setItem('scholarTheme', p.theme);
        localStorage.setItem('scholar_theme', p.theme);
      } else {
        localStorage.removeItem('scholarTheme');
        localStorage.removeItem('scholar_theme');
      }
    } catch (_) {}
  }

  let prefs = loadPrefs();
  window.scholarLang = () => (prefs.lang === 'en' ? 'en' : 'th');
  window.scholarTr = (th, en) => (prefs.lang === 'en' ? en : th);

  function applyPrefs(p) {
    if (p.theme === 'light' || p.theme === 'dark') {
      document.documentElement.setAttribute('data-theme', p.theme);
    } else {
      document.documentElement.removeAttribute('data-theme');
    }
    const isEn = p.lang === 'en';
    document.documentElement.lang = isEn ? 'en' : 'th';
    document.documentElement.style.setProperty('--stou-font-scale', String(p.fontScale || 1.0));
    document.body.classList.toggle('stou-compact', !!p.compact);

    // Update bottom tabs + desktop nav + subtitle according to language
    const tabLabels = {
      scholar: isEn ? 'Assistant' : 'ผู้ช่วย',
      catalog: isEn ? 'Catalog' : 'ทำเนียบ',
      guide: isEn ? 'Guide' : 'คู่มือ',
      drawer: isEn ? 'History' : 'ประวัติ/ค้น',
    };
    document.querySelectorAll('.stou-tab[data-tab]').forEach(el => {
      const sp = el.querySelector('span:last-child');
      if (sp && tabLabels[el.dataset.tab]) sp.textContent = tabLabels[el.dataset.tab];
    });

    document.querySelectorAll('[data-th][data-en]').forEach(el => {
      el.textContent = isEn ? el.dataset.en : el.dataset.th;
    });
    document.querySelectorAll('[data-ph-th][data-ph-en]').forEach(el => {
      el.placeholder = isEn ? el.dataset.phEn : el.dataset.phTh;
    });
  }

  // Expose compatible toggleTheme in case any legacy handler calls it
  window.toggleTheme = function () {
    const isDark = document.documentElement.getAttribute('data-theme') === 'dark' ||
      (!document.documentElement.getAttribute('data-theme') &&
        window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches);
    prefs.theme = isDark ? 'light' : 'dark';
    savePrefs(prefs);
    applyPrefs(prefs);
    syncModalUI();
  };

  // ── 2-Tab Settings Modal (Matching Mobile App settings_dialog.dart) ──
  const modalBg = document.createElement('div');
  modalBg.className = 'stou-modal-bg';
  modalBg.innerHTML =
    '<div class="stou-modal" role="dialog" aria-modal="true" aria-label="ตั้งค่า Scholar">' +
      '<div class="stou-modal-hd">' +
        '<b>' + ICONS.settings + '<span data-th="ตั้งค่า Scholar" data-en="Scholar Settings">ตั้งค่า Scholar</span></b>' +
        '<button type="button" id="stouCloseSettings" aria-label="ปิด">✕</button>' +
      '</div>' +
      '<div class="stou-modal-tabs">' +
        '<button type="button" class="stou-modal-tab active" data-mtab="ux" data-th="🎨 ตั้งค่าหน้าจอ" data-en="🎨 Display Settings">🎨 ตั้งค่าหน้าจอ</button>' +
        '<button type="button" class="stou-modal-tab" data-mtab="acc" data-th="🔑 บัญชี & รหัสเข้าใช้" data-en="🔑 Account & Code">🔑 บัญชี & รหัสเข้าใช้</button>' +
      '</div>' +
      '<div class="stou-modal-bd" id="stouTabUx">' +
        '<div><span class="stou-opt-lbl" data-th="ภาษา / Language" data-en="Language / ภาษา">ภาษา / Language</span>' +
          '<div class="stou-seg cols2" data-group="lang">' +
            '<button type="button" data-val="th">ไทย (TH)</button>' +
            '<button type="button" data-val="en">English (EN)</button>' +
          '</div></div>' +
        '<div><span class="stou-opt-lbl" data-th="ธีมสีหน้าจอ" data-en="Theme Mode">ธีมสีหน้าจอ</span>' +
          '<div class="stou-seg" data-group="theme">' +
            '<button type="button" data-val="system" data-th="ตามระบบ" data-en="System">ตามระบบ</button>' +
            '<button type="button" data-val="light" data-th="☀️ สว่าง" data-en="☀️ Light">☀️ สว่าง</button>' +
            '<button type="button" data-val="dark" data-th="🌙 มืด" data-en="🌙 Dark">🌙 มืด</button>' +
          '</div></div>' +
        '<div><span class="stou-opt-lbl" data-th="ขนาดตัวอักษร" data-en="Text Size">ขนาดตัวอักษร</span>' +
          '<div class="stou-seg cols4" data-group="fontScale">' +
            '<button type="button" data-val="0.9" data-th="เล็ก" data-en="S">เล็ก</button>' +
            '<button type="button" data-val="1" data-th="ปกติ" data-en="M">ปกติ</button>' +
            '<button type="button" data-val="1.12" data-th="ใหญ่" data-en="L">ใหญ่</button>' +
            '<button type="button" data-val="1.25" data-th="ใหญ่มาก" data-en="XL">ใหญ่มาก</button>' +
          '</div></div>' +
        '<label class="stou-row-sw"><span data-th="โหมดแสดงผลกระชับ (เห็นข้อมูลมากขึ้น)" data-en="Compact layout (show more items)">โหมดแสดงผลกระชับ (เห็นข้อมูลมากขึ้น)</span><input type="checkbox" id="stouCompactChk"></label>' +
        '<div class="stou-ver" data-th="Scholar 1.1.0 · คลังวิจัย 872 เรื่อง · คู่มือและหลักสูตร 83 เรื่อง" data-en="Scholar 1.1.0 · 872 Records · 83 Guides & Curriculum">Scholar 1.1.0 · คลังวิจัย 872 เรื่อง · คู่มือและหลักสูตร 83 เรื่อง</div>' +
      '</div>' +
      '<div class="stou-modal-bd" id="stouTabAcc" style="display:none;">' +
        '<div>' +
          '<label class="stou-opt-lbl" for="stouStuId" data-th="รหัสนักศึกษา หรือ อีเมล (บันทึกสถิติการใช้งาน)" data-en="Student ID or Email">รหัสนักศึกษา หรือ อีเมล (บันทึกสถิติการใช้งาน)</label>' +
          '<div class="stou-field-wrap"><input type="text" id="stouStuId" placeholder="เช่น รหัสนักศึกษา@stou.ac.th" data-ph-th="เช่น รหัสนักศึกษา@stou.ac.th" data-ph-en="e.g. studentid@stou.ac.th"></div>' +
        '</div>' +
        '<div>' +
          '<label class="stou-opt-lbl" for="stouAccCode" data-th="รหัสเข้าใช้ระบบ (Access Code)" data-en="Access Code">รหัสเข้าใช้ระบบ (Access Code)</label>' +
          '<div class="stou-field-wrap">' +
            '<input type="password" id="stouAccCode" placeholder="กรอกรหัสเข้าใช้จากผู้ดูแลระบบ" data-ph-th="กรอกรหัสเข้าใช้จากผู้ดูแลระบบ" data-ph-en="Enter access code" style="padding-right:40px;">' +
            '<button type="button" class="stou-eye-btn" id="stouToggleEye" title="แสดง/ซ่อนรหัส">👁</button>' +
          '</div>' +
        '</div>' +
        '<p style="margin:0; font-size:12.5px; color:var(--sub); line-height:1.5;" data-th="ข้อมูลรหัสนักศึกษาจะถูกส่งไปบันทึกสถิติการเข้าใช้บนเซิร์ฟเวอร์ มสธ. อย่างปลอดภัย" data-en="Your Student ID/Email is logged securely on the server for usage tracking.">ข้อมูลรหัสนักศึกษาจะถูกส่งไปบันทึกสถิติการเข้าใช้บนเซิร์ฟเวอร์ มสธ. อย่างปลอดภัย</p>' +
      '</div>' +
      '<div class="stou-modal-ft">' +
        '<button type="button" class="btn" id="stouResetPrefs" data-th="รีเซ็ตค่าเริ่มต้น" data-en="Reset">รีเซ็ตค่าเริ่มต้น</button>' +
        '<button type="button" class="btn btn-primary" id="stouSaveBtn" style="min-width:110px;" data-th="บันทึก" data-en="Save">บันทึก</button>' +
      '</div>' +
    '</div>';
  document.body.appendChild(modalBg);

  let activeModalTab = 'ux';
  function switchModalTab(tab) {
    activeModalTab = tab;
    modalBg.querySelectorAll('.stou-modal-tab').forEach(b => b.classList.toggle('active', b.dataset.mtab === tab));
    modalBg.querySelector('#stouTabUx').style.display = tab === 'ux' ? 'flex' : 'none';
    modalBg.querySelector('#stouTabAcc').style.display = tab === 'acc' ? 'flex' : 'none';
    modalBg.querySelector('#stouResetPrefs').style.visibility = tab === 'ux' ? 'visible' : 'hidden';
  }

  function syncModalUI() {
    modalBg.querySelectorAll('[data-group="lang"] button').forEach(b => b.classList.toggle('active', b.dataset.val === (prefs.lang || 'th')));
    modalBg.querySelectorAll('[data-group="theme"] button').forEach(b => b.classList.toggle('active', b.dataset.val === prefs.theme));
    modalBg.querySelectorAll('[data-group="fontScale"] button').forEach(b => b.classList.toggle('active', Number(b.dataset.val) === Number(prefs.fontScale)));
    const chk = modalBg.querySelector('#stouCompactChk');
    if (chk) chk.checked = !!prefs.compact;
    try {
      modalBg.querySelector('#stouStuId').value = localStorage.getItem('rnaiStudentId') || '';
      modalBg.querySelector('#stouAccCode').value = localStorage.getItem('rnaiAccessCode') || '';
    } catch (_) {}
  }

  window.openScholarSettings = function (tab) {
    syncModalUI();
    switchModalTab(tab === 'acc' ? 'acc' : 'ux');
    modalBg.classList.add('open');
  };

  modalBg.addEventListener('click', (e) => { if (e.target === modalBg) modalBg.classList.remove('open'); });
  modalBg.querySelector('#stouCloseSettings').addEventListener('click', () => modalBg.classList.remove('open'));
  modalBg.querySelectorAll('.stou-modal-tab').forEach(b => b.addEventListener('click', () => switchModalTab(b.dataset.mtab)));

  modalBg.querySelectorAll('[data-group="lang"] button').forEach(b => b.addEventListener('click', () => {
    prefs.lang = b.dataset.val; savePrefs(prefs); applyPrefs(prefs); syncModalUI();
  }));
  modalBg.querySelectorAll('[data-group="theme"] button').forEach(b => b.addEventListener('click', () => {
    prefs.theme = b.dataset.val; savePrefs(prefs); applyPrefs(prefs); syncModalUI();
  }));
  modalBg.querySelectorAll('[data-group="fontScale"] button').forEach(b => b.addEventListener('click', () => {
    prefs.fontScale = Number(b.dataset.val); savePrefs(prefs); applyPrefs(prefs); syncModalUI();
  }));
  modalBg.querySelector('#stouCompactChk').addEventListener('change', (e) => {
    prefs.compact = e.target.checked; savePrefs(prefs); applyPrefs(prefs);
  });
  modalBg.querySelector('#stouResetPrefs').addEventListener('click', () => {
    prefs = Object.assign({}, defaultPrefs); savePrefs(prefs); applyPrefs(prefs); syncModalUI();
    window.scholarToast(window.scholarTr('รีเซ็ตการตั้งค่าแล้ว', 'Settings reset'));
  });
  modalBg.querySelector('#stouToggleEye').addEventListener('click', () => {
    const inp = modalBg.querySelector('#stouAccCode');
    inp.type = inp.type === 'password' ? 'text' : 'password';
  });
  modalBg.querySelector('#stouSaveBtn').addEventListener('click', () => {
    if (activeModalTab === 'acc') {
      const stu = modalBg.querySelector('#stouStuId').value.trim();
      const code = modalBg.querySelector('#stouAccCode').value.trim();
      try {
        if (stu) localStorage.setItem('rnaiStudentId', stu);
        if (code) localStorage.setItem('rnaiAccessCode', code);
        const sec = location.protocol === 'https:' ? '; Secure' : '';
        if (stu) document.cookie = 'rnai_student=' + encodeURIComponent(stu) + '; path=/; max-age=31536000; SameSite=Lax' + sec;
        if (code) document.cookie = 'rnai_code=' + encodeURIComponent(code) + '; path=/; max-age=31536000; SameSite=Lax' + sec;
      } catch (_) {}
      if (stu) {
        fetch('api/scholar/access-log', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ student_id: stu, event: 'settings_save', client: 'web' })
        }).catch(() => {});
      }
      modalBg.classList.remove('open');
      window.scholarToast(window.scholarTr('บันทึกข้อมูลบัญชีเรียบร้อยแล้ว', 'Account settings saved'));
      if (typeof window.loadStatus === 'function') window.loadStatus();
    } else {
      modalBg.classList.remove('open');
      window.scholarToast(window.scholarTr('บันทึกการตั้งค่าแล้ว', 'Settings saved'));
    }
  });

  // ── Mount Settings Button (if page hasn't mounted one yet) ──
  const existingGear = document.getElementById('stouGearBtn');
  if (existingGear) {
    existingGear.innerHTML = ICONS.settings;
    existingGear.addEventListener('click', () => window.openScholarSettings('ux'));
  } else {
    const gearBtn = document.createElement('button');
    gearBtn.type = 'button';
    gearBtn.id = 'stouGearBtn';
    gearBtn.className = 'stou-settings-btn';
    gearBtn.title = 'ตั้งค่าหน้าจอและบัญชี';
    gearBtn.setAttribute('aria-label', 'ตั้งค่าหน้าตาและการใช้งาน');
    gearBtn.innerHTML = ICONS.settings;
    gearBtn.addEventListener('click', () => window.openScholarSettings('ux'));
    const headerActions = document.querySelector('body > header .header-actions, body > nav .header-actions');
    const topNav = document.querySelector('body > nav, body > header');
    if (headerActions) headerActions.appendChild(gearBtn);
    else if (topNav) topNav.appendChild(gearBtn);
  }

  // Wire Status Pill (if present)
  const statusPill = document.getElementById('stouStatusPill');
  if (statusPill) {
    statusPill.addEventListener('click', () => window.openScholarSettings('acc'));
  }

  // ── Mobile Bottom Navigation Bar (Material 3 · 4 Tabs with SVG Icons) ──
  const tabs = [
    { id: 'scholar', href: 'scholar.html', ico: ICONS.chat, label: 'ผู้ช่วย' },
    { id: 'catalog', href: 'catalog', ico: ICONS.catalog, label: 'ทำเนียบ' },
    { id: 'guide', href: 'guide', ico: ICONS.guide, label: 'คู่มือ' },
    { id: 'drawer', href: 'scholar.html#drawer', ico: ICONS.history, label: 'ประวัติ/ค้น' },
  ];
  const bar = document.createElement('div');
  bar.className = 'stou-tabbar';
  bar.setAttribute('role', 'navigation');
  bar.setAttribute('aria-label', 'เมนูหลัก');
  bar.innerHTML = tabs.map(t =>
    `<a class="stou-tab${t.id === page ? ' active' : ''}" href="${t.href}" data-tab="${t.id}"${t.id === page ? ' aria-current="page"' : ''}>` +
    `<span class="ico" aria-hidden="true">${t.ico}</span><span>${t.label}</span></a>`).join('');
  document.body.appendChild(bar);

  const drawerTab = bar.querySelector('[data-tab="drawer"]');
  if (page === 'scholar' && typeof window.toggleMobileDrawer === 'function') {
    drawerTab.addEventListener('click', (e) => { e.preventDefault(); window.toggleMobileDrawer(); });
    if (location.hash === '#drawer') {
      setTimeout(() => window.toggleMobileDrawer(true), 50);
      history.replaceState(null, '', location.pathname);
    }
  }

  // Apply initial prefs after mounting tabs & modal
  applyPrefs(prefs);
})();
