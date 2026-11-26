# -*- coding: utf-8 -*-
"""สคริปต์เก็บเกี่ยวข้อมูลวิทยานิพนธ์และการศึกษาค้นคว้าอิสระจาก STOUIR (DSpace 7)

ดึงข้อมูลจากระบบคลังปัญญา มหาวิทยาลัยสุโขทัยธรรมาธิราช (https://repository.stou.ac.th/)
ผ่าน DSpace REST API มาแปลงเป็นโครงสร้างระเบียนมาตรฐานสำหรับ scholar_archive.json
"""
from __future__ import annotations

import json
import re
import sys
import time
from pathlib import Path
from typing import Any, Dict, List, Optional
import urllib.parse

import httpx

STOUIR_BASE_URL = "https://repository.stou.ac.th"
SEARCH_API = f"{STOUIR_BASE_URL}/server/api/discover/search/objects"

DEFAULT_OUTPUT = Path(__file__).parent / "scholar_archive.json"


def is_thai(text: str) -> bool:
    """ตรวจสอบว่าข้อความมีอักขระภาษาไทยหรือไม่"""
    return any(0x0E00 <= ord(c) <= 0x0E7F for c in text)


def clean_text(text: str) -> str:
    """ทำความสะอาดข้อความ ตัดช่องว่างซ้ำซ้อน"""
    if not text:
        return ""
    return re.sub(r"\s+", " ", text).strip()


def parse_record(obj: dict) -> Optional[dict]:
    """แปลงข้อมูล DSpace 7 metadata ให้อยู่ในรูปแบบ scholar record"""
    meta = obj.get("metadata", {})

    def get_vals(key: str) -> List[str]:
        return [clean_text(v.get("value", "")) for v in meta.get(key, []) if clean_text(v.get("value", ""))]

    handle = obj.get("handle") or ""
    item_id = handle.split("/")[-1] if handle else obj.get("id") or str(int(time.time()))
    record_id = f"STOU-{item_id}"

    # ชื่อเรื่อง
    titles = get_vals("dc.title")
    titles_alt = get_vals("dc.title.alternative")

    if not titles:
        return None

    title_th = ""
    title_en = ""

    for t in titles + titles_alt:
        if is_thai(t) and not title_th:
            title_th = t
        elif not is_thai(t) and not title_en:
            title_en = t

    if not title_th and titles:
        title_th = titles[0]

    # ผู้วิจัย
    authors = get_vals("dc.contributor.author")
    if not authors:
        return None
    author = authors[0]

    # ปี พ.ศ.
    year_be = None
    issued_be = get_vals("dc.date.issuedBE")
    if issued_be and issued_be[0].isdigit():
        year_be = int(issued_be[0])
    else:
        issued = get_vals("dc.date.issued")
        if issued:
            m = re.search(r"\d{4}", issued[0])
            if m:
                y = int(m.group(0))
                year_be = y if y > 2400 else y + 543

    if not year_be:
        # กำหนดปีเริ่มต้นสำรองหากไม่มีระบุ
        year_be = 2560

    # ประเภทงาน (is | thesis)
    types = get_vals("dc.type")
    type_str = " ".join(types).lower()
    if "independent" in type_str or "ค้นคว้าอิสระ" in type_str or "is" in type_str:
        work_type = "is"
    else:
        work_type = "thesis"

    # ระดับปริญญา (master | doctoral)
    degree_levels = get_vals("thesis.degree.level")
    degree_str = " ".join(degree_levels).lower()
    if "เอก" in degree_str or "doctoral" in degree_str or "ph.d" in degree_str:
        degree_level = "doctoral"
    else:
        degree_level = "master"

    # สาขาวิชา / สำนัก
    program_vals = get_vals("thesis.degree.discipline")
    program = program_vals[0] if program_vals else "เทคโนโลยีและสื่อสารการศึกษา"

    faculty_vals = get_vals("thesis.degree.grantor") or get_vals("dc.publisher")
    faculty = faculty_vals[0] if faculty_vals else "สาขาวิชาศึกษาศาสตร์"

    institution = "มหาวิทยาลัยสุโขทัยธรรมาธิราช"

    # อาจารย์ที่ปรึกษา
    advisors_raw = get_vals("dc.contributor.advisor")
    advisors = []
    for adv in advisors_raw:
        # ตัดคำว่า "อาจารย์ที่ปรึกษา" ต่อท้ายออก
        adv_clean = re.sub(r"[,;]?\s*(อาจารย์)?ที่ปรึกษา.*$", "", adv).strip()
        if adv_clean and adv_clean not in advisors:
            advisors.append(adv_clean)

    # บทคัดย่อ
    abstracts = get_vals("dc.description.abstract")
    abstract_th = ""
    abstract_en = ""
    for ab in abstracts:
        if is_thai(ab) and not abstract_th:
            abstract_th = ab
        elif not is_thai(ab) and not abstract_en:
            abstract_en = ab

    if not abstract_th and abstracts:
        abstract_th = abstracts[0]

    # คำสำคัญ
    subjects = get_vals("dc.subject") + get_vals("dc.subject.other")
    keywords_th = []
    keywords_en = []
    for s in subjects:
        # แยกหากมีเครื่องหมายจุลภาคหรือเซมิโคลอน
        parts = [p.strip() for p in re.split(r"[,;]\s*", s) if p.strip()]
        for p in parts:
            if is_thai(p):
                if p not in keywords_th:
                    keywords_th.append(p)
            else:
                if p not in keywords_en:
                    keywords_en.append(p)

    fulltext_url = f"{STOUIR_BASE_URL}/handle/{handle}" if handle else ""

    return {
        "record_id": record_id,
        "title_th": title_th,
        "title_en": title_en,
        "author": author,
        "year_be": year_be,
        "work_type": work_type,
        "degree_level": degree_level,
        "program": program,
        "faculty": faculty,
        "institution": institution,
        "advisor": advisors,
        "keywords_th": keywords_th,
        "keywords_en": keywords_en,
        "abstract_th": abstract_th,
        "abstract_en": abstract_en,
        "fulltext_url": fulltext_url,
        "access_status": "open" if fulltext_url else "abstract_only",
    }


