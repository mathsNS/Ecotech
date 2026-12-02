import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/theme/app_colors.dart';
import 'auth_controller.dart';
import 'widgets/auth_field.dart';
import 'widgets/auth_layout.dart';
import 'widgets/auth_role_selector.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _credencialController = TextEditingController();
  final _senhaController = TextEditingController();
  AuthRole _tipo = AuthRole.cidadao;
  bool _carregando = false;
  bool _mostrarSenha = false;
  bool _lembrarMe = false;

  static const _configPorTipo = {
    AuthRole.cidadao: (label: 'CPF', hint: '000.000.000-00'),
    AuthRole.empresa: (label: 'CNPJ', hint: '00.000.000/0000-00'),
    AuthRole.administrador: (label: 'E-mail', hint: 'admin@ecotech.com'),
  };

  @override
  void dispose() {
    _credencialController.dispose();
    _senhaController.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (_carregando || !_formKey.currentState!.validate()) return;

    setState(() => _carregando = true);
    await ref
        .read(authControllerProvider.notifier)
        .login(
          tipo: _tipo.name,
          credencial: _credencialController.text.trim(),
          senha: _senhaController.text,
          lembrarMe: _lembrarMe,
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

  String? _validarCredencial(String? valor) {
    final texto = valor?.trim() ?? '';
    if (texto.isEmpty) return 'Campo obrigatório';
    if (_tipo == AuthRole.cidadao) {
      final digitos = texto.replaceAll(RegExp(r'\D'), '');
      if (digitos.length != 11) return 'Informe um CPF com 11 dígitos';
    } else if (_tipo == AuthRole.empresa) {
      final limpo = texto.replaceAll(RegExp(r'[^0-9A-Za-z]'), '');
      if (limpo.length != 14) return 'Informe um CNPJ com 14 caracteres';
    } else if (!texto.contains('@') || !texto.contains('.')) {
      return 'Informe um e-mail válido';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final config = _configPorTipo[_tipo]!;

    return AuthLayout(
      title: 'Que bom te ver',
      subtitle: 'Entre para continuar reciclando com impacto.',
      footer: TextButton(
        onPressed: _carregando ? null : () => context.go('/cadastro'),
        child: const Text('Não tem uma conta? Criar conta'),
      ),
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthRoleSelector(
                roles: AuthRole.values,
                value: _tipo,
                onChanged: _carregando
                    ? null
                    : (tipo) => setState(() {
                        _tipo = tipo;
                        _credencialController.clear();
                        _formKey.currentState?.reset();
                      }),
              ),
              const SizedBox(height: 20),
              AuthField(
                label: config.label,
                child: TextFormField(
                  controller: _credencialController,
                  enabled: !_carregando,
                  decoration: InputDecoration(hintText: config.hint),
                  keyboardType: _tipo == AuthRole.administrador
                      ? TextInputType.emailAddress
                      : _tipo == AuthRole.empresa
                      ? TextInputType.text
                      : TextInputType.number,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.username],
                  autocorrect: false,
                  validator: _validarCredencial,
                ),
              ),
              const SizedBox(height: 16),
              AuthField(
                label: 'Senha',
                child: TextFormField(
                  controller: _senhaController,
                  enabled: !_carregando,
                  decoration: InputDecoration(
                    hintText: 'Sua senha',
                    suffixIcon: IconButton(
                      tooltip: _mostrarSenha
                          ? 'Ocultar senha'
                          : 'Mostrar senha',
                      onPressed: _carregando
                          ? null
                          : () =>
                                setState(() => _mostrarSenha = !_mostrarSenha),
                      icon: Icon(
                        _mostrarSenha
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                  obscureText: !_mostrarSenha,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _entrar(),
                  validator: (valor) => (valor == null || valor.isEmpty)
                      ? 'Campo obrigatório'
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _carregando
                        ? null
                        : () => setState(() => _lembrarMe = !_lembrarMe),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: _lembrarMe,
                          visualDensity: VisualDensity.compact,
                          onChanged: _carregando
                              ? null
                              : (v) => setState(() => _lembrarMe = v == true),
                        ),
                        const Flexible(
                          child: Text(
                            'Lembrar de mim',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _carregando ? null : _abrirRecuperacaoSenha,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Esqueci minha senha',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _carregando ? null : _entrar,
                icon: _carregando
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.login, size: 18),
                label: Text(_carregando ? 'Entrando...' : 'Entrar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _abrirRecuperacaoSenha() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _RecuperarSenhaSheet(),
  );
}

class _RecuperarSenhaSheet extends ConsumerStatefulWidget {
  const _RecuperarSenhaSheet();

  @override
  ConsumerState<_RecuperarSenhaSheet> createState() =>
      _RecuperarSenhaSheetState();
}

class _RecuperarSenhaSheetState extends ConsumerState<_RecuperarSenhaSheet> {
  final _email = TextEditingController();
  final _token = TextEditingController();
  final _novaSenha = TextEditingController();
  final _confirma = TextEditingController();
  bool _etapaCodigo = false;
  bool _enviando = false;
  String? _erro;
  String? _aviso;

  @override
  void dispose() {
    _email.dispose();
    _token.dispose();
    _novaSenha.dispose();
    _confirma.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _etapaCodigo ? 'Redefinir senha' : 'Recuperar senha',
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _etapaCodigo
                ? 'Informe o código recebido por e-mail e escolha uma nova senha.'
                : 'Informe o e-mail da sua conta para receber o código de recuperação.',
            style: const TextStyle(fontSize: 13, color: AppColors.textLight),
          ),
          const SizedBox(height: 16),
          if (!_etapaCodigo)
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'E-mail cadastrado',
                hintText: 'voce@exemplo.com',
              ),
            )
          else ...[
            TextField(
              controller: _token,
              decoration: const InputDecoration(
                labelText: 'Código de recuperação',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _novaSenha,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Nova senha'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _confirma,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Confirmar nova senha',
              ),
            ),
          ],
          if (_aviso != null) ...[
            const SizedBox(height: 10),
            Text(
              _aviso!,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.primaryDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (_erro != null) ...[
            const SizedBox(height: 10),
            Text(
              _erro!,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.errorText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _enviando ? null : () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: _enviando
                      ? null
                      : _etapaCodigo
                      ? _redefinir
                      : _solicitar,
                  child: Text(
                    _enviando
                        ? 'Enviando...'
                        : _etapaCodigo
                        ? 'Salvar senha'
                        : 'Enviar código',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Future<void> _solicitar() async {
    final email = _email.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _erro = 'Informe um e-mail válido.');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      final resp = await ref.read(authRepositoryProvider).esqueciSenha(email);
      if (!mounted) return;
      final devToken = resp['reset_token_dev'] as String?;
      if (devToken != null && devToken.isNotEmpty) {
        _token.text = devToken;
      }
      final msgBase =
          resp['mensagem'] as String? ??
          'Instruções enviadas se o e-mail estiver cadastrado.';
      setState(() {
        _etapaCodigo = true;
        _aviso = (devToken != null && devToken.isNotEmpty)
            ? '$msgBase\nCódigo (ambiente dev): $devToken'
            : msgBase;
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _erro = error is ApiException
              ? error.mensagem
              : 'Não foi possível enviar o código.',
        );
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _redefinir() async {
    if (_token.text.trim().isEmpty || _novaSenha.text.length < 6) {
      setState(
        () => _erro = 'Informe o código e uma nova senha com ao menos 6 caracteres.',
      );
      return;
    }
    if (_novaSenha.text != _confirma.text) {
      setState(() => _erro = 'As senhas não coincidem.');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .redefinirSenha(
            token: _token.text,
            novaSenha: _novaSenha.text,
            confirmacao: _confirma.text,
          );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Senha redefinida com sucesso! Faça login novamente.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _erro = error is ApiException
              ? error.mensagem
              : 'Não foi possível redefinir a senha.',
        );
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }
}
