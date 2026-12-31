/// 通用状态组件：加载、错误、空、键值网格。
///
/// 这些是所有页面都会用到的最小集合。摆在一起而不是各页各写一份，
/// 是因为"加载态长什么样"必须全局一致——否则 25 门术数会有 25 种转圈。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/shushu/models.dart';
import 'surface.dart';

/// 加载态：一条金色细线在呼吸，不用 CircularProgressIndicator
/// （那个圆环在深墨底上太亮，破坏 95% 墨金的克制感）。
class MjLoading extends StatefulWidget {
  const MjLoading({super.key, this.message = '正在推算'});

  final String message;

  @override
  State<MjLoading> createState() => _MjLoadingState();
}

class _MjLoadingState extends State<MjLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _c,
            builder: (_, __) => Container(
              width: 120,
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    MjColors.goldLine.withValues(alpha: 0.05),
                    MjColors.goldLine.withValues(alpha: 0.25 + 0.55 * _c.value),
                    MjColors.goldLine.withValues(alpha: 0.05),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s4),
          Text(
            widget.message,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.caption,
              color: MjColors.textMuted,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// 空状态：圆角 24、充裕留白、极简暖金细线徽章 + 衬线标题 + 白话说明 + 可选胶囊行动。
///
/// 与 [MjLoading]、[MjErrorBox] 共同构成全应用加载 / 空 / 报错三态。
class MjEmptyState extends StatelessWidget {
  const MjEmptyState({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.auto_stories_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s6,
          vertical: MjGrid.s10,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(MjRadius.outer),
                  color: MjColors.surfaceSubtle,
                  border: Border.all(
                    color: MjColors.goldLine.withValues(alpha: 0.18),
                    width: 1,
                  ),
                ),
                child: Icon(icon, size: 22, color: MjColors.goldLine),
              ),
              const SizedBox(height: MjGrid.s5),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 20,
                  height: MjFont.lineSection,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w500,
                  color: MjColors.textPrimary,
                ),
              ),
              if (message != null && message!.trim().isNotEmpty) ...[
                const SizedBox(height: MjGrid.s3),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: MjFont.caption,
                    height: MjFont.lineBody,
                    color: MjColors.textMuted,
                  ),
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: MjGrid.s6),
                MjPillButton(
                  label: actionLabel!,
                  onPressed: onAction,
                  filled: false,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 报错态：白话温和、无刺眼红框，带胶囊形「重试」按钮。
class MjErrorBox extends StatelessWidget {
  const MjErrorBox({
    super.key,
    required this.message,
    this.detail,
    this.onRetry,
    this.retryLabel = '重试',
  });

  final String message;
  final String? detail;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s4,
          vertical: MjGrid.s8,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: MjPaperCard(
            padding: const EdgeInsets.fromLTRB(
              MjGrid.s6,
              MjGrid.s6,
              MjGrid.s6,
              MjGrid.s5,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(MjRadius.outer),
                    color: MjColors.error.withValues(alpha: 0.08),
                    border: Border.all(
                      color: MjColors.goldLine.withValues(alpha: 0.18),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 22,
                    color: MjColors.amber,
                  ),
                ),
                const SizedBox(height: MjGrid.s4),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 18,
                    height: MjFont.lineSection,
                    letterSpacing: 0.4,
                    fontWeight: FontWeight.w500,
                    color: MjColors.textPrimary,
                  ),
                ),
                if (detail != null && detail!.trim().isNotEmpty) ...[
                  const SizedBox(height: MjGrid.s3),
                  Text(
                    detail!,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: MjFont.caption,
                      height: MjFont.lineBody,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
                if (onRetry != null) ...[
                  const SizedBox(height: MjGrid.s5),
                  MjPillButton(
                    label: retryLabel,
                    onPressed: onRetry,
                    filled: false,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 错误态：永远给出可执行动作，不甩一段堆栈。委托给 [MjErrorBox]。
class MjErrorView extends StatelessWidget {
  const MjErrorView({
    super.key,
    required this.message,
    this.detail,
    this.onRetry,
    this.retryLabel = '重试',
  });

  final String message;
  final String? detail;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) => MjErrorBox(
        message: message,
        detail: detail,
        onRetry: onRetry,
        retryLabel: retryLabel,
      );
}

/// 空态（兼容旧调用）。委托给 [MjEmptyState]。
class MjEmptyView extends StatelessWidget {
  const MjEmptyView({super.key, required this.message, this.hint});

  final String message;
  final String? hint;

  @override
  Widget build(BuildContext context) => MjEmptyState(
        title: message,
        message: hint,
      );
}

/// 键值网格：把 [ShushuSection] 渲染成整齐的两列/单列。
///
/// 这是"一套渲染器跑 25 门术数"的关键件——各门只负责产出数据，不碰版式。
class MjSectionBlock extends StatelessWidget {
  const MjSectionBlock({super.key, required this.section});

  final ShushuSection section;

  @override
  Widget build(BuildContext context) {
    final columns = section.columns.clamp(1, 2);
    return MjPaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            section.title,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 17,
              color: MjColors.textPrimary,
              height: 1.3,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          const MjHairLine(),
          const SizedBox(height: MjGrid.s3),
          if (columns == 1)
            Column(
              children: [
                for (final r in section.rows)
                  _Row(row: r, full: true),
              ],
            )
          else
            Wrap(
              runSpacing: MjGrid.s3,
              children: [
                for (final r in section.rows)
                  FractionallySizedBox(
                    widthFactor: 1 / columns,
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: r == section.rows.last ? 0 : MjGrid.s3,
                      ),
                      child: _Row(row: r, full: false),
                    ),
                  ),
              ],
            ),
          if (section.note != null) ...[
            const SizedBox(height: MjGrid.s4),
            Text(
              section.note!,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.tiny,
                height: 1.7,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.row, required this.full});

  final ShushuRow row;
  final bool full;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: full ? 76 : 64,
          child: Text(
            row.label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.caption,
              color: MjColors.textMuted,
              height: 1.5,
            ),
          ),
        ),
        Expanded(
          child: Text(
            row.value,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.caption,
              height: 1.5,
              color: row.accent ? MjColors.goldBright : MjColors.textPrimary,
              fontFeatures: MjFont.tabularNums,
            ),
          ),
        ),
      ],
    );
  }
}

/// 信息键值对行：左标签、右内容。
class MjKvRow extends StatelessWidget {
  const MjKvRow({
    super.key,
    required this.label,
    required this.value,
    this.labelWidth = 64,
    this.labelSize = 12,
    this.valueSize = 13,
    this.valueColor,
    this.bottom = 6,
  });

  final String label;
  final String value;
  final double labelWidth;
  final double labelSize;
  final double valueSize;
  final Color? valueColor;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: labelSize,
                color: MjColors.textMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: valueSize,
                color: valueColor ?? MjColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 口径声明块。**必须显示**，不能折叠进二级页。
class MjDisclaimer extends StatelessWidget {
  const MjDisclaimer(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(MjGrid.s4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner),
        color: MjColors.inkCard,
        border: Border.all(color: MjColors.hairline, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '口径',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.tiny,
              color: MjColors.goldLine,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(width: MjGrid.s3),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.tiny,
                height: 1.75,
                color: MjColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
