# -*- coding: utf-8 -*-
"""Entry point สำหรับ rnai-scholar — ผู้ช่วยสืบค้นคลัง IS และวิทยานิพนธ์"""
from __future__ import annotations

import json
from pathlib import Path
from typing import Optional

import typer
from rich.console import Console
from rich.table import Table

from . import config, scholar_tools as stools
from .scholar_ui import DEFAULT_MODEL, PORT, serve_scholar

app = typer.Typer(help="Rnai Scholar — ผู้ช่วยสืบค้นคลัง IS และวิทยานิพนธ์ มสธ. (ระดับบัณฑิตศึกษา)")
console = Console()


@app.callback(invoke_without_command=True)
def main(
    ctx: typer.Context,
    port: int = typer.Option(PORT, "--port", "-p", help="พอร์ต HTTP server"),
    host: str = typer.Option("127.0.0.1", "--host", "-h", help="IP ที่ฟัง"),
    no_browser: bool = typer.Option(False, "--no-browser", help="ไม่เปิดเบราว์เซอร์อัตโนมัติ"),
):
    """เปิดระบบผู้ช่วยสืบค้น"""
    if ctx.invoked_subcommand is None:
        serve_scholar(port=port, host=host, open_browser=not no_browser)


@app.command()
def model(use: Optional[str] = typer.Argument(None, help="ชื่อโมเดลใน Ollama")):
    """ดูหรือเปลี่ยนโมเดลที่ใช้"""
    if use:
        config.set_value("SCHOLAR_MODEL", use)
        console.print(f"[green]✓ เปลี่ยนไปใช้ {use}[/green]")
        return
    console.print(f"[bold]โมเดลปัจจุบัน:[/bold] {config.get('SCHOLAR_MODEL') or DEFAULT_MODEL}")


@app.command()
def archive(
    path: Optional[str] = typer.Option(None, "--set", help="ตั้งพาธไฟล์คลังระเบียน"),
):
    """ดูสถานะคลังระเบียน หรือตั้งพาธไฟล์คลัง"""
    if path:
        p = Path(path).expanduser()
        if not p.is_file():
            console.print(f"[red]ไม่พบไฟล์: {p}[/red]")
            raise typer.Exit(1)
        config.set_value("RNAI_ARCHIVE", str(p))
        console.print(f"[green]✓ ตั้งคลังเป็น {p}[/green]")

    records = stools.load_archive()
    console.print(f"[bold]ระเบียนที่ใช้งานได้:[/bold] {len(records)}")
    if not records:
        console.print(
            "[yellow]คลังว่าง — ระบบจะตอบว่าค้นไม่ได้ ซึ่งเป็นพฤติกรรมที่ถูกต้อง[/yellow]\n"
            "[dim]ห้ามใส่ระเบียนสมมติเพื่อให้ระบบดูทำงาน เพราะระบบสร้างบรรณานุกรม\n"
            "จากระเบียนโดยตรง ระเบียนปลอมจะไปอยู่ในเล่มของนักศึกษา[/dim]"
        )
        return

    table = Table(title="ภาพรวมคลัง")
    table.add_column("มิติ", style="cyan")
    table.add_column("ค่า")
    for facet in ("work_type", "degree_level", "program"):
        res = stools.browse_facets(session_id="cli", facet=facet)
        vals = ", ".join(f"{v['value']} ({v['count']})" for v in res["values"][:6])
        table.add_row(facet, vals or "-")
    years = [r.get("year_be") for r in records if r.get("year_be")]
    if years:
        table.add_row("ช่วงปี", f"{min(years)}–{max(years)}")
    console.print(table)


@app.command()
def validate(path: Optional[str] = typer.Argument(None, help="ไฟล์คลังที่จะตรวจ")):
    """ตรวจไฟล์คลังว่าระเบียนครบฟิลด์บังคับและรหัสไม่ซ้ำ"""
    p = Path(path).expanduser() if path else None
    if p:
        raw = json.loads(p.read_text(encoding="utf-8")).get("records", [])
    else:
        val = config.get("RNAI_ARCHIVE")
        src = Path(val).expanduser() if val else Path(__file__).parent / "scholar_archive.json"
        raw = json.loads(src.read_text(encoding="utf-8")).get("records", [])

    problems = []
    seen: dict = {}
    for i, r in enumerate(raw):
        missing = [f for f in stools._REQUIRED_FIELDS if r.get(f) in (None, "")]
        if missing:
            problems.append(f"ระเบียนที่ {i}: ขาดฟิลด์ {missing}")
        rid = r.get("record_id")
        if rid in seen:
            problems.append(f"รหัสซ้ำ: {rid} (ระเบียนที่ {seen[rid]} และ {i})")
        elif rid:
            seen[rid] = i
        wt = r.get("work_type")
        if wt and wt not in ("is", "thesis"):
            problems.append(f"ระเบียนที่ {i}: work_type ต้องเป็น is หรือ thesis (ได้ '{wt}')")

    console.print(f"[bold]ระเบียนทั้งหมด:[/bold] {len(raw)}  "
                  f"[bold]ใช้งานได้:[/bold] {len(raw) - len([p for p in problems if 'ขาดฟิลด์' in p])}")
    if problems:
        for pr in problems[:30]:
            console.print(f"[red]✗[/red] {pr}")
        if len(problems) > 30:
            console.print(f"[dim]... และอีก {len(problems) - 30} ข้อ[/dim]")
        raise typer.Exit(1)
    console.print("[green]✓ ผ่านทุกข้อ[/green]")


@app.command()
def stats():
    """สรุปสถิติการเรียกเครื่องมือและการถูกด่านปฏิเสธ"""
    rep = stools.stats()
    if not rep.get("total"):
        console.print("[dim]ยังไม่มีการใช้งาน[/dim]")
        return
    console.print(f"[bold]เรียกทั้งหมด:[/bold] {rep['total']}  "
                  f"[green]ผ่าน {rep['accepted']}[/green]  [red]ปฏิเสธ {rep['denied']}[/red]")
    table = Table(title="แยกตามเครื่องมือ")
    table.add_column("เครื่องมือ", style="cyan")
    table.add_column("ครั้ง", justify="right")
    for tool, n in sorted(rep["by_tool"].items(), key=lambda kv: -kv[1]):
        if n:
            table.add_row(tool, str(n))
    console.print(table)
    if rep.get("top_reject_reasons"):
        console.print("\n[bold]เหตุที่ถูกปฏิเสธบ่อย[/bold]")
        for r in rep["top_reject_reasons"]:
            console.print(f"  {r['count']}× {r['reason']}")


if __name__ == "__main__":
    app()
