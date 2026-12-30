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


def _load_dotenv_if_present():
    """โหลดไฟล์ .env ในโฟลเดอร์โครงการหากมี (ไม่ทับตัวแปรที่ตั้งใน shell แล้ว)"""
    env_file = Path(__file__).resolve().parent.parent / ".env"
    if not env_file.is_file():
        return
    try:
        for line in env_file.read_text(encoding="utf-8").splitlines():
            s = line.strip()
            if not s or s.startswith("#") or "=" not in s:
                continue
            k, _, v = s.partition("=")
            k = k.strip()
            v = v.strip().strip('"').strip("'")
            if k and k not in os.environ:
                os.environ[k] = v
    except Exception:
        pass


_load_dotenv_if_present()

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


def _normalize_user_key(raw: str) -> str:
    """แปลงรหัสนักศึกษา / ชื่อผู้ใช้ ให้เป็นคีย์โฟลเดอร์ที่ปลอดภัยและเป็นมาตรฐานเดียวกันข้ามเครื่อง"""
    import re
    s = (raw or "").strip().lower()
    if not s:
        return ""
    s = re.sub(r"[^a-z0-9._@ก-๛-]+", "_", s).strip("._-").replace("..", "_")
    return s[:64]


def _projects_file(user_key: str = "") -> Path:
    uk = _normalize_user_key(user_key)
    try:
        p = (Path.home() / ".rnai" / "users" / uk / "projects.json") if uk else (Path.home() / ".rnai" / "scholar_projects.json")
        p.parent.mkdir(parents=True, exist_ok=True)
        return p
    except (PermissionError, OSError):
        base = Path(__file__).resolve().parent.parent / ".rnai"
        p = (base / "users" / uk / "projects.json") if uk else (base / "scholar_projects.json")
        p.parent.mkdir(parents=True, exist_ok=True)
        return p


def _access_log_file() -> Path:
    """ไฟล์บันทึกการเข้าใช้งานของนักศึกษา (JSONL — 1 บรรทัดต่อ 1 เหตุการณ์)"""
    try:
        p = Path.home() / ".rnai" / "student_access_log.jsonl"
        p.parent.mkdir(parents=True, exist_ok=True)
        return p
    except (PermissionError, OSError):
        p = Path(__file__).resolve().parent.parent / ".rnai" / "student_access_log.jsonl"
        p.parent.mkdir(parents=True, exist_ok=True)
        return p


def _record_student_access(
    student_id: str,
    event: str = "login",
    client: str = "unknown",
    ip: str = "",
    session_id: str = "",
    detail: str = "",
) -> dict:
    sid_clean = (student_id or "").strip()[:120]
    entry = {
        "ts": time.time(),
        "iso": time.strftime("%Y-%m-%dT%H:%M:%S%z", time.localtime()),
        "student_id": sid_clean or "(ไม่ระบุ)",
        "event": event,
        "client": client,
        "ip": ip,
        "session_id": session_id,
        "detail": (detail or "")[:120],
    }
    try:
        lf = _access_log_file()
        with lf.open("a", encoding="utf-8") as f:
            f.write(json.dumps(entry, ensure_ascii=False) + "\n")
    except Exception:
        pass
    return entry


def _read_access_log_summary(limit: int = 100) -> dict:
    lf = _access_log_file()
    if not lf.is_file():
        return {"total_events": 0, "unique_students": 0, "students": [], "recent": []}
    rows = []
    try:
        for line in lf.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line:
                continue
            try:
                rows.append(json.loads(line))
            except Exception:
                continue
    except Exception:
        pass
    students = sorted({r.get("student_id", "") for r in rows if r.get("student_id") and r.get("student_id") != "(ไม่ระบุ)"})
    return {
        "total_events": len(rows),
        "unique_students": len(students),
        "students": students,
        "recent": list(reversed(rows[-limit:])),
    }


def _load_custom_projects(user_key: str = "") -> list[dict]:
    pf = _projects_file(user_key)
    if pf.exists():
        try:
            return json.loads(pf.read_text(encoding="utf-8"))
        except Exception:
            return []
    return []


