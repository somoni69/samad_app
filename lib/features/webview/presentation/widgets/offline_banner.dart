import 'package:material_ui/material_ui.dart';

import '../../../../theme/samad_theme.dart';

/// Subtle non-blocking strip shown when connectivity drops while a loaded
/// page remains visible.
class SamadOfflineBanner extends StatelessWidget {
  const SamadOfflineBanner({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.samadColors;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: colors.paper3,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: colors.brass.withValues(alpha: 0.45)),
          ),
        ),
        padding: const EdgeInsets.only(left: 14, right: 6, top: 4, bottom: 4),
        child: Row(
          children: <Widget>[
            Icon(Icons.wifi_off_rounded, size: 16, color: colors.brassInk),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Нет сети — показана текущая страница',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelMedium?.copyWith(color: colors.ink),
              ),
            ),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 36),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                foregroundColor: colors.action,
              ),
              child: const Text('Обновить'),
            ),
          ],
        ),
      ),
    );
  }
}
