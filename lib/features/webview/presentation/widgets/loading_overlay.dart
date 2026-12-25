import 'package:material_ui/material_ui.dart';

import '../../../../theme/samad_theme.dart';

/// Branded initial loading overlay matched seamlessly to the native launch
/// background (`#F3F5F8` light / `#0F1319` dark) and 84dp Samad mark.
class SamadLoadingOverlay extends StatelessWidget {
  const SamadLoadingOverlay({
    super.key,
    required this.visible,
    this.caption = 'Загружаем рабочее пространство…',
  });

  final bool visible;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final colors = context.samadColors;
    final textTheme = Theme.of(context).textTheme;

    return ExcludeSemantics(
      excluding: !visible,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          // Stop the indeterminate progress ticker as soon as the overlay hides
          // so it never schedules background frames during a WebView session.
          child: TickerMode(
            enabled: visible,
            child: ColoredBox(
              color: colors.paper,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 32,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Image.asset(
                        'assets/brand/samad_icon.png',
                        width: 84,
                        height: 84,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                        semanticLabel: 'Логотип Samad',
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Samad',
                        style: textTheme.headlineSmall?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: 148,
                        child: ClipRRect(
                          borderRadius: const BorderRadius.all(
                            Radius.circular(2),
                          ),
                          child: LinearProgressIndicator(
                            minHeight: 2,
                            color: colors.action,
                            backgroundColor: colors.rule,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        caption,
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.ink3,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
