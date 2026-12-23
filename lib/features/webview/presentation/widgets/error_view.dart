import 'package:material_ui/material_ui.dart';

import '../../../../core/errors/webview_error.dart';
import '../../../../theme/samad_theme.dart';

/// Full-screen grounded error and offline recovery panel.
///
/// Strictly follows Samad's rule of one primary action per screen
/// («Повторить» when retryable) with calm secondary recovery actions.
class SamadErrorView extends StatelessWidget {
  const SamadErrorView({
    super.key,
    required this.error,
    required this.onRetry,
    required this.onOpenExternal,
    required this.onOpenMenu,
  });

  final AppWebViewError error;
  final VoidCallback onRetry;
  final VoidCallback onOpenExternal;
  final VoidCallback onOpenMenu;

  IconData get _icon => switch (error.kind) {
    WebViewErrorKind.noInternet => Icons.wifi_off_rounded,
    WebViewErrorKind.timeout => Icons.schedule_rounded,
    WebViewErrorKind.serverError => Icons.cloud_off_rounded,
    WebViewErrorKind.sslError => Icons.lock_outline_rounded,
    WebViewErrorKind.forbidden => Icons.block_rounded,
    WebViewErrorKind.notFound => Icons.search_off_rounded,
    WebViewErrorKind.cancelled => Icons.refresh_rounded,
    WebViewErrorKind.unknown => Icons.error_outline_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.samadColors;
    final textTheme = Theme.of(context).textTheme;
    final isDanger =
        error.kind == WebViewErrorKind.sslError ||
        error.kind == WebViewErrorKind.forbidden;

    return ColoredBox(
      color: colors.paper,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: colors.paper2,
                borderRadius: SamadRadius.panelBorder,
                border: Border.all(color: colors.rule),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: isDanger ? colors.badBg : colors.paper3,
                        borderRadius: SamadRadius.controlBorder,
                        border: Border.all(
                          color: isDanger ? colors.bad : colors.rule,
                        ),
                      ),
                      child: Icon(
                        _icon,
                        size: 22,
                        color: isDanger ? colors.badInk : colors.ink2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    error.title,
                    style: textTheme.titleMedium?.copyWith(
                      fontSize: 18,
                      color: colors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    error.description,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.ink2,
                      height: 1.45,
                    ),
                  ),
                  if (error.statusCode != null) ...<Widget>[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.paper3,
                          borderRadius: SamadRadius.controlBorder,
                          border: Border.all(color: colors.rule),
                        ),
                        child: Text(
                          'Код ответа: ${error.statusCode}',
                          style: textTheme.labelMedium?.copyWith(
                            color: colors.ink2,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (error.isRetryable) ...<Widget>[
                    FilledButton(
                      onPressed: onRetry,
                      child: const Text('Повторить'),
                    ),
                    const SizedBox(height: 10),
                  ],
                  OutlinedButton(
                    onPressed: onOpenMenu,
                    child: const Text('Сменить раздел'),
                  ),
                  const SizedBox(height: 4),
                  if (error.kind != WebViewErrorKind.sslError)
                    TextButton(
                      onPressed: onOpenExternal,
                      child: const Text('Открыть в браузере'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
