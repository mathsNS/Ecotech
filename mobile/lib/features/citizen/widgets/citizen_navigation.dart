import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../shared/widgets/app_shell.dart';
import '../../../shared/widgets/navigation_menu_sheet.dart';
import '../../communication/communication_controller.dart';

/// Barra inferior fixa do Cidadão com 4 abas + botão central destacado "+".
class CitizenNavigation extends ConsumerStatefulWidget {
  const CitizenNavigation({
    required this.selectedIndex,
    this.isShellRoot = false,
    super.key,
  });

  final int selectedIndex;
  final bool isShellRoot;

  @override
  ConsumerState<CitizenNavigation> createState() => _CitizenNavigationState();
}

class _CitizenNavigationState extends ConsumerState<CitizenNavigation> {
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ativo = widget.isShellRoot || !AppShellScope.inShell(context);
    if (ativo && _timer == null) {
      _timer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => ref.invalidate(badgesProvider),
      );
    } else if (!ativo && _timer != null) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isShellRoot && AppShellScope.inShell(context)) {
      return const SizedBox.shrink();
    }
    final badges = ref.watch(badgesProvider).valueOrNull;
    final unreadNotifications = badges?.notificacoes ?? 0;
    final unreadMessages = badges?.mensagens ?? 0;
    final totalMaisBadge = unreadNotifications + unreadMessages;
    final maisSelecionado =
        widget.selectedIndex == 3 ||
        widget.selectedIndex == 4 ||
        widget.selectedIndex < 0;
    final bottomInset = math.max(MediaQuery.paddingOf(context).bottom, 12.0);
    final barHeight = 68.0 + MediaQuery.textScalerOf(context).scale(4);

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.navBorder)),
        boxShadow: AppShadows.nav,
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SizedBox(
          height: barHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _CitizenNavItem(
                icon: LucideIcons.house,
                label: 'Início',
                selected: widget.selectedIndex == 0,
                onTap: () => context.go('/home'),
              ),
              _CitizenNavItem(
                icon: LucideIcons.package,
                label: 'Operações',
                selected: widget.selectedIndex == 1,
                onTap: () => context.go('/solicitacoes'),
              ),
              Expanded(
                child: Center(
                  child: Transform.translate(
                    offset: const Offset(0, -10),
                    child: AppTapScale(
                      key: const Key('citizen_nav_add'),
                      semanticLabel: 'Novo descarte',
                      scale: 0.93,
                      onTap: () => showNewDiscardModeSheet(context),
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.primary,
                          border: Border.all(
                            color: AppColors.background,
                            width: 3.5,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x331E6A43),
                              blurRadius: 14,
                              offset: Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Icon(
                          LucideIcons.plus,
                          size: 26,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _CitizenNavItem(
                icon: LucideIcons.wallet,
                label: 'Carteira',
                selected: widget.selectedIndex == 2,
                onTap: () => context.go('/carteira'),
              ),
              _CitizenNavItem(
                key: const Key('citizen_nav_mais'),
                icon: LucideIcons.ellipsis,
                label: 'Mais',
                selected: maisSelecionado,
                badge: totalMaisBadge,
                onTap: () => _abrirMenuCompleto(
                  context,
                  unreadNotifications: unreadNotifications,
                  unreadMessages: unreadMessages,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _abrirMenuCompleto(
    BuildContext context, {
    required int unreadNotifications,
    required int unreadMessages,
  }) => showAllFeaturesMenuSheet(
    context,
    heading: 'Menu do Cidadão',
    items: [
      const NavFeatureShortcut(
        icon: LucideIcons.circlePlus,
        title: 'Nova solicitação',
        subtitle: 'Agendar coleta domiciliar ou entrega em ponto',
        route: '/solicitacoes/nova',
      ),
      const NavFeatureShortcut(
        icon: LucideIcons.house,
        title: 'Início',
        subtitle: 'Resumo do seu impacto ambiental e pontos',
        route: '/home',
        useGo: true,
      ),
      const NavFeatureShortcut(
        icon: LucideIcons.package,
        title: 'Minhas solicitações',
        subtitle: 'Acompanhar status, QR Code e pesagem',
        route: '/solicitacoes',
        useGo: true,
      ),
      const NavFeatureShortcut(
        icon: LucideIcons.mapPin,
        title: 'Pontos de coleta',
        subtitle: 'Encontrar ecopontos disponíveis e horários',
        route: '/pontos',
      ),
      const NavFeatureShortcut(
        icon: LucideIcons.truck,
        title: 'Minhas entregas',
        subtitle: 'Histórico completo de descartes concluídos',
        route: '/entregas',
      ),
      const NavFeatureShortcut(
        icon: LucideIcons.wallet,
        title: 'Carteira e saques Pix',
        subtitle: 'Saldo disponível, pendente, EcoPoints e Pix',
        route: '/carteira',
        useGo: true,
      ),
      NavFeatureShortcut(
        icon: LucideIcons.bell,
        title: 'Notificações',
        subtitle: 'Atualizações de coletas, pesagens e saques',
        route: '/notificacoes',
        useGo: true,
        badge: unreadNotifications,
      ),
      NavFeatureShortcut(
        icon: LucideIcons.messageCircle,
        title: 'Conversas',
        subtitle: 'Mensagens diretas com empresas parceiras',
        route: '/conversas',
        useGo: true,
        badge: unreadMessages,
      ),
      const NavFeatureShortcut(
        icon: LucideIcons.user,
        title: 'Meu perfil',
        subtitle: 'Dados pessoais, senha e sair da conta',
        route: '/perfil',
      ),
    ],
  );
}

class _CitizenNavItem extends StatelessWidget {
  const _CitizenNavItem({
    super.key,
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
    child: AppTapScale(
      onTap: onTap,
      scale: 0.94,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge.count(
              count: badge,
              isLabelVisible: badge > 0,
              backgroundColor: AppColors.primary,
              textStyle: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
              child: Icon(
                icon,
                size: 22,
                color: selected ? AppColors.primary : AppColors.navInactive,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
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
