import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/data/company/company_data.dart';
import 'package:ecotech_mobile/data/company/company_repository.dart';
import 'package:ecotech_mobile/data/communication/communication_data.dart';
import 'package:ecotech_mobile/data/models/usuario.dart';
import 'package:ecotech_mobile/features/auth/auth_controller.dart';
import 'package:ecotech_mobile/features/communication/communication_controller.dart';
import 'package:ecotech_mobile/features/company/company_controller.dart';
import 'package:ecotech_mobile/features/company/oportunidades_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _AuthEmpresa extends AuthController {
  @override
  Future<Usuario?> build() async =>
      const Usuario(id: 'emp-1', nome: 'Recicla Parceira', tipo: 'empresa');
}

class _FakeCompanyRepo extends CompanyRepository {
  double? ultimoValorProposto;

  @override
  Future<AceiteOportunidadeData> aceitarOportunidade(
    String id, {
    double? valorProposto,
  }) async {
    ultimoValorProposto = valorProposto;
    return AceiteOportunidadeData(
      solicitacaoId: 'sol-99',
      endereco: 'Av Padre Cicero, 100',
      nomeContato: 'Maria Cidada',
      dataAgendamento: '2026-10-18T10:00:00',
      valorPropostoReais: valorProposto,
    );
  }
}

void main() {
  testWidgets('oportunidade exibe piso/taxa e valida proposta pre-contato', (
    tester,
  ) async {
    final repo = _FakeCompanyRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AuthEmpresa.new),
          companyRepositoryProvider.overrideWithValue(repo),
          badgesProvider.overrideWith(
            (ref) async => const BadgesData(
              notificacoes: 0,
              mensagens: 0,
              oportunidades: 1,
            ),
          ),
          oportunidadesEmpresaProvider.overrideWith(
            (ref) async => const [
              OportunidadeData(
                id: 'of-1',
                solicitacaoId: 'sol-99',
                baseId: 'base-1',
                baseNome: 'Base Centro',
                distanciaKm: 2.4,
                expiraEm: '2026-10-17T12:00:00',
                categorias: ['celular'],
                pesoEstimadoKg: 3.5,
                agendadaPara: '2026-10-18T10:00:00',
                classePreco: 'telefonia',
                pisoMinimoReais: 87.5,
                taxaFixaReais: 7.5,
              ),
            ],
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const OportunidadesEmpresaScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Piso mínimo ao cidadão'), findsOneWidget);
    expect(find.text('Taxa fixa EcoTech'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Aceitar coleta'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceitar coleta'));
    await tester.pumpAndSettle();

    expect(find.text('Proposta pré-contato'), findsOneWidget);

    // Valor abaixo do piso deve mostrar erro local e nao enviar
    await tester.enterText(find.byKey(const Key('proposta_valor_input')), '50');
    await tester.tap(find.byKey(const Key('proposta_confirmar_btn')));
    await tester.pumpAndSettle();
    expect(repo.ultimoValorProposto, isNull);
    expect(find.textContaining('Informe ao menos'), findsOneWidget);

    // Valor valido aceita e libera contato
    await tester.enterText(
      find.byKey(const Key('proposta_valor_input')),
      '110,00',
    );
    await tester.tap(find.byKey(const Key('proposta_confirmar_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repo.ultimoValorProposto, 110.0);
    expect(find.textContaining('Maria Cidada'), findsOneWidget);
    expect(find.textContaining('Proposta registrada'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