def _create_custom_project(data: dict, user_key: str = "") -> dict:
    projects = _load_custom_projects(user_key)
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
        _projects_file(user_key).write_text(json.dumps(projects, ensure_ascii=False, indent=2), encoding="utf-8")
    except Exception:
        pass
    return {"ok": True, "project": new_proj}


def _delete_user_all_data(user_key: str) -> dict:
    """ลบข้อมูลทั้งหมดของผู้ใช้คนนี้ (ประวัติแชท + Shortlist + โครงการ)"""
    uk = _normalize_user_key(user_key)
    if not uk:
        return {"ok": False, "error": "missing user_key"}
    removed_sessions = history.delete_all_for_user(uk)
    removed_shortlist = stools.clear_shortlist(user_key=uk)
    pf = _projects_file(uk)
    removed_projects = False
    if pf.exists():
        try:
            pf.unlink()
            removed_projects = True
        except Exception:
            pass
    return {
        "ok": True,
        "user_key": uk,
        "removed_sessions": removed_sessions,
        "removed_shortlist": removed_shortlist,
        "removed_projects": removed_projects,
    }


# จำนวนรอบที่ยอมให้โมเดลเรียกเครื่องมือแล้ววนกลับมาคิดต่อในหนึ่งเทิร์น
# ด่าน max_tool_calls_per_turn เป็นเพดานจำนวนการเรียก ตัวนี้เป็นเพดานจำนวนรอบ
# ต้องมีทั้งสองอย่าง เพราะโมเดลที่วนไม่เลิกจะค้างเทิร์นไว้จนผู้ใช้รอเก้อ
MAX_TOOL_ROUNDS = 3

# ── โหมด Hybrid 3 ชั้น (Gemini ตัวหลัก → Groq สำรอง Cloud → Ollama สำรองออฟไลน์) ──
# RNAI_PROVIDER:
#   • auto   (ค่าเริ่มต้น) : ลอง Gemini → Groq → Ollama ตามลำดับที่มีคีย์ สลับอัตโนมัติเมื่อเน็ตหลุด/โควตาเต็ม
#   • gemini              : ใช้ Gemini API อย่างเดียว
#   • groq                : ใช้ Groq API อย่างเดียว
#   • ollama              : ใช้ Ollama ในเครื่องอย่างเดียว (ออฟไลน์ 100%)
DEFAULT_GEMINI_MODEL = "gemini-3.5-flash-lite"
DEFAULT_GEMINI_BACKUP_MODEL = "gemini-3.1-flash-lite"
DEFAULT_GEMINI_BASE_URL = "https://generativelanguage.googleapis.com/v1beta/openai"
DEFAULT_GROQ_MODEL = "openai/gpt-oss-120b"
DEFAULT_GROQ_BASE_URL = "https://api.groq.com/openai/v1"
_CLOUD_HTTP = httpx.Client(timeout=45.0)

# ── ความยาวคำตอบและบริบท ───────────────────────────────────────────────────
# • Ollama บน CPU-only ช้ากว่า (~3.8 โทเค็น/วินาที) แต่ 700 โทเค็นสั้นเกินไปจนตัดกลางลิงก์ Markdown
#   ปรับเริ่มต้นเป็น 1400 (ปรับลดใน .env ได้ด้วย RNAI_MAX_TOKENS) ส่วน Cloud (Gemini/Groq) เปิด 2048
_NUM_PREDICT = int(os.environ.get("RNAI_MAX_TOKENS", "1400"))
_CLOUD_MAX_TOKENS = int(os.environ.get("RNAI_GEMINI_MAX_TOKENS", "2048"))
_NUM_CTX = int(os.environ.get("RNAI_NUM_CTX", "8192"))
_BREVITY = ("\n\nรูปแบบคำตอบ: กระชับ ตรงประเด็น อ่านง่าย ครบทุกประเด็นที่ผู้ใช้ถาม "
            "ไม่ต้องทวนคำถามซ้ำ และปิดท้ายด้วยแหล่งอ้างอิง/ลิงก์ให้ครบถ้วน")


