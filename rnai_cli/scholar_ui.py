# -*- coding: utf-8 -*-
"""เซิร์ฟเวอร์ UI ของโปรไฟล์สืบค้น (rnai-scholar-v1)

แยกจาก student_ui.py ของโหมดวิจัยโดยสิ้นเชิง คนละพอร์ต คนละ prompt คนละคลัง
student_ui.py ไม่ถูกแก้ จึงยังใช้เก็บข้อมูลวิทยานิพนธ์ได้ตามเดิม

ต่างจาก student_ui.py ที่จุดสำคัญสองข้อ

1. มี tool-calling loop จริง
   student_ui.py ส่ง system + user แล้วรับคำตอบกลับตรง ๆ โมเดลเรียกเครื่องมือไม่ได้เลย
   เครื่องมือหกตัวถูกเรียกได้แค่จากปุ่มใน UI ที่นี่โมเดลเรียกเองได้
   และผลการเรียกทุกครั้งถูกส่งกลับเข้าไปให้โมเดลอ่านต่อ

2. ไม่มีสถานะสัปดาห์และระดับการช่วยเหลือ
   ไม่มีการต่อบรรทัด [สถานะปัจจุบัน: สัปดาห์ที่ ...] เข้า SYSTEM prompt อีก
"""
from __future__ import annotations

import hmac
import json
import re
import os
import time
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

from . import config, history, scholar_tools as stools, ogs_tools
import httpx

from .providers import get_provider  # noqa: F401  (เก็บไว้ให้โมดูลอื่นที่ import จากที่นี่)
from .scholar_prompt import scholar_system_prompt

PORT = 8767

# ── เปิดสาธารณะผ่าน Tailscale Funnel ─────────────────────────────────────
# เว็บ/แอปเข้าได้ทั้งที่ราก "/" (ในบ้าน) และใต้ "/scholar/" (ลิงก์สาธารณะร่วมกับเกม)
_PREFIX = "/scholar"
# ตั้ง RNAI_ACCESS_CODE ใน .env ของเซิร์ฟเวอร์ → ทุก /api/* ต้องแนบรหัส (ยกเว้น /api/scholar/status)
_ACCESS_CODE = os.environ.get("RNAI_ACCESS_CODE", "").strip()
# จำกัดจำนวนคำถามแชทต่อนาทีต่อผู้ใช้ กันคนนอกยิงจน CPU เต็ม (เกมรันอยู่ VM เดียวกัน)
_CHAT_PER_MIN = int(os.environ.get("RNAI_CHAT_PER_MIN", "8"))
_RATE: dict[str, list[float]] = {}


def _rate_ok(key: str) -> bool:
    now = time.time()
    recent = [t for t in _RATE.get(key, []) if now - t < 60]
    ok = len(recent) < _CHAT_PER_MIN
    if ok:
        recent.append(now)
    _RATE[key] = recent
    return ok


def _cookie(raw: str, name: str) -> str:
    for part in (raw or "").split(";"):
        k, _, v = part.strip().partition("=")
        if k == name:
            from urllib.parse import unquote
            return unquote(v)
    return ""
DEFAULT_MODEL = "rnai-scholar-v1"

