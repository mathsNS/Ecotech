import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../communication/communication_controller.dart';
import '../company_controller.dart';

/// Barra inferior fixa da Empresa com 5 destinos diretos (Oportunidades em destaque).
class CompanyNavigation extends ConsumerStatefulWidget {
  const CompanyNavigation({required this.selectedIndex, super.key});

  final int selectedIndex;

  @override
  ConsumerState<CompanyNavigation> createState() => _CompanyNavigationState();
}

class _CompanyNavigationState extends ConsumerState<CompanyNavigation> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      ref.invalidate(oportunidadesEmpresaProvider);
      ref.invalidate(badgesProvider);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final opportunities =
        ref.watch(oportunidadesEmpresaProvider).valueOrNull?.length ?? 0;
    final unreadMessages = ref.watch(badgesProvider).valueOrNull?.mensagens ?? 0;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.navBorder)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60 + MediaQuery.textScalerOf(context).scale(12),
          child: Row(
            children: [
              _NavigationItem(
                icon: Icons.grid_view_rounded,
                label: 'Dashboard',
                selected: widget.selectedIndex == 0,
                onTap: () => context.go('/home'),
              ),
              _NavigationItem(
                icon: Icons.inventory_2_outlined,
                label: 'Operações',
                selected: widget.selectedIndex == 1,
                onTap: () => context.go('/empresa/operacoes'),
              ),
              _NavigationItem(
                icon: Icons.campaign_outlined,
                label: 'Oportunidades',
                selected: widget.selectedIndex == 2,
                badge: opportunities,
                onTap: () => context.go('/empresa/oportunidades'),
              ),
              _NavigationItem(
                icon: Icons.insert_chart_outlined_rounded,
                label: 'Relatórios',
                selected: widget.selectedIndex == 3,
                onTap: () => context.go('/relatorios'),
              ),
              _NavigationItem(
                icon: Icons.chat_bubble_outline_rounded,
                label: 'Conversas',
                selected: widget.selectedIndex == 4,
                badge: unreadMessages,
                onTap: () => context.go('/conversas'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) => Expanded(
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 36,
              height: 30,
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.navSelectedPill
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Center(
                child: Badge.count(
                  count: badge,
                  isLabelVisible: badge > 0,
                  backgroundColor: AppColors.badgeRed,
                  child: Icon(
                    icon,
                    size: 22,
                    color: selected
                        ? AppColors.primary
                        : AppColors.navInactive,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: selected ? AppColors.primary : AppColors.navInactive,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
