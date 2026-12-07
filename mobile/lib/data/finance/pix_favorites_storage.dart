import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Chave Pix favorita salva localmente pelo usuário.
class PixFavoriteKey {
  const PixFavoriteKey({
    required this.tipo,
    required this.chave,
    this.apelido = '',
  });

  final String tipo; // cpf | email | telefone | aleatoria
  final String chave;
  final String apelido;

  String get rotuloTipo => switch (tipo) {
    'cpf' => 'CPF',
    'email' => 'E-mail',
    'telefone' => 'Telefone',
    _ => 'Aleatória',
  };

  Map<String, dynamic> toJson() => {
    'tipo': tipo,
    'chave': chave,
    'apelido': apelido,
  };

  factory PixFavoriteKey.fromJson(Map<String, dynamic> json) => PixFavoriteKey(
    tipo: (json['tipo'] as String?) ?? 'aleatoria',
    chave: (json['chave'] as String?) ?? '',
    apelido: (json['apelido'] as String?) ?? '',
  );
}

/// Armazena chaves Pix favoritas no dispositivo com fallback em memória.
class PixFavoritesStorage {
  PixFavoritesStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'ecotech_pix_favoritas_v1';
  final FlutterSecureStorage _storage;
  List<PixFavoriteKey>? _cache;

  Future<List<PixFavoriteKey>> listar() async {
    if (_cache != null) return List.unmodifiable(_cache!);
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) {
        _cache = [];
        return const [];
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      _cache = decoded
          .whereType<Map>()
          .map((e) => PixFavoriteKey.fromJson(Map<String, dynamic>.from(e)))
          .where((k) => k.chave.trim().isNotEmpty)
          .toList();
      return List.unmodifiable(_cache!);
    } catch (_) {
      return List.unmodifiable(_cache ?? const []);
    }
  }

  Future<List<PixFavoriteKey>> salvar(PixFavoriteKey item) async {
    final chaveLimpa = item.chave.trim();
    if (chaveLimpa.isEmpty) return listar();
    final atuais = [...await listar()];
    atuais.removeWhere((e) => e.chave.trim() == chaveLimpa);
    atuais.insert(
      0,
      PixFavoriteKey(
        tipo: item.tipo,
        chave: chaveLimpa,
        apelido: item.apelido.trim(),
      ),
    );
    final limitadas = atuais.take(6).toList();
    _cache = limitadas;
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode(limitadas.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // Fallback seguro em memória (ex.: testes).
    }
    return List.unmodifiable(limitadas);
  }

  Future<List<PixFavoriteKey>> remover(String chave) async {
    final atuais = [...await listar()]
      ..removeWhere((e) => e.chave.trim() == chave.trim());
    _cache = atuais;
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode(atuais.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // Fallback seguro em memória.
    }
    return List.unmodifiable(atuais);
  }
}
