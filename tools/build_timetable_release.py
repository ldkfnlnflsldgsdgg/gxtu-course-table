#!/usr/bin/env python3
"""Build the 2026-2027 广西工业学院 timetable catalog and releases.

Reads the per-major XLS exports in data/exports, writes:
  * assets/preloaded_schedules.json
  * timetable/manifest.json
  * timetable/releases/<revision>/<college>/<major>/<grade>/<language>/<class>/<term>.json
  * data/exports/manifest.json

The revision is the only mutable pointer. Every timetable file is immutable
and addressed by revision so an installed app can keep old versions.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import xml.etree.ElementTree as ET
from collections import OrderedDict
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[1]
EXPORT_ROOT = ROOT / "data" / "exports"
TIMETABLE_ROOT = ROOT / "timetable"
ASSET_PATH = ROOT / "assets" / "preloaded_schedules.json"
RELEASE_SCHEMA_VERSION = 2
GRADE = "2026"
ACADEMIC_YEAR = "2026-2027"
ZONE = ZoneInfo("Asia/Shanghai")

NS = {"ss": "urn:schemas-microsoft-com:office:spreadsheet"}

CATALOG = OrderedDict(
    [
        (
            "mech",
            {
                "name": "机电工程与自动化学院",
                "website": "https://www.gxtu.edu.cn/jdxy/",
                "majors": [
                    {
                        "id": "mechanical-engineering",
                        "name": "机械工程",
                        "exportNames": ["机械工程"],
                        "classes": [
                            {"id": "1", "name": "1班"},
                            {"id": "2", "name": "2班"},
                        ],
                    }
                ],
            },
        ),
        (
            "electronics",
            {
                "name": "电子信息与集成电路学院",
                "website": "https://www.gxtu.edu.cn/dzxx/",
                "majors": [
                    {
                        "id": "electronic-information-science",
                        "name": "电子信息科学与技术",
                        "exportNames": ["电子信息科学与技术"],
                        "classes": [{"id": "default", "name": "默认"}],
                    },
                    {
                        "id": "telecom-engineering-management",
                        "name": "电信工程及管理",
                        "exportNames": ["电信工程与管理"],
                        "classes": [{"id": "default", "name": "默认"}],
                    },
                ],
            },
        ),
        (
            "computing",
            {
                "name": "计算机学院",
                "website": "https://www.gxtu.edu.cn/jsjxy/",
                "majors": [
                    {
                        "id": "computer-science",
                        "name": "计算机科学与技术",
                        "exportNames": ["计算机科学与技术"],
                        "classes": [
                            {"id": "default", "name": "1班"},
                            {"id": "2", "name": "2班"},
                        ],
                    },
                    {
                        "id": "network-engineering",
                        "name": "网络工程",
                        "exportNames": ["网络工程"],
                        "classes": [
                            {"id": "default", "name": "1班"},
                            {"id": "2", "name": "2班"},
                        ],
                    },
                    {
                        "id": "digital-media-technology",
                        "name": "数字媒体技术",
                        "exportNames": ["数字媒体技术"],
                        "classes": [
                            {"id": "default", "name": "1班"},
                            {"id": "2", "name": "2班"},
                        ],
                    },
                ],
            },
        ),
        (
            "design",
            {
                "name": "设计与创意学院",
                "website": "https://www.gxtu.edu.cn/sjycyxy/",
                "majors": [
                    {
                        "id": "industrial-design",
                        "name": "工业设计",
                        "exportNames": ["工业设计"],
                        "classes": [
                            {"id": "default", "name": "1班"},
                            {"id": "2", "name": "2班"},
                        ],
                    }
                ],
            },
        ),
        (
            "business",
            {
                "name": "数智商务与供应链学院",
                "website": "https://www.gxtu.edu.cn/szswygyl/",
                "majors": [
                    {
                        "id": "big-data-management",
                        "name": "大数据管理与应用",
                        "exportNames": ["大数据管理与应用"],
                        "classes": [{"id": "default", "name": "默认"}],
                    },
                    {
                        "id": "logistics-management",
                        "name": "物流管理",
                        "exportNames": ["物流管理"],
                        "classes": [{"id": "default", "name": "默认"}],
                    },
                ],
            },
        ),
    ]
)

LANGUAGES = [
    {"id": "en", "name": "英语"},
    {"id": "jp", "name": "日语"},
]

# Original download names kept for the export manifest. The files themselves
# were copied to data/exports/<term>/<major-id>.xls.
SOURCE_FILES = {
    ("mechanical-engineering", 1): "下载 (1).xls",
    ("mechanical-engineering", 2): "下载 (2).xls",
    ("electronic-information-science", 1): "下载 (3).xls",
    ("electronic-information-science", 2): "下载 (4).xls",
    ("telecom-engineering-management", 1): "下载 (5).xls",
    ("telecom-engineering-management", 2): "下载 (6).xls",
    ("big-data-management", 1): "下载 (11).xls",
    ("big-data-management", 2): "下载 (10).xls",
    ("logistics-management", 1): "下载 (13).xls",
    ("logistics-management", 2): "下载 (12).xls",
    ("computer-science", 1): "下载 (14).xls",
    ("computer-science", 2): "下载 (15).xls",
    ("network-engineering", 1): "下载 (17).xls",
    ("network-engineering", 2): "下载 (16).xls",
    ("digital-media-technology", 1): "下载 (18).xls",
    ("digital-media-technology", 2): "下载 (19).xls",
    ("industrial-design", 1): "下载 (21).xls",
    ("industrial-design", 2): "下载 (20).xls",
}

# 官网 2026 招生计划只有机械工程 60 人（2 个行政班），其余专业 30 人。
# 教务导出中这些专业的课程大多只有一个课程序号，由两个班共用；
# 只有《军事理论》在计算机学院三个专业与工业设计之间分成两个教学班：
# 2610122（刘俊杰）/ 2610123（石寒冬）。沿用机械工程的分班依据，
# 同一课程有多个课程序号时“号小 = 1班”，因此这四个专业也提供 1/2 班选择。
# 1 班内部沿用旧版 classId "default"，这样已安装 V1.0、原本选“默认”的用户
# 可以继续在线更新，界面仍显示“1班”。
MULTI_CLASS_MAJORS = {
    "computer-science",
    "network-engineering",
    "digital-media-technology",
    "industrial-design",
}

# 部分专业导出缺少《军事理论》/《军事技能》，但同一教学班覆盖了这些专业。
# 按教务导出的已选人数（总计与 2026 级人数吻合）和主办专业补齐，避免漏课。
MILITARY_INHERITANCE = {
    "telecom-engineering-management": {
        "军事理论": "electronic-information-science",
        "军事技能": "electronic-information-science",
    },
    "logistics-management": {
        "军事理论": "big-data-management",
        "军事技能": "big-data-management",
    },
    "network-engineering": {
        "军事理论": "computer-science",
        "军事技能": "computer-science",
    },
    "digital-media-technology": {
        "军事理论": "computer-science",
        "军事技能": "computer-science",
    },
    "industrial-design": {"军事理论": "computer-science"},
}

# 2026-12-21: Mechanical Engineering's refreshed upper-term export already
# contains the authoritative 军事技能 rows (weeks 14-16). Do not synthesize the
# old 28-slot week-14/15 grid or trim other courses for that major. Other
# majors keep the previous rule until their own exports are rechecked.
EXPORT_MILITARY_SKILL_MAJORS = {"mechanical-engineering"}

# 2026-12-28 教师通知：机械工程 1/2 班第 17-18 周周四第 3-4 节补《高等数学A1》，
# 教室 YTZ217（银滩校区综合楼 2 楼 217 室）。导出文件中尚无此条，按通知手工补录；
# 若后续导出已包含同一条记录则自动跳过，避免重复。
MANUAL_RECORD_ADDITIONS = {
    ("mechanical-engineering", 1): [
        {
            "课程序号": "2610040",
            "课程代码": "951002001",
            "课程名称": "高等数学A1",
            "星期": "4",
            "节次": "2",
            "开始周": "17",
            "结束周": "18",
            "教室": "YTZ217",
            "教师": "狄勇婧",
            "学分": "5",
        },
        # 2026-12-31 教师通知：机械工程 1 班第 18 周周一第 1-2 节加《新生项目式研讨课》，
        # 教室 YTS306（银滩校区实验楼 3 楼 306 室）。该课程序号 2610075 只属于 1 班，
        # 2 班同一时段已有《工程图学》，不加。导出文件若已包含同一条记录会自动跳过。
        {
            "课程序号": "2610075",
            "课程代码": "011011001",
            "课程名称": "新生项目式研讨课",
            "星期": "1",
            "节次": "1",
            "开始周": "18",
            "结束周": "18",
            "教室": "YTS306",
            "教师": "黄根信",
            "学分": "1",
        },
    ],
}

PERIODS = [
    {"jcmc": "1", "qssj": "08:25", "jssj": "09:10", "rsdmc": "上午"},
    {"jcmc": "2", "qssj": "09:20", "jssj": "10:05", "rsdmc": "上午"},
    {"jcmc": "3", "qssj": "10:25", "jssj": "11:10", "rsdmc": "上午"},
    {"jcmc": "4", "qssj": "11:20", "jssj": "12:05", "rsdmc": "上午"},
    {"jcmc": "5", "qssj": "15:00", "jssj": "15:45", "rsdmc": "下午"},
    {"jcmc": "6", "qssj": "15:55", "jssj": "16:40", "rsdmc": "下午"},
    {"jcmc": "7", "qssj": "17:00", "jssj": "17:45", "rsdmc": "下午"},
    {"jcmc": "8", "qssj": "17:55", "jssj": "18:40", "rsdmc": "下午"},
    {"jcmc": "9", "qssj": "19:40", "jssj": "20:25", "rsdmc": "晚上"},
    {"jcmc": "10", "qssj": "20:35", "jssj": "21:20", "rsdmc": "晚上"},
]

UPPER_CLASS1_EN = [
    "2610015", "2610018", "2610027", "2610030", "2610040",
    "2610052", "2610070", "2610073", "2610075", "2610091",
    "2610094", "2610117", "2610118", "2610129", "2610130",
]
UPPER_CLASS2_EN = [
    "2610015", "2610019", "2610027", "2610031", "2610040",
    "2610052", "2610089", "2610074", "2610076", "2610091",
    "2610095", "2610117", "2610118", "2610131", "2610137",
]
LOWER_CLASS1_EN = [
    "2620001", "2620006", "2620016", "2620020", "2620029",
    "2620039", "2620044", "2620049", "2620097", "2620099",
    "2620101", "2620102",
]
LOWER_CLASS2_EN = [
    "2620001", "2620006", "2620016", "2620021", "2620030",
    "2620040", "2620045", "2620050", "2620073", "2620098",
    "2620100", "2620102",
]

TRIM_TO_TERM = {
    ("en", "en"): (set(), set()),
}


def load_records(path: Path) -> list[dict[str, str]]:
    root = ET.parse(path).getroot()
    ws = root.find("ss:Worksheet", NS)
    table = ws.find("ss:Table", NS)
    rows: list[list[str]] = []
    for row in table.findall("ss:Row", NS):
        values = []
        for cell in row.findall("ss:Cell", NS):
            data = cell.find("ss:Data", NS)
            values.append("".join(data.itertext()).strip() if data is not None else "")
        rows.append(values)
    header_index = next(i for i, row in enumerate(rows[:5]) if "专业" in row)
    header = rows[header_index]
    result = []
    for row in rows[header_index + 1 :]:
        padded = row + [""] * (len(header) - len(row))
        if not any(padded):
            continue
        result.append(dict(zip(header, padded)))
    return result


def selected_mechanical(records, term: int, class_id: str, language: str):
    base = {
        (1, "1"): UPPER_CLASS1_EN,
        (1, "2"): UPPER_CLASS2_EN,
        (2, "1"): LOWER_CLASS1_EN,
        (2, "2"): LOWER_CLASS2_EN,
    }[(term, class_id)]
    ids = list(base)
    if language == "jp":
        ids = [x for x in ids if x not in {"2610030", "2610031", "2620049", "2620050"}]
        ids.append("2610115" if term == 1 else "2620074")
    wanted = set(ids)
    return [r for r in records if r.get("课程序号") in wanted]


def japanese_records(mechanical_records):
    return [r for r in mechanical_records if "大学日语" in r.get("课程名称", "")]


def selected_other(records, language: str, jp_rows):
    if language == "en":
        return list(records)
    own_jp = [r for r in records if "大学日语" in r.get("课程名称", "")]
    jp = own_jp or jp_rows
    return [r for r in records if "大学英语" not in r.get("课程名称", "")] + list(jp)


def selected_general(records, term: int, major_id: str, class_id: str, language: str, jp_rows):
    selected = selected_other(records, language, jp_rows)
    if major_id in MULTI_CLASS_MAJORS and term == 1 and class_id in {"default", "1", "2"}:
        section_ids = sorted(
            {
                r["课程序号"]
                for r in records
                if r.get("课程名称") == "军事理论" and r.get("课程序号")
            }
        )
        if len(section_ids) > 1:
            keep = section_ids[-1] if class_id == "2" else section_ids[0]
            selected = [
                r
                for r in selected
                if r.get("课程名称") != "军事理论" or r.get("课程序号") == keep
            ]
    return selected


def augment_military_records(
    major_id: str,
    records,
    records_by_major: dict,
    term: int,
):
    if term != 1:
        return records
    additions = []
    for course_name, source_major in MILITARY_INHERITANCE.get(major_id, {}).items():
        if any(r.get("课程名称") == course_name for r in records):
            continue
        source = records_by_major.get(source_major, [])
        additions.extend(
            dict(r) for r in source if r.get("课程名称") == course_name
        )
    return list(records) + additions if additions else records


def apply_manual_additions(major_id: str, term: int, records):
    extras = MANUAL_RECORD_ADDITIONS.get((major_id, term), [])
    if not extras:
        return records

    def key(record):
        return tuple(
            record.get(field, "")
            for field in ("课程序号", "课程名称", "星期", "节次", "开始周", "结束周", "教室")
        )

    existing = {key(record) for record in records}
    # 只给当前课表已经选中的课程序号补录，避免把只属于某个班的课程序号
    # （例如机械 1 班的 2610075 研讨课）加到同专业另一个班。
    selected_sections = {record.get("课程序号", "") for record in records}
    result = list(records)
    for extra in extras:
        if extra.get("课程序号", "") not in selected_sections:
            continue
        if key(extra) not in existing:
            result.append(dict(extra))
            existing.add(key(extra))
    return result


def span_of(jc: str):
    parts = [int(p) for p in jc.split("-") if p]
    return parts[0], parts[-1] - parts[0] + 1


def weeks_of(zcd: str):
    parts = [int(p) for p in str(zcd).split("-") if p]
    return parts[0], parts[-1]


def week_text(start: int, end: int) -> str:
    return str(start) if start == end else f"{start}-{end}"


def exclude_training_weeks(start: int, end: int):
    if end < 14 or start > 15:
        return [(start, end)]
    result = []
    if start < 14:
        result.append((start, 13))
    if end > 15:
        result.append((16, end))
    return result


def make_raw(
    records,
    term: int,
    variant: dict,
    college_name: str,
    major_name: str,
    add_military_training: bool,
    scraped_at: str,
):
    kb = []
    for record in records:
        block = int(record["节次"])
        kb.append(
            {
                "kch_id": record["课程序号"],
                "kch": record["课程代码"],
                "kcmc": record["课程名称"],
                "jxbmc": record["课程序号"],
                "xm": record["教师"],
                "cdmc": record["教室"],
                "xqj": record["星期"],
                "jc": f"{2 * block - 1}-{2 * block}",
                "zcd": week_text(record["开始周"], record["结束周"]),
                "xf": record["学分"],
                "kcxz": "",
                "kcbj": "",
                "kclb": "",
                "xqmc": "",
            }
        )

    if add_military_training:
        military_skill = next(
            (item for item in kb if item["kcmc"] == "军事技能"),
            {
                "kch_id": "MILITARY_TRAINING",
                "kch": "MILITARY_TRAINING",
                "jxbmc": "MILITARY_TRAINING",
                "xm": "",
                "xf": "2",
            },
        )
        adjusted = []
        for item in kb:
            start_node, step = span_of(item["jc"])
            if start_node + step - 1 <= 8:
                start, end = weeks_of(item["zcd"])
                for a, b in exclude_training_weeks(start, end):
                    copy = dict(item)
                    copy["zcd"] = week_text(a, b)
                    adjusted.append(copy)
            else:
                adjusted.append(item)
        for day in range(1, 8):
            for jc in ("1-2", "3-4", "5-6", "7-8"):
                adjusted.append(
                    {
                        "kch_id": military_skill["kch_id"],
                        "kch": military_skill["kch"],
                        "kcmc": "军事技能",
                        "jxbmc": military_skill["jxbmc"],
                        "xm": military_skill["xm"],
                        "cdmc": "",
                        "xqj": str(day),
                        "jc": jc,
                        "zcd": "14-15",
                        "xf": military_skill["xf"],
                        "kcxz": "",
                        "kcbj": "",
                        "kclb": "",
                        "xqmc": "",
                    }
                )
        kb = adjusted

    semester = (
        f"{ACADEMIC_YEAR}学年第1学期(2026-09-07至2027-01-17)"
        if term == 1
        else f"{ACADEMIC_YEAR}学年第2学期(2027-02-22至2027-07-04)"
    )
    return {
        "rawSchedule": {
            "kbList": kb,
            "xsxx": {
                "XM": "小霖",
                "XH": "20260001",
                "BJMC": f"{major_name}{GRADE}级",
                "ZYMC": major_name,
            },
        },
        "rawPeriods": PERIODS,
        "semesterText": semester,
        "portalInfo": {
            "name": "小霖",
            "className": f"{major_name}{GRADE}级",
            "id": "20260001",
            "college": college_name,
        },
        "scrapedAt": scraped_at,
        "variant": variant,
    }


def build_catalog():
    colleges = []
    for college_id, college in CATALOG.items():
        majors = []
        for major in college["majors"]:
            majors.append(
                {
                    "id": major["id"],
                    "name": major["name"],
                    "exportNames": major["exportNames"],
                    "languages": LANGUAGES,
                    "classes": major["classes"],
                    "grades": [GRADE],
                    "terms": [1, 2],
                }
            )
        colleges.append(
            {
                "id": college_id,
                "name": college["name"],
                "website": college["website"],
                "majors": majors,
            }
        )
    return {
        "schemaVersion": 2,
        "school": {
            "id": "gxtu",
            "name": "广西工业学院",
            "website": "https://www.gxtu.edu.cn/",
            "collegeDirectory": "https://www.gxtu.edu.cn/jxjg/list.htm",
            "programsPage": "https://www.gxtu.edu.cn/2026/0816/c70a101/page.htm",
        },
        "grades": [GRADE],
        "terms": [
            {"id": 1, "name": "上学期"},
            {"id": 2, "name": "下学期"},
        ],
        "colleges": colleges,
    }


def variant_path(variant: dict) -> str:
    return (
        f"releases/{variant['_revision']}/{variant['collegeId']}/"
        f"{variant['majorId']}/{variant['grade']}/{variant['language']}/"
        f"{variant['classId']}/{variant['term']}.json"
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--revision", default="2026-12-18-r2")
    parser.add_argument(
        "--published-at",
        default=datetime.now(ZONE).isoformat(timespec="seconds"),
    )
    parser.add_argument(
        "--notes",
        default="2026-12-31 机械工程1班第18周周一1-2节补《新生项目式研讨课》（YTS306）；17-18周周四3-4节《高等数学A1》（YTZ217）保持不变；其他专业未变。",
    )
    args = parser.parse_args()
    if not args.revision or "/" in args.revision or "\\" in args.revision:
        raise SystemExit("invalid revision")

    scraped_at = datetime.now(ZONE).isoformat(timespec="seconds")
    catalog = build_catalog()

    exports_by_major_term = {}
    mechanical = {}
    all_major_ids = [
        major["id"]
        for college in CATALOG.values()
        for major in college["majors"]
    ]
    for term in (1, 2):
        for college in CATALOG.values():
            for major in college["majors"]:
                path = EXPORT_ROOT / f"{ACADEMIC_YEAR}-{term}" / f"{major['id']}.xls"
                records = load_records(path)
                exports_by_major_term[(major["id"], term)] = records
                if major["id"] == "mechanical-engineering":
                    mechanical[term] = records
        if term == 1:
            records_by_major = {
                major_id: exports_by_major_term[(major_id, term)]
                for major_id in all_major_ids
            }
            for major_id in all_major_ids:
                exports_by_major_term[(major_id, term)] = augment_military_records(
                    major_id,
                    records_by_major[major_id],
                    records_by_major,
                    term,
                )
            mechanical[term] = exports_by_major_term[
                ("mechanical-engineering", term)
            ]

    schedules = []
    for college_id, college in CATALOG.items():
        for major in college["majors"]:
            for term in (1, 2):
                records = exports_by_major_term[(major["id"], term)]
                jp_rows = japanese_records(mechanical[term])
                classes = major["classes"]
                for class_opt in classes:
                    for language in ("en", "jp"):
                        if major["id"] == "mechanical-engineering":
                            selected = selected_mechanical(
                                records, term, class_opt["id"], language
                            )
                        else:
                            selected = selected_general(
                                records,
                                term,
                                major["id"],
                                class_opt["id"],
                                language,
                                jp_rows,
                            )
                        selected = apply_manual_additions(
                            major["id"], term, selected
                        )
                        variant = {
                            "collegeId": college_id,
                            "majorId": major["id"],
                            "grade": GRADE,
                            "language": language,
                            "classId": class_opt["id"],
                            "term": term,
                        }
                        schedules.append(
                            make_raw(
                                selected,
                                term,
                                variant,
                                college["name"],
                                major["name"],
                                add_military_training=(
                                    term == 1
                                    and major["id"] not in EXPORT_MILITARY_SKILL_MAJORS
                                ),
                                scraped_at=scraped_at,
                            )
                        )

    # Deterministic order: catalog order, major, class, term, language.
    order = []
    for college in catalog["colleges"]:
        for major in college["majors"]:
            for class_opt in major["classes"]:
                for term in (1, 2):
                    for lang in ("en", "jp"):
                        order.append(
                            (
                                college["id"],
                                major["id"],
                                class_opt["id"],
                                term,
                                lang,
                            )
                        )
    schedules.sort(
        key=lambda s: order.index(
            (
                s["variant"]["collegeId"],
                s["variant"]["majorId"],
                s["variant"]["classId"],
                s["variant"]["term"],
                s["variant"]["language"],
            )
        )
    )

    asset = {
        "schemaVersion": 2,
        "generatedAt": scraped_at,
        "catalog": catalog,
        "schedules": schedules,
    }
    ASSET_PATH.write_text(
        json.dumps(asset, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )

    entries = []
    release_root = TIMETABLE_ROOT / "releases" / args.revision
    for schedule in schedules:
        variant = dict(schedule["variant"])
        variant["_revision"] = args.revision
        rel = variant_path(variant)
        del variant["_revision"]
        payload = dict(schedule)
        payload.pop("variant", None)
        data = json.dumps(
            dict(payload, variant=schedule["variant"]),
            ensure_ascii=False,
            separators=(",", ":"),
        ).encode("utf-8")
        target = TIMETABLE_ROOT / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        digest = hashlib.sha256(data).hexdigest()
        path = rel.split("/", 2)[2]
        entries.append(
            {
                "collegeId": variant["collegeId"],
                "majorId": variant["majorId"],
                "grade": variant["grade"],
                "language": variant["language"],
                "classId": variant["classId"],
                "term": variant["term"],
                "file": rel,
                "sha256": digest,
                "size": len(data),
            }
        )

    manifest = {
        "schemaVersion": RELEASE_SCHEMA_VERSION,
        "revision": args.revision,
        "publishedAt": args.published_at,
        "notes": args.notes,
        "catalog": catalog,
        "entries": entries,
    }
    TIMETABLE_ROOT.mkdir(parents=True, exist_ok=True)
    (TIMETABLE_ROOT / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    # Data export manifest (documentation + audit trail).
    export_manifest = {
        "schemaVersion": 2,
        "school": "广西工业学院",
        "grade": GRADE,
        "collegeSource": "https://www.gxtu.edu.cn/jxjg/list.htm",
        "note": "重新逐学院逐专业导出的2026级课表。下学期按当前导出使用；2027级暂未提供。",
        "files": [],
        "notes": [
            "2026-12-31 手工补录：机械工程1班（英语/日语）第18周周一第1-2节增加《新生项目式研讨课》（课程序号2610075，教师黄根信，教室YTS306），依据教师通知。",
            "2026-12-28 手工补录：机械工程1班/2班（英语/日语）第17-18周周四第3-4节增加《高等数学A1》（课程序号2610040，教师狄勇婧，教室YTZ217），依据教师通知。",
            "2026-12-28 机械工程导出更新：上学期采用下载 (1).xls（排课与 12-21 版一致），下学期采用下载 (2).xls。",
            "2026-12-28 下学期更新内容：《大学物理Ⅰ》改为《大学物理A1》（3学分）；《大学物理实验I》更名为《大学物理实验Ⅰ》；《工程力学》（2620098）由周一1-2节调整为周二3-4节；《计算机绘图训练》《工程图学综合技能实训》调整周次和教室，2班《工程图学综合技能实训》（2620100）由1-18周无教室占位改为18-19周、教室YTS406。",
            "2026-12-21 机械工程导出更新：上学期采用下载 (1).xls、下学期采用下载 (2).xls；旧版 下载 (8).xls / 下载 (7).xls 已备份。",
            "2026-12-21 更新内容：上学期《新生项目式研讨课》（2610075/2610076）第17–19周安排调整并补充教室 YTS306；下学期仅《体育2》周次调整，体育2不计入机械工程课表；其余课程未变。",
            "其他专业导出中未出现大学日语课程，日语方向使用机械工程导出中的校级大学日语课程（2610115 / 2620074）。",
            "部分专业导出缺少《军事理论》/《军事技能》；按教学班覆盖专业和已选人数补齐，同一教学班使用原课程序号。",
            "《军事理论》两个教学班 2610122（刘俊杰）/ 2610123（石寒冬）覆盖计算机科学与技术、网络工程、数字媒体技术、工业设计；按课程序号小=1班拆分。",
            "机械工程 2026 级上学期以新导出《军事技能》记录为准：周一第1-2节、周日第9-10节，第14-16周；不再套用旧版第14-15周28时段规则。其他专业仍沿用旧规则。",
        ],
    }
    for (major_id, term), source in SOURCE_FILES.items():
        chosen = source
        records = exports_by_major_term[(major_id, term)]
        export_manifest["files"].append(
            {
                "file": f"{ACADEMIC_YEAR}-{term}/{major_id}.xls",
                "sourceFile": chosen,
                "term": "upper" if term == 1 else "lower",
                "major": major_id,
                "dataRows": len(records),
            }
        )
    (EXPORT_ROOT / "manifest.json").write_text(
        json.dumps(export_manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    print(f"schedules: {len(schedules)}")
    print(f"entries: {len(entries)}")
    print(f"manifest: {TIMETABLE_ROOT / 'manifest.json'}")
    print(f"preloaded: {ASSET_PATH} ({ASSET_PATH.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
