import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

/// Persiste se o usuário já concluiu o tutorial de boas-vindas na primeira entrada.
class OnboardingStorage {
  OnboardingStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final Set<String> _vistosMemoria = {};

  String _key(String tipo, String userId) =>
      'ecotech_onboarding_v1_${tipo}_$userId';

  Future<bool> jaViu(String tipo, String userId) async {
    final k = _key(tipo, userId);
    if (_vistosMemoria.contains(k)) return true;
    try {
      final raw = await _storage.read(key: k);
      final seen = raw == '1';
      if (seen) _vistosMemoria.add(k);
      return seen;
    } catch (_) {
      // Em testes sem canal de secure storage, evita abrir modal inesperado.
      return true;
    }
  }

  Future<void> marcarVisto(String tipo, String userId) async {
    final k = _key(tipo, userId);
    _vistosMemoria.add(k);
    try {
      await _storage.write(key: k, value: '1');
    } catch (_) {
      // Ignora indisponibilidade de storage em ambiente de teste.
    }
  }
}

final onboardingStorageProvider = Provider<OnboardingStorage>(
  (ref) => OnboardingStorage(),
);

class _OnboardingSlide {
  const _OnboardingSlide({
    required this.icon,
    required this.eyebrow,
    required this.titulo,
    required this.descricao,
  });

  final IconData icon;
  final String eyebrow;
  final String titulo;
  final String descricao;
}

class _FaqItem {
  const _FaqItem(this.pergunta, this.resposta);
  final String pergunta;
  final String resposta;
}

List<_OnboardingSlide> _slidesPorPerfil(String tipo) {
  if (tipo == 'empresa') {
    return const [
      _OnboardingSlide(
        icon: LucideIcons.warehouse,
        eyebrow: 'PASSO 1 DE 3',
        titulo: 'Bases Operacionais vs Pontos de Coleta',
        descricao:
            'Cadastre Bases Operacionais para configurar frota e raio de coleta domiciliar. Use Pontos de Coleta para endereços públicos onde o cidadão entrega presencialmente.',
      ),
      _OnboardingSlide(
        icon: LucideIcons.scanLine,
        eyebrow: 'PASSO 2 DE 3',
        titulo: 'Oportunidades e validação por QR Code',
        descricao:
            'Aceite coletas compatíveis com seu raio, escaneie o QR Code do cidadão pela câmera na entrega e registre a foto e o peso aferido na balança.',
      ),
      _OnboardingSlide(
        icon: LucideIcons.fileText,
        eyebrow: 'PASSO 3 DE 3',
        titulo: 'MTR formal, SINIR e Relatórios PNRS',
        descricao:
            'Finalize a operação avaliando o material, gere o documento MTR em PDF, vincule seu protocolo SINIR e acompanhe os indicadores ambientais no painel.',
      ),
    ];
  }
  return const [
    _OnboardingSlide(
      icon: LucideIcons.circlePlus,
      eyebrow: 'PASSO 1 DE 3',
      titulo: 'Descarte em poucos toques',
      descricao:
          'Toque no botão + na barra inferior para escolher entre coleta domiciliar (uma empresa parceira retira em casa) ou entrega em um ponto de coleta próximo.',
    ),
    _OnboardingSlide(
      icon: LucideIcons.shieldCheck,
      eyebrow: 'PASSO 2 DE 3',
      titulo: 'Entrega segura com QR Code',
      descricao:
          'Antes de entregar seus eletrônicos, apague seus dados pessoais. No encontro, apresente o QR Code (ou código curto ECO-XXXXXX) e acompanhe a pesagem.',
    ),
    _OnboardingSlide(
      icon: LucideIcons.wallet,
      eyebrow: 'PASSO 3 DE 3',
      titulo: 'Receba saldo e acumule EcoPoints',
      descricao:
          'Após a empresa finalizar e repassar o valor do descarte, seu saldo fica disponível na Carteira para saque via Pix e você sobe de nível no EcoTech.',
    ),
  ];
}

