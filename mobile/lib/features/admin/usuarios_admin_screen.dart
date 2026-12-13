import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_exception.dart';
import '../../core/formatters/app_formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/admin/admin_data.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_controls.dart';
import '../../shared/widgets/app_motion.dart';
import '../../shared/widgets/app_states.dart';
import '../communication/widgets/communication_actions.dart';
import '../company/widgets/company_states.dart';
import 'admin_controller.dart';
import 'widgets/admin_navigation.dart';

class UsuariosAdminScreen extends ConsumerStatefulWidget {
  const UsuariosAdminScreen({super.key});

  @override
  ConsumerState<UsuariosAdminScreen> createState() => _UsuariosAdminScreenState();
}

class _UsuariosAdminScreenState extends ConsumerState<UsuariosAdminScreen> {
  final _busca = TextEditingController();
  Timer? _debounce;
  String _tipo = 'todos';
  String _termo = '';
  int _pagina = 1;

  FiltroUsuariosAdmin get _filtro => FiltroUsuariosAdmin(
    tipo: _tipo,
    busca: _termo,
    pagina: _pagina,
  );

  @override
  void dispose() {
    _debounce?.cancel();
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(usuariosAdminProvider(_filtro));
    return AppBackScope(
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        extendBody: true,
        appBar: AppBar(
          backgroundColor: AppColors.canvas,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: const Text(
            'Gestão de usuários',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
          ),
          actions: [
            const CommunicationActions(),
            Padding(
              padding: const EdgeInsets.only(right: 12, left: 4),
              child: AppTapScale(
                onTap: _cadastrar,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: AppShadows.subtle,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.userPlus, size: 15, color: Colors.white),
                      SizedBox(width: 6),
                      Text(
                        'Cadastrar',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: const AdminNavigation(selectedIndex: 1),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: Column(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: AppShadows.subtle,
                        ),
                        child: TextField(
                          controller: _busca,
                          decoration: const InputDecoration(
                            hintText: 'Buscar por nome, e-mail ou documento',
                            prefixIcon: Icon(LucideIcons.search, size: 18),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                          onChanged: _buscar,
                        ),
                      ),
                      const SizedBox(height: 10),
                      AppPillSegment<String>(
                        options: const [
                          AppSegmentOption(value: 'todos', label: 'Todos'),
                          AppSegmentOption(value: 'cidadao', label: 'Cidadãos'),
                          AppSegmentOption(value: 'empresa', label: 'Empresas'),
                        ],
                        selected: _tipo,
                        onChanged: (valor) => setState(() {
                          _tipo = valor;
                          _pagina = 1;
                        }),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: state.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, _) => CompanyError(
                      error: error,
                      onRetry: () =>
                          ref.invalidate(usuariosAdminProvider(_filtro)),
                    ),
                    data: (dados) => RefreshIndicator(
                      onRefresh: () =>
                          ref.refresh(usuariosAdminProvider(_filtro).future),
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 124),
                        children: [
                          _MetricasUsuarios(dados.metricas),
                          const SizedBox(height: 14),
                          if (dados.usuarios.isEmpty)
                            const CompanyEmpty(
                              message: 'Nenhum usuário encontrado.',
                            )
                          else
                            ...dados.usuarios.map(
                              (usuario) => _UsuarioCard(
                                usuario,
                                onDesativar: usuario.ativo
                                    ? () => _desativar(usuario)
                                    : null,
                              ),
                            ),
                          if (dados.totalPaginas > 1)
                            _Paginacao(
                              pagina: dados.pagina,
                              total: dados.totalPaginas,
                              onAnterior: dados.pagina > 1
                                  ? () => setState(() => _pagina--)
                                  : null,
                              onProxima: dados.pagina < dados.totalPaginas
                                  ? () => setState(() => _pagina++)
                                  : null,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _buscar(String valor) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() {
        _termo = valor.trim();
        _pagina = 1;
      });
    });
  }

  Future<void> _cadastrar() async {
    final dados = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _CadastroUsuarioDialog(),
    );
    if (dados == null || !mounted) return;
    try {
      await ref.read(adminRepositoryProvider).cadastrarUsuario(dados);
      if (mounted) {
        ref.invalidate(usuariosAdminProvider);
        AppToast.show(
          context,
          'Usuário cadastrado com sucesso.',
          type: AppToastType.success,
        );
      }
    } catch (error) {
      _erro(error);
    }
  }

  Future<void> _desativar(AdminUsuarioData usuario) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Desativar usuário'),
        content: Text(
          'Desativar ${usuario.nome}? O histórico será preservado e a conta não poderá mais entrar.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Desativar')),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await ref.read(adminRepositoryProvider).desativarUsuario(usuario.id);
      if (!mounted) return;
      ref.invalidate(usuariosAdminProvider);
    } catch (error) {
      _erro(error);
    }
  }

  void _erro(Object error) {
    if (!mounted) return;
    AppToast.show(
      context,
      error is ApiException
          ? error.mensagem
          : 'Não foi possível concluir a operação.',
      type: AppToastType.error,
    );
  }
}

class _MetricasUsuarios extends StatelessWidget {
  const _MetricasUsuarios(this.metricas);
  final AdminMetricasUsuariosData metricas;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final largura = (constraints.maxWidth - 10) / 2;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          _Metrica('Total', metricas.total, LucideIcons.users, largura),
          _Metrica('Cidadãos', metricas.cidadaos, LucideIcons.user, largura),
          _Metrica(
            'Empresas',
            metricas.empresas,
            LucideIcons.building2,
            largura,
          ),
          _Metrica(
            'Inativos',
            metricas.inativos,
            LucideIcons.userX,
            largura,
          ),
        ],
      );
    },
  );
}

