# -*- coding: utf-8 -*-
"""เครื่องมือของโปรไฟล์สืบค้น (rnai-scholar-v1) — แปดตัวตาม rnai_search_tools_v1.json

ระบบนี้แยกจากเครื่องมือวิจัยของวิทยานิพนธ์โดยสิ้นเชิง
research_tools.py ของ v4.1 ไม่ถูกแก้ และยังใช้เก็บข้อมูลวิจัยได้ตามเดิม

ต่างจาก research_tools.py ที่จุดสำคัญสามข้อ

1. ไม่มีสถานะสัปดาห์และไม่มีระดับการถอนความช่วยเหลือ
   ด่าน top_k_cap_by_fading_level, learner_query_attempted, learner_authored
   และ learner_reported ถูกถอดออกทั้งหมด เพราะกลไก scaffolding ไม่ใช่หน้าที่ของระบบนี้

2. ด่านหลักเปลี่ยนเป็น session_record_allowlist
   เครื่องมือที่รับ record_id จะรับได้เฉพาะรหัสที่ search_archive หรือ find_related
   เคยคืนในเซสชันนั้นจริง เหตุผล — ความเสียหายที่ร้ายแรงที่สุดของผู้ช่วยสืบค้น
   คือการอ้างงานวิจัยที่ไม่มีอยู่ ถ้าโมเดลเดารหัสขึ้นมาแล้วระบบดึงบรรณานุกรมให้
   นักศึกษาจะนำไปใส่ในเล่มโดยไม่รู้ตัว ด่านนี้ทำให้การเดารหัสกลายเป็นการถูกปฏิเสธ
   ไม่ใช่การได้ข้อมูลปลอม

3. การสรุปเนื้อหาไม่ใช่ข้อห้าม
   ไม่มี forbidden_in_research_build เพราะระบบนี้ไม่ผูกกับขอบเขตในข้อเสนอวิทยานิพนธ์
"""
from __future__ import annotations

import json
import time
import uuid
from collections import OrderedDict
from pathlib import Path

from . import config

# ── ที่เก็บสถานะและ log ──────────────────────────────────────────────────────
def _resolve_state_dir() -> Path:
    try:
        p = Path.home() / ".rnai" / "scholar"
        p.mkdir(parents=True, exist_ok=True)
        return p
    except (PermissionError, OSError):
        p = Path(__file__).resolve().parent.parent / ".rnai" / "scholar"
        p.mkdir(parents=True, exist_ok=True)
        return p

STATE_DIR = _resolve_state_dir()
LOG_PATH = STATE_DIR / "tool_calls.jsonl"
SHORTLIST_PATH = STATE_DIR / "shortlist.json"

# ── สถานะต่อเซสชัน ──────────────────────────────────────────────────────────
# เซิร์ฟเวอร์เป็นโปรเซสเดียว จึงเก็บในหน่วยความจำได้ ไม่ต้องแตะดิสก์ทุกเทิร์น
# จำกัดจำนวนเซสชันไว้ เพื่อไม่ให้โตไม่มีเพดานเมื่อเปิดใช้นาน
_MAX_SESSIONS = 200
_allowlist: "OrderedDict[str, set]" = OrderedDict()   # session_id -> set(record_id)
_turn_calls: "OrderedDict[str, int]" = OrderedDict()  # session_id -> จำนวนครั้งในเทิร์นนี้
_turn_ids: "OrderedDict[str, str]" = OrderedDict()    # session_id -> turn_id
_session_users: "OrderedDict[str, str]" = OrderedDict()  # session_id -> safe user_key


def set_session_user(session_id: str, user_key: str) -> None:
    if not user_key:
        return
    _session_users[session_id] = user_key
    _session_users.move_to_end(session_id)
    while len(_session_users) > _MAX_SESSIONS:
        _session_users.popitem(last=False)


