# -*- coding: utf-8 -*-
"""SYSTEM prompt ของโปรไฟล์สืบค้น (rnai-scholar-v1)

แยกจาก prompts/__init__.py ของโหมดวิจัยโดยเจตนา ไม่แก้ไฟล์นั้นเลย
เพราะ tutor_system_prompt() ต้องตรงกับฉบับที่ใช้เทรนและประเมินของวิทยานิพนธ์เป๊ะ ๆ

ไฟล์ต้นฉบับ: rnai_cli/prompts/scholar-system-prompt.txt
ต้องตรงกับ SYSTEM ใน Modelfile.scholar-v1 ตรวจด้วย

    shasum -a 256 rnai_cli/prompts/scholar-system-prompt.txt rnai_scholar_prompt.txt
"""
from __future__ import annotations

from pathlib import Path

_FILENAME = "scholar-system-prompt.txt"

# ข้อความที่ต้องมีเสมอ ใช้ตรวจว่าโหลดไฟล์ถูกตัวและไม่ถูกตัดทอน
# เลือกจากข้อที่ขาดไม่ได้ที่สุด คือข้อห้ามแต่งระเบียนและข้อห้ามเขียนเล่มให้
_REQUIRED_MARKERS = (
    "ห้ามแต่งชื่องานวิจัย",
    "ไม่เขียนเนื้อหาวิทยานิพนธ์",
    "ระบุที่มาทุกครั้ง",
)

_cache: str | None = None


def scholar_system_prompt() -> str:
    """คืน SYSTEM prompt ของโปรไฟล์สืบค้น

    โยน RuntimeError ถ้าไฟล์ไม่ครบ ตั้งใจให้ล้มดังกว่าจะเงียบ ๆ ส่ง prompt
    ที่ไม่มีข้อห้ามแต่งระเบียน เพราะผู้ช่วยสืบค้นที่อ้างงานวิจัยปลอม
    สร้างความเสียหายมากกว่าผู้ช่วยที่ใช้ไม่ได้
    """
    global _cache
    if _cache is not None:
        return _cache

    p = Path(__file__).parent / "prompts" / _FILENAME
    if not p.is_file():
        raise FileNotFoundError(
            f"หา {_FILENAME} ไม่พบ — SYSTEM prompt ของโหมดสืบค้นหายไป "
            "ห้ามรันต่อโดยใช้ prompt สำรอง"
        )

    text = p.read_text(encoding="utf-8").strip()
    missing = [m for m in _REQUIRED_MARKERS if m not in text]
    if missing:
        raise RuntimeError(
            f"{_FILENAME} ไม่สมบูรณ์ — ขาดข้อความสำคัญ: {missing}"
        )

    _cache = text
    return _cache