def _provider_mode() -> str:
    mode = (os.environ.get("RNAI_PROVIDER") or config.get("RNAI_PROVIDER") or "auto").strip().lower()
    return mode if mode in ("auto", "gemini", "groq", "ollama") else "auto"


def _gemini_api_key() -> str:
    return (os.environ.get("GEMINI_API_KEY") or config.get("GEMINI_API_KEY") or "").strip()


def _gemini_model() -> str:
    return (os.environ.get("GEMINI_MODEL") or config.get("GEMINI_MODEL") or DEFAULT_GEMINI_MODEL).strip()


def _gemini_backup_model() -> str:
    return (os.environ.get("GEMINI_BACKUP_MODEL") or config.get("GEMINI_BACKUP_MODEL") or DEFAULT_GEMINI_BACKUP_MODEL).strip()


def _gemini_reasoning_effort() -> str:
    val = (os.environ.get("GEMINI_REASONING_EFFORT") or config.get("GEMINI_REASONING_EFFORT") or "low").strip().lower()
    return val if val in ("none", "low", "medium", "high") else "low"


def _gemini_base_url() -> str:
    return (os.environ.get("GEMINI_BASE_URL") or config.get("GEMINI_BASE_URL") or DEFAULT_GEMINI_BASE_URL).strip().rstrip("/")


def _groq_api_key() -> str:
    return (os.environ.get("GROQ_API_KEY") or config.get("GROQ_API_KEY") or "").strip()


def _groq_model() -> str:
    return (os.environ.get("GROQ_MODEL") or config.get("GROQ_MODEL") or DEFAULT_GROQ_MODEL).strip()


def _groq_base_url() -> str:
    return (os.environ.get("GROQ_BASE_URL") or config.get("GROQ_BASE_URL") or DEFAULT_GROQ_BASE_URL).strip().rstrip("/")


def _ollama_url() -> str:
    base = (os.environ.get("OLLAMA_BASE_URL") or config.get("OLLAMA_BASE_URL") or "http://localhost:11434/v1").rstrip("/")
    return (base[:-3] if base.endswith("/v1") else base) + "/api/chat"


def _active_model_display() -> str:
    mode = _provider_mode()
    if mode == "gemini":
        return _gemini_model()
    if mode == "groq":
        return _groq_model()
    if mode == "ollama":
        return _model_name()
    if _gemini_api_key():
        return f"{_gemini_model()} (Hybrid)"
    if _groq_api_key():
        return f"{_groq_model()} (Hybrid)"
    return _model_name()


def _clean_truncated_markdown(text: str, truncated: bool) -> str:
    if not text or not truncated:
        return text
    # ตัดลิงก์ Markdown ที่ยังไม่ปิดวงเล็บท้ายข้อความออก ไม่ให้แสดงผลพัง
    import re
    cleaned = re.sub(r"\[[^\]]*(?:\]\([^)]*)?$", "", text).rstrip()
    return cleaned + "\n\n*(คำตอบยาวถึงขีดจำกัดความยาว — สามารถสอบถามต่อเพิ่มเติมได้)*"


def _to_openai_messages(msgs: list, keep_extra_content: bool = False) -> list:
    """แปลงรายการ messages ให้อยู่ในรูปแบบมาตรฐาน OpenAI-compatible สำหรับ Gemini/Groq API"""
    out = []
    for m in msgs:
        role = m.get("role")
        if role == "system":
            content = (m.get("content") or "").replace("\n\n/no_think", "").strip()
            out.append({"role": "system", "content": content})
        elif role == "assistant" and m.get("tool_calls"):
            oai_calls = []
            for idx, c in enumerate(m.get("tool_calls") or []):
                fn = c.get("function") or {}
                raw_args = fn.get("arguments")
                args_str = raw_args if isinstance(raw_args, str) else json.dumps(raw_args or {}, ensure_ascii=False)
                tc = {
                    "id": c.get("id") or f"call_{idx}",
                    "type": "function",
                    "function": {"name": fn.get("name", ""), "arguments": args_str},
                }
                if keep_extra_content and c.get("extra_content"):
                    tc["extra_content"] = c["extra_content"]
                oai_calls.append(tc)
            entry = {"role": "assistant", "tool_calls": oai_calls}
            if m.get("content"):
                entry["content"] = m["content"]
            out.append(entry)
        elif role == "tool":
            out.append({
                "role": "tool",
                "tool_call_id": m.get("tool_call_id") or "call_0",
                "name": m.get("name") or m.get("tool_name") or "",
                "content": m.get("content") or "",
            })
        else:
            out.append({"role": role, "content": m.get("content") or ""})
    return out