def _shortlist_path(user_key: str = "") -> Path:
    import re
    uk = (user_key or "").strip()
    if not uk:
        return SHORTLIST_PATH
    safe_u = re.sub(r"[^a-zA-Z0-9._@ก-๛-]+", "_", uk.lower()).strip("._-").replace("..", "_")[:64] or "guest"
    try:
        p = Path.home() / ".rnai" / "users" / safe_u / "shortlist.json"
        p.parent.mkdir(parents=True, exist_ok=True)
        return p
    except (PermissionError, OSError):
        p = Path(__file__).resolve().parent.parent / ".rnai" / "users" / safe_u / "shortlist.json"
        p.parent.mkdir(parents=True, exist_ok=True)
        return p


class ToolDenied(Exception):
    """ด่านปฏิเสธการเรียก — ส่งกลับให้โมเดลเป็น tool result ไม่ throw ออกไป"""


def _bump(store: OrderedDict, key: str, default):
    if key not in store:
        store[key] = default
        if len(store) > _MAX_SESSIONS:
            store.popitem(last=False)
    store.move_to_end(key)
    return store[key]


# ── โหลดสัญญาเครื่องมือ ─────────────────────────────────────────────────────
_SPEC_FILENAME = "rnai_search_tools_v1.json"
_spec_cache: dict | None = None


def load_spec() -> dict:
    global _spec_cache
    if _spec_cache is not None:
        return _spec_cache

    val = config.get("RNAI_SEARCH_SPEC")
    if val:
        p = Path(val).expanduser()
    else:
        repo_spec = Path(__file__).parent.parent / _SPEC_FILENAME
        pkg_spec = Path(__file__).parent / _SPEC_FILENAME
        p = repo_spec if repo_spec.is_file() else pkg_spec

    if not p.is_file():
        raise SystemExit(
            f"ไม่พบสัญญาเครื่องมือที่ {p}\n"
            f"ตั้งด้วย: rnai config set RNAI_SEARCH_SPEC /path/to/{_SPEC_FILENAME}"
        )
    _spec_cache = json.loads(p.read_text(encoding="utf-8"))
    return _spec_cache


def tool_schemas() -> list:
    return load_spec()["tools"]


# ── คลังระเบียน ─────────────────────────────────────────────────────────────
_REQUIRED_FIELDS = ("record_id", "title_th", "author", "year_be", "work_type")


def load_archive() -> list:
    """อ่านคลังระเบียน คืนลิสต์ว่างถ้ายังไม่มีไฟล์

    คืนว่างแล้วให้ search บอกตรง ๆ ว่าคลังว่าง ดีกว่าแต่งผลลัพธ์
    ระเบียนที่ขาดฟิลด์บังคับจะถูกข้าม เพราะระเบียนไม่ครบทำให้สร้างบรรณานุกรมผิด
    """
    val = config.get("RNAI_ARCHIVE")
    if val:
        p = Path(val).expanduser()
    else:
        p = Path(__file__).parent / "scholar_archive.json"
    if not p.is_file():
        return []
    try:
        raw = json.loads(p.read_text(encoding="utf-8")).get("records", [])
    except Exception:
        return []
    return [r for r in raw if all(r.get(f) not in (None, "") for f in _REQUIRED_FIELDS)]


# ── รายการอ่าน (แยกรายผู้ใช้ตาม user_key) ─────────────────────────────────
def load_shortlist(user_key: str = "") -> list:
    path = _shortlist_path(user_key)
    if path.exists():
        try:
            return json.loads(path.read_text(encoding="utf-8")).get("items", [])
        except Exception:
            pass
    return []


def save_shortlist(items: list, user_key: str = "") -> None:
    path = _shortlist_path(user_key)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps({"items": items}, ensure_ascii=False, indent=2), encoding="utf-8"
    )


def clear_shortlist(user_key: str = "") -> bool:
    if not (user_key or "").strip():
        return False
    path = _shortlist_path(user_key)
    if path.exists():
        path.unlink()
        return True
    return False


