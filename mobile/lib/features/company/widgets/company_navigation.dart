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
import '../company_controller.dart';

/// Barra inferior fixa da Empresa com 4 destinos principais + menu expansivel.
class CompanyNavigation extends ConsumerStatefulWidget {
  const CompanyNavigation({
    required this.selectedIndex,
    this.isShellRoot = false,
    super.key,
  });

  final int selectedIndex;
  final bool isShellRoot;

  @override
  ConsumerState<CompanyNavigation> createState() => _CompanyNavigationState();
}

class _CompanyNavigationState extends ConsumerState<CompanyNavigation> {
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ativo = widget.isShellRoot || !AppShellScope.inShell(context);
    if (ativo && _timer == null) {
      _timer = Timer.periodic(const Duration(seconds: 30), (_) {
        ref.invalidate(oportunidadesEmpresaProvider);
        ref.invalidate(badgesProvider);
      });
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
    final opportunities =
        ref.watch(oportunidadesEmpresaProvider).valueOrNull?.length ?? 0;
    final badges = ref.watch(badgesProvider).valueOrNull;
    final unreadMessages = badges?.mensagens ?? 0;
    final unreadNotifications = badges?.notificacoes ?? 0;
    final maisSelecionado =
        widget.selectedIndex == 3 || widget.selectedIndex < 0;

    return FloatingCurvedNavBar(
      centerAction: FloatingNavCenterAction(
        key: const Key('company_nav_oportunidades'),
        icon: LucideIcons.megaphone,
        label: 'Oportunidades',
        badge: opportunities,
        selected: widget.selectedIndex == 2,
        showLabel: true,
        onTap: () => context.go('/empresa/oportunidades'),
      ),
      items: [
        FloatingNavItem(
          icon: LucideIcons.house,
          label: 'Dashboard',
          selected: widget.selectedIndex == 0,
          onTap: () => context.go('/home'),
        ),
        FloatingNavItem(
          icon: LucideIcons.package,
          label: 'Operações',
          selected: widget.selectedIndex == 1,
          onTap: () => context.go('/empresa/operacoes'),
        ),
        FloatingNavItem(
          icon: LucideIcons.messageCircle,
          label: 'Conversas',
          selected: widget.selectedIndex == 4,
          badge: unreadMessages,
          onTap: () => context.go('/conversas'),
        ),
        FloatingNavItem(
          key: const Key('company_nav_mais'),
          icon: LucideIcons.layoutGrid,
          label: 'Mais',
          selected: maisSelecionado,
          badge: unreadNotifications,
          onTap: () => _abrirMenuCompleto(
            context,
            opportunities: opportunities,
            unreadMessages: unreadMessages,
            unreadNotifications: unreadNotifications,
          ),
        ),
      ],
    );
  }

  Future<void> _abrirMenuCompleto(
    BuildContext context, {
    required int opportunities,
    required int unreadMessages,
    required int unreadNotifications,
  }) => showAllFeaturesMenuSheet(
    context,
    heading: 'Menu da Empresa',
    items: [
      const NavFeatureShortcut(
        icon: Icons.grid_view_rounded,
        title: 'Dashboard',
        subtitle: 'Indicadores gerais e pendências da operação',
        route: '/home',
        useGo: true,
      ),
      const NavFeatureShortcut(
        icon: Icons.inventory_2_outlined,
        title: 'Operações',
        subtitle: 'Aferição de peso, QR Code, etapas e MTR',
        route: '/empresa/operacoes',
        useGo: true,
      ),
      NavFeatureShortcut(
        icon: Icons.campaign_outlined,
        title: 'Oportunidades',
        subtitle: 'Coletas domiciliares com piso e proposta pré-contato',
        route: '/empresa/oportunidades',
        useGo: true,
        badge: opportunities,
      ),
      const NavFeatureShortcut(
        icon: Icons.location_on_outlined,
        title: 'Pontos de coleta',
        subtitle: 'Gerenciar locais de entrega presencial e horários',
        route: '/empresa/pontos',
      ),
      const NavFeatureShortcut(
        icon: Icons.warehouse_outlined,
        title: 'Bases operacionais',
        subtitle: 'Configurar raio de atendimento, frota e domiciliar',
        route: '/empresa/bases',
      ),
      const NavFeatureShortcut(
        icon: Icons.verified_user_outlined,
        title: 'Cadastro operacional e MTR',
        subtitle: 'Licença ambiental, frota, motoristas e destinador',
        route: '/empresa/cadastro-operacional',
      ),
      const NavFeatureShortcut(
        icon: Icons.insert_chart_outlined_rounded,
        title: 'Relatórios e PNRS',
        subtitle: 'Indicadores ambientais e exportação CSV',
        route: '/relatorios',
        useGo: true,
      ),
      const NavFeatureShortcut(
        icon: LucideIcons.bookOpen,
        title: 'Guia de classificação',
        subtitle: 'Critérios oficiais por subcategoria e estado do aparelho',
        route: '/catalogo',
      ),
      const NavFeatureShortcut(
        icon: Icons.workspace_premium_outlined,
        title: 'Planos EcoTech',
        subtitle: 'Comparar recursos e alterar assinatura',
        route: '/planos',
      ),
      NavFeatureShortcut(
        icon: Icons.notifications_none_rounded,
        title: 'Notificações',
        subtitle: 'Alertas operacionais e atualizações',
        route: '/notificacoes',
        useGo: true,
        badge: unreadNotifications,
      ),
      NavFeatureShortcut(
        icon: Icons.chat_bubble_outline_rounded,
        title: 'Conversas',
        subtitle: 'Atendimento direto aos cidadãos',
        route: '/conversas',
        useGo: true,
        badge: unreadMessages,
      ),
      const NavFeatureShortcut(
        icon: Icons.business_outlined,
        title: 'Perfil da empresa',
        subtitle: 'Dados cadastrais e configurações da conta',
        route: '/perfil',
      ),
      NavFeatureShortcut(
        icon: LucideIcons.circleHelp,
        title: 'Dúvidas rápidas e tutorial',
        subtitle: 'Guia inicial, Bases vs Pontos, QR Code e MTR',
        onTap: () => showQuickFaqSheet(context, tipo: 'empresa'),
      ),
    ],
  );
}
