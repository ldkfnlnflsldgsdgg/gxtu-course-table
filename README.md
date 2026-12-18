<div align="center">

<img src="assets/icon.png" width="88" alt="课程表图标" />

# 广西工业学院课程表

**Material 3 课程表 · 广西工业学院 2026 级定制版**

基于 [chengxixian/course-table](https://github.com/chengxixian/course-table)（GPL-3.0）定制，非学校官方应用。

</div>

---

## 当前状态

- 应用版本：**3.5.0**（versionCode 61），包名 `com.hsu.hsu_schedule`。
- 内置课表：机械工程 2026 级，1/2 班 × 英语/日语 × 上/下学期的 8 套课表。
- 在线发布文件：`timetable/manifest.json` + `timetable/releases/`（当前仍为 8 套课表一起下发的旧结构，尚未按学院/专业拆分）。
- 新专业数据：已收集 2026 级 9 个专业的上/下学期原始导出，但部分文件疑似不完整或缺失，**暂不作为正式课表对外发布**。
- App 源码里的 GitHub 仓库地址仍指向上游 `chengxixian/course-table`；把更新地址切到本仓库、重新打包 APK 属于下一步工作。

学校官网核对的学院/专业对照见 [docs/学院与专业对照.md](docs/学院与专业对照.md)。

## 学院与专业（2026 级）

| 学院 | 专业 |
|---|---|
| 机电工程与自动化学院 | 机械工程 |
| 电子信息与集成电路学院 | 电子信息科学与技术、电信工程及管理 |
| 计算机学院 | 计算机科学与技术、网络工程、数字媒体技术 |
| 设计与创意学院 | 工业设计 |
| 数智商务与供应链学院 | 大数据管理与应用、物流管理 |

学院名称以学校官网 [教学机构页面](https://www.gxtu.edu.cn/jxjg/list.htm) 为准（旧资料中的海洋工程学院、电子信息学院、计算机工程学院、经济与管理学院等名称已不采用）。

## 数据与发布

- 原始教务导出（XLS）：`data/exports/2026-2027-1/`、`data/exports/2026-2027-2/`，文件状态见 `data/exports/manifest.json`。
- 学院/专业配置草稿：`data/colleges.json`（只确认了官网名称，年级、语种、班级仍待教务确认）。
- 发布文件：`timetable/manifest.json` 与 `timetable/releases/<revision>.json`。
- 交接文档：`docs/课表程序交接文档-*.md`。

当前发布地址（仓库公开后可用）：

```text
https://raw.githubusercontent.com/ldkfnlnflsldgsdgg/gxtu-course-table/main/timetable/manifest.json
https://cdn.jsdelivr.net/gh/ldkfnlnflsldgsdgg/gxtu-course-table@main/timetable/manifest.json
```

发布脚本仍保存在交接文档记录的 `D:\DSH\work\course-table-preload\`，后续会一并移入本仓库。

## 构建

```bash
flutter pub get
flutter build apk --release --android-skip-build-dependency-validation \
  --dart-define=TIMETABLE_MANIFEST_URL=https://raw.githubusercontent.com/ldkfnlnflsldgsdgg/gxtu-course-table/main/timetable/manifest.json
```

## 目录

```text
android/                 Android 工程（含 Classy 解析器层）
assets/                  图标、字体、内置学校列表与内置课表
data/
  colleges.json          学院/专业配置草稿
  exports/               原始教务导出与清单
docs/                    交接文档、隐私政策、架构说明等
lib/                     Flutter/Dart 源码
timetable/               在线课表 manifest 与版本化 release
tools/                   开发辅助工具
tests/                   Flutter 测试
```

## 许可与署名

本仓库及其修改部分按 **GNU General Public License v3.0** 发布，Copyright (C) 2026 chengxixian 及贡献者。原始项目、Classy 解析器、FlClash 动效和其他第三方组件的署名见 [NOTICE](NOTICE)、[LICENSE](LICENSE) 与 [docs/THIRD_PARTY_NOTICES.md](docs/THIRD_PARTY_NOTICES.md)。

原始项目：[https://github.com/chengxixian/course-table](https://github.com/chengxixian/course-table)

本仓库定制修改记录见 [MODIFICATIONS.md](MODIFICATIONS.md)。