# ── log ─────────────────────────────────────────────────────────────────────
def _log(session_id: str, tool: str, args: dict, accepted: bool, reject_reason: str = "") -> None:
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    entry = {
        "ts": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
        "session_id": session_id,
        "turn_id": _turn_ids.get(session_id, ""),
        "tool": tool,
        "arguments": args,
        "accepted": accepted,
        "reject_reason": reject_reason,
    }
    with LOG_PATH.open("a", encoding="utf-8") as f:
        f.write(json.dumps(entry, ensure_ascii=False) + "\n")


def begin_turn(session_id: str = "default") -> None:
    """เรียกทุกครั้งที่ผู้ใช้ส่งข้อความใหม่ — รีเซ็ตตัวนับ แต่ไม่ล้าง allowlist

    allowlist ต้องอยู่ข้ามเทิร์น เพราะผู้ใช้มักค้นในเทิร์นหนึ่ง
    แล้วค่อยขอบรรณานุกรมในเทิร์นถัดไป
    """
    _turn_calls[session_id] = 0
    _bump(_turn_ids, session_id, "")
    _turn_ids[session_id] = uuid.uuid4().hex[:12]
    _bump(_allowlist, session_id, set())


def _allow(session_id: str, record_ids) -> None:
    _bump(_allowlist, session_id, set()).update(record_ids)


def allowed_ids(session_id: str = "default") -> set:
    return set(_allowlist.get(session_id, set()))


def reset_session(session_id: str) -> None:
    for store in (_allowlist, _turn_calls, _turn_ids):
        store.pop(session_id, None)


# ── ด่านฝั่งโฮสต์ ───────────────────────────────────────────────────────────
_ID_ARG_TOOLS = {
    "get_record": "record_id",
    "find_related": "record_id",
    "save_to_shortlist": "record_id",
    "compare_records": "record_ids",
    "format_citation": "record_ids",
}

_CITATION_FREETEXT_KEYS = ("title", "title_th", "author", "year", "year_be", "journal", "publisher")


