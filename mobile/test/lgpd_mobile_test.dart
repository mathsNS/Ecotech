import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/data/communication/communication_data.dart';
import 'package:ecotech_mobile/data/models/usuario.dart';
import 'package:ecotech_mobile/data/profile/perfil_data.dart';
import 'package:ecotech_mobile/data/profile/perfil_repository.dart';
import 'package:ecotech_mobile/features/auth/auth_controller.dart';
import 'package:ecotech_mobile/features/communication/communication_controller.dart';
import 'package:ecotech_mobile/features/profile/perfil_controller.dart';
import 'package:ecotech_mobile/features/profile/perfil_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'helpers/auth_test_app.dart';

class _FakePerfilRepo extends PerfilRepository {
  String? senhaConfirmada;

  @override
  Future<PerfilData> carregar() async => const PerfilData(
    usuario: Usuario(
      id: 'u-1',
      nome: 'Maria LGPD',
      tipo: 'cidadao',
      email: 'maria@teste.com',
    ),
    cpf: '12345678909',
    resumo: {'rank': 1, 'pontos': 100, 'finalizadas': 1},
  );

  @override
  Future<void> excluirConta({
    required String senhaAtual,
    String motivo = '',
  }) async {
    senhaConfirmada = senhaAtual;
  }
}

class _FakeAuthCtrl extends AuthController {
  bool deslogou = false;

  @override
  Future<Usuario?> build() async =>
      const Usuario(id: 'u-1', nome: 'Maria LGPD', tipo: 'cidadao');

  @override
  Future<void> logout() async {
    deslogou = true;
    state = const AsyncData(null);
  }
}

void main() {
  testWidgets('cadastro abre leitura de Termos de Uso e Politica de Privacidade', (
    tester,
  ) async {
    final repository = PendingAuthRepository();
    await pumpAuth(tester, repository, route: '/cadastro');

    await tester.ensureVisible(find.byKey(const Key('cadastro_ler_termos_btn')));
    await tester.tap(find.byKey(const Key('cadastro_ler_termos_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Termos de Uso EcoTech'), findsOneWidget);
    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('cadastro_ler_privacidade_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Lei 13.709/2018'), findsOneWidget);
  });

  testWidgets('perfil permite excluir e anonimizar conta com senha atual', (
    tester,
  ) async {
    final perfilRepo = _FakePerfilRepo();
    final authCtrl = _FakeAuthCtrl();
    final router = GoRouter(
      initialLocation: '/perfil',
      routes: [
        GoRoute(path: '/perfil', builder: (_, _) => const PerfilScreen()),
        GoRoute(
          path: '/login',
          builder: (_, _) => const Scaffold(body: Text('Tela Login')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          perfilRepositoryProvider.overrideWithValue(perfilRepo),
          authControllerProvider.overrideWith(() => authCtrl),
          badgesProvider.overrideWith(
            (ref) async => const BadgesData(
              notificacoes: 0,
              mensagens: 0,
              oportunidades: 0,
            ),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('perfil_excluir_conta_btn')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('perfil_excluir_conta_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('perfil_excluir_conta_btn')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('excluir_conta_senha_input')),
      'minhasenha',
    );
    await tester.tap(find.byKey(const Key('excluir_conta_confirmar_btn')));
    await tester.pumpAndSettle();

    expect(perfilRepo.senhaConfirmada, 'minhasenha');
    expect(authCtrl.deslogou, isTrue);
    expect(find.text('Tela Login'), findsOneWidget);
  });
}
