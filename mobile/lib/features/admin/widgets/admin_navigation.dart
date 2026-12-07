import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../shared/widgets/app_shell.dart';
import '../../../shared/widgets/floating_nav_bar.dart';

class AdminNavigation extends StatelessWidget {
  const AdminNavigation({
    required this.selectedIndex,
    this.isShellRoot = false,
    super.key,
  });

  final int selectedIndex;
  final bool isShellRoot;

  @override
  Widget build(BuildContext context) {
    if (!isShellRoot && AppShellScope.inShell(context)) {
      return const SizedBox.shrink();
    }
    return FloatingCurvedNavBar(
      items: [
        FloatingNavItem(
          icon: LucideIcons.house,
          label: 'Início',
          selected: selectedIndex == 0,
          onTap: () => context.go('/home'),
        ),
        FloatingNavItem(
          icon: LucideIcons.users,
          label: 'Usuários',
          selected: selectedIndex == 1,
          onTap: () => context.go('/admin/usuarios'),
        ),
        FloatingNavItem(
          icon: LucideIcons.route,
          label: 'Despacho',
          selected: selectedIndex == 2,
          onTap: () => context.go('/admin/despacho'),
        ),
        FloatingNavItem(
          icon: LucideIcons.slidersHorizontal,
          label: 'Overrides',
          selected: selectedIndex == 3,
          onTap: () => context.go('/admin/overrides'),
        ),
        FloatingNavItem(
          icon: LucideIcons.badgeDollarSign,
          label: 'Preços',
          selected: selectedIndex == 4,
          onTap: () => context.go('/admin/precos'),
        ),
      ],
    );
  }
}
