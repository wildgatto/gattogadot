#!/usr/bin/env python3
"""Tier 3: Local AI Vision QA Reviewer & Markdown Report Generator for GattoGadot.

Uses Python stdlib only (urllib.request) to send screenshots from <out_dir>/screenshots/
to Ollama (/api/chat) with base64 images and format="json", then writes <out_dir>/qa_report.md
combining Tier 1 assertions, Tier 2 FPS metrics, and Tier 3 visual findings.
"""

from __future__ import annotations

import argparse
import base64
import datetime as dt
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any


QA_CHECKLIST = [
    "clipped or overlapping UI panels, labels, or buttons",
    "buildings, trees, rocks, or grass intersecting or growing through the paved road",
    "blank, unreadable, single-sided, or floating road/city welcome signs",
    "distorted character anatomy, T-pose glitches, or floating/misaligned weapons",
    "pitch-black or unreadable night/dusk lighting",
]


def load_json_if_exists(path: Path) -> dict[str, Any] | None:
    if not path.is_file():
        return None
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:
        print(f"[WARN] Could not parse {path}: {exc}", file=sys.stderr)
        return None


def ollama_reachable(base_url: str, timeout: float = 5.0) -> bool:
    url = base_url.rstrip("/") + "/api/tags"
    req = urllib.request.Request(url, method="GET")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return 200 <= resp.status < 300
    except Exception:
        return False


def review_screenshot(
    img_path: Path,
    base_url: str,
    model: str,
    timeout: float = 120.0,
) -> dict[str, Any]:
    b64 = base64.b64encode(img_path.read_bytes()).decode("ascii")
    checklist_str = "\n".join(f"- {item}" for item in QA_CHECKLIST)
    prompt = (
        f"You are a game QA reviewer inspecting screenshot '{img_path.name}' from GattoGadot "
        "(a stylized 3D action game built in Godot 4.8 Forward+).\n"
        "Inspect the screenshot carefully for these defects:\n"
        f"{checklist_str}\n\n"
        "Respond strictly as JSON with keys:\n"
        '  "verdict": "PASS" | "WARN" | "FAIL",\n'
        '  "summary": "short 1-2 sentence summary",\n'
        '  "issues": ["list of specific visible defects, or empty array if none"]'
    )
    payload = {
        "model": model,
        "stream": False,
        "format": "json",
        "messages": [
            {
                "role": "user",
                "content": prompt,
                "images": [b64],
            }
        ],
    }
    url = base_url.rstrip("/") + "/api/chat"
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=data,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        raw = json.loads(resp.read().decode("utf-8"))
    content = raw.get("message", {}).get("content", "{}")
    try:
        parsed = json.loads(content)
    except Exception:
        parsed = {
            "verdict": "WARN",
            "summary": str(content)[:240],
            "issues": ["Model returned non-JSON content."],
        }
    return {
        "file": img_path.name,
        "verdict": str(parsed.get("verdict", "WARN")).upper(),
        "summary": str(parsed.get("summary", "")).strip(),
        "issues": [str(x) for x in parsed.get("issues", [])] if isinstance(parsed.get("issues"), list) else [],
    }


