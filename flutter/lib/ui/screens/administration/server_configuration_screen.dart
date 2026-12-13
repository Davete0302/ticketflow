import 'server_automation_configuration.dart';
import '../../widgets/stored_expansion_tile.dart';
import '../../widgets/automation_fields.dart';
import '../../../core/formatting/display_format.dart';
import '../../widgets/workspace_components.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_initializer.dart';
import '../../../core/providers/server_resource_provider.dart';
import '../../widgets/app_shell.dart';

class ServerConfigurationScreen extends StatelessWidget {
  const ServerConfigurationScreen({super.key, required this.ai});
  final bool ai;
  @override
  Widget build(BuildContext context) {
    if (!ai) return const ServerAutomationConfiguration();
    final api = context.read<AppServices>().api;
    if (api == null)
      return const AppShell(
        destination: null,
        content: Text('This administration page requires Server Mode.'),
      );
    return ChangeNotifierProvider(
      create: (_) => ServerResourceProvider(
        api,
        ai ? 'ai/settings' : 'automation',
        ai ? 'ai' : 'automation',
      )..load(),
      child: _ConfigurationPage(ai: ai),
    );
  }
}

class _ConfigurationPage extends StatefulWidget {
  const _ConfigurationPage({required this.ai});
  final bool ai;
  @override
  State<_ConfigurationPage> createState() => _ConfigurationPageState();
}