def fetch_stouir_records(
    query: str = "เทคโนโลยีและสื่อสารการศึกษา",
    max_records: int = 4000,
    page_size: int = 100,
    out_path: Path = DEFAULT_OUTPUT,
) -> List[dict]:
    """ดึงระเบียนงานวิจัยจาก DSpace 7 Search API ตามคำค้น ทั้งหมดจนครบ"""
    collected: List[dict] = []
    seen_ids = set()
    page = 0

    print(f"📡 เริ่มต้นเชื่อมต่อ STOUIR API: คำค้น '{query}' (เป้าหมายสูงสุด {max_records} ระเบียน)...")

    with httpx.Client(timeout=35, verify=False) as client:
        while len(collected) < max_records:
            params = {
                "query": query,
                "size": page_size,
                "page": page,
            }
            success = False
            for attempt in range(3):
                try:
                    r = client.get(SEARCH_API, params=params)
                    if r.status_code == 200:
                        success = True
                        break
                    print(f"⚠️ พยายามครั้งที่ {attempt+1}: HTTP {r.status_code}")
                    time.sleep(2)
                except Exception as ex:
                    print(f"⚠️ พยายามครั้งที่ {attempt+1} เชื่อมต่อหน้า {page} ล้มเหลว: {ex}")
                    time.sleep(2)

            if not success:
                print(f"❌ ไม่สามารถดึงหน้า {page} ได้หลังลอง 3 ครั้ง หยุดการดึงชั่วคราว")
                break

            data = r.json()
            search_res = data.get("_embedded", {}).get("searchResult", {})
            objects = search_res.get("_embedded", {}).get("objects", [])

            if not objects:
                print("🏁 สิ้นสุดรายการในคลังข้อมูล")
                break

            new_in_page = 0
            for o in objects:
                idx_obj = o.get("_embedded", {}).get("indexableObject", {})
                rec = parse_record(idx_obj)
                if rec and rec["record_id"] not in seen_ids:
                    seen_ids.add(rec["record_id"])
                    collected.append(rec)
                    new_in_page += 1
                    if len(collected) >= max_records:
                        break

            page_info = search_res.get("page", {})
            total_elem = page_info.get("totalElements", 0)
            total_pages = page_info.get("totalPages", 1)
            print(f"  • ดึงแล้ว {len(collected)} / พบทั้งหมด {total_elem} รายการ (หน้า {page + 1}/{total_pages})")

            # บันทึกเป็นระยะทุก 5 หน้า เพื่อป้องกันข้อมูลสูญหาย
            if page % 5 == 0 and collected:
                save_archive(collected, out_path)

            page += 1
            if page >= total_pages:
                break

            time.sleep(0.2)

    return collected


def save_archive(records: List[dict], out_path: Path = DEFAULT_OUTPUT) -> None:
    """บันทึกระเบียนลงไฟล์ JSON ตามโครงสร้าง scholar_archive.json"""
    archive_data = {
        "_schema_version": "1.0.0",
        "_source": f"คลังปัญญา มสธ. (STOUIR: {STOUIR_BASE_URL})",
        "_last_updated": time.strftime("%Y-%m-%d %H:%M:%S"),
        "_required_fields": ["record_id", "title_th", "author", "year_be", "work_type"],
        "records": records,
    }

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(archive_data, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"💾 บันทึกระเบียนสมบูรณ์ {len(records)} รายการ ลงที่ {out_path}")


def main():
    import argparse

    parser = argparse.ArgumentParser(description="ดึงระเบียนงานวิจัยจาก STOUIR เข้าคลัง Rnai Scholar")
    parser.add_argument("--query", "-q", default="เทคโนโลยีและสื่อสารการศึกษา", help="คำค้น")
    parser.add_argument("--limit", "-n", type=int, default=4000, help="จำนวนระเบียนสูงสุดที่ต้องการดึง")
    parser.add_argument("--out", "-o", default=str(DEFAULT_OUTPUT), help="ไฟล์บันทึกผลลัพธ์")

    args = parser.parse_args()

    out_path = Path(args.out)
    records = fetch_stouir_records(query=args.query, max_records=args.limit, out_path=out_path)
    if records:
        save_archive(records, out_path)
        print(f"\n🎉 สำเร็จ! คลังข้อมูลมีงานวิจัยและวิทยานิพนธ์จริงพร้อมใช้งาน {len(records)} เรื่อง")
    else:
        print("❌ ไม่พบระเบียนที่ตรงตามเงื่อนไข")


if __name__ == "__main__":
    main()
