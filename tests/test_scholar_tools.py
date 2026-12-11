# -*- coding: utf-8 -*-
"""ทดสอบด่านฝั่งโฮสต์ของ scholar_tools

ทุกข้อใน host_guards.reject_when ต้องมีการทดสอบคู่กันอย่างน้อยหนึ่งข้อ
ด่านที่ไม่มีเทสต์คือด่านที่ยังไม่รู้ว่าทำงาน
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from rnai_cli import config, scholar_tools as st  # noqa: E402

FIXTURE = Path(__file__).parent / "fixtures" / "archive_sample.json"


@pytest.fixture(autouse=True)
def _wire(tmp_path, monkeypatch):
    """ชี้ config ไปที่ fixture และย้ายที่เก็บ log/shortlist ไป tmp"""
    spec = Path(__file__).resolve().parent.parent / "rnai_search_tools_v1.json"

    def fake_get(key, default=None):
        return {"RNAI_ARCHIVE": str(FIXTURE), "RNAI_SEARCH_SPEC": str(spec)}.get(key, default)

    monkeypatch.setattr(config, "get", fake_get)
    monkeypatch.setattr(st, "STATE_DIR", tmp_path)
    monkeypatch.setattr(st, "LOG_PATH", tmp_path / "tool_calls.jsonl")
    monkeypatch.setattr(st, "SHORTLIST_PATH", tmp_path / "shortlist.json")
    st._spec_cache = None
    st._allowlist.clear()
    st._turn_calls.clear()
    st._turn_ids.clear()
    yield


def call(name, args, sid="s1"):
    return json.loads(st.execute(name, args, session_id=sid))


# ── คลังและการค้น ───────────────────────────────────────────────────────────
def test_archive_loads_and_skips_incomplete_records():
    recs = st.load_archive()
    assert len(recs) == 4, "fixture มี 5 ระเบียน แต่หนึ่งระเบียนขาด author ต้องถูกข้าม"
    assert all(r.get("author") for r in recs)


def test_search_finds_by_thai_substring():
    st.begin_turn("s1")
    res = call("search_archive", {"query_th": "สื่อการสอน"})
    assert res["results"], res
    assert res["results"][0]["record_id"] in {"TEST-0001", "TEST-0003"}


def test_search_by_advisor_only():
    st.begin_turn("s1")
    res = call("search_archive", {"advisor": "ข. ทดสอบ"})
    assert res["results"], res
    ids = {r["record_id"] for r in res["results"]}
    assert ids == {"TEST-0001", "TEST-0003"}
    # ตรวจสอบว่า _brief ส่ง advisor กลับมาด้วย
    assert "ข. ทดสอบ" in res["results"][0]["advisor"][0]


def test_search_by_advisor_and_keyword():
    st.begin_turn("s1")
    res = call("search_archive", {"query_th": "ปฏิสัมพันธ์", "advisor": "ข. ทดสอบ"})
    assert res["results"], res
    assert res["results"][0]["record_id"] == "TEST-0003"


def test_search_empty_archive_says_so(monkeypatch):
    monkeypatch.setattr(st, "load_archive", lambda: [])
    st.begin_turn("s1")
    res = call("search_archive", {"query_th": "อะไรก็ได้"})
    assert res["results"] == []
    assert "คลังยังไม่มีข้อมูล" in res["note"]


def test_search_no_match_does_not_invent():
    st.begin_turn("s1")
    res = call("search_archive", {"query_th": "ควอนตัมคอมพิวติ้งบนดาวอังคาร"})
    assert res["results"] == []
    assert "ห้ามแต่งผลลัพธ์" in res["note"]


def test_filters_year_and_work_type():
    st.begin_turn("s1")
    res = call("search_archive", {"query_th": "การเรียน", "year_from": 2565,
                                  "year_to": 2566, "work_type": "thesis"})
    for r in res["results"]:
        assert r["work_type"] == "thesis"
        assert 2565 <= r["year_be"] <= 2566


# ── ด่าน: session_record_allowlist ──────────────────────────────────────────
def test_get_record_denied_before_any_search():
    st.begin_turn("s1")
    res = call("get_record", {"record_id": "TEST-0001"})
    assert res["denied"] is True
    assert "ไม่เคยปรากฏในผลการค้น" in res["reason"]


def test_get_record_allowed_after_search():
    st.begin_turn("s1")
    call("search_archive", {"query_th": "สื่อการสอน"})
    res = call("get_record", {"record_id": "TEST-0001"})
    assert res.get("record_id") == "TEST-0001"
    assert "abstract_th" in res


def test_fabricated_record_id_is_denied():
    st.begin_turn("s1")
    call("search_archive", {"query_th": "สื่อการสอน"})
    res = call("get_record", {"record_id": "STOU-EDT-2566-9999"})
    assert res["denied"] is True


def test_allowlist_is_per_session():
    st.begin_turn("s1")
    call("search_archive", {"query_th": "สื่อการสอน"}, sid="s1")
    st.begin_turn("s2")
    res = call("get_record", {"record_id": "TEST-0001"}, sid="s2")
    assert res["denied"] is True, "เซสชันอื่นต้องไม่ได้สิทธิ์ตามมาด้วย"


def test_allowlist_survives_new_turn():
    st.begin_turn("s1")
    call("search_archive", {"query_th": "สื่อการสอน"})
    st.begin_turn("s1")          # ผู้ใช้พิมพ์ข้อความใหม่
    res = call("get_record", {"record_id": "TEST-0001"})
    assert res.get("record_id") == "TEST-0001", "allowlist ต้องอยู่ข้ามเทิร์น"


def test_format_citation_denied_for_unsearched_id():
    st.begin_turn("s1")
    res = call("format_citation", {"record_ids": ["TEST-0002"]})
    assert res["denied"] is True


# ── ด่าน: อื่น ๆ ────────────────────────────────────────────────────────────
def test_unknown_tool_denied():
    st.begin_turn("s1")
    res = call("web_search", {"query_th": "x"})
    assert res["denied"] is True
    assert "ไม่รู้จักเครื่องมือ" in res["reason"]


def test_max_calls_per_turn():
    st.begin_turn("s1")
    for _ in range(3):
        call("search_archive", {"query_th": "การเรียน"})
    res = call("search_archive", {"query_th": "การเรียน"})
    assert res["denied"] is True
    assert "เกิน 3 ครั้ง" in res["reason"]


def test_inverted_year_range_denied():
    st.begin_turn("s1")
    res = call("search_archive", {"query_th": "x", "year_from": 2567, "year_to": 2560})
    assert res["denied"] is True
    assert "ช่วงปีไม่ถูกต้อง" in res["reason"]


def test_top_k_clamped_not_rejected():
    st.begin_turn("s1")
    res = call("search_archive", {"query_th": "การเรียน", "top_k": 500})
    assert "denied" not in res
    assert len(res["results"]) <= 10


def test_format_citation_rejects_freetext_fields():
    st.begin_turn("s1")
    call("search_archive", {"query_th": "สื่อการสอน"})
    res = call("format_citation", {"record_ids": ["TEST-0001"],
                                   "author": "ใครก็ไม่รู้", "year": 2570})
    assert res["denied"] is True
    assert "ข้อความที่พิมพ์เอง" in res["reason"]


def test_ui_path_still_enforces_allowlist():
    """เส้นทางจาก UI ต้องผ่านด่านเดียวกับที่โมเดลเจอ

    บั๊กที่เคยมี — endpoint ของ UI เรียกฟังก์ชันเครื่องมือตรง ๆ จึงข้าม allowlist
    ส่งรหัสปลอมเข้ามาทาง HTTP แล้วได้ข้อมูลกลับไป
    """
    st.begin_turn("s1")
    res = st.execute_dict("format_citation", {"record_ids": ["FAKE-9999"]}, session_id="s1")
    assert res.get("denied") is True
    assert "ไม่เคยปรากฏในผลการค้น" in res["reason"]


def test_ui_path_does_not_consume_turn_budget():
    """ผู้ใช้กดปุ่มหลายครั้งต้องไม่ติดเพดานที่มีไว้กันโมเดลวนเรียก"""
    st.begin_turn("s1")
    for _ in range(8):
        res = st.execute_dict("search_archive", {"query_th": "การเรียน"}, session_id="s1")
        assert "denied" not in res
    # แต่โมเดลยังมีสิทธิ์เต็มสามครั้งในเทิร์นนั้น
    for _ in range(3):
        assert "denied" not in call("search_archive", {"query_th": "การเรียน"})
    assert call("search_archive", {"query_th": "การเรียน"})["denied"] is True


def test_ui_search_seeds_allowlist_for_followup():
    """ค้นจากแผงด้านข้างแล้วถามต่อในแชตได้ เพราะ allowlist ร่วมเซสชันกัน"""
    st.execute_dict("search_archive", {"query_th": "สื่อการสอน"}, session_id="s9")
    st.begin_turn("s9")
    res = call("get_record", {"record_id": "TEST-0001"}, sid="s9")
    assert res.get("record_id") == "TEST-0001"


@pytest.mark.parametrize("ids", [[], ["TEST-0001"], ["X"] * 11])
def test_compare_records_bounds(ids):
    st.begin_turn("s1")
    call("search_archive", {"query_th": "การเรียน"})
    res = call("compare_records", {"record_ids": ids})
    assert res["denied"] is True


# ── ผลลัพธ์ของเครื่องมือ ────────────────────────────────────────────────────
def test_citation_apa7_shape():
    st.begin_turn("s1")
    call("search_archive", {"query_th": "สื่อการสอน"})
    res = call("format_citation", {"record_ids": ["TEST-0001"], "style": "apa7"})
    c = res["citations"][0]["citation"]
    assert "(2566)" in c and "[" in c and "มหาวิทยาลัยสุโขทัยธรรมาธิราช]" in c


def test_citation_stou_style_differs():
    st.begin_turn("s1")
    call("search_archive", {"query_th": "สื่อการสอน"})
    apa = call("format_citation", {"record_ids": ["TEST-0001"], "style": "apa7"})
    st.begin_turn("s1")
    call("search_archive", {"query_th": "สื่อการสอน"})
    stou = call("format_citation", {"record_ids": ["TEST-0001"], "style": "stou"})
    assert apa["citations"][0]["citation"] != stou["citations"][0]["citation"]


def test_compare_records_flags_missing_synthesis_fields():
    st.begin_turn("s1")
    call("search_archive", {"query_th": "การเรียน", "top_k": 10})
    ids = [r["record_id"] for r in
           json.loads(st.execute("search_archive", {"query_th": "การเรียน", "top_k": 10},
                                 session_id="s2"))["results"]][:2]
    st.begin_turn("s3")
    call("search_archive", {"query_th": "การเรียน", "top_k": 10}, sid="s3")
    res = call("compare_records", {"record_ids": ids}, sid="s3")
    assert "rows" in res and len(res["rows"]) == 2


def test_browse_facets_counts():
    res = st.browse_facets(session_id="s1", facet="work_type")
    total = sum(v["count"] for v in res["values"])
    assert total == 4
    assert res["total_records"] == 4


def test_find_related_excludes_source():
    st.begin_turn("s1")
    call("search_archive", {"query_th": "สื่อการสอน"})
    res = call("find_related", {"record_id": "TEST-0001"})
    assert all(r["record_id"] != "TEST-0001" for r in res["results"])


def test_shortlist_roundtrip_and_dedup():
    st.begin_turn("s1")
    call("search_archive", {"query_th": "สื่อการสอน"})
    a = call("save_to_shortlist", {"record_id": "TEST-0001", "note": "กรอบแนวคิด"})
    assert a["status"] == "saved"
    st.begin_turn("s1")
    call("search_archive", {"query_th": "สื่อการสอน"})
    b = call("save_to_shortlist", {"record_id": "TEST-0001"})
    assert b["status"] == "already_saved"
    got = call("get_shortlist", {})
    assert got["total"] == 1 and got["items"][0]["note"] == "กรอบแนวคิด"


def test_search_does_not_leak_full_abstract():
    st.begin_turn("s1")
    res = call("search_archive", {"query_th": "สื่อการสอน"})
    hit = res["results"][0]
    assert "abstract_th" not in hit, "ผลการค้นต้องส่งเฉพาะ snippet เพื่อประหยัด context"
    assert len(hit["abstract_snippet"]) <= 221


# ── log ─────────────────────────────────────────────────────────────────────
def test_denied_calls_are_logged():
    st.begin_turn("s1")
    call("get_record", {"record_id": "ไม่มีจริง"})
    rows = [json.loads(l) for l in st.LOG_PATH.read_text(encoding="utf-8").splitlines() if l.strip()]
    assert rows and rows[-1]["accepted"] is False
    assert rows[-1]["reject_reason"]


def test_stats_counts_accept_and_deny():
    st.begin_turn("s1")
    call("search_archive", {"query_th": "สื่อการสอน"})
    call("get_record", {"record_id": "ไม่มีจริง"})
    rep = st.stats()
    assert rep["total"] == 2 and rep["accepted"] == 1 and rep["denied"] == 1


# ── prompt ──────────────────────────────────────────────────────────────────
def test_prompt_has_no_week_or_fading_state():
    from rnai_cli.scholar_prompt import scholar_system_prompt
    text = scholar_system_prompt()
    for banned in ("สัปดาห์", "สถานะปัจจุบัน", "ถอนความช่วยเหลือ", "L1", "L2", "L3"):
        assert banned not in text, f"พบร่องรอยกลไก fading: {banned}"


def test_prompt_keeps_the_two_rules_that_matter():
    from rnai_cli.scholar_prompt import scholar_system_prompt
    text = scholar_system_prompt()
    assert "ห้ามแต่งชื่องานวิจัย" in text
    assert "ไม่เขียนเนื้อหาวิทยานิพนธ์" in text


def test_spec_has_no_fading_guards():
    spec = st.load_spec()
    guards = json.dumps(spec["host_guards"], ensure_ascii=False)
    for banned in ("fading", "learner_query_attempted", "learner_authored", "learner_reported"):
        assert banned not in guards


def test_spec_tool_names_match_implementations():
    spec_names = {t["function"]["name"] for t in spec_tools()}
    assert spec_names == set(st.IMPLEMENTATIONS), "สัญญาและโค้ดต้องตรงกันเป๊ะ"


def spec_tools():
    return st.load_spec()["tools"]


def test_institutional_research_citation():
    rec = {
        "record_id": "TEST-INST-001",
        "author": "สุดจิต เจนนพกาญจน์",
        "year_be": 2555,
        "title_th": "การศึกษาความเป็นไปได้ในการเปิดสอนหลักสูตร",
        "institution": "มหาวิทยาลัยสุโขทัยธรรมาธิราช",
        "work_type": "institutional",
        "degree_level": "faculty",
    }
    cite_apa = st._cite_one(rec, "apa7")
    cite_stou = st._cite_one(rec, "stou")
    assert "รายงานการวิจัยสถาบัน/โครงการวิจัยของคณาจารย์" in cite_apa
    assert "รายงานการวิจัยสถาบัน/โครงการวิจัยของคณาจารย์" in cite_stou


def test_compact_for_model_keeps_citation_fields_and_shrinks():
    row = {"record_id": "STOU-1", "title_th": "ชื่อเรื่อง", "author": "ผู้วิจัย", "advisor": ["อาจารย์"],
           "year_be": 2566, "work_type": "is", "degree_level": "master", "program": "เทคโนโลยีฯ",
           "institution": "มสธ.", "methodology": "survey", "domain": "x",
           "fulltext_url": "https://repository.stou.ac.th/handle/20.500.14770/1",
           "abstract_snippet": "ก" * 220}
    full = json.dumps({"results": [row], "returned": 1}, ensure_ascii=False)
    small = st.compact_for_model("search_archive", full)
    got = json.loads(small)["results"][0]
    assert len(small) < len(full)
    for k in ("record_id", "title_th", "author", "year_be", "work_type", "fulltext_url"):
        assert got[k] == row[k]
    assert "institution" not in got and "methodology" not in got
    assert len(got["abstract_snippet"]) <= 81
    # ผลว่าง/ถูกปฏิเสธ และเครื่องมืออื่น ต้องไม่ถูกแตะ
    denied = json.dumps({"denied": True, "reason": "x"})
    assert st.compact_for_model("search_archive", denied) == denied
    assert st.compact_for_model("search_graduate_guide", full) == full
