# 课表在线更新：App 优先的静态发布方案

日期：2026-12-18

## 已确定

- 不让 App/小程序直接连接学校教务系统。
- 由维护者手动导出教务 XLS，DSH 生成版本化课表和 manifest。
- 我的电脑只作为发布工具，不作为 24 小时服务器。
- 发布内容放在 HTTPS 静态地址，App 启动/回到前台/手动操作时拉取。
- 当前仍保留 APK 内置的 8 套课表作为兜底。

## 版本化文件

```text
https://<域名>/timetable/manifest.json
https://<域名>/timetable/releases/<revision>.json
```

`manifest.json` 使用 `schemaVersion = 1`，包含 `revision`、`publishedAt`、相对 `file` 和 `sha256`。发布时先上传不可变的 release JSON，最后更新 manifest；客户端先校验 SHA-256，再原子替换本地缓存。

客户端本地保存：远程课表 JSON、revision、发布时间、上次检查时间和“自动更新已暂停”标记。下载/校验/解析失败时继续使用原课表；内置课表始终保留。

## 电脑端

- 课表生成：`D:\DSH\work\course-table-preload\build_course_table_variants.py`
- 发布文件生成：`D:\DSH\work\course-table-preload\publish_timetable.py`
- 输出目录：`D:\DSH\work\course-table-preload\publish\`
- 运行：`python publish_timetable.py`
- 每次发布生成新的 `revision` 和 `releases/<revision>.json`，并更新 `manifest.json`。

## App 配置

设置 → 课表在线更新，可填写 `manifest.json` 地址并检查更新。

也可以在构建时预置默认地址：

```powershell
flutter build apk --release --android-skip-build-dependency-validation --dart-define=TIMETABLE_MANIFEST_URL=https://<域名>/timetable/manifest.json
```

地址暂未配置时，App 只使用内置课表；配置后不会覆盖教务/网页导入来源，只有“学期/班级/外语”课表会应用在线更新。

## 域名和托管前置条件

1. 域名完成实名认证和 ICP 备案；确定主体（个人/学校/公司）。
2. 中国大陆对象存储或服务器，创建只读公开的发布目录。
3. 给域名配置 HTTPS 证书，证书和信任链有效。
4. 写入权限只给发布账号，密钥不放进 App、不提交仓库。
5. CDN 可作为加速层；manifest 短缓存，release 长缓存。
6. 小程序以后还要单独做小程序备案、类目/主体审核、请求域名白名单和隐私保护指引。

## 暂缓

- 域名、ICP、对象存储和上传命令尚未配置，当前先使用本地 `publish/` 目录。
- 远程课表的 Android 后台定时检查暂未添加；当前是启动、回到前台和手动检查。
- 小程序端尚未开发。
