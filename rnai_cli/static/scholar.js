// scholar.js — UI ของผู้ช่วยสืบค้นคลัง IS และวิทยานิพนธ์

let currentSessionId = 'sch-' + Math.random().toString(36).slice(2, 10);
let activeProjectId = 'proj-thesis-master';
let activeProjectTitle = 'วิทยานิพนธ์ (ปริญญาโท แผน ก)';
let activeProjectSub = 'แขนงวิชาเทคโนโลยีและสื่อสารการศึกษา';
let history = [];      // บทสนทนาที่ส่งกลับไปให้โมเดลเป็นบริบท
let busy = false;

const $ = (id) => document.getElementById(id);
const esc = (s) => String(s == null ? '' : s)
  .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
  .replace(/"/g, '&quot;');

function headers() {
  return { 'Content-Type': 'application/json', 'X-Session-ID': currentSessionId };
}

// ── ธีม (จัดการผ่าน stou-ui.js เป็นแหล่งเดียว) ────────────────────────────
function effectiveTheme() {
  const set = document.documentElement.getAttribute('data-theme');
  if (set) return set;
  return window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches
    ? 'dark' : 'light';
}

// ── สถานะคลัง ──────────────────────────────────────────────────────────────
async function loadStatus() {
  const pill = $('stouStatusPill');
  const pillTxt = $('statusPillText');
  try {
    const r = await fetch('api/scholar/status', { headers: headers() });
    const d = await r.json();
    const b = $('archiveBadge');
    if (d.archive_ready && b) {
      const archSize = typeof d.archive_size === 'number' ? d.archive_size.toLocaleString() : d.archive_size;
      b.textContent = `คลัง ${archSize} ระเบียน (พ.ศ. 2555–2569)`;
      b.className = 'badge ok';
    }
    if ($('modelBadge')) $('modelBadge').textContent = d.model || '';
    if (pill && pillTxt) {
      const tr = window.scholarTr || ((th) => th);
      if (d.auth_required && !d.authorized) {
        pill.className = 'status-pill warn';
        pillTxt.textContent = tr('ใส่รหัส', 'Sign in');
      } else {
        pill.className = 'status-pill';
        pillTxt.textContent = tr('ออนไลน์', 'Online');
        pill.title = `${d.model || 'Scholar'} · ${d.archive_size || 872} วิจัย · ${d.guide_docs_count || 83} คู่มือ`;
      }
    }
    if (d.guide_ready) {
      const gb = $('guideBadge');
      if (gb) {
        const sp = gb.querySelector('span');
        if (sp) {
          sp.dataset.th = `คู่มือ ${d.guide_docs_count}`;
          sp.dataset.en = `Guide ${d.guide_docs_count}`;
          sp.textContent = (window.scholarLang && window.scholarLang() === 'en')
            ? sp.dataset.en : sp.dataset.th;
        }
        gb.href = 'guide';
      }
    }
    renderShortlist(null, d.shortlist_count);
  } catch (e) {
    if (pill && pillTxt) {
      pill.className = 'status-pill offline';
      pillTxt.textContent = (window.scholarTr || ((th) => th))('ออฟไลน์', 'Offline');
    }
  }
}

// ── แถบสลับหมวด (Sidebar Tabs) ─────────────────────────────────────────────
function switchSidebarTab(tabName) {
  const tabs = ['recent', 'projects', 'search'];
  tabs.forEach((t) => {
    const btn = $('tabBtn' + t.charAt(0).toUpperCase() + t.slice(1));
    const pane = $('pane' + t.charAt(0).toUpperCase() + t.slice(1));
    if (btn && pane) {
      if (t === tabName) {
        btn.classList.add('active');
        pane.style.display = 'block';
      } else {
        btn.classList.remove('active');
        pane.style.display = 'none';
      }
    }
  });
  if (tabName === 'recent') loadRecentSessions();
  if (tabName === 'projects') loadProjects();
}

// ── สนทนาใหม่ ─────────────────────────────────────────────────────────────
function renderWelcomeHtml() {
  const tr = window.scholarTr || ((th) => th);
  return `
    <div id="empty" style="padding: 12px 0;">
      <div class="hero-card">
        <h2>${tr('ผู้ช่วยสืบค้นบัณฑิตศึกษา มสธ.', 'STOU Graduate Research Assistant')}</h2>
        <p>${tr('ค้นคลัง IS/วิทยานิพนธ์ แขนงเทคโนโลยีและสื่อสารการศึกษา 872 เรื่อง และคู่มือ &amp; หลักสูตร 14 หมวด (83 เรื่อง)', 'Search 872 EdTech IS/Thesis records and 83 official STOU graduate guides &amp; curriculum docs.')}</p>
      </div>
      <div class="suggest-heading">${tr('เริ่มจากคำถามยอดนิยม', 'Popular Questions')}</div>
      <div class="suggest-grid">
        <button type="button" class="suggest-tile" onclick="quickAsk('ขอโครงสร้างหลักสูตร ศึกษาศาสตรมหาบัณฑิต แขนงวิชาเทคโนโลยีและสื่อสารการศึกษา ทั้งแผน ก และ แผน ข พร้อมรายชื่อชุดวิชาและหน่วยกิต')">
          <span class="suggest-ico"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 21h18"/><path d="M5 21V7l7-4 7 4v14"/><path d="M9 21v-6h6v6"/></svg></span>
          <span class="suggest-lbl">${tr('หลักสูตร ศษ.ม. เทคโนโลยีฯ', 'M.Ed. EdTech Curriculum')}</span>
        </button>
        <button type="button" class="suggest-tile" onclick="quickAsk('ขอตารางรายชื่อผลงานวิจัยของอาจารย์ที่ปรึกษา ศันสนีย์ สังสรรค์อนันต์ ทั้งหมด')">
          <span class="suggest-ico"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="10" cy="7" r="4"/><path d="M10.3 15H7a4 4 0 0 0-4 4v2"/><circle cx="17" cy="17" r="3"/><path d="m21 21-1.9-1.9"/></svg></span>
          <span class="suggest-lbl">${tr('งานวิจัยของ ดร.ศันสนีย์', "Dr. Sansanee's Research")}</span>
        </button>
        <button type="button" class="suggest-tile" onclick="quickAsk('รายละเอียดชุดวิชา 27702 และตารางเปิดสอนภาคต้น-ภาคปลายของหลักสูตร ศษ.ม. เทคโนโลยีและสื่อสารการศึกษา')">
          <span class="suggest-ico"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 3h6a4 4 0 0 1 4 4v14a3 3 0 0 0-3-3H2z"/><path d="M22 3h-6a4 4 0 0 0-4 4v14a3 3 0 0 1 3-3h7z"/></svg></span>
          <span class="suggest-lbl">${tr('ชุดวิชา 27702 &amp; ตารางเปิดสอน', 'Course 27702 &amp; Schedule')}</span>
        </button>
        <button type="button" class="suggest-tile" onclick="quickAsk('ขั้นตอนการทำวิทยานิพนธ์และการศึกษาค้นคว้าอิสระของ มสธ. มีลำดับขั้นตอนอย่างไร')">
          <span class="suggest-ico"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="6" cy="19" r="3"/><path d="M9 19h8.5a3.5 3.5 0 0 0 0-7h-11a3.5 3.5 0 0 1 0-7H15"/><circle cx="18" cy="5" r="3"/></svg></span>
          <span class="suggest-lbl">${tr('ขั้นตอนทำวิทยานิพนธ์/IS', 'Thesis / IS Steps')}</span>
        </button>
      </div>
      <div class="hero-verified">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><path d="m9 12 2 2 4-4"/></svg>
        <span>${tr('ตอบจากคลังที่เชื่อมไว้เท่านั้น ถ้าไม่พบจะแจ้งว่าไม่พบ ไม่แต่งระเบียนขึ้นมา', 'Answers strictly from verified STOU archives and official guides.')}</span>
      </div>
    </div>`;
}

function startNewChat() {
  currentSessionId = 'sch-' + Math.random().toString(36).slice(2, 10);
  history = [];
  const threadInner = $('threadInner');
  if (threadInner) threadInner.innerHTML = renderWelcomeHtml();
  const qs = $('quickStrip');
  if (qs) qs.classList.remove('show');
  const inputEl = $('input');
  if (inputEl) {
    inputEl.value = '';
    inputEl.focus();
    autoGrow();
  }
  loadRecentSessions();
}

// ── Recent (ประวัติการสนทนาล่าสุด) ─────────────────────────────────────────
function formatTime(ts) {
  if (!ts) return '';
  const d = new Date(ts * 1000);
  const now = new Date();
  const isToday = d.toDateString() === now.toDateString();
  const hours = String(d.getHours()).padStart(2, '0');
  const mins = String(d.getMinutes()).padStart(2, '0');
  if (isToday) return `วันนี้ ${hours}:${mins}`;
  return `${d.getDate()}/${d.getMonth() + 1}/${d.getFullYear() + 543} ${hours}:${mins}`;
}

async function loadRecentSessions() {
  try {
    const r = await fetch('api/scholar/sessions', { headers: headers() });
    const items = await r.json();
    const cnt = $('recentCount');
    if (cnt) cnt.textContent = items.length ? `(${items.length})` : '';
    const list = $('recentList');
    if (!list) return;
    if (!items.length) {
      list.innerHTML = '<p class="muted">ยังไม่มีประวัติการสนทนา</p>';
      return;
    }
    list.innerHTML = items.map((s) => {
      const isActive = s.id === currentSessionId;
      return `
        <div class="recent-item${isActive ? ' active' : ''}" onclick="switchSession('${esc(s.id)}')">
          <div class="recent-main">
            <div class="recent-title" title="${esc(s.title)}">${esc(s.title || 'สนทนาใหม่')}</div>
            <div class="recent-sub">
              <span>${formatTime(s.updated || s.created)}</span>
              ${s.count ? `<span>· ${s.count} ข้อความ</span>` : ''}
            </div>
          </div>
          <button class="recent-del" onclick="deleteSession('${esc(s.id)}', event)" title="ลบประวัตินี้">🗑</button>
        </div>`;
    }).join('');
  } catch (e) {
    const list = $('recentList');
    if (list) list.innerHTML = '<p class="muted">โหลดประวัติไม่สำเร็จ</p>';
  }
}

async function switchSession(sid) {
  if (sid === currentSessionId) return;
  try {
    const r = await fetch('api/scholar/sessions/' + sid, { headers: headers() });
    if (!r.ok) return;
    const data = await r.json();
    currentSessionId = sid;
    history = [];
    const threadInner = $('threadInner');
    threadInner.innerHTML = '';
    const msgs = data.messages || [];
    if (!msgs.length) {
      startNewChat();
      return;
    }
    msgs.forEach((m) => {
      addMsg(m.role, m.content, m.trace);
      history.push({ role: m.role, content: m.content });
    });
    loadRecentSessions();
    $('input').focus();
  } catch (e) {
    alert('ไม่สามารถโหลดบทสนทนานี้ได้: ' + e.message);
  }
}

async function deleteSession(sid, e) {
  if (e) e.stopPropagation();
  if (!confirm('ต้องการลบประวัติการสนทนานี้หรือไม่?')) return;
  try {
    await fetch('api/scholar/sessions/' + sid, { method: 'DELETE', headers: headers() });
    if (sid === currentSessionId) {
      startNewChat();
    } else {
      loadRecentSessions();
    }
  } catch (e) {
    alert('ลบไม่สำเร็จ: ' + e.message);
  }
}

// ── โปรเจกต์ (Projects) ────────────────────────────────────────────────────
async function loadProjects() {
  try {
    const r = await fetch('api/scholar/projects', { headers: headers() });
    const d = await r.json();
    const std = d.standard || [];
    const cst = d.custom || [];
    const list = $('projectsList');
    if (!list) return;
    const all = [...std, ...cst];
    list.innerHTML = all.map((p) => {
      const isActive = p.id === activeProjectId;
      const methods = (p.methodologies || (p.methodology ? [p.methodology] : [])).slice(0, 3);
      return `
        <div class="project-card${isActive ? ' active' : ''}" onclick="selectProject('${esc(p.id)}', '${esc(p.title)}', '${esc(p.plan || p.work_type || '')}')">
          <div class="project-card-header">
            <span class="project-card-icon">${p.icon || '📁'}</span>
            <div class="project-card-title">${esc(p.title)}</div>
            <span class="tag">${esc(p.badge || 'โครงการ')}</span>
          </div>
          <div class="project-card-plan">${esc(p.plan || p.scope || p.objective || '')}</div>
          <div class="project-card-tags">
            ${methods.map(m => `<span class="tag" style="background:var(--line);color:var(--sub);">${esc(m)}</span>`).join('')}
          </div>
        </div>`;
    }).join('');
  } catch (e) {
    const list = $('projectsList');
    if (list) list.innerHTML = '<p class="muted">โหลดโปรเจกต์ไม่สำเร็จ</p>';
  }
}

function selectProject(pid, title, sub) {
  activeProjectId = pid;
  activeProjectTitle = title;
  activeProjectSub = sub;
  const bt = $('activeProjectTitle');
  const bs = $('activeProjectSub');
  if (bt) bt.textContent = title;
  if (bs) bs.textContent = sub;
  loadProjects();
  startNewChat();
}

function toggleNewProjectForm() {
  const form = $('newProjectForm');
  if (!form) return;
  form.style.display = form.style.display === 'none' ? 'block' : 'none';
}

async function submitNewProject() {
  const title = $('projTitle').value.trim();
  if (!title) {
    alert('กรุณาระบุชื่อโครงการวิจัย');
    $('projTitle').focus();
    return;
  }
  const payload = {
    title: title,
    work_type: $('projWorkType').value,
    methodology: $('projMethod').value,
    domain: $('projDomain').value,
  };
  try {
    const r = await fetch('api/scholar/projects/new', {
      method: 'POST', headers: headers(),
      body: JSON.stringify(payload)
    });
    const d = await r.json();
    toggleNewProjectForm();
    $('projTitle').value = '';
    if (d.project) {
      selectProject(d.project.id, d.project.title, `${d.project.work_type} · ${d.project.domain}`);
    }
  } catch (e) {
    alert('บันทึกโครงการไม่สำเร็จ: ' + e.message);
  }
}

// ── ค้นจากแผงด้านข้าง ──────────────────────────────────────────────────────
const WORK_LABEL = { 
  institutional: 'งานวิจัยสถาบัน/คณาจารย์',
  is: 'การศึกษาค้นคว้าอิสระ (แผน ข)', 
  thesis: 'วิทยานิพนธ์ (แผน ก)', 
  dissertation: 'ดุษฎีนิพนธ์' 
};
const LEVEL_LABEL = { faculty: 'คณาจารย์', master: 'ป.โท', doctoral: 'ป.เอก' };
const METHOD_LABEL = { r_and_d: 'วิจัยและพัฒนา', experimental: 'วิจัยเชิงทดลอง', survey: 'วิจัยเชิงสำรวจ' };

let lastSearchResults = [];
let currentResultView = 'card';

function switchResultView(view) {
  currentResultView = view;
  const btnC = $('btnViewCard');
  const btnT = $('btnViewTable');
  if (btnC) btnC.className = view === 'card' ? 'active' : '';
  if (btnT) btnT.className = view === 'table' ? 'active' : '';
  renderCurrentView();
}

async function runSearch() {
  const payload = {
    query_th: $('qTh').value.trim(),
    query_en: $('qEn').value.trim(),
    advisor: $('qAdv') ? $('qAdv').value.trim() : '',
    year_from: parseInt($('yFrom').value, 10) || 0,
    year_to: parseInt($('yTo').value, 10) || 0,
    work_type: $('wType').value,
    degree_level: $('dLevel').value,
    program: $('progScope') ? $('progScope').value : '',
    sort_by: $('sortBy').value,
    top_k: 10,
  };
  if (!payload.query_th && !payload.query_en && !payload.advisor) {
    $('results').innerHTML = '<p class="muted">ใส่คำค้นหรือชื่ออาจารย์ที่ปรึกษาก่อน</p>';
    return;
  }

  // หากมีการระบุอาจารย์ที่ปรึกษา ให้เปิดมุมมองตารางเป็นค่าเริ่มต้น
  if (payload.advisor) {
    currentResultView = 'table';
    const btnC = $('btnViewCard');
    const btnT = $('btnViewTable');
    if (btnC) btnC.className = '';
    if (btnT) btnT.className = 'active';
  }

  $('results').innerHTML = '<p class="muted">กำลังค้น…</p>';
  try {
    const r = await fetch('api/scholar/search',
      { method: 'POST', headers: headers(), body: JSON.stringify(payload) });
    renderResults(await r.json());
  } catch (e) {
    $('results').innerHTML = '<p class="muted">ค้นไม่สำเร็จ: ' + esc(e.message) + '</p>';
  }
}

function renderResults(d) {
  if (d.denied) {
    $('results').innerHTML = '<p class="muted">' + esc(d.reason) + '</p>';
    $('resCount').textContent = '';
    const vt = $('viewToggle');
    if (vt) vt.style.display = 'none';
    return;
  }
  lastSearchResults = d.results || [];
  $('resCount').textContent = lastSearchResults.length ? `(${lastSearchResults.length})` : '';
  const vt = $('viewToggle');
  if (vt) vt.style.display = lastSearchResults.length ? 'flex' : 'none';

  if (!lastSearchResults.length) {
    $('results').innerHTML = '<p class="muted">' + esc(d.note || 'ไม่พบ') + '</p>';
    return;
  }
  renderCurrentView();
}

function renderCurrentView() {
  if (!lastSearchResults || !lastSearchResults.length) return;
  if (currentResultView === 'table') {
    renderResultsTable(lastSearchResults);
  } else {
    renderResultsCards(lastSearchResults);
  }
}

function renderResultsCards(items) {
  const queryStr = encodeURIComponent(($('qAdv') ? $('qAdv').value.trim() : '') || $('qTh').value.trim());
  const headerHtml = `
    <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:8px;">
      <button class="btn-xs" onclick="sendTableToChat()" style="background:var(--accent-tint); color:var(--brand); border:1px solid var(--accent); font-weight:600;" title="ส่งผลการค้นหานี้ไปแสดงเป็นตารางในหน้าต่างสนทนา">📋 ส่งตารางเข้าแชท</button>
      <a href="catalog?q=${queryStr}&scope=all" target="_blank" class="link-handle" style="font-size:11px;">เปิดในทำเนียบ ↗</a>
    </div>`;

  $('results').innerHTML = headerHtml + items.map((r) => `
    <div class="rec">
      <div class="rec-title">${esc(r.title_th)}</div>
      <div class="rec-meta">
        <span class="tag">${esc(WORK_LABEL[r.work_type] || r.work_type)}</span>
        ${r.degree_level ? '<span class="tag">' + esc(LEVEL_LABEL[r.degree_level] || r.degree_level) + '</span>' : ''}
        ${r.methodology ? '<span class="tag" style="background:var(--line);color:var(--sub);">' + esc(METHOD_LABEL[r.methodology] || r.methodology) + '</span>' : ''}
        ${r.domain ? '<span class="tag" style="background:var(--line);color:var(--sub);">' + esc(r.domain) + '</span>' : ''}
        ${esc(r.author)} · ${esc(r.year_be)}
        ${(r.advisor && (Array.isArray(r.advisor) ? r.advisor.length : true)) ? ' · ที่ปรึกษา: ' + esc(Array.isArray(r.advisor) ? r.advisor.join(', ') : r.advisor) : (r.work_type === 'institutional' ? ' · โครงการวิจัยคณาจารย์' : '')}
      </div>
      <div class="rec-snip">${esc(r.abstract_snippet)}</div>
      <div class="rec-acts">
        <button onclick="askAbout('${esc(r.record_id)}')">ถามต่อ</button>
        <button onclick="cite('${esc(r.record_id)}')">อ้างอิง</button>
        <button onclick="addShortlist('${esc(r.record_id)}')">เก็บไว้อ่าน</button>
        ${r.fulltext_url ? `<a href="${esc(r.fulltext_url)}" target="_blank" rel="noopener" class="link-handle" style="font-size:11px; margin-left:auto; align-self:center;">STOUIR ↗</a>` : ''}
      </div>
    </div>`).join('');
}

function renderResultsTable(items) {
  const queryStr = encodeURIComponent(($('qAdv') ? $('qAdv').value.trim() : '') || $('qTh').value.trim());
  let html = `
    <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:8px;">
      <button class="btn-xs" onclick="sendTableToChat()" style="background:var(--accent-tint); color:var(--brand); border:1px solid var(--accent); font-weight:600;" title="ส่งผลการค้นหานี้ไปแสดงเป็นตารางในหน้าต่างสนทนา">📋 ส่งตารางเข้าแชท</button>
      <a href="catalog?q=${queryStr}" target="_blank" class="link-handle" style="font-size:11px;">เปิดในทำเนียบ (872 รายการ) ↗</a>
    </div>
    <div class="table-wrap">
      <table class="scholar-table">
        <thead>
          <tr>
            <th style="width:24px;">#</th>
            <th>ปี</th>
            <th>ประเภท</th>
            <th>ชื่อเรื่องและรหัส</th>
            <th>ผู้วิจัย / ที่ปรึกษา</th>
            <th>STOUIR</th>
          </tr>
        </thead>
        <tbody>`;

  items.forEach((r, idx) => {
    const wt = WORK_LABEL[r.work_type] || r.work_type || '-';
    const hasAdv = r.advisor && (Array.isArray(r.advisor) ? r.advisor.length : true);
    const advStr = hasAdv ? (Array.isArray(r.advisor) ? r.advisor.join(', ') : r.advisor) : '';
    const url = r.fulltext_url || `https://repository.stou.ac.th/handle/20.500.14770/${(r.record_id || '').replace('STOU-', '')}`;
    html += `
      <tr>
        <td style="color:var(--sub);">${idx + 1}</td>
        <td style="white-space:nowrap;"><strong>${esc(r.year_be || '-')}</strong></td>
        <td><span class="tag" style="font-size:10px;">${esc(wt)}</span></td>
        <td>
          <div style="font-weight:600; font-size:11.5px; line-height:1.4; margin-bottom:2px;">${esc(r.title_th)}</div>
          <div style="font-size:10.5px; color:var(--sub);">รหัส: ${esc(r.record_id)}</div>
        </td>
        <td>
          <div style="font-weight:600;">${esc(r.author || '-')}</div>
          ${advStr ? `<div style="font-size:10.5px; color:var(--sub); margin-top:2px;">ที่ปรึกษา: ${esc(advStr)}</div>` : (r.work_type === 'institutional' ? `<div style="font-size:10.5px; color:var(--gold); margin-top:2px;">งานวิจัยคณาจารย์</div>` : '')}
        </td>
        <td>
          <a href="${esc(url)}" target="_blank" rel="noopener" class="link-handle">เปิด ↗</a>
        </td>
      </tr>`;
  });

  html += `</tbody></table></div>`;
  $('results').innerHTML = html;
}

function sendTableToChat() {
  if (!lastSearchResults || !lastSearchResults.length) return;
  const advVal = $('qAdv') ? $('qAdv').value.trim() : '';
  const qVal = $('qTh').value.trim();
  const searchDesc = advVal ? `อาจารย์ที่ปรึกษา "${advVal}"` : `คำค้น "${qVal}"`;

  let md = `### 📚 ตารางทำเนียบงานวิจัย มสธ. แขนงเทคโนโลยีและสื่อสารการศึกษา\n`
    + `ผลการค้นหาตาม${searchDesc} พบทั้งสิ้น **${lastSearchResults.length}** รายการ:\n\n`
    + `| ลำดับ | ปี พ.ศ. | ประเภทงาน | ชื่อเรื่องและรหัสระเบียน | ผู้วิจัย | อาจารย์ที่ปรึกษา | ลิงก์ STOUIR |\n`
    + `|:---:|:---:|:---|:---|:---|:---|:---:|\n`;

  lastSearchResults.forEach((r, idx) => {
    const wt = WORK_LABEL[r.work_type] || r.work_type || '-';
    const hasAdv = r.advisor && (Array.isArray(r.advisor) ? r.advisor.length : true);
    const advStr = hasAdv ? (Array.isArray(r.advisor) ? r.advisor.join(', ') : r.advisor) : (r.work_type === 'institutional' ? 'งานวิจัยคณาจารย์' : '-');
    const url = r.fulltext_url || `https://repository.stou.ac.th/handle/20.500.14770/${(r.record_id || '').replace('STOU-', '')}`;
    const cleanTitle = (r.title_th || '').replace(/\|/g, '-').replace(/\n/g, ' ');
    md += `| ${idx + 1} | ${r.year_be || '-'} | ${wt} | ${cleanTitle}<br><code>รหัส: ${r.record_id}</code> | ${r.author || '-'} | ${advStr} | [เปิด STOUIR ↗](${url}) |\n`;
  });

  addMsg('assistant', md);
}

function askAbout(rid) {
  $('input').value = `สรุปบทคัดย่อของระเบียน ${rid} ให้หน่อย และบอกว่าใช้กรอบแนวคิดอะไร`;
  $('input').focus();
  autoGrow();
}

async function cite(rid) {
  const r = await fetch('api/scholar/citation',
    { method: 'POST', headers: headers(), body: JSON.stringify({ record_ids: [rid] }) });
  const d = await r.json();
  if (d.denied) { alert(d.reason); return; }
  const c = (d.citations || [])[0];
  if (!c) { alert(d.note || 'สร้างรายการอ้างอิงไม่ได้'); return; }
  addMsg('assistant', c.citation, [{ tool: 'format_citation', denied: false, result_summary: 'APA 7' }]);
}

async function addShortlist(rid) {
  const r = await fetch('api/scholar/shortlist',
    { method: 'POST', headers: headers(), body: JSON.stringify({ record_id: rid }) });
  const d = await r.json();
  if (d.denied) { alert(d.reason); return; }
  loadShortlist();
}

// ── รายการอ่าน ─────────────────────────────────────────────────────────────
async function loadShortlist() {
  try {
    const r = await fetch('api/scholar/shortlist', { headers: headers() });
    renderShortlist(await r.json());
  } catch (e) { /* ไม่สำคัญพอจะรบกวนผู้ใช้ */ }
}

function renderShortlist(d, countOnly) {
  if (d == null) {
    if (countOnly) $('slCount').textContent = `(${countOnly})`;
    return;
  }
  const items = d.items || [];
  $('slCount').textContent = items.length ? `(${items.length})` : '';
  $('shortlist').innerHTML = items.length
    ? items.map((i) => `
        <div class="rec">
          <div class="rec-title">${esc(i.title_th)}</div>
          <div class="rec-meta">${esc(i.author)} · ${esc(i.year_be)}
            ${i.tag ? '<span class="tag">' + esc(i.tag) + '</span>' : ''}</div>
          ${i.note ? '<div class="rec-snip">' + esc(i.note) + '</div>' : ''}
        </div>`).join('')
    : '<p class="muted">ยังไม่มี</p>';
}

// ── การแสดงผล Markdown และตาราง ─────────────────────────────────────────────
function renderInline(str) {
  if (!str) return '';
  let s = esc(str);
  // คืนค่า <br> หากถูกแปลงไป
  s = s.replace(/&lt;br\s*\/?&gt;/gi, '<br>');
  // ลิงก์ Markdown [ข้อความ](url)
  s = s.replace(/\[([^\]]+)\]\((https?:\/\/[^\s\)]+)\)/g, '<a href="$2" target="_blank" rel="noopener" class="link-handle">$1</a>');
  // ตัวหนา **ข้อความ**
  s = s.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
  // โค้ดในบรรทัด `code`
  s = s.replace(/`([^`]+)`/g, '<code>$1</code>');
  return s;
}

function renderMarkdown(md) {
  if (!md) return '';
  const lines = md.split('\n');
  let inTable = false;
  let tableHeader = [];
  let tableRows = [];
  let out = [];

  function flushTable() {
    if (!inTable) return;
    let html = '<div class="table-wrap"><table class="scholar-table"><thead><tr>';
    tableHeader.forEach(cell => {
      html += `<th>${cell}</th>`;
    });
    html += '</tr></thead><tbody>';
    tableRows.forEach(row => {
      html += '<tr>';
      row.forEach(cell => {
        html += `<td>${cell}</td>`;
      });
      html += '</tr>';
    });
    html += '</tbody></table></div>';
    out.push(html);
    inTable = false;
    tableHeader = [];
    tableRows = [];
  }

  for (let i = 0; i < lines.length; i++) {
    const rawLine = lines[i];
    const line = rawLine.trim();
    if (line.startsWith('|') && line.endsWith('|')) {
      const parts = line.slice(1, -1).split('|');
      const cells = parts.map(c => renderInline(c.trim()));
      const isSep = cells.every(c => /^:?-+:?$/.test(c.replace(/<[^>]+>/g, '').trim()));
      if (isSep) {
        continue;
      }
      if (!inTable) {
        inTable = true;
        tableHeader = cells;
      } else {
        tableRows.push(cells);
      }
    } else {
      if (inTable) flushTable();
      if (line.startsWith('### ')) {
        out.push(`<h4>${renderInline(line.slice(4))}</h4>`);
      } else if (line.startsWith('## ')) {
        out.push(`<h3>${renderInline(line.slice(3))}</h3>`);
      } else if (line.startsWith('# ')) {
        out.push(`<h2>${renderInline(line.slice(2))}</h2>`);
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        out.push(`<li>${renderInline(line.slice(2))}</li>`);
      } else if (/^\d+\.\s/.test(line)) {
        const num = line.match(/^\d+\.\s/)[0];
        out.push(`<div style="margin:4px 0;"><strong>${num}</strong>${renderInline(line.slice(num.length))}</div>`);
      } else if (line === '') {
        out.push('<div style="height:6px;"></div>');
      } else {
        out.push(`<div>${renderInline(rawLine)}</div>`);
      }
    }
  }
  if (inTable) flushTable();
  return out.join('');
}

// ── บทสนทนา ────────────────────────────────────────────────────────────────
const _msgRawStore = [];
function copyBotMsg(idx) {
  const raw = _msgRawStore[idx] || '';
  if (!raw) return;
  const done = () => {
    if (window.scholarToast) window.scholarToast(window.scholarTr ? window.scholarTr('คัดลอกคำตอบแล้ว', 'Copied to clipboard') : 'คัดลอกคำตอบแล้ว');
  };
  if (navigator.clipboard && navigator.clipboard.writeText) {
    navigator.clipboard.writeText(raw).then(done).catch(() => {});
  } else {
    const ta = document.createElement('textarea');
    ta.value = raw;
    document.body.appendChild(ta);
    ta.select();
    try { document.execCommand('copy'); done(); } catch (_) {}
    ta.remove();
  }
}

function addMsg(role, text, trace) {
  const empty = $('empty');
  if (empty) empty.remove();
  const qs = $('quickStrip');
  if (qs) qs.classList.add('show');

  const div = document.createElement('div');
  div.className = 'msg ' + (role === 'user' ? 'me' : 'bot');

  if (role === 'user') {
    div.innerHTML = `<div class="bubble">${esc(text)}</div>`;
  } else {
    const idx = _msgRawStore.push(text || '') - 1;
    const tr = window.scholarTr || ((th) => th);
    let html = `<div class="bubble">`
      + `<div class="bot-head">`
      + `<span class="bot-who"><svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 2l2.1 6.3L20 10.5l-5.9 2.2L12 19l-2.1-6.3L4 10.5l5.9-2.2z"/></svg>${tr('ผู้ช่วยสืบค้น', 'Assistant')}</span>`
      + `<button type="button" class="btn-copy-msg" onclick="copyBotMsg(${idx})"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>${tr('คัดลอก', 'Copy')}</button>`
      + `</div>`
      + `<div class="bot-body">${renderMarkdown(text)}</div>`;

    if (trace && trace.length) {
      const denied = trace.filter((t) => t.denied).length;
      html += `<details class="trace"${denied ? ' open' : ''}>`
        + `<summary>เรียกเครื่องมือ ${trace.length} ครั้ง`
        + (denied ? ` · <span class="tr-denied">ถูกปฏิเสธ ${denied}</span>` : '')
        + `</summary>`;
      for (const t of trace) {
        html += `<div class="tr-item"><span class="tr-name">${esc(t.tool)}</span> — `
          + (t.denied
            ? `<span class="tr-denied">${esc(t.reason)}</span>`
            : `<span class="tr-ok">${esc(t.result_summary)}</span>`)
          + `</div>`;
      }
      html += `</details>`;
    }
    html += `</div>`;
    div.innerHTML = html;
  }

  $('threadInner').appendChild(div);
  $('thread').scrollTop = $('thread').scrollHeight;
}

