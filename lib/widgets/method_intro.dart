/// 每一门术数排盘页的卷首「门印卡」。
///
/// 与紫微斗数主盘页的卷首结构对齐：左门印 + 门名与门风 + 三条排盘提示。
/// 各门通过 [kMethodStyles] 取自己的门色与口径，做到逐门个性化。
library;

import 'package:flutter/material.dart';

import '../data/method_style.dart';
import '../design/tokens.dart';

class MethodIntroCard extends StatelessWidget {
  const MethodIntroCard({
    super.key,
    required this.methodId,
    required this.name,
    this.subtitle,
    this.showTips = true,
  });

  final String methodId;
  final String name;
  final String? subtitle;
  final bool showTips;

  @override
  Widget build(BuildContext context) {
    final s = methodStyleOf(methodId);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: MjGrid.s4),
      padding: const EdgeInsets.all(MjGrid.s4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.outer),
        border: Border.all(color: s.accent.withValues(alpha: 0.38)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            s.accent.withValues(alpha: 0.10),
            MjColors.inkCard.withValues(alpha: 0.55),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: s.accent.withValues(alpha: 0.14),
                  border: Border.all(color: s.accent.withValues(alpha: 0.65)),
                ),
                child: Text(
                  s.seal,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 22,
                    height: 1,
                    color: s.accent,
                  ),
                ),
              ),
              const SizedBox(width: MjGrid.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 19,
                        height: 1.25,
                        letterSpacing: 1,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 10.5,
                          letterSpacing: 0.6,
                          color: s.accent.withValues(alpha: 0.9),
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      s.motto,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        height: 1.65,
                        color: MjColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (showTips) ...[
            const SizedBox(height: MjGrid.s3),
            Container(height: 1, color: s.accent.withValues(alpha: 0.18)),
            const SizedBox(height: MjGrid.s3),
            for (var i = 0; i < s.tips.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i == s.tips.length - 1 ? 0 : 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: s.accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.tips[i],
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11.5,
                          height: 1.6,
                          color: MjColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}