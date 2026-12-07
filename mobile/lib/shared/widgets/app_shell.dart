import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../features/admin/widgets/admin_navigation.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/citizen/widgets/citizen_navigation.dart';
import '../../features/company/widgets/company_navigation.dart';
import 'app_motion.dart';

/// Indica às telas filhas que a barra inferior já é mantida de forma persistente
/// pelo [ShellRoute] externo, evitando recriação a cada troca de aba.
class AppShellScope extends InheritedWidget {
  const AppShellScope({
    required super.child,
    super.key,
  });

  static bool inShell(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppShellScope>() != null;

  @override
  bool updateShouldNotify(covariant AppShellScope oldWidget) => false;
}

/// Shell persistente das rotas principais (Cidadão, Empresa e Admin).
class AppShellScaffold extends ConsumerWidget {
  const AppShellScaffold({
    required this.location,
    required this.child,
    super.key,
  });

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tipo = ref.watch(authControllerProvider).valueOrNull?.tipo;
    final bottomBar = switch (tipo) {
      'cidadao' => CitizenNavigation(
        selectedIndex: _citizenIndex(location),
        isShellRoot: true,
      ),
      'empresa' => CompanyNavigation(
        selectedIndex: _companyIndex(location),
        isShellRoot: true,
      ),
      'administrador' => AdminNavigation(
        selectedIndex: _adminIndex(location),
        isShellRoot: true,
      ),
      _ => null,
    };
    return AppShellScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        extendBody: true,
        body: child,
        bottomNavigationBar: bottomBar,
      ),
    );
  }

  static int _citizenIndex(String path) {
    if (path == '/home') return 0;
    if (path == '/solicitacoes') return 1;
    if (path == '/carteira') return 2;
    return 3; // Mais (conversas, notificacoes, perfil, etc.)
  }

  static int _companyIndex(String path) {
    if (path == '/home') return 0;
    if (path == '/empresa/operacoes') return 1;
    if (path == '/empresa/oportunidades') return 2;
    if (path == '/conversas') return 4;
    return -1; // Mais (pontos, bases, relatorios, planos, notificacoes, perfil)
  }

  static int _adminIndex(String path) {
    if (path == '/home') return 0;
    if (path == '/admin/usuarios') return 1;
    if (path == '/admin/despacho') return 2;
    if (path == '/admin/overrides') return 3;
    if (path == '/admin/precos') return 4;
    return 0;
  }
}

/// Bottom sheet aberto pelo botão central "+" da navbar do Cidadão.
Future<void> showNewDiscardModeSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.background,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Como você quer descartar?',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: AppColors.textDark,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Escolha entre agendar a retirada em casa ou levar até um ponto parceiro.',
                style: TextStyle(fontSize: 13.5, color: AppColors.textLight),
              ),
              const SizedBox(height: 18),
              _DiscardModeCard(
                icon: LucideIcons.truck,
                iconBg: AppColors.secondary,
                iconColor: AppColors.primary,
                title: 'Coleta domiciliar',
                subtitle: 'Agende a retirada no seu endereço',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  context.push('/solicitacoes/nova?tipo=domiciliar');
                },
              ),
              const SizedBox(height: 12),
              _DiscardModeCard(
                icon: LucideIcons.mapPin,
                iconBg: AppColors.goldSoft,
                iconColor: AppColors.goldText,
                title: 'Levar a um ponto de coleta',
                subtitle: 'Veja pontos próximos e horários de atendimento',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  context.push('/pontos');
                },
              ),
            ],
          ),
        ),
      ),
    );

class _DiscardModeCard extends StatelessWidget {
  const _DiscardModeCard({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppTapScale(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppShadows.subtle,
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 22, color: iconColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textLight,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            LucideIcons.chevronRight,
            size: 18,
            color: AppColors.textMuted,
          ),
        ],
      ),
    ),
  );
}