def _compact_msgs_for_tpm(msgs: list, max_tool_chars: int = 1800, max_hist: int = 6) -> list:
    """บีบอัดประวัติและผลลัพธ์เครื่องมือให้ปลอดภัยใต้เพดาน 8,000 TPM ของ Groq"""
    out = []
    for idx, m in enumerate(msgs):
        role = m.get("role")
        if role == "tool":
            c = m.get("content") or ""
            if len(c) > max_tool_chars:
                c = c[:max_tool_chars] + "\n...(ตัดทอนเพื่อความกระชับ)"
            out.append({**m, "content": c})
        elif role in ("user", "assistant") and idx > 0 and idx < len(msgs) - max_hist:
            continue
        else:
            out.append(m)
    return out


def _openai_compat_chat(
    provider_label: str,
    base_url: str,
    api_key: str,
    model: str,
    msgs: list,
    tools: list | None = None,
    max_tokens: int = _CLOUD_MAX_TOKENS,
    keep_extra_content: bool = False,
    reasoning_effort: str | None = None,
    retries_on_503: int = 0,
) -> dict:
    """เรียก OpenAI-compatible API (Gemini / Groq) คืน {content, tool_calls}"""
    if not api_key:
        raise RuntimeError(f"ยังไม่ได้ตั้งค่า API key สำหรับ {provider_label}")
    payload: dict = {
        "model": model,
        "messages": _to_openai_messages(msgs, keep_extra_content=keep_extra_content),
        "max_tokens": max_tokens,
        "temperature": 0.35,
    }
    if reasoning_effort:
        payload["reasoning_effort"] = reasoning_effort
    if tools:
        payload["tools"] = tools
        payload["tool_choice"] = "auto"
    headers = {
        "Content-Type": "application/json",
        "Authorization": f"Bearer {api_key}",
    }
    r = None
    for attempt in range(retries_on_503 + 1):
        r = _CLOUD_HTTP.post(f"{base_url}/chat/completions", json=payload, headers=headers, timeout=35.0)
        if r.status_code in (429, 502, 503, 504) and attempt < retries_on_503:
            time.sleep(0.45)
            continue
        break
    if r is None or r.status_code >= 400:
        code = r.status_code if r is not None else 0
        txt = r.text[:240] if r is not None else "no response"
        raise RuntimeError(f"{provider_label} API error HTTP {code}: {txt}")
    data = r.json()
    choice = (data.get("choices") or [{}])[0]
    msg = choice.get("message") or {}
    content = (msg.get("content") or "").strip()
    if "</think>" in content:
        content = content.split("</think>", 1)[1].strip()
    truncated = choice.get("finish_reason") == "length"
    calls = []
    for idx, c in enumerate(msg.get("tool_calls") or []):
        fn = c.get("function") or {}
        tc = {
            "id": c.get("id") or f"call_{idx}",
            "type": "function",
            "function": {"name": fn.get("name", ""), "arguments": _parse_args(fn.get("arguments"))},
        }
        if keep_extra_content and c.get("extra_content"):
            tc["extra_content"] = c["extra_content"]
        calls.append(tc)
    return {"content": _clean_truncated_markdown(content, truncated), "tool_calls": calls}


def _gemini_chat(
    msgs: list,
    tools: list | None = None,
    max_tokens: int = _CLOUD_MAX_TOKENS,
    model_override: str | None = None,
) -> dict:
    return _openai_compat_chat(
        "Gemini", _gemini_base_url(), _gemini_api_key(), model_override or _gemini_model(),
        msgs, tools=tools, max_tokens=max_tokens, keep_extra_content=True,
        reasoning_effort=_gemini_reasoning_effort(), retries_on_503=1,
    )


