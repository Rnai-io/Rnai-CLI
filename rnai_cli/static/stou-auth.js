/* รหัสเข้าใช้ Scholar + บันทึกรหัสนักศึกษา/อีเมล (เมื่อเปิดสาธารณะผ่าน Tailscale Funnel)
   - แนบรหัสเข้าใช้ (X-Access-Code) และรหัส นศ./อีเมล (X-Student-Id) ไปกับทุกคำขอ api/* อัตโนมัติ
   - ถ้าเซิร์ฟเวอร์ตอบ 401 จะแสดงหน้าต่างให้กรอกรหัส นศ./อีเมล และรหัสเข้าใช้ แล้วบันทึกลง Server */
(function () {
  var KEY = 'rnaiAccessCode';
  var STU_KEY = 'rnaiStudentId';
  var DEV_KEY = 'rnaiDeviceId';
  function getCode() { try { return localStorage.getItem(KEY) || ''; } catch (e) { return ''; } }
  function getStudent() { try { return localStorage.getItem(STU_KEY) || ''; } catch (e) { return ''; } }
  function getDevice() {
    try {
      var d = localStorage.getItem(DEV_KEY);
      if (!d) {
        d = 'web-' + Math.random().toString(36).slice(2, 10) + Date.now().toString(36).slice(-4);
        localStorage.setItem(DEV_KEY, d);
      }
      return d;
    } catch (e) { return 'web-anon'; }
  }
  function setCode(c) {
    try { localStorage.setItem(KEY, c); } catch (e) {}
    document.cookie = 'rnai_code=' + encodeURIComponent(c) + '; path=/; max-age=31536000; SameSite=Lax' +
      (location.protocol === 'https:' ? '; Secure' : '');
  }
  function setStudent(s) {
    try { localStorage.setItem(STU_KEY, s); } catch (e) {}
    document.cookie = 'rnai_student=' + encodeURIComponent(s) + '; path=/; max-age=31536000; SameSite=Lax' +
      (location.protocol === 'https:' ? '; Secure' : '');
  }
  // ตั้ง cookie device_id ไว้สำหรับโหมดผู้เยี่ยมชมไม่ให้ประวัติปนกัน
  try {
    document.cookie = 'rnai_device=' + encodeURIComponent(getDevice()) + '; path=/; max-age=31536000; SameSite=Lax' +
      (location.protocol === 'https:' ? '; Secure' : '');
  } catch (e) {}

  var nativeFetch = window.fetch.bind(window);
  var gateOpen = false;
  window.fetch = function (input, init) {
    init = init || {};
    var url = typeof input === 'string' ? input : (input && input.url) || '';
    var code = getCode();
    var stu = getStudent();
    var dev = getDevice();
    if (!/^https?:\/\//i.test(url)) {
      var h = new Headers(init.headers || (typeof input !== 'string' && input.headers) || {});
      if (code) h.set('X-Access-Code', code);
      if (stu) h.set('X-Student-Id', stu);
      if (dev) h.set('X-Device-Id', dev);
      init.headers = h;
    }
    return nativeFetch(input, init).then(function (res) {
      if (res.status === 401) showGate(!!code);
      return res;
    });
  };

  function showGate(wrong) {
    if (gateOpen) return;
    gateOpen = true;
    var css = document.createElement('style');
    css.textContent =
      '.rg-bg{position:fixed;inset:0;z-index:9999;display:flex;align-items:center;justify-content:center;padding:20px;box-sizing:border-box;' +
      'background:rgba(6,28,16,.72);backdrop-filter:blur(4px);font-family:"Noto Sans Thai","Sarabun",sans-serif}' +
      '.rg-card{width:100%;max-width:390px;box-sizing:border-box;background:#fff;color:#15201A;border-radius:20px;overflow:hidden;' +
      'box-shadow:0 20px 50px rgba(0,0,0,.35)}' +
      '.rg-top{background:linear-gradient(135deg,#08391F,#0F5B32 55%,#13703E);color:#fff;padding:18px 22px;' +
      'border-bottom:3px solid #C9A227}' +
      '.rg-top b{display:block;font-size:19px}.rg-top span{font-size:13px;opacity:.88}' +
      '.rg-body{padding:18px 22px 22px}' +
      '.rg-lbl{display:block;font-size:13px;font-weight:700;color:#15201A;margin:0 0 6px}' +
      '.rg-body input{width:100%;box-sizing:border-box;font-size:16px;padding:11px 14px;border:1.5px solid #DCE4DA;' +
      'border-radius:12px;outline:none;margin-bottom:12px}' +
      '.rg-body input:focus{border-color:#C9A227;box-shadow:0 0 0 3px rgba(201,162,39,.25)}' +
      '.rg-err{color:#B43228;font-size:13px;margin:0 0 8px;min-height:1em;text-align:center}' +
      '.rg-body button{width:100%;min-height:46px;border:0;border-radius:12px;font:inherit;' +
      'font-size:16px;font-weight:700;background:#0F5B32;color:#fff;cursor:pointer}';
    document.head.appendChild(css);
    var bg = document.createElement('div');
    bg.className = 'rg-bg';
    bg.innerHTML =
      '<form class="rg-card" autocomplete="off">' +
      '<div class="rg-top"><b>STOU · มหาวิทยาลัยสุโขทัยธรรมาธิราช</b><span>กรอกรหัสนักศึกษา/อีเมล และรหัสเข้าใช้ระบบ</span></div>' +
      '<div class="rg-body">' +
      '<label class="rg-lbl">รหัสนักศึกษา หรือ อีเมล</label>' +
      '<input type="text" id="rgStudent" placeholder="เช่น รหัสนักศึกษา@stou.ac.th" value="' + getStudent().replace(/"/g, '&quot;') + '" required>' +
      '<label class="rg-lbl">รหัสเข้าใช้ระบบ</label>' +
      '<input type="password" id="rgCode" inputmode="text" placeholder="รหัสเข้าใช้" required>' +
      '<p class="rg-err">' + (wrong ? 'รหัสเข้าใช้ไม่ถูกต้อง ลองอีกครั้ง' : '') + '</p>' +
      '<button type="submit">บันทึกและเข้าใช้งาน</button></div></form>';
    document.body.appendChild(bg);
    var form = bg.querySelector('form');
    var stuInput = bg.querySelector('#rgStudent');
    var codeInput = bg.querySelector('#rgCode');
    setTimeout(function () { (stuInput.value ? codeInput : stuInput).focus(); }, 50);
    form.addEventListener('submit', function (e) {
      e.preventDefault();
      var s = stuInput.value.trim();
      var c = codeInput.value.trim();
      if (!s || !c) return;
      setStudent(s);
      setCode(c);
      nativeFetch('api/scholar/access-log', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Access-Code': c, 'X-Student-Id': s },
        body: JSON.stringify({ student_id: s, event: 'login', client: 'web' })
      }).finally(function () { location.reload(); });
    });
  }

  document.addEventListener('DOMContentLoaded', function () {
    var h = {};
    if (getCode()) h['X-Access-Code'] = getCode();
    if (getStudent()) h['X-Student-Id'] = getStudent();
    nativeFetch('api/scholar/status', { headers: h })
      .then(function (r) { return r.json(); })
      .then(function (d) { if (d && d.auth_required && !d.authorized) showGate(!!getCode()); })
      .catch(function () {});
  });
})();
