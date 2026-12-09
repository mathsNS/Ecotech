import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_providers.dart';
import '../../data/finance/doacao_data.dart';
import '../../data/finance/finance_data.dart';
import '../../data/finance/finance_repository.dart';

final financeRepositoryProvider = Provider<FinanceRepository>(
  (ref) => FinanceRepository(apiClient: ref.watch(apiClientProvider)),
);

final carteiraProvider = FutureProvider<CarteiraData>(
  (ref) => ref.read(financeRepositoryProvider).buscarCarteira(),
);

final doacoesProvider = FutureProvider<PainelDoacoesData>(
  (ref) => ref.read(financeRepositoryProvider).buscarDoacoes(),
);

class PeriodoRelatorio {
  const PeriodoRelatorio({this.inicio, this.fim});

  final DateTime? inicio;
  final DateTime? fim;

  @override
  bool operator ==(Object other) =>
      other is PeriodoRelatorio && other.inicio == inicio && other.fim == fim;

  @override
  int get hashCode => Object.hash(inicio, fim);
}

final relatorioProvider =
    FutureProvider.family<RelatorioData, PeriodoRelatorio>(
      (ref, periodo) => ref
          .read(financeRepositoryProvider)
          .buscarRelatorio(inicio: periodo.inicio, fim: periodo.fim),
    );
