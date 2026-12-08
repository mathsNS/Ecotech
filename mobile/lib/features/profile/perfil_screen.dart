import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_exception.dart';
import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/profile/perfil_data.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_motion.dart';
import '../../shared/widgets/app_states.dart';
import '../../shared/widgets/legal_sheets.dart';
import '../../shared/widgets/onboarding_help_sheets.dart';
import '../auth/auth_controller.dart';
import '../citizen/widgets/citizen_navigation.dart';
import '../company/widgets/company_navigation.dart';
import '../dashboard/dashboard_controller.dart';
import 'perfil_controller.dart';

class PerfilScreen extends ConsumerStatefulWidget {
  const PerfilScreen({super.key});

  @override
  ConsumerState<PerfilScreen> createState() => _PerfilScreenState();
}

class _PerfilScreenState extends ConsumerState<PerfilScreen> {
  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(perfilControllerProvider);
    final tipo = estado.valueOrNull?.usuario.tipo;
    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        extendBody: tipo == 'cidadao' || tipo == 'empresa',
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text(
            'Meu perfil',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          shape: const Border(bottom: BorderSide(color: AppColors.border)),
        ),
        body: estado.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (erro, _) => AppErrorState(
            error: erro,
            fallbackMessage: 'Não foi possível carregar o perfil.',
            onRetry: () =>
                ref.read(perfilControllerProvider.notifier).recarregar(),
          ),
          data: (perfil) => RefreshIndicator(
            onRefresh: () =>
                ref.read(perfilControllerProvider.notifier).recarregar(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                16,
                20,
                16,
                tipo == 'cidadao' || tipo == 'empresa' ? 120 : 36,
              ),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      children: [
                        _HeroPerfil(perfil),
                        const SizedBox(height: 16),
                        if (perfil.usuario.tipo == 'cidadao') ...[
                          _ProgressoCidadao(perfil),
                          const SizedBox(height: 16),
                        ],
                        if (perfil.usuario.tipo == 'empresa') ...[
                          const _GestaoEmpresaCard(),
                          const SizedBox(height: 16),
                        ],
                        _DadosCadastrais(perfil),
                        if (perfil.usuario.tipo == 'cidadao' ||
                            perfil.usuario.tipo == 'empresa') ...[
                          const SizedBox(height: 16),
                          AppSectionCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'AJUDA E SUPORTE',
                                  style: AppTextStyles.sectionEyebrow,
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        key: const Key('perfil_duvidas_btn'),
                                        onPressed: () => showQuickFaqSheet(
                                          context,
                                          tipo: perfil.usuario.tipo,
                                        ),
                                        icon: const Icon(
                                          LucideIcons.circleHelp,
                                          size: 17,
                                        ),
                                        label: const Text('Dúvidas rápidas'),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        key: const Key('perfil_tutorial_btn'),
                                        onPressed: () => showOnboardingSheet(
                                          context,
                                          tipo: perfil.usuario.tipo,
                                        ),
                                        icon: const Icon(
                                          LucideIcons.bookOpen,
                                          size: 17,
                                        ),
                                        label: const Text('Ver tutorial'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () => _abrirModalEdicao(perfil),
                            icon: const Icon(Icons.edit_outlined, size: 19),
                            label: const Text('Editar perfil e senha'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _logout,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.errorText,
                              side: const BorderSide(color: AppColors.errorSoft),
                              backgroundColor: AppColors.background,
                            ),
                            icon: const Icon(Icons.logout, size: 19),
                            label: const Text('Sair da conta'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 12,
                          children: [
                            TextButton(
                              onPressed: () => showLegalDocumentSheet(
                                context,
                                titulo: 'Termos de Uso',
                                conteudo: textoTermosUso,
                              ),
                              child: const Text('Termos de Uso'),
                            ),
                            TextButton(
                              onPressed: () => showLegalDocumentSheet(
                                context,
                                titulo: 'Política de Privacidade',
                                conteudo: textoPoliticaPrivacidade,
                              ),
                              child: const Text('Privacidade (LGPD)'),
                            ),
                          ],
                        ),
                        if (tipo != 'administrador') ...[
                          const SizedBox(height: 4),
                          Center(
                            child: TextButton.icon(
                              key: const Key('perfil_excluir_conta_btn'),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.errorText,
                              ),
                              onPressed: _excluirConta,
                              icon: const Icon(
                                Icons.delete_forever_outlined,
                                size: 18,
                              ),
                              label: const Text('Excluir / anonimizar minha conta'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: switch (tipo) {
          'cidadao' => const CitizenNavigation(selectedIndex: -1),
          'empresa' => const CompanyNavigation(selectedIndex: -1),
          _ => null,
        },
      ),
    );
  }

  Future<void> _abrirModalEdicao(PerfilData perfil) async {
    final atualizado = await showModalBottomSheet<PerfilData>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ModalEditarPerfil(perfil: perfil),
    );
    if (!mounted || atualizado == null) return;
    ref
        .read(authControllerProvider.notifier)
        .atualizarUsuario(atualizado.usuario);
    ref.invalidate(dashboardControllerProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Perfil atualizado com sucesso.')),
    );
  }

  Future<void> _logout() async {
    await ref.read(authControllerProvider.notifier).logout();
    if (mounted) context.go('/login');
  }

  Future<void> _excluirConta() async {
    final dados = await showExcluirContaSheet(context);
    if (!mounted || dados == null) return;
    try {
      await ref
          .read(perfilRepositoryProvider)
          .excluirConta(senhaAtual: dados.senhaAtual, motivo: dados.motivo);
      await ref.read(authControllerProvider.notifier).logout();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Conta anonimizada conforme a LGPD.'),
        ),
      );
      context.go('/login');
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            erro is ApiException
                ? erro.mensagem
                : 'Não foi possível excluir a conta.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }
}

class _HeroPerfil extends StatelessWidget {
  const _HeroPerfil(this.perfil);

  final PerfilData perfil;

  @override
  Widget build(BuildContext context) {
    final resumo = perfil.resumo;
    final ehCidadao = perfil.usuario.tipo == 'cidadao';
    final inicial = perfil.usuario.nome.trim().isEmpty
        ? 'E'
        : perfil.usuario.nome.trim().substring(0, 1).toUpperCase();

    final metricas = ehCidadao
        ? [
            ('${resumo['rank'] ?? 1}º', 'Ranking'),
            ('${resumo['pontos'] ?? 0}', 'EcoPoints'),
            ('${resumo['finalizadas'] ?? 0}', 'Finalizadas'),
          ]
        : [
            ('${resumo['total_solicitacoes'] ?? 0}', 'Solicitações'),
            ('${resumo['finalizadas'] ?? 0}', 'Finalizadas'),
            ('${AppFormatters.numero(resumo['peso_total_kg'])} kg', 'Peso'),
          ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.gradientStart,
            AppColors.gradientMid,
            AppColors.gradientEnd,
          ],
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [
          BoxShadow(
            color: Color(0x28195437),
            blurRadius: 16,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .18),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: .38),
                width: 2,
              ),
            ),
            child: Center(
              child: Text(
                inicial,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            perfil.usuario.nome,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          if ((perfil.usuario.email ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              perfil.usuario.email!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .85),
                fontSize: 13,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              _rotuloTipo(perfil.usuario.tipo),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              for (var i = 0; i < metricas.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            metricas[i].$1,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          metricas[i].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .85),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  static String _rotuloTipo(String tipo) => switch (tipo) {
    'cidadao' => 'Cidadão EcoTech',
    'empresa' => 'Empresa Parceira',
    'administrador' => 'Administrador',
    _ => tipo,
  };
}

class _ProgressoCidadao extends StatelessWidget {
  const _ProgressoCidadao(this.perfil);

  final PerfilData perfil;

  @override
  Widget build(BuildContext context) {
    final resumo = perfil.resumo;
    final tier = Map<String, dynamic>.from(resumo['tier'] as Map? ?? const {});
    final conquistas = resumo['conquistas'] as List? ?? const [];
    final progresso =
        (((tier['progresso_pct'] as num?)?.toDouble() ?? 0) / 100)
            .clamp(0.0, 1.0);

    return AppSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SEU PROGRESSO', style: AppTextStyles.sectionEyebrow),
                    SizedBox(height: 4),
                    Text(
                      'Nível e conquistas',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                  ],
                ),
              ),
              TierBadgePill(
                tier: '${tier['nome'] ?? 'Bronze'}',
                showPrefix: true,
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progresso,
              minHeight: 10,
              backgroundColor: AppColors.secondary,
              valueColor: const AlwaysStoppedAnimation(AppColors.primary),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '${resumo['pontos'] ?? 0} EcoPoints',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
              const Spacer(),
              Text(
                '${AppFormatters.numero(resumo['peso_total_kg'])} kg reciclados',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textLight,
                ),
              ),
            ],
          ),
          if (conquistas.isNotEmpty) ...[
            const Divider(height: 28),
            const Text(
              'Conquistas',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: conquistas.map((item) {
                final conquista = Map<String, dynamic>.from(item as Map);
                final ativa = conquista['conquistada'] == true;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: ativa ? AppColors.secondary : AppColors.canvas,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: AppShadows.subtle,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        ativa
                            ? Icons.emoji_events_rounded
                            : Icons.lock_outline_rounded,
                        size: 15,
                        color: ativa
                            ? AppColors.primaryDark
                            : AppColors.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        conquista['titulo'] as String? ?? '',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ativa
                              ? AppColors.primaryDark
                              : AppColors.textLight,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('perfil_gamificacao_btn'),
              onPressed: () => context.push('/gamificacao'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              icon: const Icon(LucideIcons.trophy, size: 17),
              label: const Text('Ver missões, selos e recompensas'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => context.push('/entregas'),
              icon: const Icon(Icons.receipt_long_outlined, size: 18),
              label: const Text('Ver histórico de incentivos'),
            ),
          ),
        ],
      ),
    );
  }
}

class _GestaoEmpresaCard extends StatelessWidget {
  const _GestaoEmpresaCard();

  @override
  Widget build(BuildContext context) => AppSectionCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('GESTÃO OPERACIONAL', style: AppTextStyles.sectionEyebrow),
        const SizedBox(height: 4),
        const Text(
          'Atalhos da empresa',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 10),
        _AtalhoLinha(
          icon: Icons.location_on_outlined,
          titulo: 'Pontos de coleta',
          subtitulo: 'Gerenciar locais de entrega presencial',
          onTap: () => context.push('/empresa/pontos'),
        ),
        const Divider(height: 1),
        _AtalhoLinha(
          icon: Icons.warehouse_outlined,
          titulo: 'Bases operacionais',
          subtitulo: 'Configurar raio, capacidade e domiciliar',
          onTap: () => context.push('/empresa/bases'),
        ),
        const Divider(height: 1),
        _AtalhoLinha(
          icon: Icons.verified_user_outlined,
          titulo: 'Cadastro operacional e MTR',
          subtitulo: 'Licença ambiental, frota, motoristas e destinador',
          onTap: () => context.push('/empresa/cadastro-operacional'),
        ),
        const Divider(height: 1),
        _AtalhoLinha(
          icon: Icons.workspace_premium_outlined,
          titulo: 'Planos EcoTech',
          subtitulo: 'Comparar limites e recursos do plano',
          onTap: () => context.push('/planos'),
        ),
      ],
    ),
  );
}

