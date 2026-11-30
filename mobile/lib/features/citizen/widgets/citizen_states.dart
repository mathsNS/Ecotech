import 'package:flutter/material.dart';

import '../../../shared/widgets/app_states.dart';

class CitizenError extends StatelessWidget {
  const CitizenError({required this.error, required this.onRetry, super.key});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) =>
      AppErrorState(error: error, onRetry: onRetry);
}

class CitizenEmpty extends StatelessWidget {
  const CitizenEmpty({required this.message, this.action, super.key});
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => AppEmptyState(
    message: message,
    icon: Icons.inventory_2_outlined,
    action: action,
  );
}
