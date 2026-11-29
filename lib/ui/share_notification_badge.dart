import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';

class ShareNotificationBadge extends StatelessWidget {
  const ShareNotificationBadge({super.key, required this.count, this.child});
  final int count;
  final Widget? child;

  @override
  Widget build(BuildContext context) => count == 0
      ? child ?? const SizedBox.shrink()
      : Semantics(
          label: context.tr('{0} ghi chú mới được chia sẻ', [count]),
          child: Badge(label: Text('$count'), child: child),
        );
}
