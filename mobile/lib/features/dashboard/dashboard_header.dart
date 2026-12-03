import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_motion.dart';
import '../communication/communication_controller.dart';

class EcoTechDashboardHeader extends ConsumerStatefulWidget
    implements PreferredSizeWidget {
  const EcoTechDashboardHeader({
    required this.name,
    this.showBackButton = false,
    this.fallbackRoute = '/home',
    super.key,
  });

  final String name;
  final bool showBackButton;
  final String fallbackRoute;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  ConsumerState<EcoTechDashboardHeader> createState() =>
      _EcoTechDashboardHeaderState();
}

class _EcoTechDashboardHeaderState
    extends ConsumerState<EcoTechDashboardHeader> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => ref.invalidate(badgesProvider),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notifications =
        ref.watch(badgesProvider).valueOrNull?.notificacoes ?? 0;
    final initial = widget.name.trim().isEmpty
        ? 'E'
        : widget.name.trim().substring(0, 1).toUpperCase();
    return AppBar(
      automaticallyImplyLeading: false,
      leading: widget.showBackButton
          ? AppBackButton(fallbackRoute: widget.fallbackRoute)
          : null,
      toolbarHeight: 62,
      backgroundColor: AppColors.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const Border(bottom: BorderSide(color: AppColors.divider)),
      titleSpacing: widget.showBackButton ? 0 : 16,
      title: Image.asset(
        'assets/images/ecotech navbar.png',
        width: 112,
        fit: BoxFit.contain,
      ),
      actions: [
        IconButton(
          tooltip: 'Notificações',
          onPressed: () => context.push('/notificacoes'),
          icon: Badge.count(
            count: notifications,
            isLabelVisible: notifications > 0,
            backgroundColor: AppColors.primary,
            textStyle: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
            child: const Icon(
              LucideIcons.bell,
              size: 22,
              color: AppColors.textDark,
            ),
          ),
        ),
        const SizedBox(width: 4),
        AppTapScale(
          semanticLabel: 'Abrir perfil',
          scale: 0.93,
          onTap: () => context.push('/perfil'),
          child: CircleAvatar(
            radius: 19,
            backgroundColor: AppColors.avatarBg,
            child: Text(
              initial,
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
      ],
    );
  }
}