def _guard(name: str, args: dict, spec: dict, session_id: str,
           count_turn: bool = True) -> None:
    """ด่านเดียวที่ทุกการเรียกต้องผ่าน ทั้งจากโมเดลและจากปุ่มใน UI

    count_turn=False ใช้เมื่อผู้ใช้กดปุ่มเอง เพราะเพดานจำนวนครั้งต่อเทิร์น
    มีไว้กันโมเดลวนเรียกไม่เลิก ไม่ใช่กันผู้ใช้กดปุ่มหลายครั้ง
    ด่านอื่นทุกข้อยังบังคับเหมือนกันทั้งสองทาง โดยเฉพาะ allowlist
    """
    guards = spec["host_guards"]
    allowed_tools = {t["function"]["name"] for t in spec["tools"]}

    if name not in allowed_tools:
        raise ToolDenied(f"ไม่รู้จักเครื่องมือ '{name}' — มีเฉพาะ {sorted(allowed_tools)}")

    if count_turn:
        n = _bump(_turn_calls, session_id, 0) + 1
        _turn_calls[session_id] = n
        if n > guards["max_tool_calls_per_turn"]:
            raise ToolDenied(
                f"เรียกเครื่องมือเกิน {guards['max_tool_calls_per_turn']} ครั้งในเทิร์นเดียว "
                "ให้ตอบผู้ใช้ด้วยสิ่งที่ค้นได้แล้ว"
            )

    # ช่วงปีต้องไม่กลับหัว
    yf, yt = args.get("year_from"), args.get("year_to")
    if yf and yt and int(yf) > int(yt):
        raise ToolDenied(f"ช่วงปีไม่ถูกต้อง — year_from ({yf}) มากกว่า year_to ({yt})")

    # เพดาน top_k — ตัดลงเงียบ ๆ ดีกว่าปฏิเสธทั้งการเรียก
    if "top_k" in args:
        cap = guards["top_k_cap"]
        try:
            k = int(args["top_k"])
        except (TypeError, ValueError):
            k = cap
        args["top_k"] = max(1, min(k, cap))

    # format_citation ต้องอ้างจากระเบียน ไม่ใช่จากข้อความที่พิมพ์เอง
    if name == "format_citation":
        stray = [k for k in _CITATION_FREETEXT_KEYS if k in args]
        if stray:
            raise ToolDenied(
                f"สร้างรายการอ้างอิงจากข้อความที่พิมพ์เองไม่ได้ (พบ {stray}) "
                "ให้ค้นด้วย search_archive ก่อน แล้วส่ง record_ids ที่ได้มา"
            )

    if name == "compare_records":
        ids = args.get("record_ids") or []
        hi = guards["compare_records_max"]
        if not (2 <= len(ids) <= hi):
            raise ToolDenied(f"compare_records ต้องมี 2 ถึง {hi} ระเบียน (ได้ {len(ids)})")

    # ── ด่านหลัก: record_id ต้องมาจากการค้นจริงในเซสชันนี้ ──────────────────
    if guards.get("session_record_allowlist", {}).get("enabled") and name in _ID_ARG_TOOLS:
        key = _ID_ARG_TOOLS[name]
        want = args.get(key)
        wanted = [want] if isinstance(want, str) else list(want or [])
        have = _bump(_allowlist, session_id, set())
        unknown = [r for r in wanted if r not in have]
        if unknown:
            raise ToolDenied(
                f"รหัสระเบียน {unknown} ไม่เคยปรากฏในผลการค้นของเซสชันนี้ "
                "จึงใช้ต่อไม่ได้ ให้ค้นด้วย search_archive ก่อน "
                "แล้วใช้เฉพาะรหัสที่ได้จากผลการค้นจริง ห้ามเดารหัสขึ้นมาเอง"
            )


# ── ตัวช่วยค้น ──────────────────────────────────────────────────────────────
def _tokens(*queries: str) -> list:
    out = []
    for q in queries:
        if not q:
            continue
        for t in q.replace(",", " ").replace("/", " ").split():
            t = t.strip()
            if len(t) > 1:
                out.append(t)
    return out


def _haystack(r: dict) -> str:
    return " ".join([
        r.get("record_id", ""),
        r.get("author", ""),
        r.get("title_th", ""), r.get("title_en", ""),
        " ".join(r.get("keywords_th", []) or []),
        " ".join(r.get("keywords_en", []) or []),
        r.get("abstract_th", ""), r.get("abstract_en", ""),
        r.get("program", ""), " ".join(r.get("advisor", []) or []),
    ]).lower()


def _brief(r: dict) -> dict:
    """ย่อระเบียนสำหรับผลการค้น — ไม่ส่งบทคัดย่อเต็มเพื่อประหยัด context"""
    abstract = r.get("abstract_th") or r.get("abstract_en") or ""
    return {
        "record_id": r["record_id"],
        "title_th": r.get("title_th", ""),
        "author": r.get("author", ""),
        "advisor": r.get("advisor", []) or [],
        "year_be": r.get("year_be"),
        "work_type": r.get("work_type", ""),
        "degree_level": r.get("degree_level", ""),
        "program": r.get("program", ""),
        "institution": r.get("institution", ""),
        "methodology": r.get("methodology", ""),
        "domain": r.get("domain", ""),
        "fulltext_url": r.get("fulltext_url", ""),
        "abstract_snippet": abstract[:220] + ("…" if len(abstract) > 220 else ""),
    }


