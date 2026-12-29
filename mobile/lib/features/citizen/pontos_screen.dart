import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/geo_utils.dart';
import '../../data/citizen/citizen_data.dart';
import '../../shared/widgets/app_back_button.dart';
import 'citizen_controller.dart';
import 'widgets/citizen_states.dart';
import 'widgets/collection_point_card.dart';
import 'widgets/ponto_detail_sheet.dart';
import 'widgets/ponto_recommendation_strip.dart';
import 'widgets/pontos_map_view.dart';

class PontosScreen extends ConsumerStatefulWidget {
  const PontosScreen({this.selectionMode = false, this.selectedId, super.key});
  final bool selectionMode;
  final String? selectedId;

  @override
  ConsumerState<PontosScreen> createState() => _PontosScreenState();
}

class _PontosScreenState extends ConsumerState<PontosScreen> {
  static const _radiusOptions = <double?>[5, 10, 25, 50, null];

  final _search = TextEditingController();
  final _mapKey = GlobalKey<PontosMapViewState>();

  UserLocationData? _userLocation;
  bool _locatingGps = false;
  bool _gpsTried = false;
  double? _radiusKm = 25;
  bool _onlyOpen = false;
  String? _focusedPointId;

  @override
  void initState() {
    super.initState();
    _focusedPointId = widget.selectedId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _carregarGps(silent: true));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _carregarGps({bool silent = false}) async {
    if (_locatingGps) return;
    setState(() => _locatingGps = true);
    final fetcher = ref.read(userLocationFetcherProvider);
    final loc = await fetcher();
    if (!mounted) return;
    setState(() {
      _locatingGps = false;
      _gpsTried = true;
      if (loc != null) {
        _userLocation = loc;
      }
    });
    if (loc == null && !silent && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível acessar o GPS. Você pode informar seu CEP para ver os pontos no seu raio.',
          ),
        ),
      );
    }
  }

  Future<void> _abrirDialogoCep() async {
    final cepCtrl = TextEditingController();
    String? erroLocal;
    bool buscando = false;

    final resultado = await showDialog<UserLocationData>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Definir localização por CEP'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Usaremos as coordenadas do CEP para calcular o raio e a distância até os pontos mais próximos.',
                style: TextStyle(fontSize: 13, color: AppColors.textLight),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: cepCtrl,
                keyboardType: TextInputType.number,
                maxLength: 9,
                decoration: InputDecoration(
                  labelText: 'CEP',
                  hintText: 'Ex.: 63040-000',
                  counterText: '',
                  errorText: erroLocal,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: buscando ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: buscando
                  ? null
                  : () async {
                      final digitos = cepCtrl.text.replaceAll(RegExp(r'\D'), '');
                      if (digitos.length != 8) {
                        setDialogState(() => erroLocal = 'Informe um CEP com 8 dígitos.');
                        return;
                      }
                      setDialogState(() {
                        buscando = true;
                        erroLocal = null;
                      });
                      try {
                        final end = await ref
                            .read(citizenRepositoryProvider)
                            .consultarCep(digitos);
                        if (end.latitude == null || end.longitude == null) {
                          setDialogState(() {
                            buscando = false;
                            erroLocal = 'Não encontramos coordenadas para este CEP.';
                          });
                          return;
                        }
                        final cidade = [
                          if (end.bairro.isNotEmpty) end.bairro,
                          if (end.cidade.isNotEmpty) end.cidade,
                        ].join(', ');
                        final rotulo = cidade.isNotEmpty
                            ? cidade
                            : 'CEP ${digitos.substring(0, 5)}-${digitos.substring(5)}';
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop(
                            UserLocationData(
                              latitude: end.latitude!,
                              longitude: end.longitude!,
                              rotulo: rotulo,
                              origem: 'cep',
                            ),
                          );
                        }
                      } catch (error) {
                        setDialogState(() {
                          buscando = false;
                          erroLocal = error is ApiException
                              ? error.mensagem
                              : 'Não foi possível consultar o CEP.';
                        });
                      }
                    },
              child: buscando
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
    cepCtrl.dispose();

    if (resultado != null && mounted) {
      setState(() => _userLocation = resultado);
    }
  }

  void _select(PontoColetaData point) {
    if (widget.selectionMode) {
      Navigator.of(context).pop(point);
    } else {
      context.push(
        Uri(
          path: '/solicitacoes/nova',
          queryParameters: {'tipo': 'entrega_ponto', 'pontoId': point.id},
        ).toString(),
      );
    }
  }

  Future<void> _openDetails(PontoColetaData point) async {
    setState(() => _focusedPointId = point.id);
    _mapKey.currentState?.focusPoint(point);
    await showPontoDetailSheet(
      context,
      point: point,
      selected: point.id == widget.selectedId,
      selectionMode: widget.selectionMode,
      onSelect: () => _select(point),
    );
  }

  List<PontoColetaData> _enriquecerComDistancia(List<PontoColetaData> raw) {
    final loc = _userLocation;
    if (loc == null) return raw;
    return raw.map((p) {
      if (!p.temCoordenadas) return p;
      final km = distanciaHaversineKm(
        loc.latitude,
        loc.longitude,
        p.latitude!,
        p.longitude!,
      );
      return p.copyWithDistancia(km);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        leading: widget.selectionMode
            ? const BackButton()
            : const AppBackButton(),
        toolbarHeight: 32 + MediaQuery.textScalerOf(context).scale(24),
        title: const Text(
          'Pontos próximos',
          maxLines: 2,
          softWrap: true,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
        ),
        backgroundColor: AppColors.surfaceSubtle,
      ),
      body: SafeArea(
        child: ref
            .watch(pontosColetaProvider)
            .when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => CitizenError(
                error: error,
                onRetry: () => ref.invalidate(pontosColetaProvider),
              ),
              data: (rawPoints) {
                final enriched = _enriquecerComDistancia(rawPoints);
                final query = _search.text.trim().toLowerCase();
                final hasUserLoc = _userLocation != null;

                // 1. Filtra por texto de busca
                final byQuery = enriched
                    .where(
                      (p) => '${p.nome} ${p.empresa} ${p.endereco}'
                          .toLowerCase()
                          .contains(query),
                    )
                    .toList();

                // 2. Filtra pelo raio selecionado (quando há localização do usuário)
                final byRadius = (hasUserLoc && _radiusKm != null)
                    ? byQuery
                          .where(
                            (p) =>
                                p.distanciaKm == null ||
                                p.distanciaKm! <= _radiusKm!,
                          )
                          .toList()
                    : byQuery;
                final foraDoRaio = byQuery.length - byRadius.length;

                // 3. Filtra por "Abertos agora" se ativado
                final filtered = _onlyOpen
                    ? byRadius.where((p) => !p.fechadoAgora).toList()
                    : byRadius;

                // 4. Lista principal ordenada por PROXIMIDADE (abertos primeiro -> mais próximos)
                final proximos = [...filtered]
                  ..sort((a, b) {
                    if (a.fechadoAgora != b.fechadoAgora) {
                      return a.fechadoAgora ? 1 : -1;
                    }
                    if (a.distanciaKm != null && b.distanciaKm != null) {
                      final cmpDist = a.distanciaKm!.compareTo(b.distanciaKm!);
                      if (cmpDist != 0) return cmpDist;
                    } else if (a.distanciaKm != null) {
                      return -1;
                    } else if (b.distanciaKm != null) {
                      return 1;
                    }
                    final cmpPlan = b.destaqueNivel.compareTo(a.destaqueNivel);
                    if (cmpPlan != 0) return cmpPlan;
                    return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
                  });

                // 5. Recomendações priorizadas pelo PLANO (Enterprise > Professional) dentro do raio
                final recomendados = filtered
                    .where((p) => p.destaqueAtivo)
                    .toList()
                  ..sort((a, b) {
                    if (a.fechadoAgora != b.fechadoAgora) {
                      return a.fechadoAgora ? 1 : -1;
                    }
                    final cmpPlan = b.destaqueNivel.compareTo(a.destaqueNivel);
                    if (cmpPlan != 0) return cmpPlan;
                    if (a.distanciaKm != null && b.distanciaKm != null) {
                      final cmpDist = a.distanciaKm!.compareTo(b.distanciaKm!);
                      if (cmpDist != 0) return cmpDist;
                    }
                    final cmpNota = b.notaMedia.compareTo(a.notaMedia);
                    if (cmpNota != 0) return cmpNota;
                    return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
                  });

                final hasGeoPoints = enriched.any((p) => p.temCoordenadas);

                return RefreshIndicator(
                  onRefresh: () async {
                    final refreshed = ref.refresh(pontosColetaProvider.future);
                    await refreshed;
                    if (_userLocation?.origem == 'gps') {
                      await _carregarGps(silent: true);
                    }
                  },
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Barra de localização (GPS / CEP)
                            _LocationBar(
                              location: _userLocation,
                              locating: _locatingGps,
                              gpsTried: _gpsTried,
                              onRequestGps: () => _carregarGps(silent: false),
                              onPickCep: _abrirDialogoCep,
                              onClearLocation: _userLocation == null
                                  ? null
                                  : () => setState(() => _userLocation = null),
                            ),
                            const SizedBox(height: 12),

                            // Mapa interativo gratuito (OpenStreetMap / CARTO)
                            if (hasGeoPoints) ...[
                              PontosMapView(
                                key: _mapKey,
                                points: filtered,
                                userLocation: _userLocation,
                                radiusKm: hasUserLoc ? _radiusKm : null,
                                selectedPointId: _focusedPointId,
                                locatingGps: _locatingGps,
                                onRequestGps: () => _carregarGps(silent: false),
                                onPinTap: _openDetails,
                              ),
                              const SizedBox(height: 14),
                            ],

                            // Campo de busca
                            TextField(
                              controller: _search,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                hintText: 'Buscar por nome ou bairro',
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: query.isEmpty
                                    ? null
                                    : IconButton(
                                        tooltip: 'Limpar busca',
                                        icon: const Icon(Icons.close),
                                        onPressed: () =>
                                            setState(_search.clear),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Chips de raio e filtro "Abertos agora"
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (hasUserLoc)
                                  for (final r in _radiusOptions)
                                    ChoiceChip(
                                      label: Text(
                                        r == null ? 'Todos' : '${r.toInt()} km',
                                      ),
                                      selected: _radiusKm == r,
                                      onSelected: (_) =>
                                          setState(() => _radiusKm = r),
                                    ),
                                FilterChip(
                                  label: const Text(
                                    'Abertos',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  selected: _onlyOpen,
                                  onSelected: (v) =>
                                      setState(() => _onlyOpen = v),
                                ),
                              ],
                            ),

                            // Aviso inteligente se houver pontos fora do raio atual
                            if (foraDoRaio > 0) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.secondary,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  alignment: WrapAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      proximos.isEmpty
                                          ? 'Nenhum ponto dentro de ${_radiusKm?.toInt()} km ($foraDoRaio mais distante${foraDoRaio == 1 ? '' : 's'}).'
                                          : '+$foraDoRaio ponto${foraDoRaio == 1 ? '' : 's'} fora do raio de ${_radiusKm?.toInt()} km.',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.primaryDark,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        minimumSize: const Size(0, 30),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: () =>
                                          setState(() => _radiusKm = null),
                                      child: const Text('Ver todos'),
                                    ),
                                  ],
                                ),
                              ),
                            ],

                            // Seção 1: Recomendações por plano (logo abaixo do mapa)
                            if (recomendados.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              PontoRecommendationStrip(
                                points: recomendados,
                                selectedPointId: _focusedPointId,
                                onTapPoint: _openDetails,
                              ),
                            ],

                            const SizedBox(height: 22),

                            // Seção 2: Todos os pontos por ordem de proximidade
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                Text(
                                  hasUserLoc
                                      ? 'Mais próximos de você (${proximos.length})'
                                      : 'Pontos de coleta (${proximos.length})',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                if (hasUserLoc)
                                  Text(
                                    _radiusKm == null
                                        ? 'Por proximidade'
                                        : 'Raio de ${_radiusKm!.toInt()} km',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textLight,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            if (proximos.isEmpty)
                              CitizenEmpty(
                                message: rawPoints.isEmpty
                                    ? 'Nenhum ponto de coleta está disponível no momento.'
                                    : (_onlyOpen && byRadius.isNotEmpty)
                                    ? 'Nenhum ponto aberto neste momento dentro dos filtros atuais.'
                                    : 'Nenhum ponto encontrado. Tente outro nome ou bairro.',
                              ),
                            for (final point in proximos)
                              CollectionPointCard(
                                point: point,
                                selected: point.id == widget.selectedId,
                                onSelect: () => _select(point),
                                onOpenDetails: () => _openDetails(point),
                              ),
                            if (!widget.selectionMode) ...[
                              const SizedBox(height: 6),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    context.push('/solicitacoes/nova'),
                                icon: const Icon(Icons.home_outlined),
                                label: const Text(
                                  'Prefere que busquem em casa? Agendar coleta',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
      ),
    );
    return widget.selectionMode ? scaffold : AppBackScope(child: scaffold);
  }
}

class _LocationBar extends StatelessWidget {
  const _LocationBar({
    required this.location,
    required this.locating,
    required this.gpsTried,
    required this.onRequestGps,
    required this.onPickCep,
    this.onClearLocation,
  });

  final UserLocationData? location;
  final bool locating;
  final bool gpsTried;
  final VoidCallback onRequestGps;
  final VoidCallback onPickCep;
  final VoidCallback? onClearLocation;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              location != null ? LucideIcons.navigation : LucideIcons.mapPin,
              size: 16,
              color: location != null
                  ? AppColors.primary
                  : AppColors.textLight,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                locating
                    ? 'Obtendo sua localização...'
                    : (location?.rotulo ??
                          (gpsTried
                              ? 'Localização não ativada'
                              : 'Ative o GPS para ordenar por distância')),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textDark,
                ),
              ),
            ),
            if (onClearLocation != null)
              IconButton(
                tooltip: 'Remover localização',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                padding: EdgeInsets.zero,
                onPressed: onClearLocation,
                icon: const Icon(Icons.close, size: 16),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: locating ? null : onRequestGps,
              icon: const Icon(Icons.my_location, size: 14),
              label: Text(location?.origem == 'gps' ? 'Atualizar GPS' : 'Usar GPS'),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: onPickCep,
              icon: const Icon(LucideIcons.search, size: 13),
              label: const Text('Informar CEP'),
            ),
          ],
        ),
      ],
    ),
  );
}
