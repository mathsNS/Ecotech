import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/usuario.dart';
import '../../features/admin/despacho_admin_screen.dart';
import '../../features/admin/overrides_admin_screen.dart';
import '../../features/admin/precos_admin_screen.dart';
import '../../features/admin/usuarios_admin_screen.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/auth/cadastro_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/catalog/catalogo_screen.dart';
import '../../features/citizen/entregas_screen.dart';
import '../../features/citizen/nova_solicitacao_screen.dart';
import '../../features/citizen/pontos_screen.dart';
import '../../features/citizen/solicitacao_detalhes_screen.dart';
import '../../features/citizen/solicitacoes_screen.dart';
import '../../features/company/bases_empresa_screen.dart';
import '../../features/company/cadastro_operacional_screen.dart';
import '../../features/company/oportunidades_screen.dart';
import '../../features/company/operacao_detalhes_screen.dart';
import '../../features/company/operacoes_empresa_screen.dart';
import '../../features/company/pontos_empresa_screen.dart';
import '../../features/communication/agenda_screen.dart';
import '../../features/communication/chat_screen.dart';
import '../../features/communication/conversas_screen.dart';
import '../../features/communication/notificacoes_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/finance/carteira_screen.dart';
import '../../features/finance/doacoes_screen.dart';
import '../../features/finance/relatorios_screen.dart';
import '../../features/gamification/gamificacao_screen.dart';
import '../../features/profile/perfil_screen.dart';
import '../../features/plans/plans_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../../shared/widgets/app_shell.dart';

const _rotasPublicas = {'/login', '/cadastro'};

final initialRouteProvider = Provider<String>((ref) => '/');

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen<AsyncValue<Usuario?>>(authControllerProvider, (_, _) {
    refresh.value++;
  });
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: ref.watch(initialRouteProvider),
    refreshListenable: refresh,
    redirect: (context, state) => redirecionarRota(
      location: state.uri.path,
      authState: ref.read(authControllerProvider),
    ),
    routes: appRoutes,
  );
  ref.onDispose(router.dispose);
  return router;
});

String? redirecionarRota({
  required String location,
  required AsyncValue<Usuario?> authState,
}) {
  final caminho = location.isEmpty ? '/' : location;
  final emSplash = caminho == '/';
  final emRotaPublica = _rotasPublicas.contains(caminho);

  if (authState.isLoading) {
    return (emSplash || emRotaPublica) ? null : '/';
  }

  if (authState.hasError) {
    return (emSplash || emRotaPublica) ? null : '/login';
  }

  final usuario = authState.valueOrNull;
  if (usuario == null) {
    return emRotaPublica ? null : '/login';
  }

  if (emSplash || emRotaPublica) {
    return '/home';
  }

  if (!rotaPermitidaParaPerfil(caminho, usuario.tipo)) {
    return '/home';
  }

  return null;
}

bool rotaPermitidaParaPerfil(String path, String tipo) {
  final limpo = path.length > 1 && path.endsWith('/')
      ? path.substring(0, path.length - 1)
      : path;

  if (limpo == '/home' ||
      limpo == '/perfil' ||
      limpo == '/catalogo' ||
      limpo == '/notificacoes' ||
      limpo == '/conversas' ||
      limpo.startsWith('/conversas/')) {
    return true;
  }

  if (_ehRotaAgenda(limpo)) {
    return true;
  }

  if (limpo.startsWith('/admin/')) {
    return tipo == 'administrador';
  }

  if (limpo == '/relatorios' ||
      limpo == '/empresa/operacoes' ||
      limpo.startsWith('/empresa/operacoes/')) {
    return tipo == 'empresa' || tipo == 'administrador';
  }

  if (limpo == '/planos' || limpo.startsWith('/empresa/')) {
    return tipo == 'empresa';
  }

  if (limpo == '/carteira' ||
      limpo == '/doacoes' ||
      limpo == '/gamificacao' ||
      limpo == '/pontos' ||
      limpo == '/entregas' ||
      limpo == '/solicitacoes' ||
      limpo.startsWith('/solicitacoes/')) {
    return tipo == 'cidadao';
  }

  return false;
}