DEFAULT_SCHOLAR_PROJECTS = [
    {
        "id": "proj-thesis-master",
        "title": "วิทยานิพนธ์ (ปริญญาโท แผน ก)",
        "degree": "master",
        "plan": "แผน ก (ทำวิทยานิพนธ์ 12 หน่วยกิต)",
        "scope": "7 ขอบข่ายเทคโนโลยีและสื่อสารการศึกษา",
        "methodologies": ["วิจัยและพัฒนา (R&D)", "วิจัยเชิงทดลอง", "วิจัยเชิงสำรวจ"],
        "badge": "ปริญญาโท แผน ก",
        "icon": "🎓",
    },
    {
        "id": "proj-is-master",
        "title": "การศึกษาค้นคว้าอิสระ (ปริญญาโท แผน ข)",
        "degree": "master",
        "plan": "แผน ข (การศึกษาค้นคว้าอิสระ IS 6 หน่วยกิต + สอบประมวลความรู้)",
        "scope": "7 ขอบข่ายเทคโนโลยีและสื่อสารการศึกษา",
        "methodologies": ["วิจัยเชิงสำรวจ", "วิจัยและพัฒนา (R&D)", "วิจัยเชิงทดลอง"],
        "badge": "ปริญญาโท แผน ข",
        "icon": "📑",
    },
    {
        "id": "proj-dissertation-doc",
        "title": "ดุษฎีนิพนธ์ (ปริญญาเอก แบบ 1 และ แบบ 2)",
        "degree": "doctoral",
        "plan": "แบบ 1 (วิจัยล้วน) / แบบ 2 (ศึกษารายวิชา + วิจัย)",
        "scope": "7 ขอบข่ายเทคโนโลยีและสื่อสารการศึกษา",
        "methodologies": ["วิจัยและพัฒนา (R&D)", "วิจัยเชิงทดลอง", "วิจัยเชิงสำรวจ"],
        "badge": "ปริญญาเอก",
        "icon": "🏛️",
    },
]


def _projects_file() -> Path:
    try:
        p = Path.home() / ".rnai" / "scholar_projects.json"
        p.parent.mkdir(parents=True, exist_ok=True)
        return p
    except (PermissionError, OSError):
        p = Path(__file__).resolve().parent.parent / ".rnai" / "scholar_projects.json"
        p.parent.mkdir(parents=True, exist_ok=True)
        return p


def _load_custom_projects() -> list[dict]:
    pf = _projects_file()
    if pf.exists():
        try:
            return json.loads(pf.read_text(encoding="utf-8"))
        except Exception:
            return []
    return []


def _create_custom_project(data: dict) -> dict:
    projects = _load_custom_projects()
    title = (data.get("title") or "โครงการวิจัยใหม่").strip()
    slug = history._safe_slug(title)
    new_proj = {
        "id": f"proj-{int(time.time())}-{slug}",
        "title": title,
        "degree": data.get("degree", "master"),
        "plan": data.get("plan", ""),
        "work_type": data.get("work_type", "วิทยานิพนธ์"),
        "methodology": data.get("methodology", "วิจัยและพัฒนา (R&D)"),
        "domain": data.get("domain", "การสื่อสารทางการศึกษา"),
        "objective": data.get("objective", ""),
        "created": time.time(),
        "badge": data.get("work_type", "โครงการวิจัย"),
        "icon": "💡",
    }
    projects.append(new_proj)
    try:
        _projects_file().write_text(json.dumps(projects, ensure_ascii=False, indent=2), encoding="utf-8")
    except Exception:
        pass
    return {"ok": True, "project": new_proj}


# จำนวนรอบที่ยอมให้โมเดลเรียกเครื่องมือแล้ววนกลับมาคิดต่อในหนึ่งเทิร์น
# ด่าน max_tool_calls_per_turn เป็นเพดานจำนวนการเรียก ตัวนี้เป็นเพดานจำนวนรอบ
# ต้องมีทั้งสองอย่าง เพราะโมเดลที่วนไม่เลิกจะค้างเทิร์นไว้จนผู้ใช้รอเก้อ
MAX_TOOL_ROUNDS = 3

# ── ความเร็ว (CPU-only) ───────────────────────────────────────────────
# วัดจริงบน ubuntu-lab (4 vCPU, qwen3:8b Q4): เขียนได้ ~3.8 โทเค็น/วินาที
# • /no_think ในข้อความไม่ได้ปิดการคิดใน Ollama รุ่นใหม่ → เรียก /api/chat ตรง ส่ง "think": false
# • จำกัดความยาวคำตอบ เพราะทุก 100 โทเค็น ≈ 26 วินาที
_NUM_PREDICT = int(os.environ.get("RNAI_MAX_TOKENS", "700"))
_NUM_CTX = int(os.environ.get("RNAI_NUM_CTX", "8192"))
_BREVITY = ("\n\nรูปแบบคำตอบ: กระชับ ตรงประเด็น ไม่เกินประมาณ 8–10 บรรทัด "
            "เว้นแต่ผู้ใช้ขอรายละเอียดหรือขอตาราง ไม่ต้องทวนคำถาม ไม่ต้องใส่ลิงก์ซ้ำทุกข้อ"
            "\nห้ามใช้คำลงท้าย ครับ/ค่ะ/คะ เด็ดขาด และแทนตนเองว่า 'ผู้ช่วยสืบค้น' เท่านั้น")


