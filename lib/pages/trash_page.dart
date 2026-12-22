/// 排盘记录回收站。
///
/// 命盘记录与起课记录删除后先进入这里，可逐条恢复或彻底删除；
/// 回收站只保存在本机，按账号分桶，最多保留最近 200 条。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../state/app_state.dart';
import '../state/stores.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';

class TrashPage extends StatefulWidget {
  const TrashPage({super.key});

  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<TrashPage> {
  bool _started = false;
  String _scope = 'guest';
  List<CastTrashEntry> _castTrash = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _scope = AppScope.of(context).user?.id ?? 'guest';
    _loadCasts();
  }

  Future<void> _loadCasts() async {
    try {
      final list = await HistoryStore.loadTrash(scope: _scope);
      if (!mounted) return;
      setState(() => _castTrash = list);
    } catch (_) {
      if (mounted) setState(() => _castTrash = const []);
    }
  }

  String _fmt(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} '
        '${two(d.hour)}:${two(d.minute)}';
  }

  String _birthSubtitle(BirthTrashEntry e) {
    final b = e.birth;
    return '${b.year}-${b.month.toString().padLeft(2, '0')}-'
        '${b.day.toString().padLeft(2, '0')} · ${b.gender == 'male' ? '男' : '女'}'
        '${b.city != null && b.city!.isNotEmpty ? ' · ${b.city}' : ''}';
  }

  String _castTitle(CastHistoryEntry c) {
    final name = '${c.input['name'] ?? ''}'.trim();
    if (name.isNotEmpty) return name;
    if (c.headline.trim().isNotEmpty) return c.headline.trim();
    return c.title;
  }

  Future<bool> _confirmPurge(int count) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MjColors.isLight
            ? const Color(0xFFFAFBFB)
            : const Color(0xFF1C150E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: MjColors.goldLine.withValues(alpha: 0.28)),
        ),
        title: Text(
          '彻底删除记录',
          style: TextStyle(
            fontFamily: MjFont.serif,
            fontSize: 17,
            color: MjColors.textPrimary,
          ),
        ),
        content: Text(
          '彻底删除后无法恢复，确认删除选中的 $count 条记录吗？',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 13,
            height: 1.7,
            color: MjColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              '取消',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                color: MjColors.textSecondary,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              backgroundColor: MjColors.error.withValues(alpha: 0.16),
              foregroundColor: MjColors.error,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(MjRadius.outer),
              ),
            ),
            child: Text(
              '彻底删除',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: MjColors.error,
              ),
            ),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _restoreBirth(BirthTrashEntry e) async {
    await AppScope.read(context).restoreHistoryTrash([e]);
  }

  Future<void> _restoreCast(CastTrashEntry e) async {
    await HistoryStore.restoreTrash([e], scope: _scope);
    await _loadCasts();
  }

  Future<void> _purgeBirth(BirthTrashEntry e) async {
    if (!await _confirmPurge(1)) return;
    if (!mounted) return;
    await AppScope.read(context).purgeHistoryTrash([e]);
  }

  Future<void> _purgeCast(CastTrashEntry e) async {
    if (!await _confirmPurge(1)) return;
    await HistoryStore.purgeTrash([e], scope: _scope);
    await _loadCasts();
  }

  Future<void> _clearAll(int count) async {
    if (!await _confirmPurge(count)) return;
    if (!mounted) return;
    await AppScope.read(context).emptyHistoryTrash();
    await HistoryStore.emptyTrash(scope: _scope);
    await _loadCasts();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final births = state.historyTrash;
    final casts = _castTrash;
    final total = births.length + casts.length;
    return MjPageShell(
      title: '回收站',
      subtitle: '本机保存 · 删除的记录可恢复',
      actions: [
        if (total > 0)
          TextButton(
            onPressed: () => _clearAll(total),
            child: Text(
              '清空',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.caption,
                color: MjColors.goldLine,
              ),
            ),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '删除的命盘记录与起课记录会先放在这里，可随时恢复；彻底删除后无法恢复。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              height: 1.8,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s4),
          if (total == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: MjGrid.s8),
              child: Text(
                '回收站是空的。',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12.5,
                  color: MjColors.textMuted,
                ),
              ),
            )
          else ...[
            if (births.isNotEmpty) ...[
              _groupTitle('命盘记录', births.length),
              for (final e in births)
                _tile(
                  icon: Icons.grid_on_rounded,
                  tag: '命盘',
                  title: (e.birth.name == null || e.birth.name!.isEmpty)
                      ? '未命名 · ${e.birth.year}-${e.birth.month}-${e.birth.day}'
                      : e.birth.name!,
                  subtitle: _birthSubtitle(e),
                  deletedAt: e.deletedAt,
                  onRestore: () => _restoreBirth(e),
                  onPurge: () => _purgeBirth(e),
                ),
            ],
            if (casts.isNotEmpty) ...[
              _groupTitle('起课记录', casts.length),
              for (final e in casts)
                _tile(
                  icon: Icons.casino_outlined,
                  tag: '起课',
                  title: _castTitle(e.entry),
                  subtitle: '${e.entry.title} · ${_fmt(e.entry.at)}',
                  deletedAt: e.deletedAt,
                  onRestore: () => _restoreCast(e),
                  onPurge: () => _purgeCast(e),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _groupTitle(String text, int count) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s2, top: MjGrid.s2),
      child: Row(
        children: [
          Text(
            text,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 15,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$count 条',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10.5,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile({
    required IconData icon,
    required String tag,
    required String title,
    required String subtitle,
    required int deletedAt,
    required VoidCallback onRestore,
    required VoidCallback onPurge,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s2),
      child: MjPaperCard(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s4,
          vertical: MjGrid.s3,
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: MjColors.goldLine),
            const SizedBox(width: MjGrid.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 13.5,
                            color: MjColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(MjRadius.pill),
                          border: Border.all(
                            color: MjColors.goldLine.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          tag,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 9,
                            color: MjColors.goldLine,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 10.5,
                      color: MjColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '删除于 ${_fmt(deletedAt)}',
                    style: TextStyle(
                      fontFamily: MjFont.mono,
                      fontSize: 9,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onRestore,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '恢复',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11.5,
                        color: MjColors.goldBright,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onPurge,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '彻底删除',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 11,
                        color: MjColors.error,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
