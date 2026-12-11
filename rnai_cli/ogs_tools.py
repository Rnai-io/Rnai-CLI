# -*- coding: utf-8 -*-
"""เครื่องมือค้นคว้าคู่มือ ระเบียบ และคลังข้อมูลหลักสูตร ศษ.ม. เทคโนโลยีและสื่อสารการศึกษา มสธ. (OGS + Curriculum Offline KB)"""
from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Dict, List, Optional, Tuple

KB_PATH = Path(__file__).parent / "ogs_knowledge.json"
_kb_cache: Optional[List[dict]] = None
_kb_mtime: float = -1.0
_kb_index: List[Tuple[dict, str, str, str, str]] = []  # (doc, doc_id_l, cat_l, title_l, content_l)

_COURSE_CODE_RE = re.compile(r"\b(?:2770[2-8]|2779[4-6]|2790[24]|6501m012000[78])\b", re.IGNORECASE)


def load_knowledge_base() -> List[dict]:
    """โหลดเอกสารคู่มือ ระเบียบ และหลักสูตร มสธ. แบบแคชในหน่วยความจำ (รีโหลดอัตโนมัติเมื่อไฟล์เปลี่ยน)"""
    global _kb_cache, _kb_mtime, _kb_index
    if not KB_PATH.is_file():
        return []
    try:
        mtime = KB_PATH.stat().st_mtime
        if _kb_cache is not None and mtime == _kb_mtime:
            return _kb_cache
        data = json.loads(KB_PATH.read_text(encoding="utf-8"))
        docs = data.get("documents", [])
        _kb_cache = docs
        _kb_mtime = mtime
        _kb_index = [
            (
                d,
                str(d.get("doc_id", "")).lower(),
                str(d.get("category", "")).lower(),
                str(d.get("title", "")).lower(),
                str(d.get("content", "")).lower(),
            )
            for d in docs
        ]
        return _kb_cache
    except Exception:
        return _kb_cache or []