def _groq_chat(msgs: list, tools: list | None = None, max_tokens: int = _CLOUD_MAX_TOKENS) -> dict:
    compact = _compact_msgs_for_tpm(msgs)
    return _openai_compat_chat(
        "Groq", _groq_base_url(), _groq_api_key(), _groq_model(),
        compact, tools=tools, max_tokens=min(max_tokens, 1600), keep_extra_content=False,
    )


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
    data = r.json()
    msg = (data.get("message") or {})
    content = msg.get("content") or ""
    # กันกรณีโมเดลยังพ่น <think>…</think> ออกมาในเนื้อหา
    if "</think>" in content:
        content = content.split("</think>", 1)[1]
    truncated = data.get("done_reason") == "length"
    calls = []
    for idx, c in enumerate(msg.get("tool_calls") or []):
        fn = c.get("function") or {}
        calls.append({"id": c.get("id") or f"call_{idx}", "type": "function",
                      "function": {"name": fn.get("name", ""), "arguments": fn.get("arguments") or {}}})
    return {"content": _clean_truncated_markdown(content.strip(), truncated), "tool_calls": calls}


def _call_llm(msgs: list, tools: list | None = None) -> tuple[dict, str, str, bool, str]:
    """เรียกโมเดลตามโหมด Hybrid 3 ชั้น (Gemini → Groq → Ollama)
    คืน (resp, provider, model_name, fallback_used, fallback_reason)
    """
    mode = _provider_mode()
    if mode == "ollama":
        return _ollama_chat(msgs, tools=tools), "ollama", _model_name(), False, ""
    if mode == "gemini":
        return _gemini_chat(msgs, tools=tools), "gemini", _gemini_model(), False, ""
    if mode == "groq":
        return _groq_chat(msgs, tools=tools), "groq", _groq_model(), False, ""

    # mode == "auto" (4-tier Fast Hybrid Cascade: Gemini Primary → Gemini Backup → Groq → Ollama)
    chain: list[tuple[str, str, object]] = []
    if _gemini_api_key():
        primary = _gemini_model()
        backup = _gemini_backup_model()
        chain.append(("gemini", primary, _gemini_chat))
        if backup and backup != primary:
            chain.append(("gemini-backup", backup, lambda m, tools=None, b=backup: _gemini_chat(m, tools=tools, model_override=b)))
    if _groq_api_key():
        chain.append(("groq", _groq_model(), _groq_chat))
    chain.append(("ollama", _model_name(), _ollama_chat))

    errors: list[str] = []
    for idx, (prov, model_name, fn) in enumerate(chain):
        try:
            resp = fn(msgs, tools=tools)
            return resp, prov, model_name, (idx > 0), " | ".join(errors)
        except Exception as err:
            errors.append(f"{prov}: {err}")
            if idx == len(chain) - 1:
                raise RuntimeError(" | ".join(errors)) from err
    raise RuntimeError("ไม่พบผู้ให้บริการโมเดลที่พร้อมใช้งาน")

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


