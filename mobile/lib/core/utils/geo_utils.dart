import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

class UserLocationData {
  const UserLocationData({
    required this.latitude,
    required this.longitude,
    required this.rotulo,
    required this.origem,
  });

  final double latitude;
  final double longitude;
  final String rotulo;
  final String origem; // 'gps' | 'cep'
}

/// Calcula a distância em quilômetros entre duas coordenadas (fórmula de Haversine).
double distanciaHaversineKm(
  double lat1,
  double lng1,
  double lat2,
  double lng2,
) {
  const raioTerraKm = 6371.0;
  final dLat = _radianos(lat2 - lat1);
  final dLng = _radianos(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(_radianos(lat1)) *
          math.cos(_radianos(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  final c = 2 * math.asin(math.min(1.0, math.sqrt(a.toDouble())));
  return double.parse((raioTerraKm * c).toStringAsFixed(2));
}

double _radianos(double graus) => graus * (math.pi / 180.0);

/// Formata uma distância em km para exibição natural em português.
String formatarDistanciaKm(double km) {
  if (km < 0.1) return '< 100 m';
  if (km < 1.0) {
    final metros = (km * 1000).round();
    return '$metros m';
  }
  if (km < 10.0) {
    return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
  }
  return '${km.round()} km';
}

/// Converte código interno de categoria aceita para rótulo amigável ao cidadão.
String rotuloCategoriaAceita(String codigo) {
  switch (codigo.trim().toLowerCase()) {
    case '*':
      return 'Todos os eletrônicos';
    case 'celular':
    case 'celulares':
      return 'Celulares e tablets';
    case 'computador':
    case 'computadores':
      return 'Computadores e notebooks';
    case 'eletrodomestico':
    case 'eletrodomesticos':
      return 'Eletrodomésticos';
    case 'baterias':
    case 'pilhas':
      return 'Pilhas e baterias';
    case 'perifericos':
      return 'Acessórios e periféricos';
    default:
      final limpo = codigo.trim();
      if (limpo.isEmpty) return 'Eletrônicos';
      return '${limpo[0].toUpperCase()}${limpo.substring(1)}';
  }
}

const diasSemanaAbreviados = <String>[
  'Seg',
  'Ter',
  'Qua',
  'Qui',
  'Sex',
  'Sáb',
  'Dom',
];

/// Obtém a localização atual do dispositivo (GPS nativo ou Geolocation no Safari/Web).
Future<UserLocationData?> obterLocalizacaoDispositivo() async {
  try {
    return await _capturarGpsInterno().timeout(
      const Duration(seconds: 6),
      onTimeout: () => null,
    );
  } catch (_) {
    return null;
  }
}

Future<UserLocationData?> _capturarGpsInterno() async {
  final servicoAtivo = await Geolocator.isLocationServiceEnabled();
  if (!servicoAtivo) return null;

  var permissao = await Geolocator.checkPermission();
  if (permissao == LocationPermission.denied) {
    permissao = await Geolocator.requestPermission();
  }
  if (permissao == LocationPermission.denied ||
      permissao == LocationPermission.deniedForever) {
    return null;
  }

  final pos = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.medium,
      timeLimit: Duration(seconds: 5),
    ),
  );
  return UserLocationData(
    latitude: pos.latitude,
    longitude: pos.longitude,
    rotulo: 'Sua localização atual',
    origem: 'gps',
  );
}

/// Provider de captura de GPS (pode ser substituído em testes de widget).
final userLocationFetcherProvider =
    Provider<Future<UserLocationData?> Function()>(
      (ref) => obterLocalizacaoDispositivo,
    );

/// Provider opcional para substituir o TileProvider do mapa em testes sem rede.
final mapTileProviderOverrideProvider = Provider<TileProvider?>((ref) => null);