def _ollama_url() -> str:
    base = (config.get("OLLAMA_BASE_URL") or "http://localhost:11434/v1").rstrip("/")
    return (base[:-3] if base.endswith("/v1") else base) + "/api/chat"


def _ollama_chat(msgs: list, tools: list | None = None, max_tokens: int = _NUM_PREDICT) -> dict:
    """เรียก Ollama native API (รองรับ think:false) คืน {content, tool_calls} รูปแบบเดียวกับเดิม"""
    payload = {
        "model": _model_name(),
        "messages": msgs,
        "stream": False,
        "think": False,
        "keep_alive": os.environ.get("RNAI_KEEP_ALIVE", "30m"),
        "options": {"temperature": 0.4, "top_p": 0.9, "repeat_penalty": 1.05,
                    "num_ctx": _NUM_CTX, "num_predict": max_tokens},
    }
    if tools:
        payload["tools"] = tools
    r = httpx.post(_ollama_url(), json=payload, timeout=300)
    if r.status_code == 404:
        raise RuntimeError(f"ไม่พบโมเดล {_model_name()!r} ใน Ollama — ตรวจด้วย: ollama list")
    r.raise_for_status()
    msg = (r.json().get("message") or {})
    content = msg.get("content") or ""
    # กันกรณีโมเดลยังพ่น <think>…</think> ออกมาในเนื้อหา
    if "</think>" in content:
        content = content.split("</think>", 1)[1]
    calls = []
    for c in msg.get("tool_calls") or []:
        fn = c.get("function") or {}
        calls.append({"id": c.get("id", ""), "type": "function",
                      "function": {"name": fn.get("name", ""), "arguments": fn.get("arguments") or {}}})
    return {"content": content.strip(), "tool_calls": calls}

_STATIC = Path(__file__).parent / "static"
_MIME = {".html": "text/html; charset=utf-8", ".js": "application/javascript; charset=utf-8",
         ".css": "text/css; charset=utf-8", ".json": "application/json; charset=utf-8",
         ".csv": "text/csv; charset=utf-8", ".png": "image/png", ".svg": "image/svg+xml",
         ".ico": "image/x-icon", ".jpg": "image/jpeg"}


def _asset(name: str):
    p = _STATIC / name
    if not p.is_file():
        return None
    return p.read_bytes(), _MIME.get(p.suffix, "application/octet-stream")


def _model_name() -> str:
    return config.get("SCHOLAR_MODEL") or DEFAULT_MODEL


def _parse_args(raw) -> dict:
    """arguments ของ tool call อาจมาเป็นสตริง JSON หรือ dict แล้วแต่ backend"""
    if isinstance(raw, dict):
        return raw
    if not raw:
        return {}
    try:
        return json.loads(raw)
    except (json.JSONDecodeError, TypeError):
        return {}


# ── ทางด่วน: ขอรายชื่อ/ตารางผลงานตามอาจารย์ที่ปรึกษา ─────────────────────────
# คำถามแบบนี้ไม่ต้องให้ AI เรียบเรียง (CPU เขียนได้ ~3.8 โทเค็น/วินาที ตารางยาวเกิน 3 นาที
# จนแอปตัดการเชื่อมต่อ) เซิร์ฟเวอร์ค้นคลังแล้วสร้างตารางเองทันที ครบทุกเรื่อง ไม่มีการแต่งเพิ่ม
_TITLE_RE = re.compile(r"(?:รศ\.|ผศ\.|ศ\.|ดร\.|อ\.|อาจารย์|ท่าน)\s*")
_LIST_INTENT = ("ผลงาน", "งานวิจัย", "รายชื่อ", "ตาราง", "ทั้งหมด", "เรื่องอะไร",
                "กี่เรื่อง", "ที่ปรึกษา", "เรื่องใด", "มีอะไรบ้าง")
