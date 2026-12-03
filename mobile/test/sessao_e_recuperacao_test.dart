import 'package:ecotech_mobile/data/auth/auth_repository.dart';
import 'package:ecotech_mobile/data/models/usuario.dart';
import 'package:ecotech_mobile/features/auth/auth_controller.dart';
import 'package:ecotech_mobile/features/auth/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeAuthSessionRepo extends AuthRepository {
  bool? ultimoLembrarMe;
  String? emailSolicitado;
  String? tokenRedefinido;

  @override
  Future<Usuario?> usuarioAtual() async => null;

  @override
  Future<Usuario> login({
    required String tipo,
    required String credencial,
    required String senha,
    bool lembrarMe = false,
  }) async {
    ultimoLembrarMe = lembrarMe;
    return const Usuario(id: 'u1', nome: 'Maria', tipo: 'cidadao');
  }

  @override
  Future<Map<String, dynamic>> esqueciSenha(String email) async {
    emailSolicitado = email;
    return {'ok': true, 'mensagem': 'Código enviado!'};
  }

  @override
  Future<Map<String, dynamic>> redefinirSenha({
    required String token,
    required String novaSenha,
    required String confirmacao,
  }) async {
    tokenRedefinido = token;
    return {'ok': true};
  }
}

void main() {
  testWidgets('Login envia lembrar_me quando marcado e abre fluxo Esqueci minha senha', (
    tester,
  ) async {
    final repo = _FakeAuthSessionRepo();
    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Home Logada')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    // Testa fluxo Esqueci minha senha -> 6 caixinhas OTP -> Nova senha
    await tester.tap(find.text('Esqueci minha senha'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'maria@ecotech.com');
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();
    expect(repo.emailSolicitado, 'maria@ecotech.com');
    expect(find.text('Digite o código de verificação'), findsOneWidget);
    expect(find.byKey(const ValueKey('otp_box_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('otp_box_5')), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('otp_box_0')), '482913');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Definir nova senha'), findsOneWidget);

    await tester.tap(find.text('Voltar ao código'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alterar e-mail'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    // Marca Lembrar de mim e faz login
    await tester.tap(find.text('Lembrar de mim'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '12345678901');
    await tester.enterText(find.byType(TextFormField).at(1), 'senha123');
    final entrar = find.text('Entrar');
    await tester.ensureVisible(entrar);
    await tester.pumpAndSettle();
    await tester.tap(entrar);
    await tester.pumpAndSettle();

    expect(repo.ultimoLembrarMe, isTrue);
    expect(find.text('Home Logada'), findsOneWidget);
  });
}
