/* แถบเมนูล่างสำหรับมือถือ + สีแถบสถานะ (ใช้ร่วมทุกหน้า) */
(function () {
  const path = location.pathname.replace(/\/+$/, '') || '/';
  const page = /catalog/.test(path) ? 'catalog' : /guide/.test(path) ? 'guide' : 'scholar';
  document.body.classList.add('page-' + page);

  let meta = document.querySelector('meta[name="theme-color"]');
  if (!meta) { meta = document.createElement('meta'); meta.name = 'theme-color'; document.head.appendChild(meta); }
  meta.content = '#0B4727';
  const vp = document.querySelector('meta[name="viewport"]');
  if (vp && !/viewport-fit/.test(vp.content)) vp.content += ', viewport-fit=cover';

  const tabs = [
    { id: 'scholar', href: 'scholar.html', ico: '💬', label: 'ผู้ช่วย' },
    { id: 'catalog', href: 'catalog', ico: '📚', label: 'ทำเนียบ' },
    { id: 'guide', href: 'guide', ico: '🎓', label: 'คู่มือ' },
    { id: 'drawer', href: 'scholar.html#drawer', ico: '🗂️', label: 'ประวัติ/ค้น' },
  ];
  const bar = document.createElement('div');
  bar.className = 'stou-tabbar';
  bar.setAttribute('role', 'navigation');
  bar.setAttribute('aria-label', 'เมนูหลัก');
  bar.innerHTML = tabs.map(t =>
    `<a class="stou-tab${t.id === page ? ' active' : ''}" href="${t.href}" data-tab="${t.id}"${t.id === page ? ' aria-current="page"' : ''}>` +
    `<span class="ico" aria-hidden="true">${t.ico}</span><span>${t.label}</span></a>`).join('');
  document.body.appendChild(bar);

  // ข้อความสั้นบนจอมือถือ
  const mq = window.matchMedia('(max-width: 860px)');
  const shorten = [
    ['a[download]', '📥 Excel'],
    ['header .header-actions a[target="_blank"]', '🌐 มสธ.'],
  ];
  function applyShort() {
    shorten.forEach(([sel, txt]) => {
      const el = document.querySelector(sel);
      if (!el) return;
      if (!el.dataset.full) el.dataset.full = el.innerHTML;
      el.innerHTML = mq.matches ? txt : el.dataset.full;
    });
    const ta = document.getElementById('input');
    if (ta) {
      if (!ta.dataset.full) ta.dataset.full = ta.placeholder;
      ta.placeholder = mq.matches ? 'ถามเรื่องงานวิจัยหรือระเบียบ…' : ta.dataset.full;
    }
  }
  applyShort();
  mq.addEventListener ? mq.addEventListener('change', applyShort) : mq.addListener(applyShort);

  const drawerTab = bar.querySelector('[data-tab="drawer"]');
  if (page === 'scholar' && typeof window.toggleMobileDrawer === 'function') {
    drawerTab.addEventListener('click', (e) => { e.preventDefault(); window.toggleMobileDrawer(); });
    if (location.hash === '#drawer') {
      setTimeout(() => window.toggleMobileDrawer(true), 50);
      history.replaceState(null, '', location.pathname);
    }
  }
})();
