import 'package:material_ui/material_ui.dart';

import '../../../../core/services/download_service.dart';
import '../../../../theme/samad_theme.dart';

/// Compact bottom status strip for active, finished, or failed document downloads.
class SamadDownloadBanner extends StatelessWidget {
  const SamadDownloadBanner({
    super.key,
    required this.status,
    required this.onOpen,
    required this.onShare,
    required this.onDismiss,
    this.onSave,
  });

  final DownloadStatus status;
  final VoidCallback onOpen;
  final VoidCallback? onSave;
  final void Function(Rect? sharePositionOrigin) onShare;
  final VoidCallback onDismiss;

  static Rect? _shareOriginFor(BuildContext buttonContext) {
    final renderObject = buttonContext.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      return renderObject.localToGlobal(Offset.zero) & renderObject.size;
    }
    final size = MediaQuery.maybeSizeOf(buttonContext);
    if (size == null) {
      return null;
    }
    return Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: 24,
      height: 24,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (status.isIdle) {
      return const SizedBox.shrink();
    }

    final colors = context.samadColors;
    final textTheme = Theme.of(context).textTheme;
    final fileName = status.fileName ?? 'Документ';
    final isFailed = status.isFailed;
    final isCompleted = status.isCompleted;

    final IconData icon;
    final Color iconColor;
    final String subtitle;

    if (isFailed) {
      icon = Icons.error_outline_rounded;
      iconColor = colors.badInk;
      subtitle = status.errorMessage ?? 'Не удалось загрузить файл';
    } else if (isCompleted) {
      icon = Icons.check_circle_outline_rounded;
      iconColor = colors.okInk;
      subtitle = _formatSize(status.bytesReceived) ?? 'Файл сохранён';
    } else {
      icon = Icons.downloading_rounded;
      iconColor = colors.action;
      final pct = status.progress;
      subtitle = pct != null
          ? 'Загрузка… ${(pct.clamp(0, 1) * 100).round()}%'
          : 'Загрузка файла…';
    }

    return Material(
      color: isFailed ? colors.badBg : colors.paper2,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: isFailed ? colors.bad : colors.rule),
          ),
        ),
        padding: EdgeInsets.fromLTRB(14, 10, 6, isCompleted ? 6 : 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, size: 20, color: iconColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelLarge?.copyWith(
                          color: isFailed ? colors.badInk : colors.ink,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelMedium?.copyWith(
                          color: isFailed ? colors.badInk : colors.ink2,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Скрыть',
                  onPressed: onDismiss,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: isFailed ? colors.badInk : colors.ink3,
                  ),
                ),
              ],
            ),
            if (isCompleted) ...<Widget>[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 2,
                  alignment: WrapAlignment.start,
                  children: <Widget>[
                    TextButton.icon(
                      onPressed: onOpen,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        foregroundColor: colors.action,
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: const Text('Открыть'),
                    ),
                    if (onSave != null)
                      TextButton.icon(
                        onPressed: onSave,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          foregroundColor: colors.ink,
                          textStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        icon: const Icon(Icons.save_alt_rounded, size: 16),
                        label: const Text('Сохранить'),
                      ),
                    Builder(
                      builder: (shareContext) => TextButton.icon(
                        onPressed: () => onShare(_shareOriginFor(shareContext)),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          foregroundColor: colors.ink2,
                          textStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        icon: const Icon(Icons.ios_share_rounded, size: 16),
                        label: const Text('Поделиться'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (status.isDownloading) ...<Widget>[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ClipRRect(
                  borderRadius: const BorderRadius.all(Radius.circular(2)),
                  child: LinearProgressIndicator(
                    minHeight: 2,
                    value: status.progress,
                    color: colors.action,
                    backgroundColor: colors.rule,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String? _formatSize(int? bytes) {
    if (bytes == null || bytes <= 0) {
      return null;
    }
    if (bytes < 1024) {
      return 'Сохранено во временное хранилище · $bytes Б';
    }
    if (bytes < 1024 * 1024) {
      return 'Готово · ${(bytes / 1024).toStringAsFixed(0)} КБ';
    }
    return 'Готово · ${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }
}