def write_markdown_report(
    out_dir: Path,
    tier1: dict[str, Any] | None,
    playtest: dict[str, Any] | None,
    tier2: dict[str, Any] | None,
    vision_status: str,
    vision_note: str,
    findings: list[dict[str, Any]],
    log_errors: list[str],
    ollama_url: str,
    model: str,
) -> Path:
    lines: list[str] = []
    now = dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    lines.append("# GattoGadot Automated Gameplay QA Report")
    lines.append("")
    lines.append(f"- **Generated:** {now}")
    lines.append(f"- **Report Directory:** `{out_dir}`")
    lines.append(f"- **Log `ERROR:` Lines Detected:** {len(log_errors)}")
    lines.append("")

    # Tier 1
    lines.append("## Tier 1 — Headless Gameplay, UI-Bounds & World Invariants")
    lines.append("")
    if tier1 is None:
        lines.append("_Tier 1 was not run or `tier1_results.json` was not found._")
    else:
        passed = int(tier1.get("passed", 0))
        failed = int(tier1.get("failed", 0))
        total = int(tier1.get("total", passed + failed))
        lines.append(f"**Summary:** {passed} passed, {failed} failed (total {total})")
        lines.append("")
        lines.append("| Category | Check | Status | Detail |")
        lines.append("| --- | --- | --- | --- |")
        for r in tier1.get("results", []):
            cat = str(r.get("category", "")).replace("|", "\\|")
            chk = str(r.get("name", "")).replace("|", "\\|")
            st = str(r.get("status", ""))
            det = str(r.get("detail", "")).replace("|", "\\|")
            lines.append(f"| {cat} | {chk} | **{st}** | {det} |")
    lines.append("")

    # Playtest Bot
    lines.append("## Autonomous Playtest Bot (`qa_playtest_bot.gd`)")
    lines.append("")
    if playtest is None:
        lines.append("_Playtest bot was not run or `playtest_results.json` was not found._")
    else:
        pt_passed = int(playtest.get("passed", 0))
        pt_failed = int(playtest.get("failed", 0))
        pt_total = int(playtest.get("total", pt_passed + pt_failed))
        lines.append(f"**Summary:** {pt_passed} passed, {pt_failed} failed (total {pt_total})")
        fail_shots = playtest.get("failure_screenshots", [])
        if fail_shots:
            lines.append(f"**Failure Screenshots:** {', '.join(f'`{s}`' for s in fail_shots)}")
        lines.append("")
        lines.append("| Scenario | Check | Status | Detail |")
        lines.append("| --- | --- | --- | --- |")
        for r in playtest.get("results", []):
            sc = str(r.get("scenario", "")).replace("|", "\\|")
            chk = str(r.get("name", "")).replace("|", "\\|")
            st = str(r.get("status", ""))
            det = str(r.get("detail", "")).replace("|", "\\|")
            lines.append(f"| {sc} | {chk} | **{st}** | {det} |")
    lines.append("")

    # Tier 2
    lines.append("## Tier 2 — Real-GPU Visual Capture & FPS Metrics")
    lines.append("")
    if tier2 is None:
        lines.append("_Tier 2 was skipped or `metrics.json` was not found._")
    else:
        lines.append(f"- **Status:** **{tier2.get('status', 'UNKNOWN')}**")
        lines.append(f"- **GPU / Driver:** {tier2.get('gpu_name', 'Unknown')} (`{tier2.get('display_driver', '')}`)")
        lines.append(f"- **Resolution:** {tier2.get('resolution', '1920x1080')}")
        lines.append(f"- **Average FPS:** {tier2.get('avg_fps', 0)} (target >= {tier2.get('fps_threshold', 55)})")
        lines.append(f"- **Avg / p95 Frame Time:** {tier2.get('avg_frame_ms', 0)} ms / {tier2.get('p95_frame_ms', 0)} ms")
        lines.append(f"- **Draw Calls:** {tier2.get('draw_calls', 0)}")
        lines.append(f"- **VRAM Used:** {tier2.get('vram_mb', 0)} MB")
        shots = tier2.get("screenshots", [])
        if shots:
            lines.append("")
            lines.append("| Screenshot | Saved | Description |")
            lines.append("| --- | --- | --- |")
            for s in shots:
                lines.append(
                    f"| `{s.get('file', '')}` | {'YES' if s.get('saved') else 'NO'} | {s.get('description', '')} |"
                )
    lines.append("")

    # Tier 3
    lines.append("## Tier 3 — Local AI Vision QA Review")
    lines.append("")
    lines.append(f"- **Endpoint:** `{ollama_url}` (model: `{model}`)")
    lines.append(f"- **Status:** **{vision_status}** — {vision_note}")
    lines.append("")
    if findings:
        lines.append("| Screenshot | Verdict | Summary | Issues |")
        lines.append("| --- | --- | --- | --- |")
        for item in findings:
            issues_str = "; ".join(item.get("issues", [])) or "None"
            summary_str = str(item.get("summary", "")).replace("|", "\\|").replace("\n", " ")
            issues_clean = issues_str.replace("|", "\\|").replace("\n", " ")
            lines.append(f"| `{item.get('file', '')}` | **{item.get('verdict', '')}** | {summary_str} | {issues_clean} |")
        lines.append("")

    if log_errors:
        lines.append("## Godot Log Errors")
        lines.append("")
        lines.append("```text")
        for line in log_errors[:60]:
            lines.append(line)
        if len(log_errors) > 60:
            lines.append(f"... ({len(log_errors) - 60} more lines truncated)")
        lines.append("```")
        lines.append("")

    report_path = out_dir / "qa_report.md"
    report_path.write_text("\n".join(lines), encoding="utf-8")
    return report_path


