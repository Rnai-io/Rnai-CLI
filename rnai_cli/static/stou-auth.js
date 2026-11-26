/* รหัสเข้าใช้ Rnai Scholar (เมื่อเปิดสาธารณะผ่าน Tailscale Funnel)
   - แนบรหัสไปกับทุกคำขอ api/* อัตโนมัติ (header X-Access-Code + cookie)
   - ถ้าเซิร์ฟเวอร์ตอบ 401 จะแสดงหน้าต่างให้ใส่รหัส แล้วจำไว้ในเครื่อง */
(function () {
  var KEY = 'rnaiAccessCode';
  function getCode() { try { return localStorage.getItem(KEY) || ''; } catch (e) { return ''; } }
  function setCode(c) {
    try { localStorage.setItem(KEY, c); } catch (e) { /* โหมดส่วนตัว */ }
    document.cookie = 'rnai_code=' + encodeURIComponent(c) + '; path=/; max-age=31536000; SameSite=Lax' +
      (location.protocol === 'https:' ? '; Secure' : '');
  }

  var nativeFetch = window.fetch.bind(window);
  var gateOpen = false;
  window.fetch = function (input, init) {
    init = init || {};
    var url = typeof input === 'string' ? input : (input && input.url) || '';
    var code = getCode();
    if (code && !/^https?:\/\//i.test(url)) {
      var h = new Headers(init.headers || (typeof input !== 'string' && input.headers) || {});
      h.set('X-Access-Code', code);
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
      '.rg-card{width:100%;max-width:380px;box-sizing:border-box;background:#fff;color:#15201A;border-radius:20px;overflow:hidden;' +
      'box-shadow:0 20px 50px rgba(0,0,0,.35)}' +
      '.rg-top{background:linear-gradient(135deg,#08391F,#0F5B32 55%,#13703E);color:#fff;padding:20px 22px;' +
      'border-bottom:3px solid #C9A227}' +
      '.rg-top b{display:block;font-size:19px}.rg-top span{font-size:13.5px;opacity:.85}' +
      '.rg-body{padding:20px 22px 22px}' +
      '.rg-body input{width:100%;box-sizing:border-box;font-size:18px;padding:12px 14px;border:1.5px solid #DCE4DA;' +
      'border-radius:14px;letter-spacing:.08em;text-align:center;outline:none}' +
      '.rg-body input:focus{border-color:#C9A227;box-shadow:0 0 0 3px rgba(201,162,39,.25)}' +
      '.rg-err{color:#B43228;font-size:13.5px;margin:8px 0 0;min-height:1em;text-align:center}' +
      '.rg-body button{width:100%;margin-top:12px;min-height:48px;border:0;border-radius:14px;font:inherit;' +
      'font-size:16px;font-weight:700;background:#C9A227;color:#2A1F00;cursor:pointer}';
    document.head.appendChild(css);
    var bg = document.createElement('div');
    bg.className = 'rg-bg';
    bg.innerHTML =
      '<form class="rg-card" autocomplete="off">' +
      '<div class="rg-top"><b>Rnai Scholar · มสธ.</b><span>ใส่รหัสเข้าใช้ที่ได้รับจากผู้ดูแลระบบ</span></div>' +
      '<div class="rg-body"><input type="password" inputmode="text" placeholder="รหัสเข้าใช้" required>' +
      '<p class="rg-err">' + (wrong ? 'รหัสไม่ถูกต้อง ลองอีกครั้ง' : '') + '</p>' +
      '<button type="submit">เข้าใช้งาน</button></div></form>';
    document.body.appendChild(bg);
    var form = bg.querySelector('form');
    var input = bg.querySelector('input');
    setTimeout(function () { input.focus(); }, 50);
    form.addEventListener('submit', function (e) {
      e.preventDefault();
      var c = input.value.trim();
      if (!c) return;
      setCode(c);
      location.reload();
    });
  }

  // ตรวจตั้งแต่เปิดหน้า: ถ้าต้องใช้รหัสแต่ยังไม่มี/ผิด ให้ถามทันที
  document.addEventListener('DOMContentLoaded', function () {
    nativeFetch('api/scholar/status', { headers: getCode() ? { 'X-Access-Code': getCode() } : {} })
      .then(function (r) { return r.json(); })
      .then(function (d) { if (d && d.auth_required && !d.authorized) showGate(!!getCode()); })
      .catch(function () {});
  });
})();
