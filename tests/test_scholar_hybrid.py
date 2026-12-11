# -*- coding: utf-8 -*-
"""ทดสอบโหมด Hybrid (Gemini API ตัวหลัก + Ollama สำรองออฟไลน์) และคำพ้อง OGS"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from rnai_cli import ogs_tools, scholar_ui as ui  # noqa: E402


class _FakeResponse:
    def __init__(self, status_code: int, body: dict | str):
        self.status_code = status_code
        self._body = body
        self.text = body if isinstance(body, str) else json.dumps(body, ensure_ascii=False)

    def raise_for_status(self):
        if self.status_code >= 400:
            raise RuntimeError(f"HTTP {self.status_code}")

    def json(self):
        if isinstance(self._body, str):
            return json.loads(self._body)
        return self._body


def test_hybrid_uses_gemini_primary_with_tool_calling(monkeypatch):
    monkeypatch.setenv("RNAI_PROVIDER", "auto")
    monkeypatch.setenv("GEMINI_API_KEY", "test-gemini-key")
    monkeypatch.setenv("GEMINI_MODEL", "gemini-3.5-flash-lite")

    calls_seen = []

    def fake_post(url, json=None, headers=None, timeout=60):
        calls_seen.append((url, json, headers))
        assert "generativelanguage.googleapis.com" in url
        assert headers["Authorization"] == "Bearer test-gemini-key"
        # รอบแรก: Gemini เรียก search_graduate_guide
        if len(calls_seen) == 1:
            return _FakeResponse(200, {
                "choices": [{
                    "finish_reason": "tool_calls",
                    "message": {
                        "role": "assistant",
                        "content": "",
                        "tool_calls": [{
                            "id": "call_ogs_1",
                            "type": "function",
                            "extra_content": {"google": {"thought_signature": "sig_test_123"}},
                            "function": {
                                "name": "search_graduate_guide",
                                "arguments": '{"query": "สัมมนาเข้ม"}',
                            },
                        }],
                    },
                }]
            })
        # รอบสอง: ตรวจว่า messages แปลงเป็น OpenAI format ถูกต้อง (arguments เป็น string, ไม่มี /no_think, คง thought_signature)
        sys_msg = json["messages"][0]["content"]
        assert "/no_think" not in sys_msg
        asst_tc = [m for m in json["messages"] if m.get("role") == "assistant" and m.get("tool_calls")]
        assert asst_tc[0]["tool_calls"][0]["extra_content"]["google"]["thought_signature"] == "sig_test_123"
        tool_msgs = [m for m in json["messages"] if m.get("role") == "tool"]
        assert len(tool_msgs) == 1 and tool_msgs[0]["tool_call_id"] == "call_ogs_1"
        assert "tool_name" not in tool_msgs[0]
        return _FakeResponse(200, {
            "choices": [{
                "finish_reason": "stop",
                "message": {
                    "role": "assistant",
                    "content": "ข้อมูลกำหนดการสัมมนาเข้มสำหรับนักศึกษาเรียบร้อย",
                },
            }]
        })

    monkeypatch.setattr(ui.httpx, "post", fake_post)
    out = ui.run_turn("ขั้นตอนลงทะเบียนสัมมนาเข้ม", session_id="hyb-1")
    assert out["provider"] == "gemini"
    assert out["model"] == "gemini-3.5-flash-lite"
    assert out["fallback_used"] is False
    assert len(out["tool_trace"]) == 1
    assert out["tool_trace"][0]["tool"] == "search_graduate_guide"
    assert "สัมมนาเข้ม" in out["reply"]


def test_hybrid_falls_back_to_groq_then_ollama(monkeypatch):
    monkeypatch.setenv("RNAI_PROVIDER", "auto")
    monkeypatch.setenv("GEMINI_API_KEY", "test-gemini-key")
    monkeypatch.setenv("GROQ_API_KEY", "test-groq-key")

    # เคส 1: Gemini ล่ม (429) → สลับไป Groq สำเร็จทันที
    urls_1 = []
    def fake_post_groq_ok(url, json=None, headers=None, timeout=60):
        urls_1.append(url)
        if "generativelanguage.googleapis.com" in url:
            return _FakeResponse(429, "Quota exceeded")
        assert "api.groq.com" in url
        return _FakeResponse(200, {
            "choices": [{
                "finish_reason": "stop",
                "message": {"role": "assistant", "content": "คำตอบจาก Groq สำรอง Cloud"},
            }]
        })

    monkeypatch.setattr(ui.httpx, "post", fake_post_groq_ok)
    out1 = ui.run_turn("ทดสอบสลับไป Groq", session_id="hyb-2a")
    assert len(urls_1) == 2
    assert out1["provider"] == "groq"
    assert out1["model"] == ui._groq_model()
    assert out1["fallback_used"] is True
    assert "429" in out1.get("fallback_reason", "")

    # เคส 2: ทั้ง Gemini และ Groq ล่ม → สลับลง Ollama ออฟไลน์ในเครื่อง
    urls_2 = []
    def fake_post_both_fail(url, json=None, headers=None, timeout=60):
        urls_2.append(url)
        if "generativelanguage.googleapis.com" in url:
            return _FakeResponse(429, "Gemini quota exceeded")
        if "api.groq.com" in url:
            return _FakeResponse(503, "Groq unavailable")
        return _FakeResponse(200, {
            "done_reason": "stop",
            "message": {"role": "assistant", "content": "คำตอบจาก Ollama สำรองในเครื่อง"},
        })

    monkeypatch.setattr(ui.httpx, "post", fake_post_both_fail)
    out2 = ui.run_turn("ทดสอบสลับลง Ollama", session_id="hyb-2b")
    assert len(urls_2) == 3
    assert "generativelanguage.googleapis.com" in urls_2[0]
    assert "api.groq.com" in urls_2[1]
    assert "/api/chat" in urls_2[2]
    assert out2["provider"] == "ollama"
    assert out2["model"] == ui._model_name()
    assert out2["fallback_used"] is True
    assert "gemini:" in out2.get("fallback_reason", "") and "groq:" in out2.get("fallback_reason", "")


def test_provider_groq_only(monkeypatch):
    monkeypatch.setenv("RNAI_PROVIDER", "groq")
    monkeypatch.setenv("GEMINI_API_KEY", "test-gemini-key")
    monkeypatch.setenv("GROQ_API_KEY", "test-groq-key")

    def fake_post(url, json=None, headers=None, timeout=60):
        assert "api.groq.com" in url
        return _FakeResponse(200, {
            "choices": [{
                "finish_reason": "stop",
                "message": {"role": "assistant", "content": "Groq โหมดตรง"},
            }]
        })

    monkeypatch.setattr(ui.httpx, "post", fake_post)
    out = ui.run_turn("ทดสอบ Groq ตรง", session_id="hyb-groq")
    assert out["provider"] == "groq"
    assert out["fallback_used"] is False


def test_provider_ollama_forces_local_even_with_gemini_key(monkeypatch):
    monkeypatch.setenv("RNAI_PROVIDER", "ollama")
    monkeypatch.setenv("GEMINI_API_KEY", "test-gemini-key")

    def fake_post(url, json=None, headers=None, timeout=60):
        assert "/api/chat" in url, "โหมด ollama ต้องไม่เรียก Gemini"
        return _FakeResponse(200, {
            "done_reason": "stop",
            "message": {"role": "assistant", "content": "ออฟไลน์ 100%"},
        })

    monkeypatch.setattr(ui.httpx, "post", fake_post)
    out = ui.run_turn("ทดสอบออฟไลน์", session_id="hyb-3")
    assert out["provider"] == "ollama"
    assert out["fallback_used"] is False


def test_provider_gemini_only_raises_without_fallback(monkeypatch):
    monkeypatch.setenv("RNAI_PROVIDER", "gemini")
    monkeypatch.setenv("GEMINI_API_KEY", "test-gemini-key")

    def fake_post(url, json=None, headers=None, timeout=60):
        return _FakeResponse(503, "Service Unavailable")

    monkeypatch.setattr(ui.httpx, "post", fake_post)
    with pytest.raises(RuntimeError):
        ui.run_turn("ทดสอบ gemini อย่างเดียว", session_id="hyb-4")


def test_clean_truncated_markdown_removes_broken_link():
    broken = "ขั้นตอนทั้งหมด\nแหล่งอ้างอิง:\n[กำหนดสอบดุษฎีนิพนธ์/วิทยานิพนธ์/การศึกษาค้นคว้า"
    fixed = ui._clean_truncated_markdown(broken, truncated=True)
    assert "[กำหนดสอบ" not in fixed
    assert "ขีดจำกัดความยาว" in fixed
    assert ui._clean_truncated_markdown(broken, truncated=False) == broken


def test_ogs_search_finds_seminar_with_synonym():
    res = ogs_tools.search_graduate_guide("ลงทะเบียนสัมมนาเข้ม", top_k=5)
    ids = [r["doc_id"] for r in res["results"]]
    assert "OGS-SEMINAR-STUDENTS" in ids, f"Expected OGS-SEMINAR-STUDENTS in {ids}"
