abstract final class Display {
  static const labels = {
    'day': 'Daily',
    'week': 'Weekly',
    'month': 'Monthly',
    'open': 'Open',
    'in_progress': 'In Progress',
    'pending_review': 'Pending Review',
    'awaiting_requester': 'Awaiting Requester',
    'internal_it': 'Internal IT',
    'customer_support': 'Customer Support',
    'support_agent': 'Support Agent',
    'critical': 'Critical',
    'first_response': 'First Response',
    'sla_breached': 'SLA Breached',
    'unassigned': 'No Assignment',
    'not_applicable': 'Not Applicable',
    'knowledge_base': 'Knowledge Base',
    'ai_enabled': 'AI Enabled',
    'not_configured': 'Not Configured',
    'category_id': 'Category',
    'summary': 'Summary',
    'routing': 'Assignment',
    'reply': 'Suggested Reply',
  };
  static String action(Object? op) =>
      const {
        'summary': 'Generate Summary',
        'summarize': 'Generate Summary',
        'classify': 'Classify & Prioritize',
        'routing': 'Recommend Assignment',
        'recommend-routing': 'Recommend Assignment',
        'reply': 'Suggest Reply',
        'suggest-reply': 'Suggest Reply',
        'ask': 'Ask Knowledge Base',
      }['$op'] ??
      label(op);
  static const unavailable = 'Not Available';
  static const acronyms = {
    'ai': 'AI',
    'sla': 'SLA',
    'it': 'IT',
    'api': 'API',
    'n8n': 'n8n',
    'ollama': 'Ollama',
    'mysql': 'MySQL',
    'usd': 'USD',
  };
  static String label(Object? value) {
    if (value == null || '$value'.trim().isEmpty) return unavailable;
    if (labels.containsKey('$value')) return labels['$value']!;
    return '$value'
        .split(RegExp(r'[_.\s]+'))
        .map(
          (w) =>
              acronyms[w.toLowerCase()] ??
              (w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}'),
        )
        .join(' ');
  }

  static String number(num? value, {int digits = 0}) {
    if (value == null || !value.isFinite) return unavailable;
    final parts = value.toStringAsFixed(digits).split('.');
    final whole = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return parts.length == 1 ? whole : '$whole.${parts[1]}';
  }

  static String percent(num? v) =>
      v == null ? unavailable : '${number(v, digits: 1)}%';
  static String age(DateTime created) {
    final minutes = DateTime.now()
        .toUtc()
        .difference(created.toUtc())
        .inMinutes
        .clamp(0, 999999999);
    final hours = minutes ~/ 60;
    return hours >= 24
        ? '${hours ~/ 24}d ${hours % 24}h'
        : hours > 0
        ? '${hours}h ${minutes % 60}m'
        : '${minutes}m';
  }

  static String duration(num? seconds) {
    if (seconds == null || !seconds.isFinite) return unavailable;
    final m = (seconds.abs() / 60).floor();
    final sign = seconds < 0 ? '−' : '';
    return m < 60 ? '$sign${m}m' : '$sign${m ~/ 60}h ${m % 60}m';
  }

  static String bytes(num v) => v < 1024
      ? '${number(v)} B'
      : v < 1048576
      ? '${number(v / 1024, digits: 1)} KB'
      : '${number(v / 1048576, digits: 1)} MB';
  static String activity(String text) => text.replaceFirstMapped(
    RegExp(
      r'^(open|in_progress|pending|resolved|closed|cancelled) → (open|in_progress|pending|resolved|closed|cancelled)(?=:|$)',
    ),
    (m) => '${label(m[1])} → ${label(m[2])}',
  );
  static String date(Object? value) {
    final d = value is DateTime
        ? value.toLocal()
        : DateTime.tryParse('$value')?.toLocal();
    if (d == null) return unavailable;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}, ${d.hour % 12 == 0 ? 12 : d.hour % 12}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  static bool hidden(String key) =>
      key == 'id' ||
      ['token', 'access_token', 'authorization', 'request_id'].contains(key) ||
      key.endsWith('_id') ||
      RegExp(r'password|secret|signature|payload|settings').hasMatch(key);
  static String value(String key, Object? v) {
    if (v == null || v == '') return unavailable;
    if (v is bool) return v ? 'Yes' : 'No';
    if (key.endsWith('_at')) return date(v);
    if (v is num) {
      if (key.contains('percent')) return percent(v);
      if (key.endsWith('_hours')) return duration(v * 3600);
      if (key.endsWith('_seconds')) return duration(v);
      if (key.endsWith('_ms')) return '${number(v)} ms';
      if (key.contains('cost') || key.contains('budget'))
        return 'USD ${number(v, digits: 4)}';
      return number(v, digits: v == v.roundToDouble() ? 0 : 2);
    }
    if ([
      'status',
      'review_status',
      'ticket_type',
      'sentiment',
      'priority',
      'role',
      'role_code',
      'type',
      'operation',
      'visibility',
      'workflow',
      'last_result',
      'live_connection',
    ].contains(key))
      return label(v);
    return '$v';
  }
}
