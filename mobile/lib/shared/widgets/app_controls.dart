import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'app_motion.dart';

/// Opção individual para [AppPillSegment].
class AppSegmentOption<T> {
  const AppSegmentOption({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

/// Seletor segmentado em pílula própria do Design System EcoTech
/// (substitui o `SegmentedButton` padrão do Material).
class AppPillSegment<T> extends StatelessWidget {
  const AppPillSegment({
    required this.options,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<AppSegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(16),
      boxShadow: AppShadows.subtle,
    ),
    child: Row(
      children: [
        for (final option in options)
          Expanded(
            child: _PillSegmentItem(
              label: option.label,
              icon: option.icon,
              active: option.value == selected,
              onTap: () => onChanged(option.value),
            ),
          ),
      ],
    ),
  );
}

class _PillSegmentItem extends StatelessWidget {
  const _PillSegmentItem({
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppTapScale(
    onTap: onTap,
    scale: 0.96,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: active ? AppColors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        boxShadow: active ? AppShadows.subtle : const [],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 15,
              color: active ? Colors.white : AppColors.textLight,
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                color: active ? Colors.white : AppColors.textLight,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

enum AppToastType { info, success, error }

/// Toast flutuante limpo no padrão visual EcoTech.
class AppToast {
  AppToast._();

  static void show(
    BuildContext context,
    String message, {
    AppToastType type = AppToastType.info,
  }) {
    if (!context.mounted) return;
    final (bg, icon) = switch (type) {
      AppToastType.success => (AppColors.primaryDark, LucideIcons.circleCheck),
      AppToastType.error => (AppColors.errorText, LucideIcons.circleAlert),
      AppToastType.info => (AppColors.darkFooter, LucideIcons.info),
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: bg,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          elevation: 6,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          content: Row(
            children: [
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }
}

/// Opção para seleção via bottom sheet pesquisável [AppSelectSheet].
class AppSelectOption<T> {
  const AppSelectOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.icon,
  });

  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;
}

/// Bottom sheet de seleção limpo com busca opcional (substitui dropdowns rígidos).
class AppSelectSheet<T> extends StatefulWidget {
  const AppSelectSheet._({
    required this.title,
    required this.options,
    this.selected,
    this.searchable = false,
    this.searchHint = 'Buscar...',
  });

  final String title;
  final List<AppSelectOption<T>> options;
  final T? selected;
  final bool searchable;
  final String searchHint;

  static Future<T?> show<T>(
    BuildContext context, {
    required String title,
    required List<AppSelectOption<T>> options,
    T? selected,
    bool searchable = false,
    String searchHint = 'Buscar...',
  }) => showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => AppSelectSheet<T>._(
      title: title,
      options: options,
      selected: selected,
      searchable: searchable,
      searchHint: searchHint,
    ),
  );

  @override
  State<AppSelectSheet<T>> createState() => _AppSelectSheetState<T>();
}

class _AppSelectSheetState<T> extends State<AppSelectSheet<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final normalized = _query.trim().toLowerCase();
    final filtered = normalized.isEmpty
        ? widget.options
        : widget.options
              .where(
                (o) =>
                    o.label.toLowerCase().contains(normalized) ||
                    (o.subtitle?.toLowerCase().contains(normalized) ?? false),
              )
              .toList();

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: AppColors.textDark,
                ),
              ),
              if (widget.searchable) ...[
                const SizedBox(height: 12),
                TextField(
                  autofocus: false,
                  decoration: InputDecoration(
                    hintText: widget.searchHint,
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ],
              const SizedBox(height: 12),
              Flexible(
                child: filtered.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text(
                            'Nenhuma opção encontrada.',
                            style: TextStyle(color: AppColors.textLight),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, index) {
                          final item = filtered[index];
                          final active = item.value == widget.selected;
                          return AppTapScale(
                            onTap: () => Navigator.pop(context, item.value),
                            scale: 0.98,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                              decoration: BoxDecoration(
                                color: active
                                    ? AppColors.secondary
                                    : AppColors.canvas,
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: AppShadows.subtle,
                              ),
                              child: Row(
                                children: [
                                  if (item.icon != null) ...[
                                    Icon(
                                      item.icon,
                                      size: 18,
                                      color: active
                                          ? AppColors.primary
                                          : AppColors.textLight,
                                    ),
                                    const SizedBox(width: 10),
                                  ],
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.label,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: active
                                                ? FontWeight.w700
                                                : FontWeight.w600,
                                            color: active
                                                ? AppColors.primaryDark
                                                : AppColors.textDark,
                                          ),
                                        ),
                                        if (item.subtitle != null) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            item.subtitle!,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.textLight,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (active)
                                    const Icon(
                                      LucideIcons.check,
                                      size: 18,
                                      color: AppColors.primary,
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
