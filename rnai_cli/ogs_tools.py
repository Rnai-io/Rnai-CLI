# -*- coding: utf-8 -*-
"""เครื่องมือค้นคว้าคู่มือและระเบียบการศึกษาระดับบัณฑิตศึกษา มสธ. (OGS Knowledge Tools)"""
from __future__ import annotations

import json
from pathlib import Path
from typing import Dict, List, Optional

KB_PATH = Path(__file__).parent / "ogs_knowledge.json"
_kb_cache: Optional[List[dict]] = None


def load_knowledge_base() -> List[dict]:
    """โหลดเอกสารคู่มือและระเบียบสำนักบัณฑิตศึกษา มสธ."""
    global _kb_cache
    if _kb_cache is not None:
        return _kb_cache
    if not KB_PATH.is_file():
        return []
    try:
        data = json.loads(KB_PATH.read_text(encoding="utf-8"))
        _kb_cache = data.get("documents", [])
        return _kb_cache
    except Exception:
        return []


# คำพ้องความหมายและคำย่อทางการศึกษา มสธ.
SYNONYMS = {
    "วพ.": ["วิทยานิพนธ์", "วพ"],
    "วพ": ["วิทยานิพนธ์", "วพ"],
    "ทำเล่ม": ["จัดทำเล่ม", "รูปเล่ม", "วิทยานิพนธ์", "คู่มือ", "format"],
    "จัดทำเล่ม": ["รูปเล่ม", "วิทยานิพนธ์", "คู่มือการพิมพ์", "format"],
    "เล่ม": ["รูปเล่ม", "วิทยานิพนธ์", "คู่มือ"],
    "ป.โท": ["ปริญญาโท", "ป.โท", "มหาบัณฑิต", "แผน ก", "แผน ข"],
    "ป.เอก": ["ปริญญาเอก", "ป.เอก", "ดุษฎีนิพนธ์", "ดุษฎีบัณฑิต", "แบบ 1", "แบบ 2"],
    "is": ["การศึกษาค้นคว้าอิสระ", "ค้นคว้าอิสระ"],
    "is.": ["การศึกษาค้นคว้าอิสระ", "ค้นคว้าอิสระ"],
    "ค้นคว้าอิสระ": ["การศึกษาค้นคว้าอิสระ", "is"],
    "ดพ.": ["ดุษฎีนิพนธ์", "ดพ"],
    "ดพ": ["ดุษฎีนิพนธ์", "ดพ"],
    "แนวทาง": ["ขั้นตอน", "คู่มือ", "ระเบียบ", "เกณฑ์"],
    "มาตรฐาน": ["เกณฑ์", "ข้อกำหนด", "คู่มือ", "รูปแบบ"],
}


def search_graduate_guide(query: str, category: str = "", top_k: int = 4) -> dict:
    """ค้นหาข้อมูล ระเบียบ คู่มือ และแนวทางปฏิบัติตามคำถามของผู้เรียน

    Args:
        query: คำค้นหรือประเด็นข้อสงสัย เช่น "เกณฑ์ภาษาอังกฤษ", "ขั้นตอนทำเล่ม วพ", "แผน ก แผน ข"
        category: หมวดหมู่ (ไม่บังคับ):
            - เกณฑ์มาตรฐานภาษาอังกฤษ
            - วิทยานิพนธ์และการศึกษาค้นคว้าอิสระ
            - หลักสูตรและแผนการศึกษา
            - คู่มือและแนวปฏิบัติการศึกษา
            - กำหนดการและกิจกรรมการศึกษา
        top_k: จำนวนรายการสูงสุดที่คืน
    """
    global _kb_cache
    _kb_cache = None  # บังคับโหลดสดหากมีการอัปเดตไฟล์
    docs = load_knowledge_base()
    if not docs:
        return {"results": [], "note": "ยังไม่มีข้อมูลคู่มือบัณฑิตศึกษา"}

    raw_q = query.strip().lower()
    terms = set(raw_q.split())
    # ขยายคำพ้องความหมาย
    expanded_terms = set(terms)
    for t in terms:
        for syn_k, syn_list in SYNONYMS.items():
            if t == syn_k or syn_k in t:
                expanded_terms.update(syn_list)

    scored = []
    for d in docs:
        score = 0
        doc_cat = d.get("category", "")
        title_lower = d.get("title", "").lower()
        content_lower = d.get("content", "").lower()

        # โบนัสหมวดหมู่หากระบุ
        if category and doc_cat == category:
            score += 5

        # ตรงคำค้นหลักเต็มประโยค
        if raw_q in title_lower:
            score += 20
        elif raw_q in content_lower:
            score += 10

        # ตรงคำย่อยและคำพ้องความหมาย
        for t in expanded_terms:
            if not t:
                continue
            if t in title_lower:
                score += 6
            if t in content_lower:
                score += 2

        if score > 0:
            scored.append((score, d))

    # หากระบุ category แล้วไม่พบคู่มือที่ตรง ให้ค้นข้ามหมวดหมู่เพื่อป้องกันผลลัพธ์ว่าง
    if not scored and category:
        return search_graduate_guide(query, category="", top_k=top_k)

    scored.sort(key=lambda x: -x[0])
    hits = []
    for _, doc in scored[:top_k]:
        content_snippet = doc.get("content", "")
        if len(content_snippet) > 800:
            content_snippet = content_snippet[:800] + "..."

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
    """รายการหมวดหมู่และจำนวนเอกสารทั้งหมด"""
    docs = load_knowledge_base()
    cats: Dict[str, int] = {}
    for d in docs:
        c = d.get("category", "ทั่วไป")
        cats[c] = cats.get(c, 0) + 1
    return [{"category": c, "count": n} for c, n in sorted(cats.items(), key=lambda x: -x[1])]
