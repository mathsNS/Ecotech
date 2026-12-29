import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/core/utils/geo_utils.dart';
import 'package:ecotech_mobile/data/citizen/citizen_data.dart';
import 'package:ecotech_mobile/features/citizen/citizen_controller.dart';
import 'package:ecotech_mobile/features/citizen/pontos_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final Uint8List _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _FakeMemoryTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_transparentPng);
}

final samplePoints = [
  PontoColetaData.fromJson({
    'id': 'central',
    'nome': 'Recicla Central',
    'empresa': 'Empresa parceira',
    'endereco': 'Rua Um, Centro, Crato',
    'capacidade_kg': 100,
    'ocupacao_kg': 25,
    'disponibilidade_percentual': 75,
  }),
  PontoColetaData.fromJson({
    'id': 'norte',
    'nome': 'Unidade Norte',
    'empresa': 'Outra empresa',
    'endereco': 'Rua Dois, Triângulo',
    'capacidade_kg': 200,
    'ocupacao_kg': 200,
    'disponibilidade_percentual': 0,
  }),
];

final geoSamplePoints = [
  // Mais perto do usuário (-7.2075, -39.3155), plano Professional, aberto
  PontoColetaData.fromJson({
    'id': 'p-pro-perto',
    'nome': 'TechLixo JDN',
    'empresa': 'TechLixo Soluções',
    'endereco': 'R. São Pedro, 1250 - Juazeiro do Norte',
    'latitude': -7.2071,
    'longitude': -39.3152,
    'capacidade_kg': 500,
    'ocupacao_kg': 100,
    'disponibilidade_percentual': 80,
    'aberto_agora': true,
    'status_funcionamento': 'aberto',
    'status_texto': 'Aberto agora · fecha às 18:00',
    'plano_empresa': 'professional',
    'destaque_ativo': true,
    'destaque_nivel': 1,
    'destaque_selo': 'Recomendado',
    'nota_media': 4.7,
    'total_avaliacoes': 9,
  }),
  // Um pouco mais longe (~1.9 km), plano Enterprise (maior prioridade), aberto
  PontoColetaData.fromJson({
    'id': 'p-ent-medio',
    'nome': 'Recicla Kariri Centro',
    'empresa': 'Recicla Kariri',
    'endereco': 'Av. Leão Sampaio, 600 - Triângulo',
    'latitude': -7.2192,
    'longitude': -39.3287,
    'capacidade_kg': 1000,
    'ocupacao_kg': 200,
    'disponibilidade_percentual': 80,
    'aberto_agora': true,
    'status_funcionamento': 'aberto',
    'status_texto': 'Aberto agora · fecha às 18:00',
    'plano_empresa': 'enterprise',
    'destaque_ativo': true,
    'destaque_nivel': 2,
    'destaque_selo': 'Destaque',
    'nota_media': 4.9,
    'total_avaliacoes': 21,
  }),
  // Fechado no momento (~1.2 km), plano Free
  PontoColetaData.fromJson({
    'id': 'p-fechado',
    'nome': 'EcoPonto Fechado',
    'empresa': 'Cooperativa Local',
    'endereco': 'Av. Castelo Branco, 220',
    'latitude': -7.2140,
    'longitude': -39.3180,
    'capacidade_kg': 300,
    'ocupacao_kg': 50,
    'disponibilidade_percentual': 83,
    'aberto_agora': false,
    'status_funcionamento': 'fechado',
    'status_texto': 'Fechado no momento · abre amanhã às 08:00',
    'proximo_horario': 'Abre amanhã às 08:00',
    'plano_empresa': 'free',
    'destaque_ativo': false,
    'destaque_nivel': 0,
  }),
  // Fora do raio de 5 km (~11.6 km), Crato, aberto, Free
  PontoColetaData.fromJson({
    'id': 'p-crato-longe',
    'nome': 'GreenCycle Crato',
    'empresa': 'GreenCycle Nordeste',
    'endereco': 'Av. Contorno Norte, 850 - Crato',
    'latitude': -7.2295,
    'longitude': -39.4187,
    'capacidade_kg': 800,
    'ocupacao_kg': 120,
    'disponibilidade_percentual': 85,
    'aberto_agora': true,
    'status_funcionamento': 'aberto',
    'status_texto': 'Aberto agora · fecha às 18:00',
    'plano_empresa': 'free',
    'destaque_ativo': false,
    'destaque_nivel': 0,
  }),
];