List<_FaqItem> _faqPorPerfil(String tipo) {
  if (tipo == 'empresa') {
    return const [
      _FaqItem(
        'Qual a diferença entre Base Operacional e Ponto de Coleta?',
        'Base Operacional é a unidade interna/galpão de onde saem veículos para coleta domiciliar (com raio de atendimento e raio domiciliar). Ponto de Coleta é um local aberto ao público para o cidadão levar equipamentos presencialmente.',
      ),
      _FaqItem(
        'Como validar a entrega sem câmera disponível?',
        'Na tela de confirmação de entrega, você pode escanear o QR Code pela câmera ou digitar manualmente o código curto de contingência (formato ECO-XXXXXX) exibido no celular do cidadão.',
      ),
      _FaqItem(
        'Quando o MTR fica pronto em vez de rascunho?',
        'O MTR sai como formal/pronto quando sua empresa preenche todos os dados obrigatórios em "Cadastro operacional e MTR" (licença ambiental, motorista, veículo e destinador) e finaliza a operação.',
      ),
      _FaqItem(
        'O que acontece se houver diferença de peso >= 20%?',
        'O sistema exige justificativa e foto da balança e envia para aprovação do cidadão. Se contestado, a equipe EcoTech analisa e resolve a disputa antes da finalização.',
      ),
    ];
  }
  return const [
    _FaqItem(
      'Preciso saber o peso exato dos meus equipamentos?',
      'Não! Você pode tocar em "Não sei o peso" ao criar a solicitação. A empresa parceira fará a pesagem transparente na balança no momento da entrega.',
    ),
    _FaqItem(
      'Quando o dinheiro fica disponível para saque Pix?',
      'Assim que a empresa avalia e finaliza o descarte, o valor aparece como "Saldo pendente" e passa para "Saldo disponível" assim que o repasse é liquidado. Toque nos cards da Carteira para ver cada pedido.',
    ),
    _FaqItem(
      'Qual a diferença entre Saldo em R\$ e EcoPoints?',
      'O Saldo em R\$ é o valor financeiro que você pode sacar via Pix. Já os EcoPoints medem seu histórico de impacto ambiental e definem seu nível (Bronze, Prata, Ouro, Platina) e missões.',
    ),
    _FaqItem(
      'Como funciona o código de entrega (QR Code)?',
      'Nos detalhes da solicitação atribuída, toque em "Exibir QR Code". O coletor lê o código pela câmera (ou usa o código curto ECO-XXXXXX) para comprovar a entrega com segurança.',
    ),
  ];
}

/// Exibe o tutorial interativo de boas-vindas (3 passos) para Cidadão ou Empresa.
Future<void> showOnboardingSheet(
  BuildContext context, {
  required String tipo,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.background,
  showDragHandle: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => _OnboardingSheet(tipo: tipo),
);

class _OnboardingSheet extends StatefulWidget {
  const _OnboardingSheet({required this.tipo});
  final String tipo;

  @override
  State<_OnboardingSheet> createState() => _OnboardingSheetState();
}

class _OnboardingSheetState extends State<_OnboardingSheet> {
  final _controller = PageController();
  int _pagina = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slides = _slidesPorPerfil(widget.tipo);
    final ultima = _pagina == slides.length - 1;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  widget.tipo == 'empresa'
                      ? 'Guia rápido · Empresa'
                      : 'Bem-vindo à EcoTech',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
                const Spacer(),
                TextButton(
                  key: const Key('onboarding_pular_btn'),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Pular'),
                ),
              ],
            ),
            SizedBox(
              height: 255,
              child: PageView.builder(
                controller: _controller,
                itemCount: slides.length,
                onPageChanged: (index) => setState(() => _pagina = index),
                itemBuilder: (context, index) {
                  final slide = slides[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          decoration: const BoxDecoration(
                            color: AppColors.secondary,
                            shape: BoxShape.circle,
                            boxShadow: AppShadows.subtle,
                          ),
                          child: Icon(
                            slide.icon,
                            size: 32,
                            color: AppColors.primaryDark,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(slide.eyebrow, style: AppTextStyles.sectionEyebrow),
                        const SizedBox(height: 6),
                        Text(
                          slide.titulo,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          slide.descricao,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13.5,
                            height: 1.45,
                            color: AppColors.textLight,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < slides.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _pagina ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _pagina
                          ? AppColors.primary
                          : AppColors.secondary,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              key: const Key('onboarding_avancar_btn'),
              onPressed: () {
                if (ultima) {
                  Navigator.pop(context);
                } else {
                  _controller.nextPage(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                  );
                }
              },
              child: Text(ultima ? 'Começar a usar' : 'Próximo'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet de Dúvidas Rápidas (FAQ) por perfil, com atalho para rever o tutorial.
Future<void> showQuickFaqSheet(
  BuildContext context, {
  required String tipo,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.background,
  showDragHandle: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (sheetCtx) {
    final itens = _faqPorPerfil(tipo);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.82,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.secondary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      LucideIcons.circleHelp,
                      size: 20,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Dúvidas rápidas',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textDark,
                          ),
                        ),
                        Text(
                          tipo == 'empresa'
                              ? 'Ajuda operacional para empresas parceiras'
                              : 'Respostas rápidas para seus descartes',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: itens.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, index) {
                    final item = itens[index];
                    return Container(
                      decoration: BoxDecoration(
                        color: AppColors.canvas,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: AppShadows.subtle,
                      ),
                      child: ExpansionTile(
                        shape: const Border(),
                        collapsedShape: const Border(),
                        tilePadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 2,
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          14,
                          0,
                          14,
                          14,
                        ),
                        title: Text(
                          item.pergunta,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                        children: [
                          Text(
                            item.resposta,
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.45,
                              color: AppColors.textLight,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                key: const Key('faq_rever_tutorial_btn'),
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  showOnboardingSheet(context, tipo: tipo);
                },
                icon: const Icon(LucideIcons.bookOpen, size: 17),
                label: const Text('Rever tutorial de boas-vindas'),
              ),
            ],
          ),
        ),
      ),
    );
  },
);

