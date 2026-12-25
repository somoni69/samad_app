import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/config/app_preferences.dart';
import '../../../../theme/samad_theme.dart';

/// Grounded modal bottom sheet with section switching, theme selection,
/// browser actions, and cache/cookie cleanup confirmation.
class SamadMenuSheet extends StatefulWidget {
  const SamadMenuSheet({
    super.key,
    required this.currentSection,
    required this.defaultSection,
    required this.themePreference,
    required this.currentUrl,
    required this.appVersion,
    required this.onSelectSection,
    required this.onSetDefaultSection,
    required this.onThemePreferenceChanged,
    required this.onReload,
    required this.onCopyUrl,
    required this.onOpenPath,
    required this.onOpenExternal,
    required this.onClearCache,
    this.environmentLabel,
    this.biometricsAvailable = false,
    this.biometricLockEnabled = false,
    this.onBiometricLockChanged,
  });

  final AppSection currentSection;
  final AppSection defaultSection;
  final AppThemePreference themePreference;
  final String currentUrl;
  final String appVersion;
  final ValueChanged<AppSection> onSelectSection;
  final ValueChanged<AppSection> onSetDefaultSection;
  final ValueChanged<AppThemePreference> onThemePreferenceChanged;
  final VoidCallback onReload;
  final VoidCallback onCopyUrl;

  /// Opens a Samad page such as [AppConfig.privacyPath] inside the app.
  final ValueChanged<String> onOpenPath;
  final VoidCallback onOpenExternal;
  final VoidCallback onClearCache;
  final String? environmentLabel;
  final bool biometricsAvailable;
  final bool biometricLockEnabled;
  final Future<bool> Function(bool enabled)? onBiometricLockChanged;

  /// Presents [SamadMenuSheet] with grounded Samad sheet styling.
  static Future<void> show(
    BuildContext context, {
    required AppSection currentSection,
    required AppSection defaultSection,
    required AppThemePreference themePreference,
    required String currentUrl,
    required String appVersion,
    required ValueChanged<AppSection> onSelectSection,
    required ValueChanged<AppSection> onSetDefaultSection,
    required ValueChanged<AppThemePreference> onThemePreferenceChanged,
    required VoidCallback onReload,
    required VoidCallback onCopyUrl,
    required ValueChanged<String> onOpenPath,
    required VoidCallback onOpenExternal,
    required VoidCallback onClearCache,
    String? environmentLabel,
    bool biometricsAvailable = false,
    bool biometricLockEnabled = false,
    Future<bool> Function(bool enabled)? onBiometricLockChanged,
  }) {
    final colors = context.samadColors;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.paper2,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      shape: const RoundedRectangleBorder(
        borderRadius: SamadRadius.sheetTopBorder,
      ),
      builder: (sheetContext) => SamadMenuSheet(
        currentSection: currentSection,
        defaultSection: defaultSection,
        themePreference: themePreference,
        currentUrl: currentUrl,
        appVersion: appVersion,
        onSelectSection: onSelectSection,
        onSetDefaultSection: onSetDefaultSection,
        onThemePreferenceChanged: onThemePreferenceChanged,
        onReload: onReload,
        onCopyUrl: onCopyUrl,
        onOpenPath: onOpenPath,
        onOpenExternal: onOpenExternal,
        onClearCache: onClearCache,
        environmentLabel: environmentLabel,
        biometricsAvailable: biometricsAvailable,
        biometricLockEnabled: biometricLockEnabled,
        onBiometricLockChanged: onBiometricLockChanged,
      ),
    );
  }

  @override
  State<SamadMenuSheet> createState() => _SamadMenuSheetState();
}

class _SamadMenuSheetState extends State<SamadMenuSheet> {
  late AppSection _defaultSection;
  late AppThemePreference _themePreference;
  late bool _biometricLockEnabled;
  bool _updatingBiometrics = false;

  @override
  void initState() {
    super.initState();
    _defaultSection = widget.defaultSection;
    _themePreference = widget.themePreference;
    _biometricLockEnabled = widget.biometricLockEnabled;
  }

