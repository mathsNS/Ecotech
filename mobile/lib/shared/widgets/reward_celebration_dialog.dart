import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/dashboard/dashboard_data.dart';

/// Persiste os IDs de entregas cuja recompensa já foi celebrada ao cidadão.
class RewardCelebrationStorage {
  RewardCelebrationStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'ecotech_recompensas_celebradas_v1';
  final FlutterSecureStorage _storage;
  Set<String>? _cache;

  Future<Set<String>> listarCelebradas() async {
    if (_cache != null) return Set.unmodifiable(_cache!);
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) {
        _cache = <String>{};
        return const {};
      }
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _cache = decoded.map((e) => e.toString()).toSet();
        return Set.unmodifiable(_cache!);
      }
    } catch (_) {
      // Fallback seguro em memória.
    }
    _cache = <String>{};
    return const {};
  }

  Future<void> marcarCelebrada(String entregaId) async {
    final atual = {...await listarCelebradas(), entregaId};
    _cache = atual;
    try {
      await _storage.write(key: _key, value: jsonEncode(atual.toList()));
    } catch (_) {
      // Ignora erro de storage em ambiente de teste.
    }
  }
}

final rewardCelebrationStorageProvider = Provider<RewardCelebrationStorage>(
  (ref) => RewardCelebrationStorage(),
);

/// Verifica se uma entrega concluída é recente (últimos 14 dias) para celebrar.
bool entregaElegivelParaCelebracao(EntregaResumo entrega, {DateTime? agora}) {
  if (entrega.id.isEmpty || entrega.valor <= 0) return false;
  final norm = entrega.status.toLowerCase();
  if (norm != 'finalizado' && norm != 'pago') return false;
  final parsed = DateTime.tryParse(entrega.data);
  if (parsed == null) return false;
  final ref = agora ?? DateTime.now();
  return ref.difference(parsed).inDays.abs() <= 14;
}

/// Pop-up celebratório quando o cidadão recebe o crédito de um descarte.
Future<void> showRewardCelebrationDialog(
  BuildContext context, {
  required EntregaResumo entrega,
}) => showDialog<void>(
  context: context,
  builder: (dialogCtx) => Dialog(
    backgroundColor: AppColors.background,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 74,
            height: 74,
            decoration: const BoxDecoration(
              color: AppColors.goldSoft,
              shape: BoxShape.circle,
              boxShadow: AppShadows.subtle,
            ),
            child: const Icon(
              LucideIcons.partyPopper,
              size: 36,
              color: AppColors.goldText,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Recompensa recebida!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.secondary,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '+ ${AppFormatters.moeda(entrega.valor)} creditados',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.primaryDark,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Seu descarte com ${entrega.empresa} foi concluído! Continue reciclando com a EcoTech para acumular mais saldo e EcoPoints.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: AppColors.textLight,
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('recompensa_ver_carteira_btn'),
              onPressed: () {
                Navigator.pop(dialogCtx);
                context.go('/carteira');
              },
              icon: const Icon(LucideIcons.wallet, size: 18),
              label: const Text('Ver na carteira'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              key: const Key('recompensa_continuar_btn'),
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Continuar'),
            ),
          ),
        ],
      ),
    ),
  ),
);
