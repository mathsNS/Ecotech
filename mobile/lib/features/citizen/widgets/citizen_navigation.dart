import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../shared/widgets/app_shell.dart';
import '../../../shared/widgets/floating_nav_bar.dart';
import '../../../shared/widgets/navigation_menu_sheet.dart';
import '../../../shared/widgets/onboarding_help_sheets.dart';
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
    return FloatingCurvedNavBar(
      centerAction: FloatingNavCenterAction(
        key: const Key('citizen_nav_add'),
        icon: LucideIcons.plus,
        label: 'Novo descarte',
        onTap: () => showNewDiscardModeSheet(context),
      ),
      items: [
        FloatingNavItem(
          icon: LucideIcons.house,
          label: 'Início',
          selected: widget.selectedIndex == 0,
          onTap: () => context.go('/home'),
        ),
        FloatingNavItem(
          icon: LucideIcons.package,
          label: 'Pedidos',
          selected: widget.selectedIndex == 1,
          onTap: () => context.go('/solicitacoes'),
        ),
        FloatingNavItem(
          icon: LucideIcons.wallet,
          label: 'Carteira',
          selected: widget.selectedIndex == 2,
          onTap: () => context.go('/carteira'),
        ),
        FloatingNavItem(
          key: const Key('citizen_nav_mais'),
          icon: LucideIcons.layoutGrid,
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
      const NavFeatureShortcut(
        icon: LucideIcons.heartHandshake,
        title: 'Doações solidárias',
        subtitle: 'Doe qualquer valor a partir de R\$ 1 e ganhe EcoPoints',
        route: '/doacoes',
      ),
      const NavFeatureShortcut(
        icon: LucideIcons.trophy,
        title: 'Gamificação e EcoPoints',
        subtitle: 'Missões, check-in diário, selos, ranking e recompensas',
        route: '/gamificacao',
      ),
      const NavFeatureShortcut(
        icon: LucideIcons.bookOpen,
        title: 'Catálogo e guia de valores',
        subtitle: 'Simular estimativa e consultar classificação de aparelhos',
        route: '/catalogo',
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
      NavFeatureShortcut(
        icon: LucideIcons.circleHelp,
        title: 'Dúvidas rápidas e tutorial',
        subtitle: 'Guia inicial e perguntas frequentes do cidadão',
        onTap: () => showQuickFaqSheet(context, tipo: 'cidadao'),
      ),
    ],
  );
}