_WORK_LABEL = {"is": "IS (แผน ข)", "thesis": "วิทยานิพนธ์ (แผน ก)",
               "dissertation": "ดุษฎีนิพนธ์", "institutional": "งานวิจัยสถาบัน"}


_FULL_ARCHIVE: list | None = None


def _full_archive() -> list:
    """คลังทุกสาขา (2,705 ระเบียน) — งาน IS ของแขนงเทคโนโลยีฯ ส่วนใหญ่ STOUIR บันทึกสาขาเป็น
    "ศึกษาศาสตร์" — การค้นตามอาจารย์ที่ปรึกษาใช้คลังนี้ เพื่อให้ได้ครบทุกแขนงที่อาจารย์ดูแล"""
    global _FULL_ARCHIVE
    if _FULL_ARCHIVE is None:
        f = Path(__file__).parent / "scholar_archive_2705.json"
        try:
            d = json.loads(f.read_text(encoding="utf-8"))
            _FULL_ARCHIVE = d["records"] if isinstance(d, dict) else d
        except Exception:
            _FULL_ARCHIVE = list(stools.load_archive())
    return _FULL_ARCHIVE


def _match_advisors(text: str) -> list[str]:
    clean = _TITLE_RE.sub("", text or "")
    names = sorted({a for r in _full_archive() for a in (r.get("advisor") or []) if a})
    full = [n for n in names if n in clean]
    if full:
        return full
    hits = []
    for n in names:
        first = n.split()[0] if n.split() else ""
        if len(first) >= 4 and first in clean:
            hits.append(n)
    return hits


def _advisor_fast_path(text: str, session_id: str) -> dict | None:
    if not any(k in text for k in _LIST_INTENT):
        return None
    matched = _match_advisors(text)
    # รวมชื่อที่สะกดต่างกันเล็กน้อยในคลัง (เช่น "…อนันต" ขาดการันต์) เข้ากับชื่อเต็ม
    groups: dict[str, set] = {}
    for n in sorted(matched, key=len, reverse=True):
        canon = next((c for c in groups if n in c), None)
        groups.setdefault(canon or n, set()).add(n)
    names = list(groups)
    if not names or len(names) > 3:
        return None
    t0 = time.time()
    archive = _full_archive()
    scoped = {r["record_id"] for r in stools.load_archive()}
    parts, trace = [], []
    for name in names:
        variants = groups[name]
        rows = [r for r in archive if variants & set(r.get("advisor") or [])]
        rows.sort(key=lambda r: -(r.get("year_be") or 0))
        in_scope = sum(1 for r in rows if r["record_id"] in scoped)
        trace.append({"tool": "advisor_lookup", "arguments": {"advisor": name}, "denied": False,
                      "reason": "fast_path", "result_summary": f"พบ {len(rows)} ระเบียน"})
        parts.append(f"**ผลงานที่มี {name} เป็นอาจารย์ที่ปรึกษา — พบ {len(rows)} เรื่อง**")
        if in_scope != len(rows):
            parts.append(f"_(เป็นงานของแขนงเทคโนโลยีและสื่อสารการศึกษา {in_scope} เรื่อง · "
                         f"อีก {len(rows) - in_scope} เรื่อง STOUIR ไม่ได้ระบุแขนงนี้)_")
        parts.append("")
        for i, r in enumerate(rows, 1):
            url = r.get("fulltext_url") or ""
            link = f" · [STOUIR]({url})" if url else ""
            wt = _WORK_LABEL.get(r.get("work_type", ""), r.get("work_type", ""))
            parts.append(f"{i}. **{r.get('title_th') or '-'}**  \n"
                         f"   {r.get('author') or '-'} · พ.ศ. {r.get('year_be') or '-'} · {wt}{link}")
        parts.append("")
    parts.append(f"_ที่มา: คลังงานวิจัย มสธ. (STOUIR) {len(archive):,} ระเบียน · "
                 f"ค้นตรงจากคลัง {time.time() - t0:.2f} วินาที_")
    return {"reply": "\n".join(parts), "tool_trace": trace, "rounds": 0,
            "model": "archive-direct", "fast_path": True}


