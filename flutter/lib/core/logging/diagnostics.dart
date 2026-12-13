abstract final class Diagnostics {
  static String sanitize(Object? value) => '$value'
      .replaceAll(
        RegExp(r'Bearer\s+[^\s,;]+', caseSensitive: false),
        'Bearer [redacted]',
      )
      .replaceAllMapped(
        RegExp(
          r'''(["']?(?:password|token|secret|signature|authorization|api_key)["']?\s*[:=]\s*)(?:"[^"]*"|'[^']*'|[^\s,;}]+)''',
          caseSensitive: false,
        ),
        (m) => '${m[1]}[redacted]',
      )
      .replaceAll(RegExp(r'://[^/@\s]+:[^/@\s]+@'), '://[redacted]@');
  static String startup(Object error) {
    final type = error.runtimeType.toString().toLowerCase();
    if (type.contains('filesystem'))
      return 'Workspace files could not be accessed. Check folder permissions and available space, then retry. Existing data has been preserved.';
    if (type.contains('database') || type.contains('sqlite'))
      return 'The local database could not be opened. Close other TicketFlow windows and retry. Do not delete your database; copy diagnostics if the problem persists.';
    if (type.contains('format'))
      return 'Saved workspace configuration could not be read. Copy diagnostics for troubleshooting; existing configuration has been preserved.';
    return 'Workspace initialization could not complete. Copy diagnostics to identify the failing component, then retry.';
  }

  static String ai(Object? failure) =>
      const {
        'expired':
            'This request expired before completion. Regenerate it. If this repeats, ask an administrator to check scheduler dispatch and workflow availability.',
        'provider_unavailable':
            'The configured AI provider is unavailable. Ask an administrator to check Ollama or the selected provider, then regenerate.',
        'invalid_output':
            'The AI response did not pass validation. No recommendation was applied. Regenerate the request.',
        'integration_failure':
            'The automation workflow could not complete delivery. Ask an administrator to check the dedicated workflow service, then regenerate.',
      }['$failure'] ??
      'AI processing could not complete. No changes were applied. Regenerate or ask an administrator to inspect service health.';
}
