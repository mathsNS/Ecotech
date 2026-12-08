import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../data/catalog/catalogo_data.dart';
import '../../data/catalog/catalogo_repository.dart';
import '../../shared/widgets/app_controls.dart';
import '../../shared/widgets/app_motion.dart';

/// Abre o simulador de estimativa de valor de um modelo ou subcategoria.
Future<void> showSimuladorCatalogoSheet(
  BuildContext context, {
  required String titulo,
  required String categoria,
  required String categoriaLabel,
  required String subcategoria,
  required String subcategoriaTitulo,
  required double pesoMedioKg,
  required FaixaValoresCatalogo faixaValores,
  required List<EstadoConservacaoCatalogo> estados,
  required String avisoEstimativa,
  bool permitirDescartar = true,
  String? nomeSugerido,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.background,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
  ),
  builder: (_) => _SimuladorCatalogoSheet(
    titulo: titulo,
    categoria: categoria,
    categoriaLabel: categoriaLabel,
    subcategoria: subcategoria,
    subcategoriaTitulo: subcategoriaTitulo,
    pesoMedioKg: pesoMedioKg,
    faixaValores: faixaValores,
    estados: estados,
    avisoEstimativa: avisoEstimativa,
    permitirDescartar: permitirDescartar,
    nomeSugerido: nomeSugerido,
  ),
);

class _SimuladorCatalogoSheet extends StatefulWidget {
  const _SimuladorCatalogoSheet({
    required this.titulo,
    required this.categoria,
    required this.categoriaLabel,
    required this.subcategoria,
    required this.subcategoriaTitulo,
    required this.pesoMedioKg,
    required this.faixaValores,
    required this.estados,
    required this.avisoEstimativa,
    required this.permitirDescartar,
    this.nomeSugerido,
  });

  final String titulo;
  final String categoria;
  final String categoriaLabel;
  final String subcategoria;
  final String subcategoriaTitulo;
  final double pesoMedioKg;
  final FaixaValoresCatalogo faixaValores;
  final List<EstadoConservacaoCatalogo> estados;
  final String avisoEstimativa;
  final bool permitirDescartar;
  final String? nomeSugerido;

  @override
  State<_SimuladorCatalogoSheet> createState() =>
      _SimuladorCatalogoSheetState();
}

class _SimuladorCatalogoSheetState extends State<_SimuladorCatalogoSheet> {
  String _estadoSelecionado = 'funcionando';

