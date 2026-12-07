import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_motion.dart';

class OpportunitiesHeader extends StatelessWidget {
  const OpportunitiesHeader({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Oportunidades de coleta',
        style: TextStyle(
          fontSize: 26,
          height: 1.12,
          letterSpacing: -0.5,
          fontWeight: FontWeight.w800,
          color: AppColors.textDark,
        ),
      ),
      const SizedBox(height: 6),
      const Text(
        'Aceite coletas dentro da área atendida pelas suas bases.',
        style: TextStyle(
          fontSize: 13.5,
          color: AppColors.textLight,
          fontWeight: FontWeight.w500,
        ),
      ),
      const SizedBox(height: 16),
      AppTapScale(
        onTap: () => context.push('/empresa/bases'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(14),
            boxShadow: AppShadows.subtle,
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.warehouse, size: 18, color: AppColors.primary),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Gerenciar bases',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              SizedBox(width: 6),
              Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.secondary,
          borderRadius: BorderRadius.circular(20),
          boxShadow: AppShadows.subtle,
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(LucideIcons.lock, size: 20, color: AppColors.primary),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Privacidade protegida',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'O endereço e o contato só são liberados para a empresa que aceitar a coleta.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.textLight,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 22),
    ],
  );
}
