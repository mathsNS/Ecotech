import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/catalog/catalogo_data.dart';
import '../../data/catalog/catalogo_repository.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_controls.dart';
import '../../shared/widgets/app_motion.dart';
import '../../shared/widgets/app_states.dart';
import '../auth/auth_controller.dart';
import 'guia_classificacao_sheet.dart';

enum _CatalogoModo { modelos, guia }

class CatalogoScreen extends ConsumerStatefulWidget {
  const CatalogoScreen({super.key});

  @override
  ConsumerState<CatalogoScreen> createState() => _CatalogoScreenState();
}

class _CatalogoScreenState extends ConsumerState<CatalogoScreen> {
  final _busca = TextEditingController();
  String _categoria = '';
  _CatalogoModo _modo = _CatalogoModo.modelos;

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asyncCatalogo = ref.watch(catalogoProdutosProvider);
    final tipoUsuario = ref.watch(authControllerProvider).valueOrNull?.tipo;
    final ehCidadao = tipoUsuario == 'cidadao';
    final termo = _busca.text.trim().toLowerCase();

    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text(
            'Catálogo e guia',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        body: asyncCatalogo.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (erro, _) => AppErrorState(
            error: erro,
            fallbackMessage: 'Não foi possível carregar o catálogo.',
            onRetry: () => ref.invalidate(catalogoProdutosProvider),
          ),
          data: (catalogo) {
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

            final subcategorias = catalogo.subcategorias.where((s) {
              if (_categoria.isNotEmpty && s.categoria != _categoria) {
                return false;
              }
              if (termo.isEmpty) return true;
              final alvo =
                  '${s.titulo} ${s.resumo} ${s.exemplos.join(' ')} ${s.criterios.join(' ')}'
                      .toLowerCase();
              return alvo.contains(termo);
            }).toList();

            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () => ref.refresh(catalogoProdutosProvider.future),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 36),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ehCidadao
                                ? 'Consulte a categoria ideal do seu aparelho e simule o crédito estimado antes de agendar.'
                                : 'Referência oficial de subcategorias, exemplos de modelos e tabela de conservação.',
                            style: const TextStyle(
                              fontSize: 13.5,
                              height: 1.4,
                              color: AppColors.textLight,
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            key: const Key('catalogo_campo_busca'),
                            controller: _busca,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText:
                                  'Buscar modelo ou aparelho (ex.: Nitro 5, iPhone 13...)',
                              prefixIcon: const Icon(
                                LucideIcons.search,
                                size: 18,
                              ),
                              suffixIcon: termo.isEmpty
                                  ? null
                                  : IconButton(
                                      onPressed: () =>
                                          setState(() => _busca.clear()),
                                      icon: const Icon(LucideIcons.x, size: 16),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 12),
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
                                  _CatFilterChip(
                                    label: cat.$2,
                                    active: _categoria == cat.$1,
                                    onTap: () =>
                                        setState(() => _categoria = cat.$1),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          AppPillSegment<_CatalogoModo>(
                            selected: _modo,
                            onChanged: (novo) => setState(() => _modo = novo),
                            options: const [
                              AppSegmentOption(
                                value: _CatalogoModo.modelos,
                                label: 'Modelos e simulador',
                              ),
                              AppSegmentOption(
                                value: _CatalogoModo.guia,
                                label: 'Guia de categorias',
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          if (_modo == _CatalogoModo.modelos)
                            if (modelos.isEmpty)
                              const _EmptyCatalogCard()
                            else
                              Container(
                                decoration: BoxDecoration(
                                  color: AppColors.background,
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: AppShadows.card,
                                ),
                                child: Column(
                                  children: [
                                    for (var i = 0; i < modelos.length; i++) ...[
                                      _ModeloRow(
                                        modelo: modelos[i],
                                        onTap: () => showSimuladorCatalogoSheet(
                                          context,
                                          titulo: modelos[i].nome,
                                          categoria: modelos[i].categoria,
                                          categoriaLabel:
                                              modelos[i].categoriaLabel,
                                          subcategoria: modelos[i].subcategoria,
                                          subcategoriaTitulo:
                                              modelos[i].subcategoriaTitulo,
                                          pesoMedioKg: modelos[i].pesoMedioKg,
                                          faixaValores: modelos[i].faixaValores,
                                          estados: catalogo.estadosConservacao,
                                          avisoEstimativa:
                                              catalogo.avisoEstimativa,
                                          permitirDescartar: ehCidadao,
                                          nomeSugerido: modelos[i].nome,
                                        ),
                                      ),
                                      if (i < modelos.length - 1)
                                        const Divider(
                                          height: 1,
                                          indent: 16,
                                          endIndent: 16,
                                          color: AppColors.divider,
                                        ),
                                    ],
                                  ],
                                ),
                              )
                          else if (subcategorias.isEmpty)
                            const _EmptyCatalogCard()
                          else
                            Column(
                              children: [
                                for (final sub in subcategorias) ...[
                                  _SubcategoriaGuiaCard(
                                    sub: sub,
                                    onSimular: () => showSimuladorCatalogoSheet(
                                      context,
                                      titulo: sub.titulo,
                                      categoria: sub.categoria,
                                      categoriaLabel: sub.categoriaLabel,
                                      subcategoria: sub.subcategoria,
                                      subcategoriaTitulo: sub.titulo,
                                      pesoMedioKg: sub.pesoMedioKg,
                                      faixaValores: sub.faixaValores,
                                      estados: catalogo.estadosConservacao,
                                      avisoEstimativa: catalogo.avisoEstimativa,
                                      permitirDescartar: ehCidadao,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                              ],
                            ),
                          const SizedBox(height: 16),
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
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  catalogo.avisoEstimativa,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    height: 1.4,
                                    color: AppColors.textLight,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CatFilterChip extends StatelessWidget {
  const _CatFilterChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppTapScale(
    onTap: onTap,
    scale: 0.96,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: active ? AppColors.primary : AppColors.background,
        borderRadius: BorderRadius.circular(999),
        boxShadow: AppShadows.subtle,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: active ? Colors.white : AppColors.textDark,
        ),
      ),
    ),
  );
}

class _ModeloRow extends StatelessWidget {
  const _ModeloRow({required this.modelo, required this.onTap});

  final ModeloCatalogo modelo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = switch (modelo.categoria) {
      'computador' => LucideIcons.laptop,
      'eletrodomestico' => LucideIcons.refrigerator,
      _ => LucideIcons.smartphone,
    };
    return InkWell(
      key: Key('catalogo_modelo_${modelo.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.secondary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 19, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    modelo.nome,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${modelo.subcategoriaTitulo} · ~${AppFormatters.numero(modelo.pesoMedioKg, casas: 2)} kg',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textLight,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'até ${AppFormatters.moeda(modelo.faixaValores.funcionando)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'mín. ${AppFormatters.moeda(modelo.faixaValores.sucata)}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textLight,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SubcategoriaGuiaCard extends StatelessWidget {
  const _SubcategoriaGuiaCard({required this.sub, required this.onSimular});

  final SubcategoriaCatalogo sub;
  final VoidCallback onSimular;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(20),
      boxShadow: AppShadows.card,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sub.categoriaLabel,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub.titulo,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '~${AppFormatters.numero(sub.pesoMedioKg, casas: 1)} kg',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          sub.resumo,
          style: const TextStyle(
            fontSize: 12.5,
            height: 1.4,
            color: AppColors.textLight,
          ),
        ),
        const SizedBox(height: 12),
        for (final criterio in sub.criterios)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '•  ',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Expanded(
                  child: Text(
                    criterio,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        const Divider(height: 1, color: AppColors.divider),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                '${AppFormatters.moeda(sub.faixaValores.sucata)} a ${AppFormatters.moeda(sub.faixaValores.funcionando)}',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
            TextButton.icon(
              key: Key('catalogo_simular_${sub.subcategoria}'),
              onPressed: onSimular,
              icon: const Icon(LucideIcons.calculator, size: 15),
              label: const Text('Simular'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _EmptyCatalogCard extends StatelessWidget {
  const _EmptyCatalogCard();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(20),
      boxShadow: AppShadows.subtle,
    ),
    child: const Column(
      children: [
        Icon(LucideIcons.searchX, size: 28, color: AppColors.textLight),
        SizedBox(height: 10),
        Text(
          'Nenhum aparelho encontrado para essa busca.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textDark,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Você pode abrir a aba "Guia de categorias" ou informar qualquer modelo livremente na solicitação.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, color: AppColors.textLight),
        ),
      ],
    ),
  );
}
