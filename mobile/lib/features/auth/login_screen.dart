import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

enum _EtapaRecuperacao { email, codigo, novaSenha }

class _RecuperarSenhaSheet extends ConsumerStatefulWidget {
  const _RecuperarSenhaSheet();

  @override
  ConsumerState<_RecuperarSenhaSheet> createState() =>
      _RecuperarSenhaSheetState();
}

class _RecuperarSenhaSheetState extends ConsumerState<_RecuperarSenhaSheet> {
  final _email = TextEditingController();
  final _digitos = List.generate(6, (_) => TextEditingController());
  final _focos = List.generate(6, (_) => FocusNode());
  final _keyFocos = List.generate(6, (_) => FocusNode(skipTraversal: true));
  final _novaSenha = TextEditingController();
  final _confirma = TextEditingController();
  _EtapaRecuperacao _etapa = _EtapaRecuperacao.email;
  bool _enviando = false;
  bool _mostrarSenha = false;
  bool _mostrarConfirma = false;
  String? _erro;
  String? _aviso;
  String? _codigoDev;

  String get _codigoCompleto => _digitos.map((c) => c.text.trim()).join();

  @override
  void dispose() {
    _email.dispose();
    for (final c in _digitos) {
      c.dispose();
    }
    for (final f in _focos) {
      f.dispose();
    }
    for (final f in _keyFocos) {
      f.dispose();
    }
    _novaSenha.dispose();
    _confirma.dispose();
    super.dispose();
  }

