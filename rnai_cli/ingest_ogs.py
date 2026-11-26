# -*- coding: utf-8 -*-
"""สคริปต์เก็บเกี่ยวข้อมูลระเบียบ คู่มือ และแนวทางการศึกษาจากสำนักบัณฑิตศึกษา มสธ. (OGS)

ดึงข้อมูลจากเว็บไซต์สำนักบัณฑิตศึกษา https://ogs.stou.ac.th/ ผ่าน WordPress REST API
นำมาจัดโครงสร้างเป็นฐานความรู้สำหรับระบบถาม-ตอบและให้คำแนะนำการเรียนระดับบัณฑิตศึกษา
"""
from __future__ import annotations

import json
import re
import sys
import time
from html import unescape
from pathlib import Path
from typing import Any, Dict, List, Optional

import httpx

OGS_BASE_URL = "https://ogs.stou.ac.th"
PAGES_API = f"{OGS_BASE_URL}/wp-json/wp/v2/pages"
POSTS_API = f"{OGS_BASE_URL}/wp-json/wp/v2/posts"
MEDIA_API = f"{OGS_BASE_URL}/wp-json/wp/v2/media"

DEFAULT_OUTPUT = Path(__file__).parent / "ogs_knowledge.json"


def clean_html(raw_html: str) -> str:
    """แปลง HTML เป็นข้อความธรรมดาที่อ่านง่าย จัดรูปแบบย่อหน้า"""
    if not raw_html:
        return ""
    # แปลง br และ p เป็นขึ้นบรรทัดใหม่
    text = re.sub(r"<(?:br|br/|p|\/p|div|\/div|h[1-6]|\/h[1-6]|li)>", "\n", raw_html, flags=re.IGNORECASE)
    # ตัดแท็ก HTML อื่นๆ
    text = re.sub(r"<[^>]+>", " ", text)
    # แปลง HTML entities
    text = unescape(text)
    # ตัดช่องว่างซ้ำซ้อน
    lines = [re.sub(r"[ \t]+", " ", line).strip() for line in text.split("\n")]
    text = "\n".join(line for line in lines if line)
    return text.strip()


def categorize(title: str, content: str) -> str:
    """จัดหมวดหมู่ข้อมูลตามเนื้อหา"""
    t = (title + " " + content).lower()
    if any(k in t for k in ["ภาษาอังกฤษ", "stou-ept", "tu-get", "cu-tep", "ielts", "toefl"]):
        return "เกณฑ์มาตรฐานภาษาอังกฤษ"
    if any(k in t for k in ["วิทยานิพนธ์", "ค้นคว้าอิสระ", "ดุษฎีนิพนธ์", "วพ", "is", "เค้าโครง", "สัมมนาเข้ม"]):
        return "วิทยานิพนธ์และการศึกษาค้นคว้าอิสระ"
    if any(k in t for k in ["หลักสูตร", "โครงสร้าง", "ป.โท", "ป.เอก", "ประกาศนียบัตรบัณฑิต", "แผน 1", "แผน 2", "หน่วยกิต"]):
        return "หลักสูตรและแผนการศึกษา"
    if any(k in t for k in ["คู่มือ", "แนวปฏิบัติ", "มาตรฐานการบริการ"]):
        return "คู่มือและแนวปฏิบัติการศึกษา"
    if any(k in t for k in ["ปฐมนิเทศ", "สัมมนาเสริม", "กำหนดการ", "ปฏิทิน", "กิจกรรม"]):
        return "กำหนดการและกิจกรรมการศึกษา"
    return "ข้อมูลทั่วไปและการบริการ"


def fetch_all_items(client: httpx.Client, endpoint: str) -> List[dict]:
    """ดึงข้อมูลทั้งหมดจาก WordPress REST API endpoint โดยจัดการ pagination"""
    all_items: List[dict] = []
    page = 1
    per_page = 100

    while True:
        try:
            r = client.get(endpoint, params={"per_page": per_page, "page": page})
            if r.status_code == 400:  # เกินหน้าสุดท้าย
                break
            if r.status_code != 200:
                print(f"⚠️ ดึง {endpoint} หน้า {page} ได้รับรหัส {r.status_code}")
                break

            items = r.json()
            if not items or not isinstance(items, list):
                break

            all_items.extend(items)
            total_pages = int(r.headers.get("x-wp-totalpages", 1))
            if page >= total_pages:
                break
            page += 1
            time.sleep(0.3)
        except Exception as e:
            print(f"⚠️ ข้อผิดพลาดในการเชื่อมต่อ {endpoint} หน้า {page}: {e}")
            break

    return all_items