# คำพ้องความหมาย คำย่อ และคำค้นหลักสูตร มสธ.
SYNONYMS = {
    "วพ.": ["วิทยานิพนธ์", "27795", "วพ"],
    "วพ": ["วิทยานิพนธ์", "27795", "วพ"],
    "วิทยานิพนธ์": ["วิทยานิพนธ์", "27795", "แผน ก"],
    "ทำเล่ม": ["จัดทำเล่ม", "รูปเล่ม", "วิทยานิพนธ์", "คู่มือ", "format"],
    "จัดทำเล่ม": ["รูปเล่ม", "วิทยานิพนธ์", "คู่มือการพิมพ์", "format"],
    "เล่ม": ["รูปเล่ม", "วิทยานิพนธ์", "คู่มือ"],
    "ป.โท": ["ปริญญาโท", "ป.โท", "มหาบัณฑิต", "ศษ.ม.", "แผน ก", "แผน ข"],
    "ศษ.ม.": ["ศึกษาศาสตรมหาบัณฑิต", "หลักสูตร", "เทคโนโลยีและสื่อสารการศึกษา", "แผน ก", "แผน ข"],
    "m.ed": ["ศึกษาศาสตรมหาบัณฑิต", "หลักสูตร", "เทคโนโลยีและสื่อสารการศึกษา"],
    "ป.เอก": ["ปริญญาเอก", "ป.เอก", "ดุษฎีนิพนธ์", "ดุษฎีบัณฑิต", "แบบ 1", "แบบ 2"],
    "is": ["การศึกษาค้นคว้าอิสระ", "ค้นคว้าอิสระ", "27794", "แผน ข"],
    "is.": ["การศึกษาค้นคว้าอิสระ", "ค้นคว้าอิสระ", "27794", "แผน ข"],
    "ค้นคว้าอิสระ": ["การศึกษาค้นคว้าอิสระ", "27794", "is"],
    "ดพ.": ["ดุษฎีนิพนธ์", "ดพ"],
    "ดพ": ["ดุษฎีนิพนธ์", "ดพ"],
    "แนวทาง": ["ขั้นตอน", "คู่มือ", "ระเบียบ", "เกณฑ์"],
    "มาตรฐาน": ["เกณฑ์", "ข้อกำหนด", "คู่มือ", "รูปแบบ"],
    "สัมมนาเข้ม": ["กำหนดการสัมมนาสำหรับนักศึกษา", "สัมมนาเข้ม", "สัมมนา", "เสริมทักษะ"],
    "สัมมนา": ["กำหนดการสัมมนาสำหรับนักศึกษา", "สัมมนาเข้ม", "27704", "สัมมนา"],
    "ลงทะเบียน": ["การลงทะเบียนเรียน", "คู่มือการลงทะเบียนเรียน", "ชุดวิชาที่เปิดให้ลงทะเบียนเรียน", "เปิดสอน"],
    "ประมวลความรู้": ["รหัสชุดวิชาสอบประมวลความรู้", "comprehensive", "แผน ข"],
    "ithesis": ["stou ithesis", "ithesis", "วิทยานิพนธ์"],
    "อักขราวิสุทธิ์": ["อักขราวิสุทธิ์", "คัดลอกผลงาน", "plagiarism"],
    "ภาษาอังกฤษ": ["stou-ept", "เกณฑ์ภาษาอังกฤษ", "intensive english"],
    # ── คำค้นหลักสูตร ศษ.ม. เทคโนโลยีและสื่อสารการศึกษา ──
    "โครงสร้างหลักสูตร": ["โครงสร้างหลักสูตร", "หน่วยกิต", "แผน ก", "แผน ข", "36 หน่วยกิต", "หมวดวิชาเฉพาะ"],
    "หลักสูตร": ["หลักสูตร", "โครงสร้างหลักสูตร", "ศษ.ม.", "เทคโนโลยีและสื่อสารการศึกษา", "ชุดวิชา"],
    "ชุดวิชา": ["ชุดวิชา", "27702", "27703", "27704", "27705", "27706", "27707", "27708", "27794", "27795", "27796"],
    "หน่วยกิต": ["36 หน่วยกิต", "โครงสร้างหลักสูตร", "แผน ก", "แผน ข"],
    "แผนก": ["แผน ก", "แบบ ก 2", "27795", "วิทยานิพนธ์"],
    "แผนข": ["แผน ข", "27794", "การศึกษาค้นคว้าอิสระ"],
    "เปิดสอน": ["ตารางการเปิดสอนชุดวิชา", "ภาคต้น", "ภาคปลาย"],
    "ภาคต้น": ["ตารางการเปิดสอนชุดวิชา", "ภาคต้น", "27702", "27703"],
    "ภาคปลาย": ["ตารางการเปิดสอนชุดวิชา", "ภาคปลาย"],
    "คณาจารย์": ["รายชื่อคณาจารย์ประจำหลักสูตร", "เขมณัฏฐ์", "ทวีวัฒน์", "วรางคณา", "วาสนา", "ศันสนีย์"],
    "อาจารย์ประจำหลักสูตร": ["รายชื่อคณาจารย์ประจำหลักสูตร", "คณาจารย์", "เทคโนโลยีและสื่อสารการศึกษา"],
    "ประสบการณ์วิชาชีพ": ["27796", "ประสบการณ์วิชาชีพมหาบัณฑิต", "อบรมเข้ม"],
    "อบรมเข้ม": ["27796", "ประสบการณ์วิชาชีพมหาบัณฑิต", "อบรมเข้ม"],
    "ประมวลสาระ": ["27702", "27703", "หน่วยที่ 1", "สามัญทัศน์การวิจัย", "ระบบและการจัดระบบ"],
    "การจัดระบบ": ["27703", "การจัดระบบทางการศึกษา", "สามัญทัศน์การจัดระบบ", "วิเคราะห์ระบบ", "สังเคราะห์ระบบ"],
    "พฤติกรรมระบบ": ["27703", "สามัญทัศน์ระบบและพฤติกรรมระบบ", "หน่วยที่ 1"],
    "แบบจำลองระบบ": ["27703", "ขั้นตอนหลักในการจัดระบบ", "สังเคราะห์ระบบ"],
    "แนวการศึกษา": ["27702", "หน่วยที่ 1", "สามัญทัศน์การวิจัย"],
    "สามัญทัศน์": ["27702", "หน่วยที่ 1", "สามัญทัศน์การวิจัย"],
    "ขอบข่าย": ["27702", "1.1.2", "ขอบข่ายการวิจัย", "27704"],
    "อายุผลงาน": ["27702", "1.3.3", "อายุผลงานวิจัย"],
    "คุณสมบัติ": ["คุณสมบัติผู้สมัคร", "2.30", "ทดลองเรียน"],
    "เกรด": ["3.00", "2.30", "เกณฑ์การเรียนการสอน"],
    "gpax": ["3.00", "2.30", "เกณฑ์"],
}