def _matches_filters(r: dict, work_type: str, degree_level: str, program: str,
                     advisor: str, institution: str, year_from, year_to) -> bool:
    if work_type and work_type != "both" and r.get("work_type") != work_type:
        return False
    if degree_level and degree_level != "both" and r.get("degree_level") != degree_level:
        return False
    if program:
        prog_target = program.lower()
        prog_in_record = (r.get("program", "") or "").lower()
        if prog_target not in prog_in_record:
            text_context = (r.get("title_th", "") + " " + r.get("abstract_th", "")).lower()
            if prog_target not in text_context:
                return False
    if institution and institution.lower() not in (r.get("institution", "") or "").lower():
        return False
    if advisor:
        advisors = " ".join(r.get("advisor", []) or []).lower()
        if advisor.lower() not in advisors:
            return False
    y = r.get("year_be")
    if year_from and (y is None or int(y) < int(year_from)):
        return False
    if year_to and (y is None or int(y) > int(year_to)):
        return False
    return True


# ── การทำงานของเครื่องมือทั้งแปด ────────────────────────────────────────────
def search_archive(session_id: str, query_th: str = "", query_en: str = "",
                   year_from: int = 0, year_to: int = 0, work_type: str = "both",
                   degree_level: str = "both", program: str = "", advisor: str = "",
                   institution: str = "", top_k: int = 5, sort_by: str = "relevance") -> dict:
    archive = load_archive()
    if not archive:
        return {"results": [], "note": "คลังยังไม่มีข้อมูล ยังสืบค้นให้ไม่ได้ ให้แจ้งผู้ใช้ตรง ๆ"}

    terms = _tokens(query_th, query_en)
    full = (query_th or "").strip().lower()
    has_text_query = bool(terms or full)
    scored = []
    for r in archive:
        if not _matches_filters(r, work_type, degree_level, program, advisor,
                                institution, year_from, year_to):
            continue
        hay = _haystack(r)
        score = sum(1 for t in terms if t.lower() in hay)
        # ให้น้ำหนักพิเศษเมื่อคำค้นทั้งก้อนอยู่ในชื่อเรื่อง ผู้วิจัย หรือรหัสระเบียน
        title = (r.get("title_th", "") + " " + r.get("title_en", "")).lower()
        author = (r.get("author", "") or "").lower()
        rec_id = (r.get("record_id", "") or "").lower()
        if full and (full in author or full == rec_id):
            score += 5
        elif full and full in title:
            score += 3
        elif full and full in hay:
            score += 1

        # ให้น้ำหนักเพิ่มเมื่อตรงกับชื่ออาจารย์ที่ปรึกษา
        if advisor:
            advisors_str = " ".join(r.get("advisor", []) or []).lower()
            if advisor.lower() in advisors_str:
                score += 3

        # กรณีค้นด้วยตัวกรอง (เช่น advisor, program, ปี) โดยไม่ได้ระบุคำค้น text
        if not has_text_query:
            score = max(score, 1)

        if score:
            scored.append((score, r))

    if sort_by == "year_desc":
        scored.sort(key=lambda x: (-(x[1].get("year_be") or 0), -x[0]))
    elif sort_by == "year_asc":
        scored.sort(key=lambda x: ((x[1].get("year_be") or 0), -x[0]))
    else:
        scored.sort(key=lambda x: (-x[0], -(x[1].get("year_be") or 0)))

    hits = [_brief(r) for _, r in scored[:top_k]]
    _allow(session_id, [h["record_id"] for h in hits])
    if not hits:
        return {"results": [], "returned": 0, "total_matched": 0, "total_in_archive": len(archive),
                "note": "ไม่พบระเบียนที่ตรง ให้เสนอคำค้นอื่นหรือขยายช่วงปี ห้ามแต่งผลลัพธ์"}
    out = {
        "results": hits,
        "returned": len(hits),
        "total_matched": len(scored),
        "total_in_archive": len(archive),
    }
    if len(scored) > len(hits):
        out["note"] = (
            f"พบทั้งหมด {len(scored)} ระเบียนในคลัง ระบบแสดง {len(hits)} ระเบียนแรก "
            "ให้แจ้งจำนวนรวมทั้งหมดแก่ผู้ใช้ด้วยเสมอ และแนะนำให้เปิดดูครบทุกรายการที่หน้าทำเนียบงานวิจัย (/catalog)"
        )
    return out