  void _preencherCodigo(String raw) {
    final limpo = raw.replaceAll(RegExp(r'\D'), '');
    for (var i = 0; i < 6; i++) {
      _digitos[i].text = i < limpo.length ? limpo[i] : '';
    }
    if (limpo.length >= 6) {
      _focos[5].requestFocus();
    } else if (limpo.isNotEmpty) {
      _focos[limpo.length].requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final titulo = switch (_etapa) {
      _EtapaRecuperacao.email => 'Recuperar senha',
      _EtapaRecuperacao.codigo => 'Digite o código de verificação',
      _EtapaRecuperacao.novaSenha => 'Definir nova senha',
    };
    final subtitulo = switch (_etapa) {
      _EtapaRecuperacao.email =>
        'Informe o e-mail da sua conta para receber o código de 6 dígitos.',
      _EtapaRecuperacao.codigo =>
        'Digite os 6 dígitos enviados para ${_email.text.trim()}.',
      _EtapaRecuperacao.novaSenha =>
        'Crie uma nova senha segura com pelo menos 6 caracteres.',
    };
    return SafeArea(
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
              titulo,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitulo,
              style: const TextStyle(fontSize: 13, color: AppColors.textLight),
            ),
            const SizedBox(height: 18),
            if (_etapa == _EtapaRecuperacao.email)
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'E-mail cadastrado',
                  hintText: 'voce@exemplo.com',
                ),
              )
            else if (_etapa == _EtapaRecuperacao.codigo) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(
                  6,
                  (i) => SizedBox(
                    width: 46,
                    child: KeyboardListener(
                      focusNode: _keyFocos[i],
                      onKeyEvent: (event) {
                        if (event is KeyDownEvent &&
                            event.logicalKey == LogicalKeyboardKey.backspace &&
                            _digitos[i].text.isEmpty &&
                            i > 0) {
                          _digitos[i - 1].clear();
                          _focos[i - 1].requestFocus();
                          setState(() => _erro = null);
                        }
                      },
                      child: TextField(
                        key: ValueKey('otp_box_$i'),
                        controller: _digitos[i],
                        focusNode: _focos[i],
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          counterText: '',
                          contentPadding: EdgeInsets.symmetric(vertical: 12),
                        ),
                        onChanged: (valor) {
                          if (valor.length > 1) {
                            _preencherCodigo(valor);
                          } else if (valor.isNotEmpty && i < 5) {
                            _focos[i + 1].requestFocus();
                          }
                          setState(() => _erro = null);
                        },
                      ),
                    ),
                  ),
                ),
              ),
              if (_codigoDev != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.secondary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.developer_mode_rounded,
                        size: 18,
                        color: AppColors.primaryDark,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Código em ambiente dev: $_codigoDev',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _preencherCodigo(_codigoDev!);
                          _erro = null;
                        }),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 32),
                        ),
                        child: const Text('Preencher'),
                      ),
                    ],
                  ),
                ),
              ],
            ] else ...[
              TextField(
                controller: _novaSenha,
                obscureText: !_mostrarSenha,
                decoration: InputDecoration(
                  labelText: 'Nova senha',
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _mostrarSenha = !_mostrarSenha),
                    icon: Icon(
                      _mostrarSenha
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _confirma,
                obscureText: !_mostrarConfirma,
                decoration: InputDecoration(
                  labelText: 'Confirmar nova senha',
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _mostrarConfirma = !_mostrarConfirma),
                    icon: Icon(
                      _mostrarConfirma
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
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
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _enviando ? null : _acaoSecundaria,
                    child: Text(switch (_etapa) {
                      _EtapaRecuperacao.email => 'Cancelar',
                      _EtapaRecuperacao.codigo => 'Alterar e-mail',
                      _EtapaRecuperacao.novaSenha => 'Voltar ao código',
                    }),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _enviando ? null : _acaoPrincipal,
                    child: Text(
                      _enviando
                          ? 'Enviando...'
                          : switch (_etapa) {
                              _EtapaRecuperacao.email => 'Enviar código',
                              _EtapaRecuperacao.codigo => 'Continuar',
                              _EtapaRecuperacao.novaSenha => 'Salvar senha',
                            },
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _acaoSecundaria() {
    if (_etapa == _EtapaRecuperacao.email) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _erro = null;
      _etapa = _etapa == _EtapaRecuperacao.novaSenha
          ? _EtapaRecuperacao.codigo
          : _EtapaRecuperacao.email;
    });
  }

  Future<void> _acaoPrincipal() async {
    switch (_etapa) {
      case _EtapaRecuperacao.email:
        await _solicitar();
      case _EtapaRecuperacao.codigo:
        if (_codigoCompleto.length != 6) {
          setState(() => _erro = 'Digite os 6 dígitos do código de verificação.');
          return;
        }
        setState(() {
          _erro = null;
          _aviso = null;
          _etapa = _EtapaRecuperacao.novaSenha;
        });
      case _EtapaRecuperacao.novaSenha:
        await _redefinir();
    }
  }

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
      final msgBase =
          resp['mensagem'] as String? ??
          'Instruções enviadas se o e-mail estiver cadastrado.';
      for (final c in _digitos) {
        c.clear();
      }
      setState(() {
        _etapa = _EtapaRecuperacao.codigo;
        _codigoDev = (devToken != null && devToken.isNotEmpty)
            ? devToken
            : null;
        _aviso = msgBase;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focos.first.requestFocus();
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
    if (_codigoCompleto.length != 6) {
      setState(() {
        _erro = 'Informe o código de 6 dígitos.';
        _etapa = _EtapaRecuperacao.codigo;
      });
      return;
    }
    if (_novaSenha.text.length < 6) {
      setState(
        () => _erro = 'A nova senha deve ter pelo menos 6 caracteres.',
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
            token: _codigoCompleto,
            novaSenha: _novaSenha.text,
            confirmacao: _confirma.text,
          );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Senha redefinida com sucesso! Faça login novamente.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        final msg = error is ApiException
            ? error.mensagem
            : 'Não foi possível redefinir a senha.';
        setState(() {
          _erro = msg;
          if (msg.toLowerCase().contains('código') ||
              msg.toLowerCase().contains('codigo') ||
              msg.toLowerCase().contains('expirado')) {
            _etapa = _EtapaRecuperacao.codigo;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }
}
