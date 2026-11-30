import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/data/communication/communication_data.dart';
import 'package:ecotech_mobile/data/models/usuario.dart';
import 'package:ecotech_mobile/data/profile/perfil_data.dart';
import 'package:ecotech_mobile/data/profile/perfil_repository.dart';
import 'package:ecotech_mobile/features/auth/auth_controller.dart';
import 'package:ecotech_mobile/features/communication/communication_controller.dart';
import 'package:ecotech_mobile/features/communication/notificacoes_screen.dart';
import 'package:ecotech_mobile/features/company/company_controller.dart';
import 'package:ecotech_mobile/features/profile/perfil_controller.dart';
import 'package:ecotech_mobile/features/profile/perfil_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _CitizenAuth extends AuthController {
  @override
  Future<Usuario?> build() async => const Usuario(
    id: 'c1',
    nome: 'Ana Silva',
    tipo: 'cidadao',
    email: 'ana@ecotech.test',
  );
}

class _CompanyAuth extends AuthController {
  @override
  Future<Usuario?> build() async => const Usuario(
    id: 'e1',
    nome: 'Recicla Kariri',
    tipo: 'empresa',
    email: 'contato@recicla.test',
  );
}

class _FakePerfilRepo extends PerfilRepository {
  _FakePerfilRepo(this.dados);
  final PerfilData dados;

  @override
  Future<PerfilData> carregar() async => dados;
}

void main() {
  testWidgets('notificacoes agrupa por dia e filtra nao lidas', (tester) async {
    final hoje = DateTime.now().toIso8601String();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_CitizenAuth.new),
          badgesProvider.overrideWith(
            (ref) async => const BadgesData(
              notificacoes: 1,
              mensagens: 0,
              oportunidades: 0,
            ),
          ),
          notificacoesProvider.overrideWith(
            (ref) async => NotificacoesPaginaData(
              itens: [
                NotificacaoData(
                  id: 1,
                  tipo: 'agenda',
                  titulo: 'Horário confirmado',
                  mensagem: 'Sua coleta foi agendada.',
                  criadaEm: hoje,
                  lida: false,
                  destino: '/solicitacoes/1/agenda',
                ),
                NotificacaoData(
                  id: 2,
                  tipo: 'pagamento',
                  titulo: 'Saldo creditado',
                  mensagem: 'Você recebeu R\$ 30,00.',
                  criadaEm: hoje,
                  lida: true,
                  destino: '/carteira',
                ),
              ],
              naoLidas: 1,
              temMais: false,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const NotificacoesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('HOJE'), findsOneWidget);
    expect(find.text('Horário confirmado'), findsOneWidget);
    expect(find.text('Saldo creditado'), findsOneWidget);

    await tester.tap(find.text('Não lidas'));
    await tester.pumpAndSettle();

    expect(find.text('Horário confirmado'), findsOneWidget);
    expect(find.text('Saldo creditado'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('perfil abre modal 2 abas e empresa exibe atalhos operacionais', (
    tester,
  ) async {
    final perfilEmpresa = PerfilData(
      usuario: const Usuario(
        id: 'e1',
        nome: 'Recicla Kariri',
        tipo: 'empresa',
        email: 'contato@recicla.test',
      ),
      cnpj: '12.345.678/0001-99',
      razaoSocial: 'Recicla Kariri Ltda',
      resumo: const {
        'total_solicitacoes': 10,
        'finalizadas': 8,
        'peso_total_kg': 45.5,
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_CompanyAuth.new),
          perfilRepositoryProvider.overrideWithValue(
            _FakePerfilRepo(perfilEmpresa),
          ),
          oportunidadesEmpresaProvider.overrideWith((ref) async => const []),
          badgesProvider.overrideWith(
            (ref) async => const BadgesData(
              notificacoes: 0,
              mensagens: 0,
              oportunidades: 0,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const PerfilScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Empresa Parceira'), findsOneWidget);
    expect(find.text('Pontos de coleta'), findsOneWidget);
    expect(find.text('Bases operacionais'), findsOneWidget);
    expect(find.text('Planos EcoTech'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Editar perfil e senha'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Editar perfil e senha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar perfil e senha'));
    await tester.pumpAndSettle();

    expect(find.text('Dados'), findsOneWidget);
    expect(find.text('Alterar senha'), findsOneWidget);
    await tester.tap(find.text('Alterar senha'));
    await tester.pumpAndSettle();
    expect(find.text('Senha atual'), findsOneWidget);
    expect(find.text('Nova senha'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