def get_record(session_id: str, record_id: str) -> dict:
    for r in load_archive():
        if r["record_id"] == record_id:
            return r
    return {"error": "not_found", "record_id": record_id,
            "note": "ไม่พบระเบียนนี้ในคลัง ห้ามเติมข้อมูลแทน"}


def find_related(session_id: str, record_id: str, top_k: int = 5) -> dict:
    archive = load_archive()
    src = next((r for r in archive if r["record_id"] == record_id), None)
    if src is None:
        return {"error": "not_found", "record_id": record_id}

    keys = set(k.lower() for k in (src.get("keywords_th", []) or []))
    keys |= set(k.lower() for k in (src.get("keywords_en", []) or []))
    prog = (src.get("program", "") or "").lower()

    scored = []
    for r in archive:
        if r["record_id"] == record_id:
            continue
        rk = set(k.lower() for k in (r.get("keywords_th", []) or []))
        rk |= set(k.lower() for k in (r.get("keywords_en", []) or []))
        score = len(keys & rk)
        if prog and (r.get("program", "") or "").lower() == prog:
            score += 1
        if score:
            scored.append((score, r))
    scored.sort(key=lambda x: (-x[0], -(x[1].get("year_be") or 0)))

    hits = [_brief(r) for _, r in scored[:top_k]]
    _allow(session_id, [h["record_id"] for h in hits])
    return {"source": record_id, "results": hits} if hits else \
           {"source": record_id, "results": [], "note": "ไม่พบงานที่เกี่ยวข้องในคลัง"}


_COMPARE_FIELDS = {
    "objective": "objective", "population": "population", "sample": "sample",
    "instrument": "instrument", "analysis": "analysis", "findings": "findings",
    "limitations": "limitations", "theory": "theory",
}
_DEFAULT_COMPARE = ["objective", "sample", "instrument", "findings"]


def compare_records(session_id: str, record_ids: list, fields: list | None = None) -> dict:
    fields = [f for f in (fields or _DEFAULT_COMPARE) if f in _COMPARE_FIELDS] or _DEFAULT_COMPARE
    archive = {r["record_id"]: r for r in load_archive()}
    rows, missing = [], []
    for rid in record_ids:
        r = archive.get(rid)
        if r is None:
            missing.append(rid)
            continue
        row = {"record_id": rid, "author": r.get("author", ""), "year_be": r.get("year_be"),
               "title_th": r.get("title_th", "")}
        for f in fields:
            # ฟิลด์สังเคราะห์ที่คลังยังไม่มี ให้คืน null ไม่ใช่เดาจากบทคัดย่อ
            row[f] = r.get(_COMPARE_FIELDS[f])
        rows.append(row)
    out = {"fields": fields, "rows": rows}
    if missing:
        out["missing"] = missing
    if any(all(row.get(f) in (None, "") for f in fields) for row in rows):
        out["note"] = ("บางระเบียนยังไม่มีข้อมูลฟิลด์สังเคราะห์ในคลัง "
                       "ให้สรุปจากบทคัดย่อด้วย get_record แล้วบอกผู้ใช้ว่าสรุปมาจากบทคัดย่อ")
    return out


def browse_facets(session_id: str, facet: str, filter_program: str = "") -> dict:
    archive = load_archive()
    if filter_program:
        archive = [r for r in archive
                   if filter_program.lower() in (r.get("program", "") or "").lower()]
    counts: dict = {}
    for r in archive:
        if facet == "advisor":
            for a in (r.get("advisor", []) or []):
                counts[a] = counts.get(a, 0) + 1
        else:
            key = r.get("year_be" if facet == "year" else facet)
            if key in (None, ""):
                continue
            counts[str(key)] = counts.get(str(key), 0) + 1
    items = sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))
    return {"facet": facet, "total_records": len(archive),
            "values": [{"value": k, "count": v} for k, v in items[:40]]}


