import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_states.dart';
import '../auth/auth_controller.dart';

/// Tela de partida: exibe a marca EcoTech enquanto verifica a sessão ativa.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authControllerProvider, (previous, proximo) {
      proximo.whenData((usuario) {
        context.go(usuario != null ? '/home' : '/login');
      });
    });

    final state = ref.watch(authControllerProvider);
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.surfaceSubtle,
              AppColors.background,
              AppColors.secondary,
            ],
            stops: [0.0, 0.58, 1.0],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: state.when(
                  loading: () => const _SplashCarregando(),
                  data: (_) => const _SplashCarregando(),
                  error: (erro, _) => _SplashErro(
                    error: erro,
                    onRetry: () =>
                        ref.read(authControllerProvider.notifier).reload(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SplashCarregando extends StatelessWidget {
  const _SplashCarregando();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset(
        'assets/images/Ecotech logo completa.png',
        width: 210,
        fit: BoxFit.contain,
        semanticLabel: 'EcoTech',
      ),
      const SizedBox(height: 16),
      const Text(
        'Descarte responsável com impacto real',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.textLight,
        ),
      ),
      const SizedBox(height: 36),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(24),
          boxShadow: AppShadows.subtle,
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: AppColors.primary,
              ),
            ),
            SizedBox(width: 12),
            Text(
              'Verificando sua sessão...',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryDark,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _SplashErro extends StatelessWidget {
  const _SplashErro({required this.onRetry, required this.error});

  final Object error;

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset(
        'assets/images/ecotech navbar.png',
        width: 136,
        fit: BoxFit.contain,
        semanticLabel: 'EcoTech',
      ),
      Flexible(
        child: AppErrorState(
          error: error,
          fallbackMessage: 'Não foi possível verificar sua sessão.',
          onRetry: onRetry,
        ),
      ),
    ],
  );
}
