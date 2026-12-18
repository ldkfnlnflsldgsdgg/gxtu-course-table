import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import '../app_controller.dart';
import '../app_meta.dart';
import '../calendar_export.dart';
import '../google_calendar_import.dart';
import '../models.dart';
import 'components.dart';
import '../pixel_icons.dart';
import '../ui_theme.dart';
import 'about_screen.dart';
import 'import_web_screen.dart';
import 'import_file_screen.dart';
import '../imported_source.dart';
import '../school_registry.dart';
import '../flow_upload_service.dart';
import '../timetable_catalog.dart';
import 'timetable_selection_screen.dart';

class SettingsScreen extends StatelessWidget {
  final AppController controller;
  final VoidCallback onLogin;
  const SettingsScreen({
    super.key,
    required this.controller,
    required this.onLogin,
  });

  @override
  Widget build(BuildContext context) {
    final schedule = controller.schedule;
    final scheme = Theme.of(context).colorScheme;
    final settings = controller.settings;
    final imported = controller.usingImportedSource
        ? controller.currentImportedSource
        : null;
    final isFileImport =
        (Uri.tryParse(imported?.url ?? '')?.host ?? '') == 'local.import';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 30),
      children: [
        PageHeader(
          kicker: '偏好与数据',
          title: '设置',
          subtitle: '管理课表选择、在线更新、桌面小组件与日历。',
          actions: [
            FilledButton.icon(
              onPressed: controller.syncing ? null : () => _sync(context),
              icon: controller.syncing
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(PixelIcons.sync, size: 17),
              label: Text(controller.syncing ? '同步中' : '立即同步'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SectionCard(
          kicker: 'MY TIMETABLE',
          title: '我的课表',
          subtitle: '首次进入时按学院 → 专业 → 年级 → 语种选择；课表页左上角只切换上/下学期。',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                controller.currentSelectionLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                controller.catalog.terms.isEmpty
                    ? '暂无配置'
                    : '数据来自学校官网核对的学院/专业配置；组合不存在时会明确提示。',
                style: TextStyle(
                  fontSize: 9.5,
                  height: 1.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => TimetableSelectionScreen(
                        controller: controller,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.tune, size: 17),
                  label: const Text('修改学院 / 专业 / 年级 / 语种 / 班级'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          kicker: 'DATA',
          title: '课程数据',
          subtitle: '清空本机保存的课表、课表选择和小组件显示。',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                controller.usingPresetSemesters
                    ? (controller.usingRemoteTimetable
                          ? '当前来源：在线更新的 2026-2027 学年课表'
                          : '当前来源：内置 2026-2027 学年上、下两学期课表')
                    : controller.usingImportedSource
                    ? (isFileImport ? '当前来源：本地文件导入' : '当前来源：网页导入（未适配高校）')
                    : '当前来源：本机已有课表',
                style: TextStyle(fontSize: 9, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              if (controller.usingImportedSource) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () async {
                      await controller.useNativeSource();
                    },
                    icon: const Icon(Icons.restore, size: 17),
                    label: const Text('恢复课表选择'),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _clearAllCourses(context),
                  icon: const Icon(Icons.delete_outline, size: 17),
                  label: const Text('一键清除所有课程信息'),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _resetMoves(context),
                  icon: const Icon(Icons.restore, size: 17),
                  label: const Text('重置课程位置调整'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          kicker: 'TIMETABLE UPDATE',
          title: '课表在线更新',
          subtitle: '从静态更新地址读取版本化课表；下载失败或校验失败时继续使用当前课表。',
          child: _TimetableUpdateCard(controller: controller),
        ),
        const SizedBox(height: 12),
        SectionCard(
          kicker: 'AUTOMATION',
          title: '自动检查更新',
          subtitle: '课表在打开或回到应用时自动检查更新；有新版本时只下载当前选择的组合。',
          child: Column(
            children: [
              SettingRow(
                title: '每日自动更新',
                subtitle: '应用在后台或托盘运行时生效',
                trailing: Switch(
                  value: settings.autoSync,
                  onChanged: (v) =>
                      controller.updateSettings(settings.copyWith(autoSync: v)),
                ),
              ),
              Divider(height: 1, color: scheme.outlineVariant),
              SettingRow(
                title: '更新时间',
                subtitle: '建议在上午第一节课前完成',
                trailing: TextButton(
                  onPressed: () => _pickTime(context, settings),
                  child: Text(
                    settings.refreshTime,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          kicker: 'WIDGET',
          title: '桌面小组件',
          subtitle: Platform.isAndroid
              ? 'Material 3 桌面小组件：4×3 下一节与今日、4×4 周课表、4×2 两日、2×2 今日、2×1 下一节。'
              : '将主窗口切换为悬浮小组件，始终置顶在桌面。',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Platform.isAndroid
                          ? '可在桌面长按添加，也可以直接点击按钮；不同尺寸显示的内容不同，添加后会跟随课表自动刷新。'
                          : '悬浮模式会隐藏导航与侧栏，只保留下一节课与今日课程。',
                      style: TextStyle(
                        fontSize: 10,
                        height: 1.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      if (Platform.isAndroid) {
                        await controller.requestPinWidget();
                      } else {
                        await _enterCompact(context);
                      }
                    },
                    icon: Icon(
                      Platform.isAndroid
                          ? PixelIcons.widgets_outlined
                          : PixelIcons.picture_in_picture_alt_outlined,
                      size: 17,
                    ),
                    label: Text(Platform.isAndroid ? '添加 4×3 小组件' : '悬浮模式'),
                  ),
                ],
              ),
              if (Platform.isAndroid) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _WidgetPinButton(
                        label: '4×4 周课表',
                        onPressed: () => controller.requestPinWeekWidget(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _WidgetPinButton(
                        label: '4×2 两日',
                        onPressed: () => controller.requestPinTwoDayWidget(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _WidgetPinButton(
                        label: '2×2 今日',
                        onPressed: () => controller.requestPinTodayWidget(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _WidgetPinButton(
                        label: '2×1 下一节',
                        onPressed: () => controller.requestPinNextWidget(),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          kicker: 'CALENDAR',
          title: '系统日历',
          subtitle: Platform.isAndroid
              ? '一次写入本学期全部课程到系统日历；支持 Google、华为、小米、Outlook、本地日历等可写日历。首次使用会请求日历权限。'
              : '一次性生成本学期全部课程事件（.ics），再导入 Google 日历。不会一节课一节课添加。',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: controller.schedule == null
                      ? null
                      : () => _importAll(context),
                  icon: Icon(PixelIcons.event_available_outlined, size: 18),
                  label: Text(
                    Platform.isAndroid ? '选择系统日历并导入全部课程' : '导出全部课程到系统日历',
                  ),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => CalendarExport.openGoogleImport(),
                  icon: Icon(PixelIcons.open_in_new, size: 15),
                  label: const Text('打开日历导入页'),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await controller.addNextToGoogle();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(ok ? '已打开下一节课的 Google 日历事件' : '接下来没有课程'),
                      ),
                    );
                  },
                  icon: Icon(PixelIcons.add, size: 16),
                  label: const Text('只添加下一节'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '提示：Android 会直接写入你选择的系统日历（需要日历权限）。每节按 45 分钟计算，连续两节为 90 分钟。重复导入会自动跳过已存在的事件。',
                style: TextStyle(
                  fontSize: 9,
                  height: 1.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          kicker: 'APPEARANCE',
          title: '外观',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '主题',
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 1,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  for (final entry in [
                    ('light', '浅色'),
                    ('dark', '深色'),
                    ('system', '跟随系统'),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: settings.theme == entry.$1,
                      onSelected: (_) => controller.updateSettings(
                        settings.copyWith(theme: entry.$1),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '配色风格',
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 1,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final entry in HsuTheme.palettes.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: settings.palette == entry.key,
                      onSelected: (_) => controller.updateSettings(
                        settings.copyWith(palette: entry.key),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '字体',
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 1,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('仿宋 + Times'),
                    selected: settings.fontStyle != 'pixel',
                    onSelected: (_) => controller.updateSettings(
                      settings.copyWith(fontStyle: 'fangsoong'),
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('像素字体'),
                    selected: settings.fontStyle == 'pixel',
                    onSelected: (_) => controller.updateSettings(
                      settings.copyWith(fontStyle: 'pixel'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '图标',
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 1,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Material 图标'),
                    selected: settings.iconStyle != 'pixel',
                    onSelected: (_) => controller.updateSettings(
                      settings.copyWith(iconStyle: 'material'),
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('像素图标'),
                    selected: settings.iconStyle == 'pixel',
                    onSelected: (_) => controller.updateSettings(
                      settings.copyWith(iconStyle: 'pixel'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '单个课时长度',
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 1,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('45 分钟 / 节'),
                    selected: settings.durationMode == '45',
                    onSelected: (_) => controller.updateSettings(
                      settings.copyWith(durationMode: '45'),
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('按实际课间'),
                    selected: settings.durationMode == 'actual',
                    onSelected: (_) => controller.updateSettings(
                      settings.copyWith(durationMode: 'actual'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '默认按每节 45 分钟生成日历；连续两节为 90 分钟，不含 10 分钟课间。',
                style: TextStyle(fontSize: 9, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          kicker: 'ABOUT',
          title: '关于',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AboutRow(label: '版本', value: '${AppMeta.displayVersion} · ${AppMeta.version}'),
              _AboutRow(label: '数据', value: '信息门户 / 教务管理系统'),
              const SizedBox(height: 9),
              Text(
                '非官方工具，仅用于个人课表查看与日历整理。登录信息只保存在本机。',
                style: TextStyle(
                  fontSize: 9,
                  height: 1.55,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () => controller.clearCredentials(),
                    icon: Icon(PixelIcons.logout, size: 15),
                    label: const Text('清除登录信息'),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AboutScreen()),
                    ),
                    icon: Icon(PixelIcons.info_outline, size: 15),
                    label: const Text('关于课程表'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _importWeb(
    BuildContext context, {
    String? initialUrl,
    String? schoolName,
    String schoolType = '',
    bool allowFlowUpload = false,
  }) async {
    if (!Platform.isAndroid) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('网页导入目前仅支持 Android')));
      return;
    }
    final source = await Navigator.of(context).push<ImportedSource>(
      MaterialPageRoute(
        builder: (_) => ImportWebScreen(
          initialUrl: initialUrl,
          strongAi: false,
          schoolType: schoolType,
        ),
      ),
    );
    if (source == null || !context.mounted) return;
    try {
      await controller.applyImportedSource(source);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
          content: Text('网页课表已导入'),
        ),
      );
      if (allowFlowUpload) {
        await _askUploadFlow(
          context,
          source,
          schoolName: schoolName ?? '未命名高校',
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导入失败：$e')));
    }
  }

  Future<void> _uploadExistingFlow(BuildContext context) async {
    final source = controller.currentImportedSource;
    if (source == null || source.url.startsWith('https://local.import/')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('还没有网页导入记录，请先用「未适配高校导入」导入一次课表')),
      );
      return;
    }
    await _askUploadFlow(context, source, schoolName: '未命名高校');
  }

  Future<void> _askUploadFlow(
    BuildContext context,
    ImportedSource source, {
    required String schoolName,
  }) async {
    final host = Uri.tryParse(source.url)?.host ?? '';
    final defaultName = schoolName == '未命名高校' ? host : schoolName;
    final nameController = TextEditingController(text: defaultName);
    final upload = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('上传这份导入流程？'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '提交后由维护者审核合并；合并后其他用户可以在“已适配高校”里搜索到这所学校。\n\n只上传学校名称和课表网址；不会上传账号、密码或 Cookie。',
              style: TextStyle(fontSize: 11, height: 1.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: '学校名称',
                hintText: '例如：某某大学',
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('暂不上传'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('上传'),
          ),
        ],
      ),
    );
    final actualName = nameController.text.trim();
    nameController.dispose();
    if (upload != true || !context.mounted) return;
    if (actualName.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('学校名称不能为空')));
      return;
    }
    try {
      final pr = await FlowUploadService.upload(
        school: actualName,
        source: source,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pr == null ? '已提交导入流程' : '已提交 PR：$pr')),
      );
    } catch (e) {
      if (!context.mounted) return;
      final networkError =
          e is HandshakeException || e is SocketException || e is HttpException;
      final issueUrl = Uri.https(
        'github.com',
        '/ldkfnlnflsldgsdgg/gxtu-course-table/issues/new',
        {
          'title': '新增高校导入流程：$actualName',
          'body': '学校：$actualName\n课表网址：${source.url}\n\n由课程表 App 提交。',
        },
      );
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(networkError ? '上传通道连接失败' : '上传未完成'),
          content: Text(
            networkError
                ? '当前网络无法完成 TLS 握手，常见原因是 VPN 或网络拦截。请关闭 VPN 后重试；也可以先在 GitHub 手动提交。'
                : '$e\n\n可以复制信息后到 GitHub 提交。',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(
                  ClipboardData(text: '$actualName\n${source.url}'),
                );
                Navigator.pop(ctx);
              },
              child: const Text('复制信息'),
            ),
            FilledButton(
              onPressed: () {
                launchUrl(issueUrl, mode: LaunchMode.externalApplication);
                Navigator.pop(ctx);
              },
              child: const Text('去 GitHub 提交'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _searchSchool(BuildContext context) async {
    final query = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final q = query.text.trim();
          final filtered = SchoolRegistry.schools.value
              .where(
                (s) =>
                    s.name.contains(q) ||
                    s.aliases.any((a) => a.contains(q)) ||
                    s.type.contains(q),
              )
              .toList();
          return AlertDialog(
            scrollable: true,
            title: Text('搜索已适配高校（${SchoolRegistry.schools.value.length}）'),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: query,
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: '输入高校名称',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 12),
                  if (filtered.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('没有匹配的高校'),
                    )
                  else
                    SizedBox(
                      height: 320,
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final school = filtered[i];
                          return ListTile(
                            title: Text(school.name),
                            subtitle: Text(school.note),
                            onTap: () {
                              Navigator.pop(ctx);
                              if (school.native) {
                                onLogin();
                              } else {
                                _importWeb(
                                  context,
                                  initialUrl: school.loginUrl,
                                  schoolName: school.name,
                                  schoolType: school.type,
                                );
                              }
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('关闭'),
              ),
            ],
          );
        },
      ),
    );
    query.dispose();
  }

  Future<void> _resetMoves(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重置课程位置？'),
        content: const Text('会撤销所有手动拖动的位置，课程恢复到教务原始星期/节次。手动添加的课程不会删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('重置'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await controller.resetMeetingMoves();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('课程位置已恢复')));
  }

  Future<void> _clearAllCourses(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清除所有课程信息？'),
        content: const Text('会删除本机课表、网页导入源和小组件显示，保留登录账号，之后可重新同步。此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await controller.clearAllCourses();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('课程信息已清除')));
  }

  Future<void> _importFile(BuildContext context) async {
    final source = await Navigator.of(context).push<ImportedSource>(
      MaterialPageRoute(
        builder: (_) => ImportFileScreen(controller: controller),
      ),
    );
    if (source == null || !context.mounted) return;
    try {
      await controller.applyImportedSource(source);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('文件课表已导入')));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导入失败：$e')));
    }
  }

  Future<void> _sync(BuildContext context) async {
    await controller.sync();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          controller.error == null ? '课表已同步' : '同步失败：${controller.error}',
        ),
      ),
    );
  }

  Future<void> _importAll(BuildContext context) async {
    final schedule = controller.schedule;
    if (schedule == null) return;
    if (!Platform.isAndroid) {
      try {
        final path = await CalendarExport.saveIcs(
          schedule,
          controller.settings.durationMode,
        );
        await CalendarExport.openGoogleImport();
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已导出全部课程：$path\n在 Google 日历导入页选择该文件即可。')),
        );
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('导出失败：$e')));
      }
      return;
    }
    try {
      final calendars = await GoogleCalendarImport.listCalendars();
      if (!context.mounted) return;
      if (calendars.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('没有找到可写入的系统日历，请先在系统中添加日历账号')),
        );
        return;
      }
      final selected = await showDialog<CalendarTargetInfo>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('选择系统日历'),
          children: [
            for (final c in calendars)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, c),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_month_outlined),
                  title: Text(c.name),
                  subtitle: Text(
                    [
                      c.accountName,
                      c.accountType,
                    ].where((e) => e.isNotEmpty).join(' · '),
                  ),
                ),
              ),
          ],
        ),
      );
      if (selected == null || !context.mounted) return;
      final result = await GoogleCalendarImport.importAll(
        schedule,
        controller.settings.durationMode,
        calendarId: selected.id,
      );
      if (!context.mounted) return;
      final skipped = result.skipped > 0 ? '，跳过 ${result.skipped} 个已存在事件' : '';
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
          content: Text(
            '已写入 ${result.inserted} 个课程事件到 ${result.calendarName}$skipped。',
          ),
        ),
      );
    } on CalendarPermissionException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('未导入：${e.message}')));
    } on NoWritableCalendarException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导入失败：$e')));
    }
  }

  Future<void> _shareAll(BuildContext context) async {
    try {
      final schedule = controller.schedule;
      if (schedule == null) return;
      final count = await CalendarExport.shareAll(
        schedule,
        controller.settings.durationMode,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已生成 $count 个课程事件（全部课程），请选择 Google 日历。')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  Future<void> _pickTime(BuildContext context, AppSettings settings) async {
    final parts = settings.refreshTime.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.first) ?? 7,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '') ?? 30,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: '每天自动同步时间',
    );
    if (picked == null) return;
    final text =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    await controller.updateSettings(settings.copyWith(refreshTime: text));
  }

  Future<void> _enterCompact(BuildContext context) async {
    if (!Platform.isWindows) return;
    await controller.setCompactMode(true);
    await windowManager.setAlwaysOnTop(true);
    await windowManager.setSkipTaskbar(true);
    await windowManager.setResizable(false);
    await windowManager.setSize(const Size(400, 620));
    await windowManager.center();
  }
}

class _WidgetPinButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  const _WidgetPinButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        visualDensity: VisualDensity.compact,
      ),
      icon: Icon(PixelIcons.add, size: 15),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11.5),
      ),
    );
  }
}