function quickAsk(t) { $('input').value = t; sendMsg(); }

async function sendMsg() {
  if (busy) return;
  if (typeof stopVoiceInput === 'function') stopVoiceInput();
  const text = $('input').value.trim();
  if (!text) return;

  addMsg('user', text);
  $('input').value = '';
  autoGrow();
  busy = true;
  $('send').disabled = true;

  const pending = document.createElement('div');
  pending.className = 'msg bot';
  pending.innerHTML = '<div class="typing-row"><span class="stou-spinner"></span><span>กำลังค้นข้อมูลและเรียบเรียงคำตอบ…</span></div>';
  $('threadInner').appendChild(pending);
  $('thread').scrollTop = $('thread').scrollHeight;

  try {
    const r = await fetch('api/scholar/chat', {
      method: 'POST', headers: headers(),
      body: JSON.stringify({ message: text, history: history.slice(-8) }),
    });
    const d = await r.json();
    pending.remove();
    if (d.error) {
      addMsg('assistant', d.error + (d.detail ? '\n\n' + d.detail : ''));
    } else {
      addMsg('assistant', d.reply, d.tool_trace);
      history.push({ role: 'user', content: text });
      history.push({ role: 'assistant', content: d.reply });
      loadShortlist();
      loadRecentSessions();
    }
  } catch (e) {
    pending.remove();
    addMsg('assistant', 'ส่งคำถามไม่สำเร็จ (' + e.message + ') — กรุณารีเฟรชหน้าเว็บแล้วส่งใหม่อีกครั้ง');
  } finally {
    busy = false;
    $('send').disabled = false;
    $('input').focus();
  }
}

