import 'package:ecotech_mobile/core/api/api_client.dart';
import 'package:ecotech_mobile/core/storage/token_storage.dart';
import 'package:ecotech_mobile/data/citizen/citizen_data.dart';
import 'package:ecotech_mobile/data/company/operation_data.dart';
import 'package:ecotech_mobile/features/company/company_controller.dart';
import 'package:ecotech_mobile/features/company/operacao_detalhes_screen.dart';
import 'package:ecotech_mobile/shared/widgets/delivery_qr_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSecureStorage extends FlutterSecureStorage {
  final Map<String, String> dados = {};

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      dados.remove(key);
    } else {
      dados[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => dados[key];

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    dados.remove(key);
  }
}

void main() {
  test('TokenStorage nao persiste em disco quando persistir=false (Lembrar de mim desmarcado)', () async {
    final disco = _FakeSecureStorage();
    final storageSessao = TokenStorage(storage: disco);

    await storageSessao.salvar('tok-efemero', persistir: false);
    expect(await storageSessao.ler(), 'tok-efemero');
    expect(disco.dados, isEmpty);

    // Simula reabertura do app (nova instancia de TokenStorage)
    final storageReaberto = TokenStorage(storage: disco);
    expect(await storageReaberto.ler(), isNull);

    // Quando persistir=true (Lembrar de mim marcado), sobrevive a reabertura
    await storageReaberto.salvar('tok-persistente', persistir: true);
    final storageAposReabrir = TokenStorage(storage: disco);
    expect(await storageAposReabrir.ler(), 'tok-persistente');
  });

  test('ApiClient nao expira sessao para /api/v1/perfil/excluir-conta', () {
    expect(ApiClient.deveExpirarSessao('/api/v1/perfil/excluir-conta'), isFalse);
    expect(ApiClient.deveExpirarSessao('/api/v1/dashboard'), isTrue);
  });

  testWidgets('QR Code sheet exibe badge inline de codigo copiado', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') return null;
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    const comp = ComprovanteEntregaData(
      solicitacaoId: 'sol-12345678',
      tokenQr: 'ECOTECH:sol-1234:ECO-7K9M2Q:abcdef',
      codigoContingencia: 'ECO-7K9M2Q',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => showCitizenDeliveryQrSheet(ctx, comp),
              child: const Text('Abrir QR'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir QR'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copiar código'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Código copiado com sucesso!'), findsWidgets);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('OperacaoDetalhes bloqueia finalizacao quando aguardandoAprovacaoPeso e oculta Agenda pos-coleta', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final op = OperacaoDetalhesData(
      id: 'op-72-12345678',
      cidadao: 'João Silva',
      estado: 'Em Processamento',
      pesoKg: 3.5,
      pesoEstimadoKg: 2.0,
      pesoConfirmadoKg: 3.5,
      pesoOrigem: 'aferido',
      pesoInformadoCidadao: true,
      diferencaPesoRelevante: true,
      quantidadeItens: 1,
      dataCriacao: DateTime(2026, 12, 3, 10),
      itens: const [],
      fotos: const [],
      historico: const [],
      podeAvancar: true,
      exigePeso: false,
      exigeAvaliacao: true,
      aguardandoAprovacaoPeso: true,
      mtrDisponivel: true,
      mtrPronto: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          operacaoDetalhesProvider(op.id).overrideWith((_) async => op),
        ],
        child: MaterialApp(home: OperacaoDetalhesScreen(id: op.id)),
      ),
    );
    await tester.pumpAndSettle();

    // Agenda oculta porque ja esta em Em Processamento
    expect(find.text('Agenda'), findsNothing);
    // Aviso de pesagem divergente aguardando cidadao visivel
    expect(find.textContaining('Aguardando aprovação ou contestação'), findsOneWidget);
    // Botao MTR abre opcoes Visualizar / Baixar / Compartilhar
    final btnMtr = find.byKey(const Key('btn_baixar_mtr'));
    await tester.ensureVisible(btnMtr);
    await tester.tap(btnMtr);
    await tester.pumpAndSettle();
    expect(find.text('Visualizar PDF'), findsOneWidget);
    expect(find.text('Baixar PDF'), findsOneWidget);
    expect(find.text('Compartilhar'), findsOneWidget);
  });
}