def run_turn(text: str, session_id: str, history_msgs: list | None = None) -> dict:
    """เทิร์นหนึ่งของบทสนทนา พร้อม tool loop (รองรับ Hybrid Gemini + Ollama Fallback)

    คืน {"reply": str, "tool_trace": [...], "rounds": int, "model": str,
         "provider": str, "fallback_used": bool}
    """
    stools.begin_turn(session_id)
    schemas = stools.tool_schemas()

    msgs = [{"role": "system", "content": scholar_system_prompt() + _BREVITY + "\n\n/no_think"}]
    clean_hist = list(history_msgs or [])
    # กันกรณีแอปส่งข้อความล่าสุดซ้ำเข้ามาทั้งใน history และ message
    while clean_hist and clean_hist[-1].get("role") == "user" and (clean_hist[-1].get("content") or "").strip() == text.strip():
        clean_hist.pop()
    msgs.extend(clean_hist)
    msgs.append({"role": "user", "content": text})

    trace: list = []
    reply = ""
    rounds = 0
    used_provider = "ollama"
    used_model = _model_name()
    fallback_used = False
    fallback_reason = ""

    for rounds in range(1, MAX_TOOL_ROUNDS + 1):
        resp, used_provider, used_model, fb, fb_err = _call_llm(msgs, tools=schemas)
        if fb:
            fallback_used = True
            fallback_reason = fb_err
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
                "tool_call_id": c.get("id", "") or f"call_{len(trace)}",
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
        resp, used_provider, used_model, fb, fb_err = _call_llm(msgs)
        if fb:
            fallback_used = True
            fallback_reason = fb_err
        reply = resp.get("content") or reply

    # กันกรณีโมเดลคืนข้อความว่างหลังเรียกเครื่องมือ: บังคับสรุปผลแบบไม่ใช้เครื่องมืออีก 1 ครั้ง
    if not (reply or "").strip():
        msgs.append({
            "role": "user",
            "content": "กรุณาสรุปคำตอบเป็นภาษาไทยที่ชัดเจน กระชับ จากข้อมูลที่ค้นได้ข้างต้น (ห้ามส่งข้อความว่าง)",
        })
        try:
            resp2, used_provider, used_model, fb2, fb_err2 = _call_llm(msgs, tools=None)
            if fb2:
                fallback_used = True
                fallback_reason = fb_err2
            reply = (resp2.get("content") or "").strip()
        except Exception:
            pass

    out = {
        "reply": reply or "(ไม่มีคำตอบ)",
        "tool_trace": trace,
        "rounds": rounds,
        "model": used_model,
        "provider": used_provider,
        "fallback_used": fallback_used,
    }
    if fallback_reason:
        out["fallback_reason"] = fallback_reason
    return out