class _Metrica extends StatelessWidget {
  const _Metrica(this.rotulo, this.valor, this.icone, this.largura);
  final String rotulo;
  final int valor;
  final IconData icone;
  final double largura;

  @override
  Widget build(BuildContext context) => Container(
    width: largura,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(18),
      boxShadow: AppShadows.card,
    ),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.secondary,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icone, color: AppColors.primary, size: 19),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$valor',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 19,
                  color: AppColors.textDark,
                ),
              ),
              Text(
                rotulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textLight,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _UsuarioCard extends StatelessWidget {
  const _UsuarioCard(this.usuario, {required this.onDesativar});
  final AdminUsuarioData usuario;
  final VoidCallback? onDesativar;

  @override
  Widget build(BuildContext context) => AppSectionCard(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(15),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: usuario.ativo ? AppColors.secondary : AppColors.canvas,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            usuario.tipo == 'empresa'
                ? LucideIcons.building2
                : LucideIcons.user,
            size: 20,
            color: usuario.ativo ? AppColors.primary : AppColors.textLight,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      usuario.nome,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _AtivoBadge(usuario.ativo),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                usuario.email,
                style: const TextStyle(fontSize: 13, color: AppColors.textDark),
              ),
              Text(
                usuario.documento,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textLight,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                usuario.tipo == 'empresa'
                    ? '${usuario.plano ?? 'free'} · ${AppFormatters.numero(usuario.descartadoMesKg)} kg no mês'
                    : '${usuario.pontos ?? 0} pontos',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Cadastro: ${AppFormatters.dataHoraTexto(usuario.dataCadastro)}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        if (onDesativar != null)
          IconButton(
            tooltip: 'Desativar',
            onPressed: onDesativar,
            icon: const Icon(
              LucideIcons.userX,
              size: 19,
              color: AppColors.errorText,
            ),
          ),
      ],
    ),
  );
}

class _AtivoBadge extends StatelessWidget {
  const _AtivoBadge(this.ativo);
  final bool ativo;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: (ativo ? AppColors.success : AppColors.textLight).withValues(alpha: .12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      ativo ? 'Ativo' : 'Inativo',
      style: TextStyle(
        color: ativo ? AppColors.success : AppColors.textLight,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _Paginacao extends StatelessWidget {
  const _Paginacao({
    required this.pagina,
    required this.total,
    this.onAnterior,
    this.onProxima,
  });
  final int pagina;
  final int total;
  final VoidCallback? onAnterior;
  final VoidCallback? onProxima;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      IconButton(onPressed: onAnterior, icon: const Icon(Icons.chevron_left)),
      Text('$pagina de $total'),
      IconButton(onPressed: onProxima, icon: const Icon(Icons.chevron_right)),
    ],
  );
}

class _CadastroUsuarioDialog extends StatefulWidget {
  const _CadastroUsuarioDialog();
  @override
  State<_CadastroUsuarioDialog> createState() => _CadastroUsuarioDialogState();
}

class _CadastroUsuarioDialogState extends State<_CadastroUsuarioDialog> {
  final _form = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _email = TextEditingController();
  final _documento = TextEditingController();
  final _razao = TextEditingController();
  final _senha = TextEditingController();
  String _tipo = 'cidadao';

  @override
  void dispose() {
    _nome.dispose();
    _email.dispose();
    _documento.dispose();
    _razao.dispose();
    _senha.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Cadastrar usuário'),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppPillSegment<String>(
              options: const [
                AppSegmentOption(value: 'cidadao', label: 'Cidadão'),
                AppSegmentOption(value: 'empresa', label: 'Empresa'),
              ],
              selected: _tipo,
              onChanged: (valor) => setState(() => _tipo = valor),
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _nome, decoration: const InputDecoration(labelText: 'Nome'), validator: _obrigatorio),
            const SizedBox(height: 10),
            TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'E-mail'), validator: _obrigatorio),
            const SizedBox(height: 10),
            TextFormField(
              controller: _documento,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: _tipo == 'empresa' ? 'CNPJ' : 'CPF'),
              validator: _obrigatorio,
            ),
            if (_tipo == 'empresa') ...[
              const SizedBox(height: 10),
              TextFormField(controller: _razao, decoration: const InputDecoration(labelText: 'Razão social'), validator: _obrigatorio),
            ],
            const SizedBox(height: 10),
            TextFormField(
              controller: _senha,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Senha inicial'),
              validator: (value) => (value?.length ?? 0) < 6 ? 'Use pelo menos 6 caracteres.' : null,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      ElevatedButton(onPressed: _salvar, child: const Text('Cadastrar')),
    ],
  );

  String? _obrigatorio(String? valor) =>
      (valor?.trim().isEmpty ?? true) ? 'Campo obrigatório.' : null;

  void _salvar() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, {
      'tipo': _tipo,
      'nome': _nome.text.trim(),
      'email': _email.text.trim(),
      'senha': _senha.text,
      if (_tipo == 'cidadao') 'cpf': _documento.text.trim(),
      if (_tipo == 'empresa') 'cnpj': _documento.text.trim(),
      if (_tipo == 'empresa') 'razao_social': _razao.text.trim(),
    });
  }
}
