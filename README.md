<div align="center">

<img src="assets/icon.png" width="88" alt="课程表图标" />

# 广西工业学院课程表

**Material 3 课程表 · 广西工业学院 2026 级定制版**

基于 [chengxixian/course-table](https://github.com/chengxixian/course-table)（GPL-3.0）定制，非学校官方应用。

</div>

---

## 当前状态

- 应用版本：**正式版 V1.0.2**（版本号 1.0.2，versionCode 66），包名 `com.hsu.hsu_schedule`。
- 首次进入按 **学院 → 专业 → 年级 → 语种 → 班级** 选择（只有一个班的专业不显示班级）；进入课表页后左上角只切换上学期 / 下学期。
- 内置 2026 级 **5 个学院、9 个专业、英语/日语共 56 套课表**；机械工程按行政班分 1/2 班；计算机科学与技术、网络工程、数字媒体技术、工业设计按《军事理论》两个教学班分 1/2 班；其余专业一个班。
- 在线更新采用 `manifest.json`（schemaVersion 2）+ 按组合的版本文件；客户端只下载当前选择。
- 支持保留多个已下载版本、切换版本、删除旧版本、回退到内置课表；下载或校验失败时保留当前课表。
- 课表更新地址固定在本仓库，新增课表版本不需要重新安装 APK；App 自身的版本更新仍通过 GitHub Releases。

最新下载：[Releases](https://github.com/ldkfnlnflsldgsdgg/gxtu-course-table/releases/latest)

## 学院与专业（2026 级）

| 学院 | 专业 |
|---|---|
| 机电工程与自动化学院 | 机械工程（1/2 班） |
| 电子信息与集成电路学院 | 电子信息科学与技术、电信工程及管理 |
| 计算机学院 | 计算机科学与技术、网络工程、数字媒体技术 |
| 设计与创意学院 | 工业设计 |
| 数智商务与供应链学院 | 大数据管理与应用、物流管理 |

学院名称以学校官网 [教学机构页面](https://www.gxtu.edu.cn/jxjg/list.htm) 为准。2027 级数据暂未提供。

《军事理论》教学班 `2610122`（刘俊杰）对应 1 班，`2610123`（石寒冬）对应 2 班，覆盖计算机科学与技术、网络工程、数字媒体技术、工业设计四个专业；这些专业的其他课程两班共用。2026 级上学期机械工程以新导出《军事技能》记录为准（周一第 1-2 节、周日第 9-10 节，第 14–16 周）；其他专业当前仍按第 14–15 周周一至周日第 1–8 节 28 个《军事技能》时段处理。

## 固定发布地址

```text
https://raw.githubusercontent.com/ldkfnlnflsldgsdgg/gxtu-course-table/main/timetable/manifest.json
https://api.github.com/repos/ldkfnlnflsldgsdgg/gxtu-course-table/contents/timetable/manifest.json?ref=main
https://cdn.jsdelivr.net/gh/ldkfnlnflsldgsdgg/gxtu-course-table@main/timetable/manifest.json
```

App 已内置上述地址。以后更新课表时，只需运行生成脚本并推送 `timetable/`：

```bash
python tools/build_timetable_release.py --revision 2026-12-18-r5
git add timetable assets/preloaded_schedules.json
git commit -m "Update timetable"
git push
```

## 数据

- 原始教务导出：`data/exports/2026-2027-1/`、`data/exports/2026-2027-2/`，按专业命名，状态见 `data/exports/manifest.json`。
- 学院/专业配置：随 `assets/preloaded_schedules.json` 与 `timetable/manifest.json` 发布。
- 生成脚本：`tools/build_timetable_release.py`。
- 下学期课表按当前教务导出使用；后续拿到完整数据后重新生成即可。
- 其他专业的日语方向使用机械工程导出中的校级大学日语课程（2610115 / 2620074）。

## 构建

```bash
flutter pub get
flutter build apk --release --android-skip-build-dependency-validation
```

## 目录

```text
android/                 Android 工程（含 Classy 解析器层）
assets/                  图标、字体、内置学校列表与内置课表
data/exports/            原始教务导出与清单
docs/                    交接文档、隐私政策、架构说明等
lib/                     Flutter/Dart 源码
timetable/               在线课表 manifest 与版本化 release
tools/                   生成与开发辅助工具
test/                    Flutter 测试
```

## 许可与署名

本仓库及其修改部分按 **GNU General Public License v3.0** 发布，Copyright (C) 2026 chengxixian 及贡献者。原始项目、Classy 解析器、FlClash 动效和其他第三方组件的署名见 [NOTICE](NOTICE)、[LICENSE](LICENSE) 与 [docs/THIRD_PARTY_NOTICES.md](docs/THIRD_PARTY_NOTICES.md)。

原始项目：[https://github.com/chengxixian/course-table](https://github.com/chengxixian/course-table)

本仓库定制修改记录见 [MODIFICATIONS.md](MODIFICATIONS.md)。
