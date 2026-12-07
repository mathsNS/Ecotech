import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/formatters/input_masks.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/legal_sheets.dart';
import 'auth_controller.dart';
import 'widgets/auth_field.dart';
import 'widgets/auth_layout.dart';
import 'widgets/auth_role_selector.dart';

class CadastroScreen extends ConsumerStatefulWidget {
  const CadastroScreen({super.key});

  @override
  ConsumerState<CadastroScreen> createState() => _CadastroScreenState();
}

class _CadastroScreenState extends ConsumerState<CadastroScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomeController = TextEditingController();
  final _emailController = TextEditingController();
  final _cpfController = TextEditingController();
  final _cnpjController = TextEditingController();
  final _razaoSocialController = TextEditingController();
  final _senhaController = TextEditingController();
  final _senhaConfirmacaoController = TextEditingController();
  bool _isCidadao = true;
  bool _carregando = false;
  bool _mostrarSenha = false;
  bool _mostrarConfirmacao = false;
  bool _aceitouTermos = false;
  bool _aceitouPrivacidade = false;
  bool _mostrarErroLgpd = false;

  @override
  void dispose() {
    _nomeController.dispose();
    _emailController.dispose();
    _cpfController.dispose();
    _cnpjController.dispose();
    _razaoSocialController.dispose();
    _senhaController.dispose();
    _senhaConfirmacaoController.dispose();
    super.dispose();
  }

  Future<void> _criarConta() async {
    if (_carregando) return;
    final formValido = _formKey.currentState!.validate();
    final lgpdValido = _aceitouTermos && _aceitouPrivacidade;
    if (!lgpdValido) {
      setState(() => _mostrarErroLgpd = true);
    }
    if (!formValido || !lgpdValido) return;

    setState(() => _carregando = true);
    await ref
        .read(authControllerProvider.notifier)
        .registrar(
          tipo: _isCidadao ? 'cidadao' : 'empresa',
          nome: _nomeController.text.trim(),
          email: _emailController.text.trim(),
          senha: _senhaController.text,
          senhaConfirmacao: _senhaConfirmacaoController.text,
          cpf: _isCidadao
              ? InputMasks.apenasDigitos(_cpfController.text)
              : null,
          cnpj: _isCidadao
              ? null
              : InputMasks.limparCnpj(_cnpjController.text),
          razaoSocial: _isCidadao ? null : _razaoSocialController.text.trim(),
        );
    if (!mounted) return;
    setState(() => _carregando = false);

    final estado = ref.read(authControllerProvider);
    estado.whenOrNull(
      data: (usuario) {
        if (usuario != null) context.go('/home');
      },
      error: (erro, _) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(erro.toString()),
            backgroundColor: AppColors.error,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      title: 'Criar conta',
      subtitle: 'Escolha como você quer fazer parte da EcoTech.',
      footer: TextButton(
        onPressed: _carregando ? null : () => context.go('/login'),
        child: const Text('Já tem uma conta? Entrar'),
      ),
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthRoleSelector(
                roles: const [AuthRole.cidadao, AuthRole.empresa],
                value: _isCidadao ? AuthRole.cidadao : AuthRole.empresa,
                onChanged: _carregando
                    ? null
                    : (role) =>
                          setState(() => _isCidadao = role == AuthRole.cidadao),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.secondary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  _isCidadao
                      ? 'Descarte eletrônicos com segurança e ganhe saldo e EcoPoints a cada entrega.'
                      : 'Receba coletas na sua região, gerencie operações e emita relatórios ambientais.',
                  style: const TextStyle(
                    color: AppColors.primaryDark,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_isCidadao) ...[
                _campo(
                  'Nome completo',
                  _nomeController,
                  hint: 'Seu nome',
                  autofill: AutofillHints.name,
                ),
                _campo(
                  'CPF',
                  _cpfController,
                  hint: '000.000.000-00',
                  keyboard: TextInputType.number,
                  formatters: [cpfInputFormatter()],
                  validator: (valor) {
                    final obrigatorio = _obrigatorio(valor);
                    if (obrigatorio != null) return obrigatorio;
                    final digitos = InputMasks.apenasDigitos(valor!);
                    return digitos.length == 11
                        ? null
                        : 'Informe um CPF com 11 dígitos';
                  },
                ),
              ] else ...[
                _campo(
                  'Razão social',
                  _razaoSocialController,
                  hint: 'Nome jurídico da empresa',
                ),
                _campo(
                  'CNPJ',
                  _cnpjController,
                  hint: '00.000.000/0000-00',
                  keyboard: TextInputType.text,
                  formatters: [cnpjInputFormatter()],
                  validator: (valor) {
                    final obrigatorio = _obrigatorio(valor);
                    if (obrigatorio != null) return obrigatorio;
                    final limpo = InputMasks.limparCnpj(valor!);
                    return limpo.length == 14
                        ? null
                        : 'Informe um CNPJ com 14 caracteres';
                  },
                ),
                _campo(
                  'Nome da empresa',
                  _nomeController,
                  hint: 'Nome exibido no aplicativo',
                  autofill: AutofillHints.organizationName,
                ),
              ],
              _campo(
                'E-mail',
                _emailController,
                hint: _isCidadao ? 'voce@exemplo.com' : 'contato@empresa.com',
                keyboard: TextInputType.emailAddress,
                autofill: AutofillHints.email,
                validator: (valor) {
                  final obrigatorio = _obrigatorio(valor);
                  if (obrigatorio != null) return obrigatorio;
                  final texto = valor!.trim();
                  return texto.contains('@') && texto.contains('.')
                      ? null
                      : 'Informe um e-mail válido';
                },
              ),
              _campo(
                'Senha',
                _senhaController,
                hint: 'Mínimo de 6 caracteres',
                password: true,
                visible: _mostrarSenha,
                onToggleVisible: () =>
                    setState(() => _mostrarSenha = !_mostrarSenha),
                autofill: AutofillHints.newPassword,
                validator: (valor) =>
                    _obrigatorio(valor) ??
                    (valor!.length < 6 ? 'Use pelo menos 6 caracteres' : null),
              ),
              _campo(
                'Confirmar senha',
                _senhaConfirmacaoController,
                hint: 'Repita a senha',
                password: true,
                visible: _mostrarConfirmacao,
                onToggleVisible: () =>
                    setState(() => _mostrarConfirmacao = !_mostrarConfirmacao),
                last: true,
                autofill: AutofillHints.newPassword,
                validator: (valor) =>
                    _obrigatorio(valor) ??
                    (valor != _senhaController.text
                        ? 'As senhas não conferem'
                        : null),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: AppShadows.subtle,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ConsentCheckboxRow(
                      checkboxKey: const Key('cadastro_aceite_termos_check'),
                      value: _aceitouTermos,
                      enabled: !_carregando,
                      prefix: 'Li e aceito os ',
                      linkLabel: 'Termos de Uso',
                      linkKey: const Key('cadastro_ler_termos_btn'),
                      onChanged: (v) => setState(() {
                        _aceitouTermos = v;
                        if (_aceitouTermos && _aceitouPrivacidade) {
                          _mostrarErroLgpd = false;
                        }
                      }),
                      onOpenDocument: () => showLegalDocumentSheet(
                        context,
                        titulo: 'Termos de Uso',
                        conteudo: textoTermosUso,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _ConsentCheckboxRow(
                      checkboxKey: const Key(
                        'cadastro_aceite_privacidade_check',
                      ),
                      value: _aceitouPrivacidade,
                      enabled: !_carregando,
                      prefix: 'Li e aceito a ',
                      linkLabel: 'Política de Privacidade',
                      linkKey: const Key('cadastro_ler_privacidade_btn'),
                      onChanged: (v) => setState(() {
                        _aceitouPrivacidade = v;
                        if (_aceitouTermos && _aceitouPrivacidade) {
                          _mostrarErroLgpd = false;
                        }
                      }),
                      onOpenDocument: () => showLegalDocumentSheet(
                        context,
                        titulo: 'Política de Privacidade',
                        conteudo: textoPoliticaPrivacidade,
                      ),
                    ),
                    if (_mostrarErroLgpd &&
                        (!_aceitouTermos || !_aceitouPrivacidade)) ...[
                      const SizedBox(height: 6),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          'Aceite os Termos de Uso e a Política de Privacidade para continuar.',
                          style: TextStyle(
                            color: AppColors.error,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _carregando ? null : _criarConta,
                icon: _carregando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.person_add_alt_outlined, size: 18),
                label: Text(_carregando ? 'Criando conta...' : 'Criar conta'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _campo(
    String label,
    TextEditingController controller, {
    String? hint,
    String? autofill,
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
    bool password = false,
    bool visible = false,
    VoidCallback? onToggleVisible,
    bool last = false,
    FormFieldValidator<String>? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: AuthField(
        label: '$label *',
        child: TextFormField(
          key: ValueKey(label),
          controller: controller,
          enabled: !_carregando,
          inputFormatters: formatters,
          decoration: InputDecoration(
            hintText: hint,
            suffixIcon: password && onToggleVisible != null
                ? IconButton(
                    tooltip: visible ? 'Ocultar senha' : 'Mostrar senha',
                    onPressed: _carregando ? null : onToggleVisible,
                    icon: Icon(
                      visible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 20,
                    ),
                  )
                : null,
          ),
          keyboardType: keyboard,
          obscureText: password && !visible,
          autocorrect: !password,
          enableSuggestions: !password,
          autofillHints: autofill == null ? null : [autofill],
          textInputAction: last ? TextInputAction.done : TextInputAction.next,
          onFieldSubmitted: last ? (_) => _criarConta() : null,
          validator: validator ?? _obrigatorio,
        ),
      ),
    );
  }

  String? _obrigatorio(String? valor) =>
      (valor == null || valor.trim().isEmpty) ? 'Campo obrigatório' : null;
}

class _ConsentCheckboxRow extends StatelessWidget {
  const _ConsentCheckboxRow({
    required this.checkboxKey,
    required this.value,
    required this.enabled,
    required this.prefix,
    required this.linkLabel,
    required this.linkKey,
    required this.onChanged,
    required this.onOpenDocument,
  });

  final Key checkboxKey;
  final bool value;
  final bool enabled;
  final String prefix;
  final String linkLabel;
  final Key linkKey;
  final ValueChanged<bool> onChanged;
  final VoidCallback onOpenDocument;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Checkbox(
        key: checkboxKey,
        value: value,
        activeColor: AppColors.primary,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        onChanged: enabled ? (v) => onChanged(v ?? false) : null,
      ),
      Expanded(
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            GestureDetector(
              onTap: enabled ? () => onChanged(!value) : null,
              child: Text(
                prefix,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textDark,
                ),
              ),
            ),
            TextButton(
              key: linkKey,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: onOpenDocument,
              child: Text(
                linkLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const Text(
              ' *',
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.error,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