class _ConfigurationPageState extends State<_ConfigurationPage> {
  Map? health;
  bool checking = false;
  @override
  Widget build(BuildContext context) {
    final p = context.watch<ServerResourceProvider>();
    final settings = (p.data?['settings'] as Map?)?.cast<String, dynamic>();
    return AppShell(
      destination: null,
      pageTitle: widget.ai ? 'AI administration' : 'Automation configuration',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.ai ? 'AI settings and usage' : 'Automation settings',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          if (p.loading) const LinearProgressIndicator(),
          if (p.error != null) Text(p.error!),
          if (settings != null) ...[
            _ConfigurationForm(
              key: ValueKey(settings['version']),
              ai: widget.ai,
              settings: settings,
            ),
            if (widget.ai) ...[
              OutlinedButton(
                onPressed: checking
                    ? null
                    : () async {
                        setState(() => checking = true);
                        try {
                          final result =
                              await context.read<AppServices>().api!.request(
                                    'GET',
                                    'ai/health',
                                  )
                                  as Map;
                          if (mounted) setState(() => health = result);
                        } catch (_) {
                          if (mounted)
                            setState(
                              () => health = {
                                'status':
                                    'Health check failed; verify local services.',
                              },
                            );
                        } finally {
                          if (mounted) setState(() => checking = false);
                        }
                      },
                child: Text(
                  checking ? 'Checking…' : 'Check local provider health',
                ),
              ),
              if (health != null) DisplayData(health),
              const StoredExpansionTile(
                storageId: 'server-configuration-screen-1',
                maintainState: true,
                title: Text('Usage & Capacity'),
                children: [_AdminData(title: 'Last 30 days', path: 'ai/usage')],
              ),
              const StoredExpansionTile(
                storageId: 'server-configuration-screen-2',
                maintainState: true,
                title: Text('Execution History'),
                children: [
                  _AdminData(
                    title: 'AI executions',
                    path: 'ai/executions',
                    paged: true,
                  ),
                ],
              ),
            ] else ...[
              _AdminData(
                title: 'Automation execution and event history',
                path: 'automation',
                paged: true,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ConfigurationForm extends StatefulWidget {
  const _ConfigurationForm({
    super.key,
    required this.ai,
    required this.settings,
  });
  final bool ai;
  final Map<String, dynamic> settings;
  @override
  State<_ConfigurationForm> createState() => _ConfigurationFormState();
}

class _ConfigurationFormState extends State<_ConfigurationForm> {
  final form = GlobalKey<FormState>();
  late final value = Map<String, dynamic>.from(
    jsonDecode(jsonEncode(widget.settings)) as Map,
  );
  final Map<String, TextEditingController> controllers = {};
  bool dirty = false;
  String? saved;
  TextEditingController field(String key) => controllers.putIfAbsent(
    key,
    () => TextEditingController(
      text: value[key] is List
          ? const JsonEncoder.withIndent('  ').convert(value[key])
          : '${value[key] ?? ''}',
    ),
  );
  void changed() {
    dirty = true;
    context.read<ServerResourceProvider>().editing = true;
  }

  @override
  void dispose() {
    for (final c in controllers.values) c.dispose();
    super.dispose();
  }

  Widget toggle(String key, String label) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    value: value[key] == true,
    onChanged: (v) {
      changed();
      setState(() => value[key] = v);
    },
  );
  Widget input(
    String key,
    String label, {
    bool number = false,
    bool decimal = false,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextFormField(
      controller: field(key),
      maxLines: lines,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(labelText: label),
      onChanged: (_) => changed(),
      validator: (v) {
        if (v == null || v.trim().isEmpty) return 'Enter $label.';
        if (number && (decimal ? double.tryParse(v) : int.tryParse(v)) == null)
          return 'Enter a valid number.';
        if (lines > 1) {
          try {
            if (jsonDecode(v) is! List) return 'Enter a JSON array.';
          } catch (_) {
            return 'Enter valid JSON.';
          }
        }
        return null;
      },
    ),
  );
  @override
  Widget build(BuildContext context) {
    final p = context.watch<ServerResourceProvider>();
    final group = (value[widget.ai ? 'features' : 'workflows'] as Map)
        .cast<String, dynamic>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              toggle(
                'enabled',
                widget.ai
                    ? 'Enable AI independently of Telegram'
                    : 'Enable external automation',
              ),
              Text(
                widget.ai
                    ? 'Recommendations require human review. Cloud processing never activates as a fallback.'
                    : 'Telegram sends require configured n8n credentials and explicitly approved destinations. Saving these settings does not supply credentials.',
              ),
              if (widget.ai) ...[
                DropdownButtonFormField<String>(
                  initialValue: value['provider'] as String,
                  decoration: const InputDecoration(labelText: 'Provider'),
                  items: [
                    for (final v in ['ollama', 'cloud'])
                      DropdownMenuItem(value: v, child: Text(Display.label(v))),
                  ],
                  onChanged: (v) {
                    changed();
                    setState(() => value['provider'] = v);
                  },
                ),
                input('model', 'Model'),
                toggle(
                  'auto_analyze',
                  'Automatically analyze new tickets with local AI',
                ),
                toggle('cloud_enabled', 'Allow optional cloud processing'),
                toggle(
                  'cloud_consent',
                  'Explicitly consent to sending authorized context to the configured cloud provider',
                ),
              ] else ...[
                toggle(
                  'ready',
                  'I configured credentials, activated workflows and verified approved destinations',
                ),
                input('daily_time', 'Daily time (Asia/Manila, HH:mm)'),
                input('web_url', 'TicketFlow web URL'),
              ],
              StoredExpansionTile(
                storageId: 'server-configuration-screen-3',
                maintainState: true,
                title: Text(
                  widget.ai ? 'Available AI actions' : 'Enabled workflows',
                ),
                children: [
                  for (final key in group.keys)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(Display.label(key)),
                      value: group[key] == true,
                      onChanged: (v) {
                        changed();
                        setState(() => group[key] = v == true);
                        value[widget.ai ? 'features' : 'workflows'] = group;
                      },
                    ),
                ],
              ),
              if (widget.ai)
                StoredExpansionTile(
                  storageId: 'server-configuration-screen-4',
                  maintainState: true,
                  title: const Text('Usage Limits & Cloud Budget'),
                  children: [
                    for (final key in [
                      'per_user_daily',
                      'global_daily',
                      'concurrency',
                      'context_chars',
                      'context_tokens',
                      'output_tokens',
                      'timeout',
                      'cloud_daily_requests',
                    ])
                      input(key, Display.label(key), number: true),
                    for (final key in [
                      'cloud_daily_budget',
                      'input_price_per_million',
                      'output_price_per_million',
                    ])
                      input(
                        key,
                        Display.label(key),
                        number: true,
                        decimal: true,
                      ),
                    const Text(
                      'Cloud endpoint allowlists and credentials are deployment settings. Usage estimates are not billing guarantees.',
                    ),
                  ],
                )
              else ...[
                for (final key in ['rules', 'destinations'])
                  AutomationFields(
                    rows: value[key] as List,
                    destinations: key == 'destinations',
                    onChanged: (rows) {
                      changed();
                      setState(() => value[key] = rows);
                    },
                  ),
                const Text(
                  'Destinations require explicit audience approval. Bot credentials remain in n8n.',
                ),
              ],
              if (p.error != null) Text(p.error!),
              if (saved != null) Text(saved!),
              FilledButton(
                onPressed: p.working
                    ? null
                    : () async {
                        if (!form.currentState!.validate()) return;
                        final body = Map<String, Object?>.from(value);
                        for (final entry in controllers.entries) {
                          final text = entry.value.text.trim();
                          if (['rules', 'destinations'].contains(entry.key))
                            body[entry.key] = jsonDecode(text);
                          else if ([
                            'model',
                            'daily_time',
                            'web_url',
                          ].contains(entry.key))
                            body[entry.key] = text;
                          else
                            body[entry.key] = num.parse(text);
                        }
                        final result = await p.mutate(
                          widget.ai ? 'ai/settings' : 'automation',
                          widget.ai ? 'PATCH' : 'PUT',
                          body,
                        );
                        if (result != null) {
                          p.editing = false;
                          dirty = false;
                          if (mounted)
                            setState(() => saved = 'Settings saved.');
                          await p.load();
                        }
                      },
                child: Text(p.working ? 'Saving…' : 'Save settings'),
              ),
              if (p.updatesAvailable)
                const Text(
                  'Server settings changed. Your unsaved form has been preserved; refresh after copying it if a version conflict occurs.',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminData extends StatefulWidget {
  const _AdminData({
    required this.title,
    required this.path,
    this.paged = false,
  });
  final String title, path;
  final bool paged;
  @override
  State<_AdminData> createState() => _AdminDataState();
}

class _AdminDataState extends State<_AdminData> {
  int page = 0;
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => ServerResourceProvider(
      context.read<AppServices>().api!,
      widget.path,
      widget.path.startsWith('ai/') ? 'ai' : 'automation',
    )..load(),
    child: Builder(
      builder: (context) {
        final p = context.watch<ServerResourceProvider>();
        final rows =
            p.data?.entries.where((e) => e.value is List).toList() ?? [];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (p.loading) const LinearProgressIndicator(),
                if (p.error != null) Text(p.error!),
                if (p.data != null) ...[DisplayData(p.data)],
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: p.busy ? null : () => p.load(),
                      child: const Text('Refresh'),
                    ),
                    if (widget.paged) ...[
                      TextButton(
                        onPressed: page == 0 || p.busy
                            ? null
                            : () {
                                setState(() => page--);
                                p.load('${widget.path}?page=$page');
                              },
                        child: const Text('Previous'),
                      ),
                      Text('Page ${page + 1}'),
                      TextButton(
                        onPressed:
                            p.busy ||
                                !rows.any((e) => (e.value as List).length >= 25)
                            ? null
                            : () {
                                setState(() => page++);
                                p.load('${widget.path}?page=$page');
                              },
                        child: const Text('Next'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
