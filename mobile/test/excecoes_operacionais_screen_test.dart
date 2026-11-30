import 'package:ecotech_mobile/data/citizen/citizen_data.dart';
import 'package:ecotech_mobile/data/citizen/citizen_repository.dart';
import 'package:ecotech_mobile/data/company/operation_data.dart';
import 'package:ecotech_mobile/data/company/operation_repository.dart';
import 'package:ecotech_mobile/features/citizen/citizen_controller.dart';
import 'package:ecotech_mobile/features/citizen/solicitacao_detalhes_screen.dart';
import 'package:ecotech_mobile/features/company/company_controller.dart';
import 'package:ecotech_mobile/features/company/operacao_detalhes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeCitizenRepo extends CitizenRepository {
  String? canceladoId;
  String? canceladoMotivo;
  String? noshowMotivo;

  @override
  Future<SolicitacaoDetalhesData> buscarSolicitacao(String id) async =>
      SolicitacaoDetalhesData(
        id: id,
        estado: 'Solicitado',
        pesoEstimadoKg: 4.0,
        pesoConfirmadoKg: null,
        pesoOrigem: 'estimado',
        quantidadeItens: 1,
        pesoInformadoCidadao: false,
        itens: const [],
        fotos: const [],
        historico: const [],
        empresa: 'EcoRecicla',
        podeCancelar: true,
        podeRegistrarNoShow: true,
      );

  @override
  Future<Map<String, dynamic>> cancelarSolicitacao(
    String id, {
    String motivo = '',
  }) async {
    canceladoId = id;
    canceladoMotivo = motivo;
    return {'estado': 'Cancelado'};
  }

  @override
  Future<Map<String, dynamic>> registrarNoShow(
    String id,
    String motivo,
  ) async {
    noshowMotivo = motivo;
    return {'noshow_count': 1};
  }
}

class _FakeOperationRepo extends OperationRepository {
  String? desistenciaMotivo;
  String? noshowMotivo;

  @override
  Future<OperacaoDetalhesData> buscar(String id) async => OperacaoDetalhesData(
    id: id,
    cidadao: 'Ana Cidadã',
    estado: 'Solicitado',
    pesoKg: 4.0,
    pesoEstimadoKg: 4.0,
    pesoConfirmadoKg: null,
    pesoOrigem: 'estimado',
    quantidadeItens: 1,
    dataCriacao: DateTime(2026, 12, 1),
    pesoInformadoCidadao: false,
    diferencaPesoRelevante: false,
    itens: const [],
    fotos: const [],
    historico: const [],
    podeAvancar: true,
    exigePeso: true,
    exigeAvaliacao: false,
    podeDesistir: true,
    podeRegistrarNoShow: true,
  );

  @override
  Future<Map<String, dynamic>> desistir(String id, String motivo) async {
    desistenciaMotivo = motivo;
    return {'estado': 'Buscando Empresa'};
  }

  @override
  Future<Map<String, dynamic>> registrarNoShow(
    String id,
    String motivo,
  ) async {
    noshowMotivo = motivo;
    return {'noshow_count': 1};
  }
}

void main() {
  testWidgets('Cidadão pode cancelar solicitação pelo bottom sheet', (
    tester,
  ) async {
    final repo = _FakeCitizenRepo();
    final router = GoRouter(
      initialLocation: '/solicitacoes/sol-12345678',
      routes: [
        GoRoute(
          path: '/solicitacoes/:id',
          builder: (_, state) =>
              SolicitacaoDetalhesScreen(id: state.pathParameters['id']!),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [citizenRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final btn = find.text('Cancelar solicitação');
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Imprevisto pessoal');
    await tester.tap(find.text('Confirmar cancelamento'));
    await tester.pumpAndSettle();

    expect(repo.canceladoId, 'sol-12345678');
    expect(repo.canceladoMotivo, 'Imprevisto pessoal');
  });

  testWidgets('Empresa desiste da coleta exigindo motivo obrigatório', (
    tester,
  ) async {
    final repo = _FakeOperationRepo();
    final router = GoRouter(
      initialLocation: '/empresa/operacoes/op-12345678',
      routes: [
        GoRoute(
          path: '/empresa/operacoes',
          builder: (_, _) => const Scaffold(body: Text('Lista Operações')),
        ),
        GoRoute(
          path: '/empresa/operacoes/:id',
          builder: (_, state) =>
              OperacaoDetalhesScreen(id: state.pathParameters['id']!),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [operationRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final btn = find.text('Desistir da coleta');
    await tester.scrollUntilVisible(btn, 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();

    // Tenta confirmar sem motivo -> exibe erro
    await tester.tap(find.text('Confirmar desistência'));
    await tester.pumpAndSettle();
    expect(find.text('Informe o motivo para continuar.'), findsOneWidget);
    expect(repo.desistenciaMotivo, isNull);

    // Preenche motivo -> envia e volta para lista
    await tester.enterText(find.byType(TextField), 'Veículo em manutenção');
    await tester.tap(find.text('Confirmar desistência'));
    await tester.pumpAndSettle();

    expect(repo.desistenciaMotivo, 'Veículo em manutenção');
    expect(find.text('Lista Operações'), findsOneWidget);
  });
}