Future<void> pumpPoints(
  WidgetTester tester, {
  Future<List<PontoColetaData>> Function()? load,
  ValueChanged<PontoColetaData?>? onSelected,
  UserLocationData? userLocation,
  double scale = 1,
  Size size = const Size(320, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        pontosColetaProvider.overrideWith(
          (ref) => load?.call() ?? Future.value(samplePoints),
        ),
        userLocationFetcherProvider.overrideWithValue(() async => userLocation),
        mapTileProviderOverrideProvider.overrideWithValue(
          _FakeMemoryTileProvider(),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final point = await Navigator.of(context).push<PontoColetaData>(
                  MaterialPageRoute(
                    builder: (_) => const PontosScreen(selectionMode: true),
                  ),
                );
                onSelected?.call(point);
              },
              child: const Text('Escolher ponto'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Escolher ponto'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('busca por endereço, mostra vazio e permite limpar', (
    tester,
  ) async {
    await pumpPoints(tester);
    await tester.enterText(find.byType(TextField), 'centro');
    await tester.pumpAndSettle();
    expect(find.text('Recicla Central'), findsOneWidget);
    expect(find.text('Unidade Norte'), findsNothing);
    await tester.enterText(find.byType(TextField), 'inexistente');
    await tester.pumpAndSettle();
    expect(
      find.text('Nenhum ponto encontrado. Tente outro nome ou bairro.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Limpar busca'));
    await tester.pumpAndSettle();
    expect(find.text('Unidade Norte'), findsOneWidget);
  });

  testWidgets('seleção retorna o ponto com fonte ampliada sem overflow', (
    tester,
  ) async {
    PontoColetaData? selected;
    await pumpPoints(tester, scale: 2, onSelected: (point) => selected = point);
    await tester.ensureVisible(find.text('Selecionar ponto').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selecionar ponto').first);
    await tester.pumpAndSettle();
    expect(selected?.id, 'central');
    expect(tester.takeException(), isNull);
  });

  testWidgets('erro permite recarregar e lista vazia permite atualização', (
    tester,
  ) async {
    var attempts = 0;
    await pumpPoints(
      tester,
      load: () async {
        if (attempts++ == 0) {
          throw DioException(
            requestOptions: RequestOptions(path: '/pontos'),
            type: DioExceptionType.connectionError,
          );
        }
        return [];
      },
    );
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    expect(find.textContaining('Sem conexão'), findsOneWidget);
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(
      find.text('Nenhum ponto de coleta está disponível no momento.'),
      findsOneWidget,
    );
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 350));
    await tester.pumpAndSettle();
    expect(attempts, 3);
  });

  testWidgets(
    'renderiza mapa interativo, diferencia pin fechado e prioriza recomendações por plano + proximidade por raio',
    (tester) async {
      await pumpPoints(
        tester,
        size: const Size(412, 920),
        load: () async => geoSamplePoints,
        userLocation: const UserLocationData(
          latitude: -7.2075,
          longitude: -39.3155,
          rotulo: 'Sua localização atual',
          origem: 'gps',
        ),
      );

      // 1. Mapa interativo visível com pins
      expect(find.byKey(const Key('pontos_interactive_map')), findsOneWidget);
      expect(find.byKey(const Key('map_pin_p-pro-perto')), findsOneWidget);
      expect(find.byKey(const Key('map_pin_p-ent-medio')), findsOneWidget);
      expect(find.byKey(const Key('map_pin_p-fechado')), findsOneWidget);

      // 2. Recomendações por plano (Enterprise primeiro, depois Professional; Free fora)
      expect(find.text('Recomendados para você'), findsOneWidget);
      final recEntX = tester.getTopLeft(find.byKey(const Key('rec_card_p-ent-medio'))).dx;
      final recProX = tester.getTopLeft(find.byKey(const Key('rec_card_p-pro-perto'))).dx;
      expect(recEntX, lessThan(recProX));
      expect(find.byKey(const Key('rec_card_p-fechado')), findsNothing);

      // 3. Filtro de raio: selecionar 5 km oculta Crato (~11.6 km) e mostra botão 'Ver todos'
      await tester.ensureVisible(find.text('5 km'));
      await tester.tap(find.text('5 km'));
      await tester.pumpAndSettle();
      expect(find.text('GreenCycle Crato'), findsNothing);
      expect(find.text('Ver todos'), findsOneWidget);

      // 4. Ao clicar no pin FECHADO, expande folha informando que está fechado no momento
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 400));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('map_pin_p-fechado')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ponto_fechado_banner')), findsOneWidget);
      expect(find.text('Este local está fechado no momento'), findsOneWidget);
      expect(find.textContaining('Abre amanhã às 08:00'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