def search_graduate_guide(query: str, category: str = "", top_k: int = 4) -> dict:
    """ค้นหาข้อมูล ระเบียบ คู่มือ และคลังข้อมูลหลักสูตร ศษ.ม. เทคโนโลยีและสื่อสารการศึกษา (ออฟไลน์ เร็ว <1ms)"""
    docs = load_knowledge_base()
    if not docs:
        return {"results": [], "note": "ยังไม่มีข้อมูลคู่มือบัณฑิตศึกษา"}

    raw_q = query.strip().lower()
    cat_filter = category.strip().lower()
    codes = set(c.lower() for c in _COURSE_CODE_RE.findall(raw_q))
    terms = set(re.split(r"[\s,/()]+", raw_q))
    terms.discard("")

    # ขยายคำพ้องความหมาย ทั้งจากคำย่อยและจากประโยคเต็ม (รองรับภาษาไทยที่ไม่มีช่องว่าง)
    expanded_terms = set(terms) | codes
    for syn_k, syn_list in SYNONYMS.items():
        if syn_k in raw_q or any(t == syn_k or syn_k in t for t in terms):
            expanded_terms.update(s.lower() for s in syn_list)

    scored = []
    for d, doc_id_l, cat_l, title_l, content_l in _kb_index:
        score = 0

        # โบนัสหมวดหมู่หากระบุ
        if cat_filter and (cat_filter == cat_l or cat_filter in cat_l):
            score += 8

        # จับรหัสชุดวิชา / รหัสหลักสูตรแบบตรงตัว (ความแม่นยำสูงสุด)
        for code in codes:
            if code in doc_id_l or code in title_l:
                score += 45
            elif code in content_l:
                score += 20

        # ตรงคำค้นหลักเต็มประโยค
        if raw_q and raw_q in title_l:
            score += 24
        elif raw_q and raw_q in content_l:
            score += 12

        # ตรงคำย่อยและคำพ้องความหมาย
        for t in expanded_terms:
            if len(t) < 2:
                continue
            if t in title_l:
                score += 7
            if t in content_l:
                score += 2

        if score > 0:
            scored.append((score, d))

    if not scored and category:
        return search_graduate_guide(query, category="", top_k=top_k)

    scored.sort(key=lambda x: -x[0])
    hits = []
    for _, doc in scored[:top_k]:
        content_snippet = doc.get("content", "")
        if len(content_snippet) > 1500:
            content_snippet = content_snippet[:1500] + "..."

        hits.append({
            "doc_id": doc.get("doc_id"),
            "title": doc.get("title"),
            "category": doc.get("category"),
            "snippet": content_snippet,
            "url": doc.get("url"),
        })

    return {
        "results": hits,
        "returned": len(hits),
        "total_matches": len(scored),
        "query": query,
    }


def get_graduate_guide_doc(doc_id: str) -> dict:
    """ดึงเอกสารฉบับเต็มตาม doc_id"""
    docs = load_knowledge_base()
    for d in docs:
        if d.get("doc_id") == doc_id:
            return d
    return {"error": "not_found", "doc_id": doc_id}


def list_guide_categories() -> List[dict]:
    """รายการหมวดหมู่และจำนวนเอกสารทั้งหมด (จัดหมวดหลักสูตร ศษ.ม. เทคโนโลยีและสื่อสารการศึกษา ไว้บนสุด)"""
    docs = load_knowledge_base()
    cats: Dict[str, int] = {}
    for d in docs:
        c = d.get("category", "ทั่วไป")
        cats[c] = cats.get(c, 0) + 1
    priority = "หลักสูตร ศษ.ม. เทคโนโลยีและสื่อสารการศึกษา"
    items = [{"category": c, "count": n} for c, n in sorted(cats.items(), key=lambda x: (0 if x[0] == priority else 1, -x[1]))]
    return items
