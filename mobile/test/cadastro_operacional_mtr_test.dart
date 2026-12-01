import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/data/company/company_data.dart';
import 'package:ecotech_mobile/data/company/company_repository.dart';
import 'package:ecotech_mobile/data/company/operation_data.dart';
import 'package:ecotech_mobile/data/company/operation_repository.dart';
import 'package:ecotech_mobile/features/company/cadastro_operacional_screen.dart';
import 'package:ecotech_mobile/features/company/company_controller.dart';
import 'package:ecotech_mobile/features/company/operacao_detalhes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCompanyRepo extends CompanyRepository {
  Map<String, dynamic>? ultimoSalvo;
  CadastroOperacionalData atual = const CadastroOperacionalData(
    pronto: false,
    status: 'rascunho',
    licencaVencida: false,
    pendencias: ['Licenca ambiental nao informada'],
  );

  @override
  Future<CadastroOperacionalData> buscarCadastroOperacional() async => atual;

  @override
  Future<CadastroOperacionalData> salvarCadastroOperacional(
    Map<String, dynamic> dados,
  ) async {
    ultimoSalvo = dados;
    atual = const CadastroOperacionalData(
      pronto: true,
      status: 'pronto',
      licencaVencida: false,
      pendencias: [],
      responsavelTecnico: 'Eng. Ana',
      telefoneOperacional: '(88) 99999-0000',
      licencaAmbientalNumero: 'LO-2026-01',
      licencaAmbientalValidade: '2027-12-31',
      frota: [
        {'placa': 'ABC1D23', 'modelo': 'Fiorino'},
      ],
      motoristas: [
        {'nome': 'Carlos', 'cpf': '11122233344'},
      ],
      destinadorNome: 'EcoDestino',
      destinadorLicenca: 'LO-DEST',
    );
    return atual;
  }
}

class _FakeOpRepo extends OperationRepository {
  String? sinirRegistrado;

  @override
  Future<Map<String, dynamic>> registrarProtocoloSinir(
    String id,
    String protocoloSinir,
  ) async {
    sinirRegistrado = protocoloSinir;
    return {'mtr_protocolo_sinir': protocoloSinir, 'mtr_status': 'emitido_sinir'};
  }
}

void main() {
  testWidgets('cadastro operacional exibe pendencias e salva como pronto', (
    tester,
  ) async {
    final repo = _FakeCompanyRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [companyRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const CadastroOperacionalScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('MTR em modo rascunho'), findsOneWidget);
    expect(find.textContaining('Licenca ambiental nao informada'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('cad_op_responsavel')), 'Eng. Ana');
    await tester.enterText(find.byKey(const Key('cad_op_licenca_num')), 'LO-2026-01');
    await tester.scrollUntilVisible(
      find.byKey(const Key('cad_op_salvar_btn')),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('cad_op_salvar_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cad_op_salvar_btn')));
    await tester.pumpAndSettle();

    expect(repo.ultimoSalvo?['responsavel_tecnico'], 'Eng. Ana');
    expect(find.textContaining('MTR pronto para emissão formal'), findsOneWidget);
  });

  testWidgets('operacao oculta MTR quando indisponivel', (tester) async {
    final opRepo = _FakeOpRepo();
    final detalhesIndisponivel = OperacaoDetalhesData(
      id: 'sol-free-001',
      cidadao: 'Maria',
      estado: 'Solicitado',
      pesoKg: 2.0,
      pesoEstimadoKg: 2.0,
      pesoConfirmadoKg: null,
      pesoOrigem: 'estimado',
      quantidadeItens: 1,
      dataCriacao: DateTime(2026, 5, 1),
      pesoInformadoCidadao: true,
      diferencaPesoRelevante: false,
      itens: const [],
      fotos: const [],
      historico: const [],
      podeAvancar: true,
      exigePeso: true,
      exigeAvaliacao: false,
      mtrDisponivel: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          operationRepositoryProvider.overrideWithValue(opRepo),
          operacaoDetalhesProvider(
            'sol-free-001',
          ).overrideWith((ref) async => detalhesIndisponivel),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const OperacaoDetalhesScreen(id: 'sol-free-001'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('btn_baixar_mtr')), findsNothing);
  });

  testWidgets('operacao exibe MTR e permite registrar SINIR quando disponivel', (
    tester,
  ) async {
    final opRepo = _FakeOpRepo();
    final detalhesPronto = OperacaoDetalhesData(
      id: 'sol-pro-002',
      cidadao: 'Joao',
      estado: 'Reciclado',
      pesoKg: 5.0,
      pesoEstimadoKg: 5.0,
      pesoConfirmadoKg: 5.0,
      pesoOrigem: 'aferido',
      quantidadeItens: 1,
      dataCriacao: DateTime(2026, 5, 1),
      pesoInformadoCidadao: true,
      diferencaPesoRelevante: false,
      itens: const [],
      fotos: const [],
      historico: const [],
      podeAvancar: false,
      exigePeso: false,
      exigeAvaliacao: false,
      mtrDisponivel: true,
      mtrPronto: true,
      podeRegistrarSinir: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          operationRepositoryProvider.overrideWithValue(opRepo),
          operacaoDetalhesProvider(
            'sol-pro-002',
          ).overrideWith((ref) async => detalhesPronto),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const OperacaoDetalhesScreen(id: 'sol-pro-002'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('btn_registrar_sinir')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('btn_registrar_sinir')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('btn_baixar_mtr')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_registrar_sinir')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('sinir_protocolo_input')),
      'SINIR-2026-7788',
    );
    await tester.tap(find.byKey(const Key('sinir_confirmar_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(opRepo.sinirRegistrado, 'SINIR-2026-7788');
  });
}