class _AtalhoLinha extends StatelessWidget {
  const _AtalhoLinha({
    required this.icon,
    required this.titulo,
    required this.subtitulo,
    required this.onTap,
  });

  final IconData icon;
  final String titulo;
  final String subtitulo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(vertical: 4),
    onTap: onTap,
    leading: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.secondary,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: AppColors.primaryDark, size: 20),
    ),
    title: Text(
      titulo,
      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
    ),
    subtitle: Text(
      subtitulo,
      style: const TextStyle(fontSize: 12, color: AppColors.textLight),
    ),
    trailing: const Icon(
      Icons.chevron_right_rounded,
      color: AppColors.textMuted,
    ),
  );
}

class _DadosCadastrais extends StatelessWidget {
  const _DadosCadastrais(this.perfil);

  final PerfilData perfil;

  @override
  Widget build(BuildContext context) {
    final campos = <MapEntry<String, String>>[
      MapEntry('Nome', perfil.usuario.nome),
      MapEntry('E-mail', perfil.usuario.email ?? ''),
      if (perfil.cpf != null) MapEntry('CPF', perfil.cpf!),
      if (perfil.cnpj != null) MapEntry('CNPJ', perfil.cnpj!),
      if (perfil.razaoSocial != null)
        MapEntry('Razão social', perfil.razaoSocial!),
      if (perfil.dataCadastro != null)
        MapEntry('Cadastro', AppFormatters.dataTexto(perfil.dataCadastro!)),
    ];
    return AppSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('CONTA', style: AppTextStyles.sectionEyebrow),
          const SizedBox(height: 4),
          const Text(
            'Dados cadastrais',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < campos.length; i++) ...[
            if (i > 0) const Divider(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 108,
                  child: Text(
                    campos[i].key,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textLight,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    campos[i].value,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ModalEditarPerfil extends ConsumerStatefulWidget {
  const _ModalEditarPerfil({required this.perfil});

  final PerfilData perfil;

  @override
  ConsumerState<_ModalEditarPerfil> createState() => _ModalEditarPerfilState();
}

class _ModalEditarPerfilState extends ConsumerState<_ModalEditarPerfil> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nome;
  late final TextEditingController _email;
  final _senhaAtual = TextEditingController();
  final _novaSenha = TextEditingController();
  final _confirmaSenha = TextEditingController();

  int _aba = 0;
  bool _salvando = false;
  bool _verAtual = false;
  bool _verNova = false;
  bool _verConfirma = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _nome = TextEditingController(text: widget.perfil.usuario.nome);
    _email = TextEditingController(text: widget.perfil.usuario.email ?? '');
  }

  @override
  void dispose() {
    _nome.dispose();
    _email.dispose();
    _senhaAtual.dispose();
    _novaSenha.dispose();
    _confirmaSenha.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset + 20),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Editar perfil',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 14),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(
                      value: 0,
                      icon: Icon(Icons.person_outline, size: 17),
                      label: Text('Dados'),
                    ),
                    ButtonSegment(
                      value: 1,
                      icon: Icon(Icons.lock_outline, size: 17),
                      label: Text('Alterar senha'),
                    ),
                  ],
                  selected: {_aba},
                  onSelectionChanged: _salvando
                      ? null
                      : (valor) => setState(() {
                          _aba = valor.first;
                          _erro = null;
                        }),
                ),
                const SizedBox(height: 18),
                if (_aba == 0) ...[
                  TextFormField(
                    controller: _nome,
                    enabled: !_salvando,
                    decoration: const InputDecoration(labelText: 'Nome'),
                    validator: (v) => (v?.trim().length ?? 0) < 3
                        ? 'Informe um nome válido.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _email,
                    enabled: !_salvando,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'E-mail'),
                    validator: (v) => !(v?.contains('@') ?? false)
                        ? 'Informe um e-mail válido.'
                        : null,
                  ),
                ] else ...[
                  const Text(
                    'Informe sua senha atual e escolha uma nova senha com pelo menos 6 caracteres.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textLight),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _senhaAtual,
                    enabled: !_salvando,
                    obscureText: !_verAtual,
                    decoration: InputDecoration(
                      labelText: 'Senha atual',
                      suffixIcon: IconButton(
                        tooltip: _verAtual ? 'Ocultar senha' : 'Mostrar senha',
                        onPressed: () => setState(() => _verAtual = !_verAtual),
                        icon: Icon(
                          _verAtual
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 20,
                        ),
                      ),
                    ),
                    validator: (v) => (v == null || v.isEmpty)
                        ? 'Informe a senha atual.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _novaSenha,
                    enabled: !_salvando,
                    obscureText: !_verNova,
                    decoration: InputDecoration(
                      labelText: 'Nova senha',
                      suffixIcon: IconButton(
                        tooltip: _verNova ? 'Ocultar senha' : 'Mostrar senha',
                        onPressed: () => setState(() => _verNova = !_verNova),
                        icon: Icon(
                          _verNova
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 20,
                        ),
                      ),
                    ),
                    validator: (v) => (v == null || v.length < 6)
                        ? 'Use pelo menos 6 caracteres.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _confirmaSenha,
                    enabled: !_salvando,
                    obscureText: !_verConfirma,
                    decoration: InputDecoration(
                      labelText: 'Confirmar nova senha',
                      suffixIcon: IconButton(
                        tooltip:
                            _verConfirma ? 'Ocultar senha' : 'Mostrar senha',
                        onPressed: () =>
                            setState(() => _verConfirma = !_verConfirma),
                        icon: Icon(
                          _verConfirma
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 20,
                        ),
                      ),
                    ),
                    validator: (v) => v != _novaSenha.text
                        ? 'As senhas não coincidem.'
                        : null,
                  ),
                ],
                if (_erro != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _erro!,
                    style: const TextStyle(
                      color: AppColors.errorText,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _salvando
                            ? null
                            : () => Navigator.pop(context),
                        child: const Text('Cancelar'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _salvando ? null : _salvar,
                        child: _salvando
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Salvar'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _salvar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _salvando = true;
      _erro = null;
    });
    final atualizado = await ref
        .read(perfilControllerProvider.notifier)
        .salvar(
          nome: _nome.text.trim(),
          email: _email.text.trim(),
          senhaAtual: _aba == 1 ? _senhaAtual.text : '',
          novaSenha: _aba == 1 ? _novaSenha.text : '',
          confirmaSenha: _aba == 1 ? _confirmaSenha.text : '',
        );
    if (!mounted) return;
    if (atualizado != null) {
      Navigator.pop(context, atualizado);
      return;
    }
    final estado = ref.read(perfilControllerProvider);
    setState(() {
      _salvando = false;
      _erro = estado.hasError
          ? estado.error.toString()
          : 'Não foi possível salvar as alterações.';
    });
  }
}
