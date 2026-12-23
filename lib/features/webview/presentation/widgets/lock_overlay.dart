import 'package:material_ui/material_ui.dart';

import '../../../../theme/samad_theme.dart';

/// Solid, grounded privacy and biometric unlock screen shown when app lock is
/// active or while the app sits in the OS app switcher.
///
/// Uses Samad's `paper` surface with zero glassmorphism/blur and provides a
/// confirmed session-reset action so users can never be locked out.
class SamadLockOverlay extends StatelessWidget {
  const SamadLockOverlay({
    super.key,
    required this.onUnlock,
    required this.onResetSession,
    this.isAuthenticating = false,
    this.errorMessage,
  });

  final VoidCallback onUnlock;
  final VoidCallback onResetSession;
  final bool isAuthenticating;
  final String? errorMessage;

  Future<void> _confirmResetSession(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colors = dialogContext.samadColors;
        return AlertDialog(
          title: const Text('Сбросить сессию?'),
          content: const Text(
            'Cookies, кэш и вход по биометрии будут сброшены. '
            'Для дальнейшей работы потребуется войти снова.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.bad,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Сбросить'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    onResetSession();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.samadColors;
    final textTheme = Theme.of(context).textTheme;
    final hasError = errorMessage != null && errorMessage!.trim().isNotEmpty;

    return Material(
      color: colors.paper,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Center(
                    child: Image.asset(
                      'assets/brand/samad_icon.png',
                      width: 72,
                      height: 72,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                      semanticLabel: 'Логотип Samad',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Samad',
                    textAlign: TextAlign.center,
                    style: textTheme.headlineSmall?.copyWith(color: colors.ink),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Приложение заблокировано для защиты данных CRM.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(color: colors.ink2),
                  ),
                  if (hasError) ...<Widget>[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: colors.badBg,
                        borderRadius: SamadRadius.controlBorder,
                        border: Border.all(color: colors.bad),
                      ),
                      child: Text(
                        errorMessage!.trim(),
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.badInk,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: isAuthenticating ? null : onUnlock,
                    child: isAuthenticating
                        ? TickerMode(
                            enabled: isAuthenticating,
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.ink3,
                              ),
                            ),
                          )
                        : const Text('Разблокировать'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: isAuthenticating
                        ? null
                        : () => _confirmResetSession(context),
                    style: TextButton.styleFrom(foregroundColor: colors.badInk),
                    child: const Text('Сбросить сессию'),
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