def run_turn(text: str, session_id: str, history_msgs: list | None = None) -> dict:
    """เทิร์นหนึ่งของบทสนทนา พร้อม tool loop

    คืน {"reply": str, "tool_trace": [...], "rounds": int, "model": str}
    """
    stools.begin_turn(session_id)
    fast = _advisor_fast_path(text, session_id)
    if fast:
        return fast
    schemas = stools.tool_schemas()

    msgs = [{"role": "system", "content": scholar_system_prompt() + _BREVITY + "\n\n/no_think"}]
    msgs.extend(history_msgs or [])
    msgs.append({"role": "user", "content": text})

    trace: list = []
    reply = ""
    rounds = 0

    for rounds in range(1, MAX_TOOL_ROUNDS + 1):
        resp = _ollama_chat(msgs, tools=schemas)   # ห้ามสลับโมเดลเงียบ ๆ คำตอบต้องรู้ที่มา
        calls = resp.get("tool_calls") or []
        reply = resp.get("content") or ""

        if not calls:
            break

        msgs.append({"role": "assistant", "content": reply, "tool_calls": calls})
        for c in calls:
            fn = c.get("function", {}) or {}
            name = fn.get("name", "")
            args = _parse_args(fn.get("arguments"))
            result = stools.execute(name, args, session_id=session_id)
            parsed = _parse_args(result)
            trace.append({
                "tool": name,
                "arguments": args,
                "denied": bool(parsed.get("denied")),
                "reason": parsed.get("reason", ""),
                "result_summary": _summarize(name, parsed),
            })
            msgs.append({
                "role": "tool",
                "tool_call_id": c.get("id", ""),
                "name": name,
                "tool_name": name,
                "content": result,
            })
    else:
        # ครบเพดานรอบแล้วโมเดลยังเรียกเครื่องมืออยู่ ต้องบีบให้สรุปด้วยสิ่งที่มี
        msgs.append({
            "role": "user",
            "content": "ถึงเพดานการเรียกเครื่องมือแล้ว ให้สรุปคำตอบจากผลที่ค้นได้แล้วเท่านั้น "
                       "ห้ามเรียกเครื่องมือเพิ่ม และห้ามเติมข้อมูลที่ยังไม่ได้ค้น",
        })
        resp = _ollama_chat(msgs)
        reply = resp.get("content") or reply

    return {"reply": _clean_polite(reply) or "(ไม่มีคำตอบ)", "tool_trace": trace,
            "rounds": rounds, "model": _model_name()}


_POLITE_RE = re.compile(r"\s*(?:นะ)?(?:ครับ|ค่ะ|คะ)(?=[\s.,!?:;)\]]|$)")


def _clean_polite(text: str) -> str:
    """ลบคำลงท้าย ครับ/ค่ะ/คะ ตามกฎ Persona มสธ. (ไม่แตะคำอย่าง 'คะแนน')"""
    return _POLITE_RE.sub("", text or "").strip()