def build_knowledge_base() -> List[dict]:
    """สร้างชุดฐานความรู้จาก Pages, Posts และเอกสาร PDF สำคัญของ OGS"""
    knowledge: List[dict] = []
    seen_urls = set()

    print(f"📡 เริ่มต้นดึงข้อมูลจากสำนักบัณฑิตศึกษา มสธ. ({OGS_BASE_URL})...")

    with httpx.Client(timeout=30, verify=False, follow_redirects=True) as client:
        # 1. ดึง Pages
        print("  • กำลังเก็บข้อมูลหน้าเนื้อหาหลัก (Pages)...")
        pages = fetch_all_items(client, PAGES_API)
        for p in pages:
            raw_title = p.get("title", {}).get("rendered", "")
            title = unescape(re.sub(r"<[^>]+>", "", raw_title)).strip()
            content = clean_html(p.get("content", {}).get("rendered", ""))
            link = p.get("link", "")
            slug = p.get("slug", "")

            # ข้ามหน้าที่เป็นหน้าทดสอบหรือเนื้อหาว่าง
            if not title or len(content) < 30 or any(test in slug.lower() for test in ["test", "hahaha", "nine", "sdasdasd"]):
                continue

            doc_id = f"OGS-PAGE-{slug}"
            cat = categorize(title, content)

            knowledge.append({
                "doc_id": doc_id,
                "title": title,
                "slug": slug,
                "category": cat,
                "content": content,
                "url": link,
                "updated_at": p.get("modified", ""),
            })
            seen_urls.add(link)

        # 2. ดึง Posts
        print("  • กำลังเก็บข้อมูลประกาศและรายละเอียดสาขาวิชา (Posts)...")
        posts = fetch_all_items(client, POSTS_API)
        for p in posts:
            raw_title = p.get("title", {}).get("rendered", "")
            title = unescape(re.sub(r"<[^>]+>", "", raw_title)).strip()
            content = clean_html(p.get("content", {}).get("rendered", ""))
            link = p.get("link", "")
            slug = p.get("slug", "")

            if not title or len(content) < 30:
                continue

            doc_id = f"OGS-POST-{slug}"
            cat = categorize(title, content)

            knowledge.append({
                "doc_id": doc_id,
                "title": title,
                "slug": slug,
                "category": cat,
                "content": content,
                "url": link,
                "updated_at": p.get("modified", ""),
            })
            seen_urls.add(link)

        # 3. ดึง Media / เอกสารระเบียบสำคัญ (PDFs)
        print("  • กำลังรวบรวมรายการระเบียบ เกณฑ์มาตรฐาน และแบบฟอร์มสำคัญ (PDFs)...")
        media = fetch_all_items(client, MEDIA_API)
        pdf_docs = []
        for m in media:
            url = m.get("source_url", "")
            raw_title = m.get("title", {}).get("rendered", "")
            title = unescape(re.sub(r"<[^>]+>", "", raw_title)).strip()

            if url.endswith(".pdf"):
                pdf_docs.append({
                    "title": title,
                    "url": url,
                    "category": categorize(title, title),
                })

        # รวบรวมหมวดหมู่ระเบียบและเอกสารดาวน์โหลดสำคัญ
        if pdf_docs:
            summary_content = "รายการระเบียบ ประกาศ และเอกสารสำคัญระดับบัณฑิตศึกษา มสธ.:\n"
            for pdf in pdf_docs:
                summary_content += f"- {pdf['title']} ({pdf['category']}): {pdf['url']}\n"

            knowledge.append({
                "doc_id": "OGS-DOCS-REGULATIONS",
                "title": "รวมประกาศ เกณฑ์มาตรฐานภาษาอังกฤษ และระเบียบการศึกษา มสธ.",
                "slug": "regulations-summary",
                "category": "เกณฑ์มาตรฐานภาษาอังกฤษ",
                "content": summary_content,
                "url": f"{OGS_BASE_URL}/manual/",
                "updated_at": time.strftime("%Y-%m-%d"),
            })

    print(f"✅ รวบรวมเอกสารองค์ความรู้สำเร็จทั้งหมด {len(knowledge)} หมวด")
    return knowledge


def save_knowledge_base(data: List[dict], out_path: Path = DEFAULT_OUTPUT) -> None:
    """บันทึกฐานความรู้ลงไฟล์ JSON"""
    kb = {
        "_schema_version": "1.0.0",
        "_source": f"สำนักบัณฑิตศึกษา มหาวิทยาลัยสุโขทัยธรรมาธิราช ({OGS_BASE_URL})",
        "_harvested_at": time.strftime("%Y-%m-%d %H:%M:%S"),
        "total_documents": len(data),
        "documents": data,
    }
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(kb, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"💾 บันทึกฐานความรู้สำเร็จที่ {out_path}")


def main():
    import argparse

    parser = argparse.ArgumentParser(description="ดึงข้อมูลจาก OGS STOU เพื่อสร้างฐานความรู้")
    parser.add_argument("--out", "-o", default=str(DEFAULT_OUTPUT), help="ไฟล์บันทึกผลลัพธ์")

    args = parser.parse_args()
    data = build_knowledge_base()
    if data:
        save_knowledge_base(data, Path(args.out))


if __name__ == "__main__":
    main()
