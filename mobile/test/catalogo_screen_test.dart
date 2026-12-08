import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ecotech_mobile/core/theme/app_theme.dart';
import 'package:ecotech_mobile/data/catalog/catalogo_data.dart';
import 'package:ecotech_mobile/data/catalog/catalogo_repository.dart';
import 'package:ecotech_mobile/features/catalog/catalogo_screen.dart';

const _catalogoFake = CatalogoProdutosData(
  avisoEstimativa:
      'Valores de referência baseados na tabela oficial. O crédito final depende da conferência presencial.',
  estadosConservacao: [
    EstadoConservacaoCatalogo(
      codigo: 'funcionando',
      titulo: 'Funcionando',
      multiplicador: 1.0,
      resumo: 'Liga normalmente e sem avarias graves.',
    ),
    EstadoConservacaoCatalogo(
      codigo: 'defeito_leve',
      titulo: 'Defeito leve',
      multiplicador: 0.4,
      resumo: 'Pequenos defeitos como bateria viciada.',
    ),
    EstadoConservacaoCatalogo(
      codigo: 'defeito_grave',
      titulo: 'Defeito grave',
      multiplicador: 0.15,
      resumo: 'Não liga ou tela quebrada.',
    ),
    EstadoConservacaoCatalogo(
      codigo: 'sucata',
      titulo: 'Sucata / Reciclagem',
      multiplicador: 0.0,
      resumo: 'Destinado à reciclagem de materiais.',
    ),
  ],
  subcategorias: [
    SubcategoriaCatalogo(
      subcategoria: 'notebook_gamer',
      categoria: 'computador',
      categoriaLabel: 'Computador',
      titulo: 'Notebook Gamer / Workstation',
      resumo: 'Notebooks com placa de vídeo dedicada GTX/RTX.',
      criterios: ['GPU dedicada RTX/GTX', 'Peso típico acima de 2,2 kg'],
      exemplos: ['Acer Nitro 5', 'Dell G15'],
      pesoMedioKg: 2.5,
      faixaValores: FaixaValoresCatalogo(
        sucata: 50,
        defeitoGrave: 450,
        defeitoLeve: 1200,
        funcionando: 3000,
      ),
    ),
    SubcategoriaCatalogo(
      subcategoria: 'iphone',
      categoria: 'celular',
      categoriaLabel: 'Celular / Smartphone',
      titulo: 'iPhone (Apple)',
      resumo: 'Smartphones Apple iPhone.',
      criterios: ['Sistema iOS', 'Remover iCloud antes da entrega'],
      exemplos: ['iPhone 13'],
      pesoMedioKg: 0.19,
      faixaValores: FaixaValoresCatalogo(
        sucata: 20,
        defeitoGrave: 375,
        defeitoLeve: 1000,
        funcionando: 2500,
      ),
    ),
  ],
  modelos: [
    ModeloCatalogo(
      id: 'mod-nitro5',
      nome: 'Acer Nitro 5',
      marca: 'Acer',
      categoria: 'computador',
      categoriaLabel: 'Computador',
      subcategoria: 'notebook_gamer',
      subcategoriaTitulo: 'Notebook Gamer / Workstation',
      pesoMedioKg: 2.5,
      faixaValores: FaixaValoresCatalogo(
        sucata: 50,
        defeitoGrave: 450,
        defeitoLeve: 1200,
        funcionando: 3000,
      ),
    ),
    ModeloCatalogo(
      id: 'mod-ip13',
      nome: 'Apple iPhone 13',
      marca: 'Apple',
      categoria: 'celular',
      categoriaLabel: 'Celular / Smartphone',
      subcategoria: 'iphone',
      subcategoriaTitulo: 'iPhone (Apple)',
      pesoMedioKg: 0.17,
      faixaValores: FaixaValoresCatalogo(
        sucata: 20,
        defeitoGrave: 375,
        defeitoLeve: 1000,
        funcionando: 2500,
      ),
    ),
  ],
);

void main() {
  testWidgets(
    'catálogo filtra modelos, simula estados de conservação e exibe guia de categorias',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogoProdutosProvider.overrideWith((_) async => _catalogoFake),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const CatalogoScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Acer Nitro 5'), findsOneWidget);
      expect(find.text('Apple iPhone 13'), findsOneWidget);

      // Filtra por busca
      await tester.enterText(
        find.byKey(const Key('catalogo_campo_busca')),
        'Nitro',
      );
      await tester.pumpAndSettle();
      expect(find.text('Acer Nitro 5'), findsOneWidget);
      expect(find.text('Apple iPhone 13'), findsNothing);

      // Abre simulador e alterna estado Funcionando -> Defeito leve -> Sucata
      await tester.tap(find.byKey(const Key('catalogo_modelo_mod-nitro5')));
      await tester.pumpAndSettle();
      expect(find.text('R\$ 3.000,00'), findsWidgets);

      await tester.ensureVisible(
        find.byKey(const Key('simulador_estado_defeito_leve')),
      );
      await tester.tap(find.byKey(const Key('simulador_estado_defeito_leve')));
      await tester.pumpAndSettle();
      final valorWidget = tester.widget<Text>(
        find.byKey(const Key('simulador_valor_estimado')),
      );
      expect(valorWidget.data, 'R\$ 1.200,00');

      // Fecha simulador e abre aba Guia de categorias
      Navigator.of(tester.element(find.byKey(const Key('simulador_valor_estimado')))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Guia de categorias'));
      await tester.pumpAndSettle();
      expect(find.text('Notebook Gamer / Workstation'), findsOneWidget);
      expect(find.text('GPU dedicada RTX/GTX'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