def _summarize(name: str, parsed: dict) -> str:
    if parsed.get("denied"):
        return "ถูกด่านปฏิเสธ"
    if "results" in parsed:
        n = len(parsed["results"])
        return f"พบ {n} ระเบียน" if n else (parsed.get("note") or "ไม่พบ")
    if "citations" in parsed:
        return f"สร้างรายการอ้างอิง {len(parsed['citations'])} รายการ"
    if "rows" in parsed:
        return f"ตารางสังเคราะห์ {len(parsed['rows'])} แถว"
    if "values" in parsed:
        return f"ภาพรวมคลัง {len(parsed['values'])} ค่า"
    if parsed.get("error") == "not_found":
        return "ไม่พบระเบียน"
    if "items" in parsed:
        return f"รายการอ่าน {parsed.get('total', 0)} เรื่อง"
    return parsed.get("status", "สำเร็จ")


class ScholarHandler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _sid(self) -> str:
        return self.headers.get("X-Session-ID", "").strip() or "default"

    def _json(self, obj: dict, code: int = 200):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _bytes(self, body: bytes, ctype: str):
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _code_ok(self) -> bool:
        if not _ACCESS_CODE:
            return True
        given = (self.headers.get("X-Access-Code", "")
                 or _cookie(self.headers.get("Cookie", ""), "rnai_code")).strip()
        return hmac.compare_digest(given.encode("utf-8"), _ACCESS_CODE.encode("utf-8"))

    def _client_key(self) -> str:
        fwd = self.headers.get("X-Forwarded-For", "").split(",")[0].strip()
        return fwd or self.client_address[0]

    def _route(self):
        """ตัด prefix /scholar ออก + ตรวจรหัสเข้าใช้ คืน None เมื่อส่งคำตอบไปแล้ว"""
        u = urlparse(self.path)
        p = u.path
        if p == _PREFIX:
            self.send_response(301)
            self.send_header("Location", _PREFIX + "/" + (("?" + u.query) if u.query else ""))
            self.send_header("Content-Length", "0")
            self.end_headers()
            return None
        if p.startswith(_PREFIX + "/"):
            p = p[len(_PREFIX):] or "/"
        if p.startswith("/api/") and p != "/api/scholar/status" and not self._code_ok():
            self._json({"error": "ต้องใส่รหัสเข้าใช้ก่อน", "auth_required": True}, 401)
            return None
        return p

    def _body(self) -> dict:
        length = int(self.headers.get("Content-Length", 0))
        if not length:
            return {}
        return json.loads(self.rfile.read(length))

    def do_GET(self):
        route = self._route()
        if route is None:
            return

        if route in ("/", "/index.html", "/scholar.html"):
            a = _asset("scholar.html")
            return self._bytes(*a) if a else self._json({"error": "scholar.html not found"}, 404)

        if route in ("/catalog", "/catalog.html"):
            a = _asset("catalog.html")
            return self._bytes(*a) if a else self._json({"error": "catalog.html not found"}, 404)

        if route in ("/guide", "/guide.html"):
            a = _asset("guide.html")
            return self._bytes(*a) if a else self._json({"error": "guide.html not found"}, 404)

        if route in (
            "/scholar.js", "/style.css", "/stou-theme.css", "/stou-ui.js", "/stou-auth.js",
            "/stou_research_2555_2569.csv", "/edtech_stou_2555_2569.csv",
            "/oet_logo_gold.png", "/oet_logo_gold_512.png", "/app_launcher_icon_512.png",
            "/favicon.ico"
        ):
            a = _asset(route.lstrip("/"))
            return self._bytes(*a) if a else self._json({"error": "asset not found"}, 404)

        if route == "/api/scholar/catalog":
            archive = stools.load_archive()
            light = []
            for r in archive:
                light.append({
                    "id": r.get("record_id"),
                    "y": r.get("year_be"),
                    "t": r.get("title_th"),
                    "a": r.get("author"),
                    "adv": r.get("advisor"),
                    "w": r.get("work_type"),
                    "m": r.get("methodology"),
                    "dom": r.get("domain"),
                    "u": r.get("fulltext_url"),
                    "p": r.get("program", ""),
                    "e": r.get("edtech_evidence", []),
                })
            return self._json(light)

        if route == "/api/scholar/status":
            archive = stools.load_archive()
            kb = ogs_tools.load_knowledge_base()
            categories = ogs_tools.list_guide_categories()
            return self._json({
                "model": _model_name(),
                "archive_size": len(archive),
                "guide_docs_count": len(kb),
                "guide_categories_count": len(categories),
                "shortlist_count": len(stools.load_shortlist()),
                "archive_ready": bool(archive),
                "guide_ready": bool(kb),
                "auth_required": bool(_ACCESS_CODE),
                "authorized": self._code_ok(),
            })

        if route == "/api/scholar/guide/categories":
            return self._json(ogs_tools.list_guide_categories())

        if route == "/api/scholar/guide/all":
            return self._json(ogs_tools.load_knowledge_base())

        if route == "/api/scholar/guide/search":
            q = parse_qs(urlparse(self.path).query)
            query = (q.get("q") or [""])[0]
            cat = (q.get("cat") or [""])[0]
            return self._json(ogs_tools.search_graduate_guide(query, category=cat))

        if route == "/api/scholar/facets":
            q = parse_qs(urlparse(self.path).query)
            facet = (q.get("facet") or ["program"])[0]
            return self._json(stools.execute_dict(
                "browse_facets", {"facet": facet}, session_id=self._sid()))

        if route == "/api/scholar/shortlist":
            q = parse_qs(urlparse(self.path).query)
            return self._json(stools.execute_dict(
                "get_shortlist", {"tag": (q.get("tag") or [""])[0]}, session_id=self._sid()))

        if route == "/api/scholar/stats":
            return self._json(stools.stats())

        if route == "/api/scholar/sessions":
            return self._json(history.list_sessions())

        if route.startswith("/api/scholar/sessions/"):
            sid = route[len("/api/scholar/sessions/"):].strip("/")
            d = history.load(sid)
            return self._json(d if d else {"error": "not found"}, 200 if d else 404)

        if route == "/api/scholar/projects":
            return self._json({
                "standard": DEFAULT_SCHOLAR_PROJECTS,
                "custom": _load_custom_projects(),
            })

        return self._json({"error": "not found"}, 404)

    def do_DELETE(self):
        route = self._route()
        if route is None:
            return
        if route.startswith("/api/scholar/sessions/"):
            sid = route[len("/api/scholar/sessions/"):].strip("/")
            ok = history.delete(sid)
            return self._json({"ok": ok})
        return self._json({"error": "not found"}, 404)

    def do_POST(self):
        route = self._route()
        if route is None:
            return
        try:
            # ทุก endpoint ด้านล่างผ่าน execute_dict() ซึ่งผ่านด่านเดียวกับที่โมเดลเจอ
            # ห้ามเรียก stools.search_archive() หรือฟังก์ชันเครื่องมืออื่นตรง ๆ จากที่นี่
            # เพราะจะข้ามด่าน allowlist ทำให้ส่งรหัสระเบียนปลอมเข้ามาทาง HTTP ได้
            if route == "/api/scholar/search":
                req = self._body()
                return self._json(stools.execute_dict("search_archive", {
                    "query_th": (req.get("query_th") or "").strip(),
                    "query_en": (req.get("query_en") or "").strip(),
                    "advisor": (req.get("advisor") or "").strip(),
                    "year_from": int(req.get("year_from") or 0),
                    "year_to": int(req.get("year_to") or 0),
                    "work_type": req.get("work_type") or "both",
                    "degree_level": req.get("degree_level") or "both",
                    "program": req.get("program") or "",
                    "top_k": int(req.get("top_k") or 10),
                    "sort_by": req.get("sort_by") or "relevance",
                }, session_id=self._sid()))

            if route == "/api/scholar/record":
                req = self._body()
                return self._json(stools.execute_dict(
                    "get_record", {"record_id": (req.get("record_id") or "").strip()},
                    session_id=self._sid()))

            if route == "/api/scholar/shortlist":
                req = self._body()
                return self._json(stools.execute_dict("save_to_shortlist", {
                    "record_id": (req.get("record_id") or "").strip(),
                    "note": req.get("note") or "",
                    "tag": req.get("tag") or "",
                }, session_id=self._sid()))

            if route == "/api/scholar/citation":
                req = self._body()
                return self._json(stools.execute_dict("format_citation", {
                    "record_ids": req.get("record_ids") or [],
                    "style": req.get("style") or "apa7",
                }, session_id=self._sid()))

            if route == "/api/scholar/guide/search":
                req = self._body()
                return self._json(stools.execute_dict("search_graduate_guide", {
                    "query": (req.get("query") or "").strip(),
                    "category": req.get("category") or "",
                    "top_k": int(req.get("top_k") or 4),
                }, session_id=self._sid()))

            if route == "/api/scholar/guide/doc":
                req = self._body()
                return self._json(ogs_tools.get_graduate_guide_doc(req.get("doc_id") or ""))

            if route == "/api/scholar/sessions/new":
                req = self._body()
                title = (req.get("title") or "สนทนาใหม่").strip()
                proj_name = (req.get("project_name") or "").strip()
                intent_text = f"โปรเจกต์: {proj_name}" if proj_name else ""
                sid = history.new_session(
                    title=title,
                    model=_model_name(),
                    intent=intent_text,
                    create_folder=False,
                    create_memory=False,
                )
                return self._json({"ok": True, "id": sid, "title": title})

            if route == "/api/scholar/projects/new":
                req = self._body()
                return self._json(_create_custom_project(req))

            if route == "/api/scholar/chat":
                if not _rate_ok(self._client_key()):
                    return self._json({"error": "ถามถี่เกินไป กรุณารอสักครู่แล้วลองใหม่"}, 429)
                req = self._body()
                text = (req.get("message") or "").strip()
                if not text:
                    return self._json({"error": "ข้อความว่าง"}, 400)
                sid = self._sid()
                t0 = time.time()
                try:
                    out = run_turn(text, sid, req.get("history") or [])
                except Exception as e:
                    return self._json({
                        "error": "เชื่อมต่อโมเดลไม่ได้ ตรวจว่า ollama ทำงานอยู่และมีโมเดล "
                                 f"{_model_name()} แล้วหรือยัง",
                        "detail": str(e),
                    }, 503)
                out["elapsed"] = time.time() - t0

                # บันทึกลง history อัตโนมัติ เพื่อให้ปรากฏใน Recent ทันที
                try:
                    rec = history.load(sid)
                    if not rec:
                        first_title = text.split("\n")[0][:45].strip() or "สนทนาใหม่"
                        history.new_session(
                            title=first_title,
                            model=_model_name(),
                            session_id=sid,
                            create_folder=False,
                            create_memory=False,
                        )
                    history.append(sid, "user", text)
                    history.append(sid, "assistant", out.get("reply", ""), model=_model_name())
                except Exception:
                    pass

                return self._json(out)

            return self._json({"error": "not found"}, 404)
        except Exception as e:
            return self._json({"error": str(e)}, 500)


def serve_scholar(port: int = PORT, host: str = "127.0.0.1", open_browser: bool = True):
    server = ThreadingHTTPServer((host, port), ScholarHandler)
    url = f"http://{'localhost' if host == '127.0.0.1' else host}:{port}"
    n = len(stools.load_archive())
    print("\n📚 Rnai Scholar — ผู้ช่วยสืบค้นคลัง IS และวิทยานิพนธ์ พร้อมใช้งาน")
    print(f"  • URL: {url}")
    print(f"  • โมเดล: {_model_name()}")
    print(f"  • ระเบียนในคลัง: {n}")
    if not n:
        print("    ⚠️  คลังว่าง ระบบจะตอบว่าค้นไม่ได้ ซึ่งถูกต้อง")
        print("       ใส่ข้อมูลที่ rnai_cli/scholar_archive.json หรือตั้ง RNAI_ARCHIVE")
    print("กด Ctrl+C เพื่อหยุด\n")
    if open_browser:
        try:
            webbrowser.open(url)
        except Exception:
            pass
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        server.server_close()