  @override
  Widget build(BuildContext context) {
    final valorEstimado = widget.faixaValores.valorParaEstado(
      _estadoSelecionado,
    );
    final estadoAtual = widget.estados.firstWhere(
      (e) => e.codigo == _estadoSelecionado,
      orElse: () => const EstadoConservacaoCatalogo(
        codigo: 'funcionando',
        titulo: 'Funcionando',
        multiplicador: 1.0,
        resumo: '',
      ),
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.categoriaLabel} · ${widget.subcategoriaTitulo}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.titulo,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Peso médio de referência: ${AppFormatters.numero(widget.pesoMedioKg, casas: 2)} kg',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textLight),
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              decoration: BoxDecoration(
                color: AppColors.secondary.withValues(alpha: .65),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Estimativa · ${estadoAtual.titulo}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    AppFormatters.moeda(valorEstimado),
                    key: const Key('simulador_valor_estimado'),
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.8,
                      color: AppColors.primaryDark,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (estadoAtual.resumo.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      estadoAtual.resumo,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: AppColors.textLight,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Selecione o estado de conservação',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 10),
            for (final estado in widget.estados) ...[
              _EstadoOptionRow(
                estado: estado,
                valor: widget.faixaValores.valorParaEstado(estado.codigo),
                selecionado: _estadoSelecionado == estado.codigo,
                onTap: () =>
                    setState(() => _estadoSelecionado = estado.codigo),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    LucideIcons.info,
                    size: 14,
                    color: AppColors.textLight,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    widget.avisoEstimativa,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.4,
                      color: AppColors.textLight,
                    ),
                  ),
                ),
              ],
            ),
            if (widget.permitirDescartar) ...[
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  key: const Key('simulador_btn_descartar'),
                  onPressed: () {
                    final uri = Uri(
                      path: '/solicitacoes/nova',
                      queryParameters: {
                        'categoria': widget.categoria,
                        'subcategoria': widget.subcategoria,
                        if ((widget.nomeSugerido ?? '').isNotEmpty)
                          'nome': widget.nomeSugerido!,
                        'peso': widget.pesoMedioKg.toString(),
                      },
                    );
                    Navigator.pop(context);
                    context.push(uri.toString());
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(LucideIcons.recycle, size: 18),
                  label: const Text(
                    'Descartar este aparelho',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EstadoOptionRow extends StatelessWidget {
  const _EstadoOptionRow({
    required this.estado,
    required this.valor,
    required this.selecionado,
    required this.onTap,
  });

  final EstadoConservacaoCatalogo estado;
  final double valor;
  final bool selecionado;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppTapScale(
    key: Key('simulador_estado_${estado.codigo}'),
    onTap: onTap,
    scale: 0.985,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: selecionado ? AppColors.primary : AppColors.canvas,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            selecionado ? LucideIcons.circleDot : LucideIcons.circle,
            size: 16,
            color: selecionado ? Colors.white : AppColors.textLight,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              estado.titulo,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: selecionado ? Colors.white : AppColors.textDark,
              ),
            ),
          ),
          Text(
            AppFormatters.moeda(valor),
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: selecionado ? Colors.white : AppColors.primaryDark,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Bottom sheet reutilizável de busca de modelo + guia de classificação.
///
/// Quando [permitirSelecao] é `true` (Nova Solicitação), retorna
/// [CatalogoSelecaoDispositivo] ao tocar em um modelo ou subcategoria.
/// Quando `false` (referência na avaliação da Empresa), funciona em modo consulta.
Future<CatalogoSelecaoDispositivo?> showGuiaClassificacaoSheet(
  BuildContext context, {
  String categoriaInicial = '',
  String subcategoriaDestaque = '',
  bool permitirSelecao = true,
}) => showModalBottomSheet<CatalogoSelecaoDispositivo>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.background,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
  ),
  builder: (_) => _GuiaClassificacaoSheet(
    categoriaInicial: categoriaInicial,
    subcategoriaDestaque: subcategoriaDestaque,
    permitirSelecao: permitirSelecao,
  ),
);

enum _GuiaAba { modelos, categorias, estados }

class _GuiaClassificacaoSheet extends ConsumerStatefulWidget {
  const _GuiaClassificacaoSheet({
    required this.categoriaInicial,
    required this.subcategoriaDestaque,
    required this.permitirSelecao,
  });

  final String categoriaInicial;
  final String subcategoriaDestaque;
  final bool permitirSelecao;

  @override
  ConsumerState<_GuiaClassificacaoSheet> createState() =>
      _GuiaClassificacaoSheetState();
}

class _GuiaClassificacaoSheetState
    extends ConsumerState<_GuiaClassificacaoSheet> {
  final _busca = TextEditingController();
  late _GuiaAba _aba;
  late String _categoria;

  @override
  void initState() {
    super.initState();
    _aba = widget.permitirSelecao ? _GuiaAba.modelos : _GuiaAba.categorias;
    _categoria = widget.categoriaInicial;
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asyncCatalogo = ref.watch(catalogoProdutosProvider);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    final termo = _busca.text.trim().toLowerCase();

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.permitirSelecao
                  ? 'Buscar modelo ou classificar'
                  : 'Guia de classificação técnica',
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.permitirSelecao
                  ? 'Toque em um modelo para preencher automaticamente ou compare as categorias.'
                  : 'Referência de critérios por subcategoria e estado de conservação.',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textLight,
              ),
            ),
            const SizedBox(height: 14),
            AppPillSegment<_GuiaAba>(
              selected: _aba,
              onChanged: (nova) => setState(() => _aba = nova),
              options: [
                if (widget.permitirSelecao)
                  const AppSegmentOption(
                    value: _GuiaAba.modelos,
                    label: 'Modelos',
                  ),
                const AppSegmentOption(
                  value: _GuiaAba.categorias,
                  label: 'Categorias',
                ),
                const AppSegmentOption(
                  value: _GuiaAba.estados,
                  label: 'Estados',
                ),
              ],
            ),
            if (_aba != _GuiaAba.estados) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('guia_campo_busca'),
                controller: _busca,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Ex.: Nitro 5, Galaxy A54, iPhone 13, Geladeira...',
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  suffixIcon: termo.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () => setState(() => _busca.clear()),
                          icon: const Icon(LucideIcons.x, size: 16),
                        ),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final cat in const [
                      ('', 'Todos'),
                      ('celular', 'Celulares'),
                      ('computador', 'Computadores'),
                      ('eletrodomestico', 'Eletrodomésticos'),
                    ]) ...[
                      ChoiceChip(
                        label: Text(cat.$2),
                        selected: _categoria == cat.$1,
                        onSelected: (_) => setState(() => _categoria = cat.$1),
                        showCheckmark: false,
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.canvas,
                        side: BorderSide.none,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _categoria == cat.$1
                              ? Colors.white
                              : AppColors.textDark,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: asyncCatalogo.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Não foi possível carregar o guia agora.',
                        style: TextStyle(color: AppColors.textLight),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: () =>
                            ref.invalidate(catalogoProdutosProvider),
                        child: const Text('Tentar novamente'),
                      ),
                    ],
                  ),
                ),
                data: (catalogo) {
                  if (_aba == _GuiaAba.estados) {
                    return ListView.separated(
                      itemCount: catalogo.estadosConservacao.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final est = catalogo.estadosConservacao[idx];
                        final pct = est.multiplicador > 0
                            ? '${(est.multiplicador * 100).round()}% da base'
                            : 'Valor mínimo sucata';
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.canvas,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      est.titulo,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textDark,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    pct,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                est.resumo,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  height: 1.4,
                                  color: AppColors.textLight,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  }

                  if (_aba == _GuiaAba.modelos) {
                    final modelos = catalogo.modelos.where((m) {
                      if (_categoria.isNotEmpty && m.categoria != _categoria) {
                        return false;
                      }
                      if (termo.isEmpty) return true;
                      final alvo =
                          '${m.nome} ${m.marca} ${m.subcategoriaTitulo} ${m.categoriaLabel}'
                              .toLowerCase();
                      return alvo.contains(termo);
                    }).toList();
                    if (modelos.isEmpty) {
                      return const Center(
                        child: Text(
                          'Nenhum modelo encontrado. Você pode escolher a categoria manualmente ou digitar o nome livremente.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textLight),
                        ),
                      );
                    }
                    return ListView.separated(
                      itemCount: modelos.length,
                      separatorBuilder: (_, _) => const Divider(
                        height: 1,
                        color: AppColors.divider,
                      ),
                      itemBuilder: (_, idx) {
                        final mod = modelos[idx];
                        return ListTile(
                          key: Key('guia_modelo_${mod.id}'),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          title: Text(
                            mod.nome,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textDark,
                            ),
                          ),
                          subtitle: Text(
                            '${mod.subcategoriaTitulo} · ~${AppFormatters.numero(mod.pesoMedioKg, casas: 2)} kg · ${AppFormatters.moeda(mod.faixaValores.sucata)} a ${AppFormatters.moeda(mod.faixaValores.funcionando)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textLight,
                            ),
                          ),
                          trailing: const Icon(
                            LucideIcons.chevronRight,
                            size: 16,
                            color: AppColors.textLight,
                          ),
                          onTap: () => Navigator.pop(
                            context,
                            CatalogoSelecaoDispositivo(
                              categoria: mod.categoria,
                              subcategoria: mod.subcategoria,
                              nome: mod.nome,
                              pesoMedioKg: mod.pesoMedioKg,
                            ),
                          ),
                        );
                      },
                    );
                  }

                  final subs = catalogo.subcategorias.where((s) {
                    if (_categoria.isNotEmpty && s.categoria != _categoria) {
                      return false;
                    }
                    if (termo.isEmpty) return true;
                    final alvo =
                        '${s.titulo} ${s.resumo} ${s.exemplos.join(' ')} ${s.criterios.join(' ')}'
                            .toLowerCase();
                    return alvo.contains(termo);
                  }).toList();
                  return ListView.separated(
                    itemCount: subs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final sub = subs[idx];
                      final destacada =
                          sub.subcategoria == widget.subcategoriaDestaque;
                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: destacada
                              ? AppColors.secondary.withValues(alpha: .65)
                              : AppColors.canvas,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    sub.titulo,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${AppFormatters.moeda(sub.faixaValores.sucata)} – ${AppFormatters.moeda(sub.faixaValores.funcionando)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              sub.resumo,
                              style: const TextStyle(
                                fontSize: 12,
                                height: 1.35,
                                color: AppColors.textLight,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final criterio in sub.criterios)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Text(
                                  '• $criterio',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textDark,
                                  ),
                                ),
                              ),
                            if (widget.permitirSelecao) ...[
                              const SizedBox(height: 10),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  key: Key('guia_escolher_${sub.subcategoria}'),
                                  onPressed: () => Navigator.pop(
                                    context,
                                    CatalogoSelecaoDispositivo(
                                      categoria: sub.categoria,
                                      subcategoria: sub.subcategoria,
                                      pesoMedioKg: sub.pesoMedioKg,
                                    ),
                                  ),
                                  child: const Text('Usar esta categoria'),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
