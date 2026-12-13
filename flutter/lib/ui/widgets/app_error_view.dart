import 'stored_expansion_tile.dart';
import 'package:flutter/services.dart';
import '../../core/logging/diagnostics.dart';
import 'package:flutter/material.dart';
import '../../core/constants/app_labels.dart';

class AppErrorView extends StatelessWidget {
  const AppErrorView({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
    this.diagnostics,
    this.selectableDiagnostics = true,
  });
  final String? diagnostics;
  final bool selectableDiagnostics;
  final String title;
  final String message;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (diagnostics != null)
              StoredExpansionTile(
                storageId: 'app-error-view-1',
                title: const Text('Diagnostic Details'),
                children: [
                  if (selectableDiagnostics)
                    SelectableText(
                      Diagnostics.sanitize(diagnostics),
                      style: const TextStyle(fontSize: 12),
                    ),
                  if (!selectableDiagnostics)
                    Text(
                      Diagnostics.sanitize(diagnostics),
                      style: const TextStyle(fontSize: 12),
                    ),
                  TextButton.icon(
                    onPressed: () => Clipboard.setData(
                      ClipboardData(text: Diagnostics.sanitize(diagnostics)),
                    ),
                    icon: const Icon(Icons.copy),
                    label: const Text('Copy Diagnostics'),
                  ),
                ],
              ),
            if (onRetry != null) ...[
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text(AppLabels.retry),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
