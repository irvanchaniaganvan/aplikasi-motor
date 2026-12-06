import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Placeholder racing-themed assistant mark; replace its single icon source
/// when Rawatin's final assistant identity is ready.
class AssistantAvatar extends StatelessWidget {
  const AssistantAvatar({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = RawatinColors.of(context);
    return Semantics(
      label: 'Asisten Rawatin',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: colors.primarySoft,
          shape: BoxShape.circle,
          border: Border.all(color: colors.line),
        ),
        child: Icon(
          AppIcons.racingVisor,
          color: colors.primary,
          size: size * .58,
        ),
      ),
    );
  }
}
