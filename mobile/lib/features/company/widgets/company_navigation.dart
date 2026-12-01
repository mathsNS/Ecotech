import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/navigation_menu_sheet.dart';
import '../../communication/communication_controller.dart';
import '../company_controller.dart';

/// Barra inferior fixa da Empresa com 4 destinos principais + menu expansivel.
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
    final badges = ref.watch(badgesProvider).valueOrNull;
    final unreadMessages = badges?.mensagens ?? 0;
    final unreadNotifications = badges?.notificacoes ?? 0;
    final maisSelecionado =
        widget.selectedIndex == 3 || widget.selectedIndex < 0;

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
                icon: Icons.chat_bubble_outline_rounded,
                label: 'Conversas',
                selected: widget.selectedIndex == 4,
                badge: unreadMessages,
                onTap: () => context.go('/conversas'),
              ),
              _NavigationItem(
                key: const Key('company_nav_mais'),
                icon: Icons.apps_rounded,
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
          ),
        ),
      ),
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
    ],
  );
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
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