bool _ehRotaAgenda(String caminho) {
  final segmentos = caminho.split('/').where((s) => s.isNotEmpty).toList();
  return segmentos.length == 3 &&
      segmentos[0] == 'solicitacoes' &&
      segmentos[2] == 'agenda';
}

final List<RouteBase> appRoutes = [
  GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
  GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
  GoRoute(
    path: '/cadastro',
    builder: (context, state) => const CadastroScreen(),
  ),
  ShellRoute(
    builder: (context, state, child) => AppShellScaffold(
      location: state.uri.path,
      child: child,
    ),
    routes: [
      GoRoute(
        path: '/home',
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        path: '/perfil',
        builder: (context, state) => const PerfilScreen(),
      ),
      GoRoute(
        path: '/planos',
        builder: (context, state) => const PlansScreen(),
      ),
      GoRoute(
        path: '/carteira',
        builder: (context, state) => const CarteiraScreen(),
      ),
      GoRoute(
        path: '/relatorios',
        builder: (context, state) => const RelatoriosScreen(),
      ),
      GoRoute(
        path: '/solicitacoes',
        builder: (context, state) => const SolicitacoesScreen(),
      ),
      GoRoute(
        path: '/conversas',
        builder: (context, state) => const ConversasScreen(),
      ),
      GoRoute(
        path: '/notificacoes',
        builder: (context, state) => const NotificacoesScreen(),
      ),
      GoRoute(
        path: '/empresa/oportunidades',
        builder: (context, state) => const OportunidadesEmpresaScreen(),
      ),
      GoRoute(
        path: '/empresa/operacoes',
        builder: (context, state) => const OperacoesEmpresaScreen(),
      ),
      GoRoute(
        path: '/empresa/pontos',
        builder: (context, state) => const PontosEmpresaScreen(),
      ),
      GoRoute(
        path: '/empresa/bases',
        builder: (context, state) => const BasesEmpresaScreen(),
      ),
      GoRoute(
        path: '/admin/usuarios',
        builder: (context, state) => const UsuariosAdminScreen(),
      ),
      GoRoute(
        path: '/admin/despacho',
        builder: (context, state) => const DespachoAdminScreen(),
      ),
      GoRoute(
        path: '/admin/overrides',
        builder: (context, state) => const OverridesAdminScreen(),
      ),
      GoRoute(
        path: '/admin/precos',
        builder: (context, state) => const PrecosAdminScreen(),
      ),
    ],
  ),
  GoRoute(path: '/pontos', builder: (context, state) => const PontosScreen()),
  GoRoute(
    path: '/gamificacao',
    builder: (context, state) => const GamificacaoScreen(),
  ),
  GoRoute(
    path: '/doacoes',
    builder: (context, state) => const DoacoesScreen(),
  ),
  GoRoute(
    path: '/catalogo',
    builder: (context, state) => const CatalogoScreen(),
  ),
  GoRoute(
    path: '/solicitacoes/nova',
    builder: (context, state) => NovaSolicitacaoScreen(
      tipoInicial: state.uri.queryParameters['tipo'],
      pontoIdInicial: state.uri.queryParameters['pontoId'],
      categoriaInicial: state.uri.queryParameters['categoria'],
      subcategoriaInicial: state.uri.queryParameters['subcategoria'],
      nomeInicial: state.uri.queryParameters['nome'],
      pesoInicial: state.uri.queryParameters['peso'],
    ),
  ),
  GoRoute(
    path: '/solicitacoes/:id',
    builder: (context, state) =>
        SolicitacaoDetalhesScreen(id: state.pathParameters['id']!),
  ),
  GoRoute(
    path: '/solicitacoes/:id/agenda',
    builder: (context, state) =>
        AgendaScreen(solicitacaoId: state.pathParameters['id']!),
  ),
  GoRoute(
    path: '/conversas/:id',
    builder: (context, state) =>
        ChatScreen(solicitacaoId: state.pathParameters['id']!),
  ),
  GoRoute(
    path: '/entregas',
    builder: (context, state) => const EntregasScreen(),
  ),
  GoRoute(
    path: '/empresa/operacoes/:id',
    builder: (context, state) =>
        OperacaoDetalhesScreen(id: state.pathParameters['id']!),
  ),
  GoRoute(
    path: '/empresa/cadastro-operacional',
    builder: (context, state) => const CadastroOperacionalScreen(),
  ),
];