def collect_log_errors(out_dir: Path) -> list[str]:
    errs: list[str] = []
    for log_name in ("tier1.log", "playtest.log", "tier2.log"):
        log_path = out_dir / log_name
        if not log_path.is_file():
            continue
        for line in log_path.read_text(encoding="utf-8", errors="replace").splitlines():
            if "ERROR:" in line or "SCRIPT ERROR:" in line:
                errs.append(f"[{log_name}] {line}")
    return errs


def main() -> int:
    parser = argparse.ArgumentParser(description="GattoGadot Tier 3 Local AI Vision QA Reviewer")
    parser.add_argument("--out-dir", required=True, help="QA report directory containing screenshots/")
    parser.add_argument("--skip-ollama", action="store_true", help="Assemble qa_report.md without calling Ollama")
    args = parser.parse_args()

    out_dir = Path(args.out_dir).expanduser().resolve()
    out_dir.mkdir(parents=True, exist_ok=True)
    shot_dir = out_dir / "screenshots"

    ollama_url = os.environ.get("OLLAMA_URL", "http://ai:11434")
    model = os.environ.get("OLLAMA_MODEL", "gemma4:12b")

    tier1 = load_json_if_exists(out_dir / "tier1_results.json")
    playtest = load_json_if_exists(out_dir / "playtest_results.json")
    tier2 = load_json_if_exists(out_dir / "metrics.json")
    log_errors = collect_log_errors(out_dir)

    findings: list[dict[str, Any]] = []
    vision_status = "SKIPPED"
    vision_note = ""

    pngs = sorted(shot_dir.glob("*.png")) if shot_dir.is_dir() else []

    if args.skip_ollama:
        vision_note = "Skipped by runner flag (--skip-vision / --headless-only)."
    elif not pngs:
        vision_note = "No PNG screenshots found under screenshots/."
    elif not ollama_reachable(ollama_url):
        vision_note = f"Ollama unreachable at {ollama_url}; skipped gracefully so Tier 1 + Tier 2 remain offline-safe."
        print(f"[SKIP] {vision_note}")
    else:
        print(f"=== GattoGadot Tier 3 Vision Review ({len(pngs)} screenshots via {ollama_url} / {model}) ===")
        had_fail = False
        had_error = False
        for img_path in pngs:
            try:
                res = review_screenshot(img_path, ollama_url, model)
                findings.append(res)
                if res["verdict"] == "FAIL":
                    had_fail = True
                print(f"[{res['verdict']}] {img_path.name}: {res['summary']}")
            except urllib.error.URLError as exc:
                had_error = True
                findings.append({
                    "file": img_path.name,
                    "verdict": "SKIP",
                    "summary": f"Request failed: {exc}",
                    "issues": [],
                })
                print(f"[SKIP] {img_path.name}: {exc}")
            except Exception as exc:
                had_error = True
                findings.append({
                    "file": img_path.name,
                    "verdict": "WARN",
                    "summary": f"Unexpected error: {exc}",
                    "issues": [],
                })
                print(f"[WARN] {img_path.name}: {exc}")
        if had_fail:
            vision_status = "FAIL"
            vision_note = "One or more screenshots reported FAIL findings."
        elif had_error:
            vision_status = "WARN"
            vision_note = "Completed with one or more skipped/error responses."
        else:
            vision_status = "PASS"
            vision_note = f"Reviewed {len(findings)} screenshot(s) cleanly."

        (out_dir / "vision_findings.json").write_text(
            json.dumps(
                {
                    "tier": 3,
                    "status": vision_status,
                    "note": vision_note,
                    "ollama_url": ollama_url,
                    "model": model,
                    "findings": findings,
                },
                indent=2,
            ),
            encoding="utf-8",
        )

    report_path = write_markdown_report(
        out_dir=out_dir,
        tier1=tier1,
        playtest=playtest,
        tier2=tier2,
        vision_status=vision_status,
        vision_note=vision_note,
        findings=findings,
        log_errors=log_errors,
        ollama_url=ollama_url,
        model=model,
    )
    print(f"[OK] Wrote QA report: {report_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
