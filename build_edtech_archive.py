"""สร้างคลังแขนงวิชาเทคโนโลยีและสื่อสารการศึกษา มสธ. (พ.ศ. 2555–2569) จากคลังดิบ STOUIR

เกณฑ์ (ยืนยันกับหน้า STOUIR จริง 26 พ.ย. 2569 — ระเบียน 5557):
  STOUIR บันทึก "Degree Discipline" ของงาน IS แขนงนี้เป็น "ศึกษาศาสตร์" (สาขาแม่)
  แต่ช่อง Subject ระบุ "แขนงวิชาเทคโนโลยีและสื่อสารการศึกษา" ไว้ชัดเจน
  → นับเป็นของแขนงเมื่อ (1) Subject มีคำ "เทคโนโลยีและสื่อสารการศึกษา" หรือ (2) program ระบุแขนงตรงตัว

ลำดับในคลัง: งานนักศึกษา (IS / วิทยานิพนธ์ / ดุษฎีนิพนธ์) ก่อน แล้วจึงงานวิจัยคณาจารย์ เรียงปีใหม่→เก่า
ใช้: python3 build_edtech_archive.py
"""
import csv, json, shutil
from pathlib import Path

ROOT = Path(__file__).parent / "rnai_cli"
SRC_ALL = ROOT / "scholar_archive_all.json"
OUT = ROOT / "scholar_archive.json"
BACKUP = ROOT / "scholar_archive_482_backup.json"
MOBILE = Path(__file__).parent / "rnai_mobile/assets/data/scholar_archive.json"
CSV_OUT = ROOT / "static/edtech_stou_2555_2569.csv"
BRANCH = "เทคโนโลยีและสื่อสารการศึกษา"
METH_CODE = {"วิจัยและพัฒนา (R&D)": "r_and_d", "วิจัยเชิงสำรวจ": "survey", "วิจัยเชิงทดลอง": "experimental"}
METH_LABEL = {v: k for k, v in METH_CODE.items()}
WT_LABEL = {"is": "การศึกษาค้นคว้าอิสระ (แผน ข)", "thesis": "วิทยานิพนธ์ (แผน ก)",
            "dissertation": "ดุษฎีนิพนธ์", "institutional": "งานวิจัยสถาบัน/โครงการวิจัยของคณาจารย์"}
STUDENT = {"is", "thesis", "dissertation"}


def records(path):
    d = json.loads(path.read_text(encoding="utf-8"))
    return d["records"] if isinstance(d, dict) else d


def main():
    if not BACKUP.exists():
        shutil.copy2(OUT, BACKUP)                       # เก็บคลัง 482 เรื่องเดิมไว้ครั้งแรก
    old = {r["record_id"]: r for r in records(BACKUP)}  # ฉบับที่จัดประเภทงานสถาบันไว้แล้ว
    picked = {}
    for r in records(SRC_ALL):
        if not 2555 <= (r.get("year_be") or 0) <= 2569:
            continue
        by_subject = any(BRANCH in k for k in r.get("keywords_th") or [])
        by_program = BRANCH in (r.get("program") or "")
        if not (by_subject or by_program):
            continue
        rec = dict(old.get(r["record_id"], r))        # ใช้ฉบับเดิมถ้ามี (มีการจัดประเภทแล้ว)
        rec["methodology"] = METH_CODE.get(rec.get("methodology"), rec.get("methodology", ""))
        rec["edtech_evidence"] = [e for e, ok in (("subject", by_subject), ("program", by_program)) if ok]
        picked[r["record_id"]] = rec

    recs = sorted(picked.values(), key=lambda r: (r.get("work_type") not in STUDENT, -(r.get("year_be") or 0)))
    students = sum(1 for r in recs if r.get("work_type") in STUDENT)
    meta = {
        "_schema_version": "1.1.0",
        "_source": "STOUIR (คลังข้อมูลงานวิจัย มสธ.) — คัดแขนงวิชาเทคโนโลยีและสื่อสารการศึกษาจากช่อง Subject + program",
        "_last_updated": "2569-11-26",
        "_required_fields": ["record_id", "title_th", "author", "year_be", "fulltext_url"],
        "_scope": "แขนงวิชาเทคโนโลยีและสื่อสารการศึกษา",
        "_year_range": "2555-2569",
        "_total_records": len(recs),
        "_student_works": students,
        "_institutional_works": len(recs) - students,
        "_selection_rule": "subject มีคำ 'เทคโนโลยีและสื่อสารการศึกษา' หรือ program ระบุแขนงตรงตัว",
        "records": recs,
    }
    text = json.dumps(meta, ensure_ascii=False, indent=1)
    OUT.write_text(text, encoding="utf-8")
    MOBILE.write_text(text, encoding="utf-8")

    with CSV_OUT.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["ลำดับ", "รหัสระเบียน", "ปี_พศ", "ชื่อเรื่องภาษาไทย", "ชื่อเรื่องภาษาอังกฤษ", "ผู้วิจัย",
                    "อาจารย์ที่ปรึกษา", "ประเภทงาน", "ระดับการศึกษา", "ระเบียบวิธีวิจัย",
                    "ขอบข่ายเทคโนโลยีและสื่อสารการศึกษา", "แขนงวิชา_สาขาวิชา", "หลักฐานแขนง", "ลิงก์ฉบับเต็ม_Handle"])
        for i, r in enumerate(recs, 1):
            w.writerow([i, r["record_id"], r.get("year_be", ""), r.get("title_th", ""), r.get("title_en", ""),
                        r.get("author", ""), ", ".join(r.get("advisor") or []),
                        WT_LABEL.get(r.get("work_type"), r.get("work_type", "")), r.get("degree_level", ""),
                        METH_LABEL.get(r.get("methodology"), r.get("methodology", "")), r.get("domain", ""),
                        r.get("program", ""), "+".join(r["edtech_evidence"]), r.get("fulltext_url", "")])
    print(f"รวม {len(recs)} เรื่อง · งานนักศึกษา {students} · งานคณาจารย์ {len(recs) - students}")


if __name__ == "__main__":
    main()
