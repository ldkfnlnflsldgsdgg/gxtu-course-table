#!/usr/bin/env python3
"""Build a virtual test release for 机械工程 1 班 英语.

The generated release keeps all other combinations unchanged. For the two
selected entries, every day Monday-Sunday has one course in periods 1-4 for
weeks 1-19. The bundled asset is deliberately not changed: the real timetable
remains available through "内置课表".
"""
from __future__ import annotations

import argparse
import hashlib
import json
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[1]
TIMETABLE_ROOT = ROOT / "timetable"
ZONE = ZoneInfo("Asia/Shanghai")
COLLEGE = "mech"
MAJOR = "mechanical-engineering"
GRADE = "2026"
LANGUAGE = "en"
CLASS_ID = "1"
TARGET_TERMS = (1, 2)
COURSE_NAMES = {1: "虚拟课程A（测试）", 2: "虚拟课程B（测试）"}


def variant_path(revision: str, variant: dict) -> str:
    return (
        f"releases/{revision}/{variant['collegeId']}/{variant['majorId']}/"
        f"{variant['grade']}/{variant['language']}/{variant['classId']}/"
        f"{variant['term']}.json"
    )


def make_virtual_schedule(base: dict, term: int) -> dict:
    raw = dict(base)
    schedule = dict(raw.get("rawSchedule") or {})
    class_name = COURSE_NAMES[term]
    course_id = f"VIRTUAL-{term}"
    schedule["kbList"] = [
        {
            "kch_id": course_id,
            "kch": course_id,
            "kcmc": class_name,
            "jxbmc": course_id,
            "xm": "测试教师",
            "cdmc": "测试教室",
            "xqj": str(day),
            "jc": "1-4",
            "zcd": "1-19",
            "xf": "0",
            "kcxz": "测试",
            "kcbj": "",
            "kclb": "",
            "xqmc": "",
        }
        for day in range(1, 8)
    ]
    raw["rawSchedule"] = schedule
    # Keep the existing student/semester fields from the real entry.
    return raw


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--revision", required=True)
    parser.add_argument(
        "--published-at",
        default=datetime.now(ZONE).isoformat(timespec="seconds"),
    )
    args = parser.parse_args()
    revision = args.revision
    if not revision or "/" in revision or "\\" in revision:
        raise SystemExit("invalid revision")

    manifest_path = TIMETABLE_ROOT / "manifest.json"
    old_manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    catalog = old_manifest["catalog"]
    entries = []
    for old_entry in old_manifest["entries"]:
        variant = {
            "collegeId": old_entry["collegeId"],
            "majorId": old_entry["majorId"],
            "grade": old_entry["grade"],
            "language": old_entry["language"],
            "classId": old_entry["classId"],
            "term": old_entry["term"],
        }
        source = TIMETABLE_ROOT / old_entry["file"]
        data = json.loads(source.read_text(encoding="utf-8"))
        is_target = (
            variant["collegeId"] == COLLEGE
            and variant["majorId"] == MAJOR
            and variant["grade"] == GRADE
            and variant["language"] == LANGUAGE
            and variant["classId"] == CLASS_ID
            and variant["term"] in TARGET_TERMS
        )
        if is_target:
            data = make_virtual_schedule(data, variant["term"])
        rel = variant_path(revision, variant)
        target = TIMETABLE_ROOT / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(
            json.dumps(data, ensure_ascii=False, separators=(",", ":")),
            encoding="utf-8",
        )
        bytes_data = target.read_bytes()
        entries.append(
            {
                "collegeId": variant["collegeId"],
                "majorId": variant["majorId"],
                "grade": variant["grade"],
                "language": variant["language"],
                "classId": variant["classId"],
                "term": variant["term"],
                "file": rel,
                "sha256": hashlib.sha256(bytes_data).hexdigest(),
                "size": len(bytes_data),
            }
        )

    notes = (
        "虚拟测试课表：机械工程 1 班 英语，上/下学期，"
        "周一至周日每天第 1-4 节为同一门测试课程，第 1-19 周。"
        "其他组合仍为真实课表；内置课表仍为真实课表。"
    )
    new_manifest = {
        "schemaVersion": 2,
        "revision": revision,
        "publishedAt": args.published_at,
        "notes": notes,
        "catalog": catalog,
        "entries": entries,
    }
    manifest_path.write_text(
        json.dumps(new_manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"revision={revision} entries={len(entries)}")
    for entry in entries:
        if (
            entry["collegeId"] == COLLEGE
            and entry["majorId"] == MAJOR
            and entry["language"] == LANGUAGE
            and entry["classId"] == CLASS_ID
        ):
            print(f"virtual {entry['term']} {entry['file']}")


if __name__ == "__main__":
    main()