// ── ช่องพิมพ์ ──────────────────────────────────────────────────────────────
function autoGrow() {
  const el = $('input');
  el.style.height = 'auto';
  el.style.height = Math.min(el.scrollHeight, 160) + 'px';
}

// ── พิมพ์ด้วยเสียง (Web Speech API) ───────────────────────────────────────
let voiceRec = null;
let voiceListening = false;
let voiceBaseText = '';

function setVoiceUi(listening) {
  voiceListening = listening;
  const btn = $('micBtn');
  const banner = $('voiceBanner');
  if (btn) {
    btn.classList.toggle('listening', listening);
    btn.title = listening ? 'หยุดฟังเสียง' : 'พูดคำถามด้วยไมโครโฟน';
    btn.setAttribute('aria-label', btn.title);
  }
  if (banner) banner.classList.toggle('show', listening);
}

function stopVoiceInput() {
  if (voiceRec && voiceListening) {
    try { voiceRec.stop(); } catch (_) {}
  }
  setVoiceUi(false);
}

function toggleVoiceInput() {
  if (busy) return;
  if (voiceListening) {
    stopVoiceInput();
    return;
  }
  const SpeechRec = window.SpeechRecognition || window.webkitSpeechRecognition;
  if (!SpeechRec) {
    alert('เบราว์เซอร์นี้ยังไม่รองรับการพิมพ์ด้วยเสียง แนะนำใช้ Safari / Chrome รุ่นล่าสุด หรือเปิดผ่านแอป STOU Helper ครับ');
    return;
  }
  if (!voiceRec) {
    voiceRec = new SpeechRec();
    voiceRec.lang = 'th-TH';
    voiceRec.interimResults = true;
    voiceRec.continuous = false;
    voiceRec.maxAlternatives = 1;

    voiceRec.onresult = (evt) => {
      let transcript = '';
      for (let i = 0; i < evt.results.length; i++) {
        transcript += evt.results[i][0].transcript;
      }
      const spoken = transcript.trim();
      const inputEl = $('input');
      if (inputEl) {
        inputEl.value = voiceBaseText
          ? (spoken ? `${voiceBaseText} ${spoken}` : voiceBaseText)
          : spoken;
        autoGrow();
      }
    };
    voiceRec.onerror = (evt) => {
      setVoiceUi(false);
      if (evt.error === 'not-allowed' || evt.error === 'service-not-allowed') {
        alert('กรุณาอนุญาตสิทธิ์การใช้ไมโครโฟนในเบราว์เซอร์ก่อนใช้งานครับ');
      }
    };
    voiceRec.onend = () => {
      setVoiceUi(false);
      const inputEl = $('input');
      if (inputEl) inputEl.focus();
    };
  }
  const inputEl = $('input');
  voiceBaseText = inputEl ? inputEl.value.trim() : '';
  try {
    setVoiceUi(true);
    voiceRec.start();
  } catch (_) {
    setVoiceUi(false);
  }
}

$('input').addEventListener('input', autoGrow);
$('input').addEventListener('keydown', (e) => {
  if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); sendMsg(); }
});
['qTh', 'qEn'].forEach((id) => {
  $(id).addEventListener('keydown', (e) => { if (e.key === 'Enter') runSearch(); });
});

function toggleMobileDrawer(forceState) {
  const side = $('side');
  const backdrop = $('drawerBackdrop');
  if (!side || !backdrop) return;
  const open = typeof forceState === 'boolean' ? forceState : !side.classList.contains('open');
  side.classList.toggle('open', open);
  backdrop.classList.toggle('open', open);
}

loadStatus();
loadShortlist();
loadRecentSessions();
loadProjects();

// ตรวจสอบพารามิเตอร์ URL เพื่อถามคำถามอัตโนมัติ (เช่น มาจากหน้า /guide)
(function checkUrlAsk() {
  const urlParams = new URLSearchParams(window.location.search);
  const askParam = urlParams.get('ask');
  if (askParam) {
    setTimeout(() => {
      quickAsk(askParam);
    }, 350);
  }
})();