def _summarize(name: str, parsed: dict) -> str:
    if parsed.get("denied"):
        return "ถูกด่านปฏิเสธ"
    if "results" in parsed:
        n = len(parsed["results"])
        tm = parsed.get("total_matched")
        if tm and tm > n:
            return f"พบ {tm} ระเบียน (แสดง {n})"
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

    def _user_identity(self, req: dict | None = None) -> tuple[str, str]:
        """คืน (raw_student_id, safe_user_key) แยกข้อมูลรายคน:
        1) รหัสนักศึกษา/ชื่อผู้ใช้ (ย้ายเครื่องแล้วประวัติตามไปด้วยได้)
        2) โหมดผู้เยี่ยมชม: แยกตาม X-Device-Id หรือ session เพื่อไม่ให้ปนกับคนอื่น"""
        raw_stu = (
            (req.get("student_id") if isinstance(req, dict) else "")
            or self.headers.get("X-Student-Id", "")
            or _cookie(self.headers.get("Cookie", ""), "rnai_student")
        ).strip()
        if raw_stu:
            uk = _normalize_user_key(raw_stu)
            if uk:
                return raw_stu, uk
        dev_id = (
            (req.get("device_id") if isinstance(req, dict) else "")
            or self.headers.get("X-Device-Id", "")
            or _cookie(self.headers.get("Cookie", ""), "rnai_device")
        ).strip()
        if dev_id:
            uk = _normalize_user_key(f"guest_{dev_id}")
            if uk:
                return "", uk
        sid = self._sid()
        return "", _normalize_user_key(f"guest_{sid}") or "guest_default"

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

        if route in ("/privacy", "/privacy.html"):
            a = _asset("privacy.html")
            return self._bytes(*a) if a else self._json({"error": "privacy.html not found"}, 404)

        if route in ("/support", "/support.html"):
            a = _asset("support.html")
            return self._bytes(*a) if a else self._json({"error": "support.html not found"}, 404)

        if route in (
            "/scholar.js", "/style.css", "/stou-theme.css", "/stou-ui.js", "/stou-auth.js",
            "/stou_research_2555_2569.csv", "/edtech_stou_2555_2569.csv",
            "/rnai_logo.png", "/oet_logo_gold.png", "/oet_logo_gold_512.png", "/app_launcher_icon_512.png",
            "/stou_seal_official.png", "/stou_seal_official.svg", "/stou_logo_official.png",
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
                })
            return self._json(light)

        if route == "/api/scholar/status":
            archive = stools.load_archive()
            kb = ogs_tools.load_knowledge_base()
            categories = ogs_tools.list_guide_categories()
            raw_stu, uk = self._user_identity()
            return self._json({
                "model": _active_model_display(),
                "provider": _provider_mode(),
                "gemini_configured": bool(_gemini_api_key()),
                "gemini_model": _gemini_model(),
                "groq_configured": bool(_groq_api_key()),
                "groq_model": _groq_model(),
                "ollama_model": _model_name(),
                "archive_size": len(archive),
                "guide_docs_count": len(kb),
                "guide_categories_count": len(categories),
                "shortlist_count": len(stools.load_shortlist(user_key=uk)),
                "archive_ready": bool(archive),
                "guide_ready": bool(kb),
                "auth_required": bool(_ACCESS_CODE),
                "authorized": self._code_ok(),
                "student_id": raw_stu,
                "user_key": uk,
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
            _, uk = self._user_identity()
            sid = self._sid()
            stools.set_session_user(sid, uk)
            return self._json(stools.execute_dict(
                "get_shortlist", {"tag": (q.get("tag") or [""])[0]}, session_id=sid))

        if route == "/api/scholar/stats":
            return self._json(stools.stats())

        if route == "/api/scholar/sessions":
            _, uk = self._user_identity()
            return self._json(history.list_sessions(user_id=uk))

        if route.startswith("/api/scholar/sessions/"):
            _, uk = self._user_identity()
            sid = route[len("/api/scholar/sessions/"):].strip("/")
            d = history.load(sid, user_id=uk)
            return self._json(d if d else {"error": "not found"}, 200 if d else 404)

        if route == "/api/scholar/projects":
            _, uk = self._user_identity()
            return self._json({
                "standard": DEFAULT_SCHOLAR_PROJECTS,
                "custom": _load_custom_projects(user_key=uk),
            })

        if route == "/api/scholar/access-log":
            q = parse_qs(urlparse(self.path).query)
            limit = min(500, max(1, int((q.get("limit") or ["100"])[0])))
            return self._json(_read_access_log_summary(limit=limit))

        return self._json({"error": "not found"}, 404)

    def do_DELETE(self):
        route = self._route()
        if route is None:
            return
        if route == "/api/scholar/user/data":
            _, uk = self._user_identity()
            return self._json(_delete_user_all_data(uk))
        if route.startswith("/api/scholar/sessions/"):
            _, uk = self._user_identity()
            sid = route[len("/api/scholar/sessions/"):].strip("/")
            ok = history.delete(sid, user_id=uk)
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
                _, uk = self._user_identity(req)
                sid = self._sid()
                stools.set_session_user(sid, uk)
                return self._json(stools.execute_dict("save_to_shortlist", {
                    "record_id": (req.get("record_id") or "").strip(),
                    "note": req.get("note") or "",
                    "tag": req.get("tag") or "",
                }, session_id=sid))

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
                _, uk = self._user_identity(req)
                title = (req.get("title") or "สนทนาใหม่").strip()
                proj_name = (req.get("project_name") or "").strip()
                intent_text = f"โปรเจกต์: {proj_name}" if proj_name else ""
                sid = history.new_session(
                    title=title,
                    model=_model_name(),
                    intent=intent_text,
                    create_folder=False,
                    create_memory=False,
                    user_id=uk,
                )
                return self._json({"ok": True, "id": sid, "title": title, "user_key": uk})

            if route == "/api/scholar/projects/new":
                req = self._body()
                _, uk = self._user_identity(req)
                return self._json(_create_custom_project(req, user_key=uk))

            if route == "/api/scholar/access-log":
                req = self._body()
                student_id = (
                    req.get("student_id")
                    or self.headers.get("X-Student-Id", "")
                    or _cookie(self.headers.get("Cookie", ""), "rnai_student")
                ).strip()
                client = (req.get("client") or "mobile").strip()
                event = (req.get("event") or "login").strip()
                entry = _record_student_access(
                    student_id=student_id,
                    event=event,
                    client=client,
                    ip=self._client_key(),
                    session_id=self._sid(),
                    detail=str(req.get("detail") or ""),
                )
                return self._json({"ok": True, "recorded": entry})

            if route == "/api/scholar/chat":
                if not _rate_ok(self._client_key()):
                    return self._json({"error": "ถามถี่เกินไป กรุณารอสักครู่แล้วลองใหม่"}, 429)
                req = self._body()
                text = (req.get("message") or "").strip()
                if not text:
                    return self._json({"error": "ข้อความว่าง"}, 400)
                sid = self._sid()
                student_id, uk = self._user_identity(req)
                stools.set_session_user(sid, uk)
                _record_student_access(
                    student_id=student_id or uk,
                    event="chat",
                    client=(req.get("client") or ("mobile" if sid.startswith("mob") else "web")),
                    ip=self._client_key(),
                    session_id=sid,
                    detail=text[:80],
                )
                t0 = time.time()
                try:
                    out = run_turn(text, sid, req.get("history") or [])
                except Exception as e:
                    return self._json({
                        "error": "เชื่อมต่อโมเดลไม่ได้ ตรวจค่า GEMINI_API_KEY หรือตรวจว่า ollama "
                                 f"ทำงานอยู่และมีโมเดล {_model_name()} แล้วหรือยัง",
                        "detail": str(e),
                    }, 503)
                out["elapsed"] = time.time() - t0
                out["user_key"] = uk
                used_model = out.get("model") or _active_model_display()

                # บันทึกลง history แยกรายคน (ย้ายเครื่องแล้วประวัติตามไปด้วยได้เมื่อใช้รหัส น.ศ. เดียวกัน)
                try:
                    rec = history.load(sid, user_id=uk)
                    if not rec:
                        first_title = text.split("\n")[0][:45].strip() or "สนทนาใหม่"
                        history.new_session(
                            title=first_title,
                            model=used_model,
                            session_id=sid,
                            create_folder=False,
                            create_memory=False,
                            user_id=uk,
                        )
                    history.append(sid, "user", text, user_id=uk)
                    history.append(sid, "assistant", out.get("reply", ""), model=used_model, user_id=uk)
                except Exception:
                    pass

                return self._json(out)

            return self._json({"error": "not found"}, 404)
        except Exception as e:
            return self._json({"error": str(e)}, 500)


class ReuseAddressServer(ThreadingHTTPServer):
    allow_reuse_address = True


def serve_scholar(port: int = PORT, host: str = "127.0.0.1", open_browser: bool = True):
    _load_dotenv_if_present()
    server = ReuseAddressServer((host, port), ScholarHandler)
    url = f"http://{'localhost' if host == '127.0.0.1' else host}:{port}"
    n = len(stools.load_archive())
    mode = _provider_mode()
    print("\n📚 Rnai Scholar — ผู้ช่วยสืบค้นคลัง IS และวิทยานิพนธ์ พร้อมใช้งาน")
    print(f"  • URL: {url}")
    if mode == "auto":
        chain_names = []
        if _gemini_api_key():
            chain_names.append(f"Gemini ({_gemini_model()})")
        if _groq_api_key():
            chain_names.append(f"Groq ({_groq_model()})")
        chain_names.append(f"Ollama ({_model_name()})")
        if len(chain_names) > 1:
            print(f"  • โหมด: Hybrid ({' → '.join(chain_names)})")
        else:
            print(f"  • โหมด: Local Ollama ({_model_name()})")
    elif mode == "gemini":
        print(f"  • โหมด: Gemini API ({_gemini_model()})")
    elif mode == "groq":
        print(f"  • โหมด: Groq API ({_groq_model()})")
    else:
        print(f"  • โหมด: Local Ollama ({_model_name()})")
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