  @override
  void didUpdateWidget(covariant SamadMenuSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.defaultSection != widget.defaultSection) {
      _defaultSection = widget.defaultSection;
    }
    if (oldWidget.themePreference != widget.themePreference) {
      _themePreference = widget.themePreference;
    }
    if (oldWidget.biometricLockEnabled != widget.biometricLockEnabled) {
      _biometricLockEnabled = widget.biometricLockEnabled;
    }
  }

  static IconData _sectionIcon(AppSection section) => switch (section) {
    AppSection.crm => Icons.grid_view_rounded,
    AppSection.lk => Icons.person_outline_rounded,
    AppSection.settings => Icons.settings_outlined,
    AppSection.site => Icons.public_rounded,
  };

  void _handleSetDefault(AppSection section) {
    HapticFeedback.selectionClick();
    setState(() {
      _defaultSection = section;
    });
    widget.onSetDefaultSection(section);
  }

  void _handleThemeChanged(AppThemePreference preference) {
    HapticFeedback.selectionClick();
    setState(() {
      _themePreference = preference;
    });
    widget.onThemePreferenceChanged(preference);
  }

  Future<void> _handleBiometricToggle(bool nextValue) async {
    final handler = widget.onBiometricLockChanged;
    if (handler == null || _updatingBiometrics) {
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _updatingBiometrics = true;
    });
    final accepted = await handler(nextValue);
    if (!mounted) {
      return;
    }
    setState(() {
      _updatingBiometrics = false;
      if (accepted) {
        _biometricLockEnabled = nextValue;
      }
    });
  }

  Future<void> _confirmAndClearCache(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colors = dialogContext.samadColors;
        return AlertDialog(
          title: const Text('Очистить кэш и cookies?'),
          content: const Text(
            'Сессия CRM и сохранённые файлы будут удалены. '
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
                foregroundColor: Theme.of(dialogContext).colorScheme.onError,
                minimumSize: const Size(0, 44),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Очистить'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    Navigator.of(context).pop();
    widget.onClearCache();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.samadColors;
    final textTheme = Theme.of(context).textTheme;
    final hostLabel = _extractDisplayUrl(widget.currentUrl);

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.paper2,
            borderRadius: SamadRadius.sheetTopBorder,
            border: Border(
              top: BorderSide(color: colors.rule),
              left: BorderSide(color: colors.rule),
              right: BorderSide(color: colors.rule),
            ),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.rule2,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(SamadRadius.pill),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Image.asset(
                      'assets/brand/samad_icon.png',
                      width: 28,
                      height: 28,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  'Samad',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.titleMedium?.copyWith(
                                    color: colors.ink,
                                  ),
                                ),
                              ),
                              if (widget.environmentLabel != null &&
                                  widget.environmentLabel!
                                      .trim()
                                      .isNotEmpty) ...<Widget>[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.paper3,
                                    borderRadius: const BorderRadius.all(
                                      Radius.circular(SamadRadius.cell),
                                    ),
                                    border: Border.all(
                                      color: colors.brass.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    widget.environmentLabel!.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.labelSmall?.copyWith(
                                      color: colors.brassInk,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          Text(
                            hostLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: colors.ink3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Закрыть',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, color: colors.ink2),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Разделы',
                  style: textTheme.labelMedium?.copyWith(
                    color: colors.ink3,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                ...AppSection.values.map((section) {
                  final isActive = section == widget.currentSection;
                  final isDefault = section == _defaultSection;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Material(
                      color: isActive ? colors.wash : colors.paper,
                      borderRadius: SamadRadius.controlBorder,
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(context).pop();
                          widget.onSelectSection(section);
                        },
                        borderRadius: SamadRadius.controlBorder,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.only(left: 12, right: 4),
                          decoration: BoxDecoration(
                            borderRadius: SamadRadius.controlBorder,
                            border: Border.all(
                              color: isActive ? colors.washLine : colors.rule,
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                _sectionIcon(section),
                                size: 19,
                                color: isActive ? colors.action : colors.ink2,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  section.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: colors.ink,
                                    fontWeight: isActive
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (isActive)
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Icon(
                                    Icons.check_rounded,
                                    size: 18,
                                    color: colors.action,
                                  ),
                                ),
                              IconButton(
                                tooltip: isDefault
                                    ? 'Открывается при запуске'
                                    : 'Открывать при запуске',
                                onPressed: () => _handleSetDefault(section),
                                icon: Icon(
                                  isDefault
                                      ? Icons.star_rounded
                                      : Icons.star_outline_rounded,
                                  size: 19,
                                  color: isDefault ? colors.brass : colors.ink3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 12),
                Text(
                  'Тема оболочки',
                  style: textTheme.labelMedium?.copyWith(
                    color: colors.ink3,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                _ThemeSelector(
                  value: _themePreference,
                  onChanged: _handleThemeChanged,
                ),
                if (widget.biometricsAvailable &&
                    widget.onBiometricLockChanged != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Material(
                    color: colors.paper,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: SamadRadius.controlBorder,
                      side: BorderSide(color: colors.rule),
                    ),
                    child: SwitchListTile(
                      value: _biometricLockEnabled,
                      onChanged: _updatingBiometrics
                          ? null
                          : _handleBiometricToggle,
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 2,
                      ),
                      shape: const RoundedRectangleBorder(
                        borderRadius: SamadRadius.controlBorder,
                      ),
                      activeThumbColor: colors.onAction,
                      activeTrackColor: colors.action,
                      inactiveThumbColor: colors.ink3,
                      inactiveTrackColor: colors.paper3,
                      title: Text(
                        'Вход по биометрии',
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      subtitle: Text(
                        'Защита при возврате в приложение',
                        style: textTheme.labelSmall?.copyWith(
                          color: colors.ink3,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 8),
                _ActionTile(
                  icon: Icons.refresh_rounded,
                  label: 'Обновить страницу',
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.onReload();
                  },
                ),
                _ActionTile(
                  icon: Icons.copy_rounded,
                  label: 'Скопировать ссылку',
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.onCopyUrl();
                  },
                ),
                _ActionTile(
                  icon: Icons.open_in_browser_rounded,
                  label: 'Открыть в браузере',
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.onOpenExternal();
                  },
                ),
                _ActionTile(
                  icon: Icons.delete_outline_rounded,
                  label: 'Очистить кэш и cookies',
                  isDanger: true,
                  onTap: () => _confirmAndClearCache(context),
                ),
                const SizedBox(height: 8),
                const Divider(),
                const SizedBox(height: 8),
                _ActionTile(
                  icon: Icons.privacy_tip_outlined,
                  label: 'Политика конфиденциальности',
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.onOpenPath(AppConfig.privacyPath);
                  },
                ),
                _ActionTile(
                  icon: Icons.person_remove_outlined,
                  label: 'Удаление аккаунта и данных',
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.onOpenPath(AppConfig.deleteAccountPath);
                  },
                ),
                const SizedBox(height: 8),
                const Divider(),
                const SizedBox(height: 10),
                Text(
                  'Версия ${widget.appVersion}',
                  textAlign: TextAlign.center,
                  style: textTheme.labelSmall?.copyWith(color: colors.ink3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _extractDisplayUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.host.isEmpty) {
      return rawUrl;
    }
    final path = uri.path.isEmpty ? '/' : uri.path;
    return '${uri.host}$path';
  }
}

class _ThemeSelector extends StatelessWidget {
  const _ThemeSelector({required this.value, required this.onChanged});

  final AppThemePreference value;
  final ValueChanged<AppThemePreference> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.samadColors;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.paper,
        borderRadius: SamadRadius.controlBorder,
        border: Border.all(color: colors.rule),
      ),
      child: Row(
        children: AppThemePreference.values.map((option) {
          final selected = option == value;
          return Expanded(
            child: InkWell(
              onTap: () => onChanged(option),
              borderRadius: const BorderRadius.all(
                Radius.circular(SamadRadius.cell),
              ),
              child: Container(
                constraints: const BoxConstraints(minHeight: 40),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: selected ? colors.paper2 : Colors.transparent,
                  borderRadius: const BorderRadius.all(
                    Radius.circular(SamadRadius.cell),
                  ),
                  border: Border.all(
                    color: selected ? colors.rule2 : Colors.transparent,
                  ),
                ),
                child: Text(
                  option == AppThemePreference.system
                      ? 'Система'
                      : option.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: selected ? colors.ink : colors.ink2,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isDanger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isDanger;

  @override
  Widget build(BuildContext context) {
    final colors = context.samadColors;
    final textTheme = Theme.of(context).textTheme;
    final fg = isDanger ? colors.badInk : colors.ink;
    final iconColor = isDanger ? colors.badInk : colors.ink2;

    return InkWell(
      onTap: onTap,
      borderRadius: SamadRadius.controlBorder,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