class _TimetableUpdateCard extends StatefulWidget {
  final AppController controller;
  const _TimetableUpdateCard({required this.controller});

  @override
  State<_TimetableUpdateCard> createState() => _TimetableUpdateCardState();
}

class _TimetableUpdateCardState extends State<_TimetableUpdateCard> {
  late final TextEditingController _url;

  AppController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(
      text: controller.settings.timetableManifestUrl,
    );
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  bool _validUrl(String value) {
    if (value.isEmpty) return true;
    final uri = Uri.tryParse(value);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  Future<bool> _saveUrl({bool announce = true}) async {
    final text = _url.text.trim();
    if (!_validUrl(text)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('更新地址必须是完整的 http(s) 地址')));
      return false;
    }
    await controller.updateSettings(
      controller.settings.copyWith(timetableManifestUrl: text),
    );
    if (!mounted) return true;
    if (announce) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('自定义更新地址已保存；留空时使用固定仓库地址')),
      );
    }
    return true;
  }

  Future<void> _check() async {
    if (!await _saveUrl(announce: false)) return;
    if (!mounted) return;
    await controller.refreshPresetTimetable();
    if (!mounted) return;
    final message =
        controller.error ??
        controller.timetableNotice ??
        (controller.remoteTimetableRevision == null
            ? '当前继续使用内置课表'
            : '课表检查完成，当前版本 ${controller.remoteTimetableRevision}');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _use(String revision) async {
    await controller.activateTimetableVersion(revision);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          revision == 'bundled' ? '已切回内置课表' : '已切换到版本 $revision',
        ),
      ),
    );
  }

  Future<void> _delete(StoredTimetableVersion version) async {
    final active = controller.activeTimetableRevision == version.revision;
    if (active) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('删除当前正在使用的版本？'),
          content: Text(
            '将删除版本 ${version.revision}，并自动切回内置课表。之后仍可重新检查更新下载最新版。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('删除并切回内置'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await controller.deleteTimetableVersion(version.revision);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已删除版本 ${version.revision}')),
    );
  }

  Widget _versionTile({
    required String title,
    required String subtitle,
    required bool active,
    required VoidCallback? onUse,
    VoidCallback? onDelete,
    bool builtin = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: active
            ? scheme.primaryContainer.withValues(alpha: 0.55)
            : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active ? scheme.primary : scheme.outlineVariant,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            active ? Icons.check_circle : Icons.history,
            size: 18,
            color: active ? scheme.primary : scheme.outline,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (active)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '当前',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                            color: scheme.onPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9,
                    height: 1.4,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (!builtin || !active) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 4,
                    runSpacing: 2,
                    children: [
                      if (!active)
                        TextButton(
                          onPressed: onUse,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 28),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('使用此版本'),
                        ),
                      if (onDelete != null)
                        TextButton.icon(
                          onPressed: onDelete,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 28),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            foregroundColor: scheme.error,
                          ),
                          icon: const Icon(Icons.delete_outline, size: 14),
                          label: const Text('删除'),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final controller = widget.controller;
    final selection = controller.selection;
    final active = controller.activeTimetableRevision;
    final pinned = controller.currentSelectionPinned;
    final versions = controller.currentRemoteVersions;
    final revision = controller.remoteTimetableRevision;
    final checkedAt = controller.remoteTimetableCheckedAt;
    final publishedAt = controller.remoteTimetablePublishedAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (selection == null) ...[
          Text(
            '还没有选择课表，请先在上方“我的课表”里选择学院、专业、年级和语种。',
            style: TextStyle(
              fontSize: 9.5,
              height: 1.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ] else ...[
          Text(
            '当前组合：${controller.currentSelectionLabel}',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            '固定地址：${controller.timetableManifestUrl}',
            style: TextStyle(
              fontSize: 9,
              height: 1.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            enableSuggestions: false,
            maxLines: 2,
            minLines: 1,
            style: const TextStyle(fontSize: 11),
            decoration: const InputDecoration(
              labelText: '自定义更新地址（留空使用固定仓库地址）',
              hintText: 'https://…/timetable/manifest.json',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: controller.syncing ? null : _check,
                  icon: controller.syncing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cloud_download_outlined, size: 17),
                  label: Text(controller.syncing ? '检查中…' : '检查更新'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: controller.syncing ? null : () => _saveUrl(),
                  icon: const Icon(Icons.save_outlined, size: 17),
                  label: const Text('保存地址'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                _Fact(
                  label: '当前版本',
                  value: revision ?? '内置课表',
                ),
                _Fact(
                  label: '发布时间',
                  value: publishedAt == null
                      ? '—'
                      : formatLastSync(publishedAt),
                ),
                _Fact(
                  label: '上次检查',
                  value: checkedAt == null
                      ? '—'
                      : formatLastSync(checkedAt),
                ),
                _Fact(
                  label: '自动切换',
                  value: pinned ? '已固定当前版本' : '自动使用最新版',
                ),
              ],
            ),
          ),
          if (controller.timetableNotice != null) ...[
            const SizedBox(height: 8),
            Text(
              controller.timetableNotice!,
              style: TextStyle(
                fontSize: 9.5,
                height: 1.5,
                color: scheme.tertiary,
              ),
            ),
          ],
          if (controller.error != null) ...[
            const SizedBox(height: 8),
            Text(
              controller.error!,
              style: TextStyle(
                fontSize: 9.5,
                height: 1.5,
                color: scheme.error,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            '课表版本',
            style: TextStyle(
              fontSize: 9,
              letterSpacing: 1.2,
              color: scheme.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          _versionTile(
            title: '内置课表',
            subtitle: 'App 自带 · 所有学院/专业/语种均可离线使用',
            active: active == 'bundled',
            builtin: true,
            onUse: () => _use('bundled'),
          ),
          for (final version in versions.reversed)
            _versionTile(
              title: '在线版本 ${version.revision}',
              subtitle:
                  '${formatLastSync(version.publishedAt)} 发布${version.notes.isEmpty ? '' : ' · ${version.notes}'}',
              active: active == version.revision,
              onUse: () => _use(version.revision),
              onDelete: () => _delete(version),
            ),
          if (versions.isEmpty)
            Text(
              '还没有下载过在线版本，当前使用内置课表。',
              style: TextStyle(
                fontSize: 9,
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  final String label;
  final String value;
  const _Fact({required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 8.5,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
      ],
    );
  }
}

class _AboutRow extends StatelessWidget {
  final String label;
  final String value;
  const _AboutRow({required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}
