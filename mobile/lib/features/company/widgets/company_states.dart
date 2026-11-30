import 'package:flutter/material.dart';

import '../../../shared/widgets/app_states.dart';

class CompanyError extends StatelessWidget {
  const CompanyError({required this.error, required this.onRetry, super.key});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) =>
      AppErrorState(error: error, onRetry: onRetry);
}

class CompanyEmpty extends StatelessWidget {
  const CompanyEmpty({required this.message, this.action, super.key});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => AppEmptyState(
    message: message,
    icon: Icons.inbox_outlined,
    action: action,
  );
}