_WORK_LABEL = {
    ("is", "master"): "การศึกษาค้นคว้าอิสระปริญญามหาบัณฑิต",
    ("is", "doctoral"): "การศึกษาค้นคว้าอิสระปริญญาดุษฎีบัณฑิต",
    ("thesis", "master"): "วิทยานิพนธ์ปริญญามหาบัณฑิต",
    ("thesis", "doctoral"): "วิทยานิพนธ์ปริญญาดุษฎีบัณฑิต",
    ("institutional", "faculty"): "รายงานการวิจัยสถาบัน/โครงการวิจัยของคณาจารย์",
    ("institutional", "master"): "รายงานการวิจัยสถาบัน/โครงการวิจัยของคณาจารย์",
    ("institutional", "doctoral"): "รายงานการวิจัยสถาบัน/โครงการวิจัยของคณาจารย์",
    ("institutional", ""): "รายงานการวิจัยสถาบัน/โครงการวิจัยของคณาจารย์",
}


def _cite_one(r: dict, style: str) -> str:
    author = r.get("author", "")
    year = r.get("year_be", "")
    title = r.get("title_th", "")
    inst = r.get("institution", "")
    wt = r.get("work_type", "")
    dl = r.get("degree_level", "")
    label = _WORK_LABEL.get((wt, dl), "รายงานการวิจัยสถาบัน/โครงการวิจัยของคณาจารย์" if wt == "institutional" else "วิทยานิพนธ์ปริญญามหาบัณฑิต")
    if style == "stou":
        return f"{author}. ({year}). {title}. {label}, {inst}."
    return f"{author}. ({year}). {title} [{label}, {inst}]."


def format_citation(session_id: str, record_ids: list, style: str = "apa7") -> dict:
    archive = {r["record_id"]: r for r in load_archive()}
    out, missing = [], []
    for rid in record_ids:
        r = archive.get(rid)
        if r is None:
            missing.append(rid)
            continue
        out.append({"record_id": rid, "citation": _cite_one(r, style)})
    res = {"style": style, "citations": out}
    if missing:
        res["missing"] = missing
        res["note"] = "รหัสที่ไม่พบในคลังไม่ถูกสร้างรายการอ้างอิง ห้ามเติมให้เอง"
    return res


def save_to_shortlist(session_id: str, record_id: str, note: str = "", tag: str = "") -> dict:
    archive = {r["record_id"]: r for r in load_archive()}
    if record_id not in archive:
        return {"error": "not_found", "record_id": record_id}
    uk = _session_users.get(session_id, "")
    items = load_shortlist(user_key=uk)
    if any(i["record_id"] == record_id for i in items):
        return {"status": "already_saved", "record_id": record_id, "total": len(items)}
    r = archive[record_id]
    items.append({"record_id": record_id, "title_th": r.get("title_th", ""),
                  "author": r.get("author", ""), "year_be": r.get("year_be"),
                  "note": note, "tag": tag,
                  "saved_at": time.strftime("%Y-%m-%dT%H:%M:%S%z")})
    save_shortlist(items, user_key=uk)
    return {"status": "saved", "record_id": record_id, "total": len(items)}


def get_shortlist(session_id: str, tag: str = "") -> dict:
    uk = _session_users.get(session_id, "")
    items = load_shortlist(user_key=uk)
    if tag:
        items = [i for i in items if i.get("tag") == tag]
    return {"items": items, "total": len(items)}


def search_graduate_guide(session_id: str, query: str, category: str = "", top_k: int = 4) -> dict:
    from . import ogs_tools
    return ogs_tools.search_graduate_guide(query=query, category=category, top_k=top_k)


