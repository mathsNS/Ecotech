import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

const versaoLegalAtual = '2026.1';

const avisoLimpezaDadosDispositivo =
    'Antes de entregar seu equipamento, faça backup, remova contas '
    '(Google/iCloud), retire cartões SIM/SD e faça a restauração de fábrica '
    'para proteger seus dados pessoais.';

const textoTermosUso =
    'Termos de Uso EcoTech (v2026.1)\n\n'
    'A plataforma EcoTech conecta cidadãos e empresas recicladoras licenciadas '
    'para logística reversa de resíduos eletroeletrônicos conforme a Lei 12.305/2010 (PNRS).\n\n'
    '• O cidadão declara origem lícita dos equipamentos e compromete-se a remover '
    'dados pessoais antes da entrega.\n'
    '• Empresas parceiras comprometem-se com pisos mínimos, aferição transparente '
    'de peso, destinação ambientalmente adequada e emissão formal de MTR.\n'
    '• Valores financeiros seguem o ledger em reais (com saque via Pix) e EcoPoints permanentes.';

const textoPoliticaPrivacidade =
    'Política de Privacidade EcoTech (v2026.1 — LGPD)\n\n'
    'Em conformidade com a Lei 13.709/2018 (LGPD), coletamos apenas os dados '
    'estritamente necessários para operação das coletas, repasses via Pix e '
    'obrigações legais ambientais (MTR/SINIR).\n\n'
    '• Metadados EXIF/GPS de fotos enviadas são removidos automaticamente no servidor.\n'
    '• Você pode solicitar a exclusão e anonimização de sua conta a qualquer momento '
    'pela tela de Perfil.\n'
    '• Registros fiscais e Manifestos de Transporte de Resíduos (MTR) já emitidos '
    'são mantidos de forma anonimizada para cumprimento legal.';

Future<void> showLegalDocumentSheet(
  BuildContext context, {
  required String titulo,
  required String conteudo,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
  ),
  builder: (sheetContext) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                titulo,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
            ),
            IconButton(
              onPressed: () => Navigator.pop(sheetContext),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const Divider(height: 1),
        const SizedBox(height: 12),
        Flexible(
          child: SingleChildScrollView(
            child: Text(
              conteudo,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.55,
                color: AppColors.textDark,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => Navigator.pop(sheetContext),
          child: const Text('Entendi'),
        ),
      ],
    ),
  ),
);

Future<({String senhaAtual, String motivo})?> showExcluirContaSheet(
  BuildContext context,
) => showModalBottomSheet<({String senhaAtual, String motivo})>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
  ),
  builder: (_) => const _ExcluirContaSheet(),
);

class _ExcluirContaSheet extends StatefulWidget {
  const _ExcluirContaSheet();

  @override
  State<_ExcluirContaSheet> createState() => _ExcluirContaSheetState();
}

class _ExcluirContaSheetState extends State<_ExcluirContaSheet> {
  final _senhaCtrl = TextEditingController();
  final _motivoCtrl = TextEditingController();
  String? _erro;

  @override
  void dispose() {
    _senhaCtrl.dispose();
    _motivoCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, inset + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Excluir e anonimizar conta',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.errorText,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Seus dados pessoais (nome, e-mail, documento e chave Pix) serão anonimizados '
            'e todas as sessões encerradas. Registros legais de MTR já emitidos permanecem '
            'preservados de forma anonimizada conforme a LGPD/PNRS.',
            style: TextStyle(fontSize: 12.5, color: AppColors.textLight),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('excluir_conta_senha_input'),
            controller: _senhaCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: 'Confirme sua senha atual',
              errorText: _erro,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _motivoCtrl,
            decoration: const InputDecoration(
              labelText: 'Motivo (opcional)',
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  key: const Key('excluir_conta_confirmar_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.error,
                  ),
                  onPressed: () {
                    final s = _senhaCtrl.text;
                    if (s.isEmpty) {
                      setState(() => _erro = 'Informe sua senha atual.');
                      return;
                    }
                    Navigator.pop(
                      context,
                      (senhaAtual: s, motivo: _motivoCtrl.text.trim()),
                    );
                  },
                  child: const Text('Confirmar exclusão'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
