import 'package:material_ui/material_ui.dart';

import '../../../../core/config/app_config.dart';
import '../../../../theme/samad_theme.dart';

/// Compact 48dp bottom utility bar replacing a redundant native top AppBar.
///
/// Samad web pages (`/crm`, `/crm/admin`, `/lk`) already render their own
/// sticky 56px top header. Placing navigation, section switching, reload, and
/// menu here avoids double headers and keeps reload reachable on 2D scrollers
/// (chessboard, Gantt schedule, Kanban boards, and modals).
class SamadBottomBar extends StatelessWidget {
  const SamadBottomBar({
    super.key,
    required this.currentSection,
    required this.canGoBack,
    required this.isLoading,
    required this.onBack,
    required this.onOpenSections,
    required this.onReload,
    required this.onOpenMenu,
    this.environmentLabel,
  });

  final AppSection currentSection;
  final bool canGoBack;
  final bool isLoading;
  final VoidCallback onBack;
  final VoidCallback onOpenSections;
  final VoidCallback onReload;
  final VoidCallback onOpenMenu;
  final String? environmentLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.samadColors;
    final textTheme = Theme.of(context).textTheme;
    final envLabel = environmentLabel?.trim();
    final showEnvChip = envLabel != null && envLabel.isNotEmpty;

    return Material(
      color: colors.paper2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.rule)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: <Widget>[
                  IconButton(
                    tooltip: 'Назад',
                    onPressed: canGoBack ? onBack : null,
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      size: 20,
                      color: canGoBack ? colors.ink : colors.field,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Flexible(
                            child: InkWell(
                              onTap: onOpenSections,
                              borderRadius: SamadRadius.controlBorder,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 36,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.paper3,
                                  borderRadius: SamadRadius.controlBorder,
                                  border: Border.all(color: colors.rule),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: colors.action,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    Flexible(
                                      child: Text(
                                        currentSection.shortLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.labelMedium?.copyWith(
                                          color: colors.ink,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.expand_more_rounded,
                                      size: 16,
                                      color: colors.ink3,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (showEnvChip) ...<Widget>[
                            const SizedBox(width: 6),
                            Semantics(
                              label: 'Среда: $envLabel',
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.paper3,
                                  borderRadius: const BorderRadius.all(
                                    Radius.circular(SamadRadius.cell),
                                  ),
                                  border: Border.all(
                                    color: colors.brass.withValues(alpha: 0.6),
                                  ),
                                ),
                                child: Text(
                                  envLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: colors.brassInk,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Обновить страницу',
                    onPressed: onReload,
                    icon: isLoading
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.action,
                            ),
                          )
                        : Icon(
                            Icons.refresh_rounded,
                            size: 20,
                            color: colors.ink2,
                          ),
                  ),
                  IconButton(
                    tooltip: 'Меню',
                    onPressed: onOpenMenu,
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      size: 22,
                      color: colors.ink2,
                    ),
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