IMPLEMENTATIONS = {
    "search_archive": search_archive,
    "get_record": get_record,
    "find_related": find_related,
    "compare_records": compare_records,
    "browse_facets": browse_facets,
    "format_citation": format_citation,
    "save_to_shortlist": save_to_shortlist,
    "get_shortlist": get_shortlist,
    "search_graduate_guide": search_graduate_guide,
}


# ── ทางเข้าเดียว ────────────────────────────────────────────────────────────
def execute(name: str, args: dict, session_id: str = "default",
            count_turn: bool = True) -> str:
    """ทางเข้าเดียวของทุกการเรียกเครื่องมือ คืนสตริง JSON เสมอ

    เป็นสตริงเพื่อให้ใส่เป็น content ของ role=tool ได้ตรง
    ฝั่ง UI ใช้ execute_dict() ซึ่งห่อตัวนี้ไว้ ห้ามเรียกฟังก์ชันเครื่องมือตรง ๆ
    จากที่อื่น เพราะจะข้ามด่าน allowlist ทั้งหมด

    การถูกปฏิเสธไม่ใช่ข้อผิดพลาดของระบบ แต่เป็นข้อความสอนที่ส่งกลับให้โมเดล
    เพื่อให้มันแก้พฤติกรรมในเทิร์นเดียวกัน แทนที่จะล้มทั้งบทสนทนา
    """
    spec = load_spec()
    args = dict(args or {})
    try:
        _guard(name, args, spec, session_id, count_turn=count_turn)
    except ToolDenied as e:
        _log(session_id, name, args, accepted=False, reject_reason=str(e))
        return json.dumps({"denied": True, "reason": str(e)}, ensure_ascii=False)

    fn = IMPLEMENTATIONS[name]
    args.pop("session_id", None)
    try:
        result = fn(session_id=session_id, **args)
    except TypeError as e:
        _log(session_id, name, args, accepted=False, reject_reason=f"bad arguments: {e}")
        return json.dumps(
            {"error": f"อาร์กิวเมนต์ไม่ถูกต้องสำหรับ {name}: {e}"}, ensure_ascii=False)
    _log(session_id, name, args, accepted=True)
    return json.dumps(result, ensure_ascii=False)


def execute_dict(name: str, args: dict, session_id: str = "default",
                 count_turn: bool = False) -> dict:
    """เหมือน execute() แต่คืน dict ให้ฝั่ง HTTP ส่งต่อได้เลย

    ค่าปริยาย count_turn=False เพราะผู้เรียกหลักคือปุ่มใน UI
    """
    return json.loads(execute(name, args, session_id=session_id, count_turn=count_turn))


# ── ตัวช่วยสำหรับผู้ดูแลระบบ ────────────────────────────────────────────────
def stats() -> dict:
    """สรุป log การเรียกเครื่องมือ ใช้ดูว่าด่านไหนทำงานบ่อย"""
    if not LOG_PATH.exists():
        return {"total": 0}
    rows = [json.loads(l) for l in LOG_PATH.read_text(encoding="utf-8").splitlines() if l.strip()]
    denied = [r for r in rows if not r["accepted"]]
    return {
        "total": len(rows),
        "accepted": len(rows) - len(denied),
        "denied": len(denied),
        "by_tool": {t: sum(1 for r in rows if r["tool"] == t) for t in IMPLEMENTATIONS},
        "top_reject_reasons": _top([r["reject_reason"][:60] for r in denied]),
        "archive_size": len(load_archive()),
    }


def _top(values: list, n: int = 5) -> list:
    counts: dict = {}
    for v in values:
        counts[v] = counts.get(v, 0) + 1
    return [{"reason": k, "count": c}
            for k, c in sorted(counts.items(), key=lambda kv: -kv[1])[:n]]
