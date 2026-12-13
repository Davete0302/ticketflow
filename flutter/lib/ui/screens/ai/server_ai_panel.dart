import '../../widgets/stored_expansion_tile.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_initializer.dart';
import '../../../core/formatting/display_format.dart';
import '../../../core/logging/diagnostics.dart';
import '../../../core/providers/server_resource_provider.dart';
import '../../../core/providers/ticket_detail_provider.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/workspace_components.dart';

class TicketAssistantScope extends StatelessWidget {
  const TicketAssistantScope({
    super.key,
    required this.ticketId,
    required this.child,
  });
  final String ticketId;
  final Widget child;
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    key: ValueKey(('ticket-ai-feed', ticketId)),
    create: (_) => ServerResourceProvider(
      context.read<AppServices>().api!,
      'tickets/$ticketId/ai/recommendations',
      'ai',
    )..load(),
    child: child,
  );
}

class ServerAiPanel extends StatelessWidget {
  const ServerAiPanel({
    super.key,
    required this.ticketId,
    required this.version,
    required this.staff,
    required this.onDraft,
    this.replyOnly = false,
  });
  final String ticketId;
  final int version;
  final bool staff, replyOnly;
  final ValueChanged<String> onDraft;
  @override
  Widget build(BuildContext context) => _AiBody(
    key: ValueKey(('ticket-ai-panel', ticketId, replyOnly)),
    ticketId: ticketId,
    version: version,
    staff: staff,
    onDraft: onDraft,
    replyOnly: replyOnly,
  );
}

class _AiBody extends StatefulWidget {
  const _AiBody({
    super.key,
    required this.ticketId,
    required this.version,
    required this.staff,
    required this.onDraft,
    required this.replyOnly,
  });
  final String ticketId;
  final int version;
  final bool staff, replyOnly;
  final ValueChanged<String> onDraft;
  @override
  State<_AiBody> createState() => _AiBodyState();
}

class _AiBodyState extends State<_AiBody> {
  String style = 'professional';
  String? selected;
  List<dynamic> related = [];
  Future<void> generate(String operation) async {
    final p = context.read<ServerResourceProvider>();
    final result = await p.mutate(
      'tickets/${widget.ticketId}/ai/$operation',
      'POST',
      {'style': style, 'comprehensive': operation == 'classify'},
    );
    if (result is Map) {
      selected = result['id'] as String?;
      await p.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ServerResourceProvider>();
    final rows = (p.data?['requests'] as List? ?? [])
        .where(
          (r) => widget.replyOnly
              ? r['operation'] == 'reply'
              : r['operation'] != 'reply' && r['operation'] != 'ask',
        )
        .toList();
    final row =
        rows.where((r) => r['id'] == selected).firstOrNull ?? rows.firstOrNull;
    final busy = rows.any(
      (r) =>
          ['pending', 'processing'].contains(r['status']) &&
          DateTime.tryParse('${r['expires_at']}')?.isAfter(DateTime.now()) !=
              false,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                size: 20,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                widget.replyOnly ? 'Suggested Reply' : 'AI Insights',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            widget.replyOnly
                ? 'Generate a draft, edit it, and send it yourself.'
                : 'Review the analysis before applying changes. Ticket fields remain unchanged until you approve.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (widget.replyOnly) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: p.working || busy
                    ? null
                    : () => generate('suggest-reply'),
                icon: const Icon(Icons.edit_note),
                label: Text(
                  row == null ? 'Generate Draft' : 'Regenerate Draft',
                ),
              ),
            ),
            StoredExpansionTile(
              storageId: 'server-ai-panel-1',
              tilePadding: EdgeInsets.zero,
              title: const Text('Reply Style'),
              children: [
                DropdownButtonFormField<String>(
                  initialValue: style,
                  isExpanded: true,
                  items: [
                    for (final v in [
                      'professional',
                      'troubleshooting',
                      'information_request',
                      'resolution',
                      'follow_up',
                    ])
                      DropdownMenuItem(value: v, child: Text(Display.label(v))),
                  ],
                  onChanged: (v) => setState(() => style = v!),
                ),
              ],
            ),
          ] else ...[
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (widget.staff)
                  FilledButton.icon(
                    onPressed: p.working || busy
                        ? null
                        : () => generate('classify'),
                    icon: const Icon(Icons.insights_outlined),
                    label: Text(
                      row == null ? 'Analyze Ticket' : 'Regenerate Insights',
                    ),
                  ),
                OutlinedButton(
                  onPressed: p.working || busy
                      ? null
                      : () => generate('summarize'),
                  child: const Text('Summarize Ticket'),
                ),
              ],
            ),
            StoredExpansionTile(
              storageId: 'server-ai-panel-2',
              tilePadding: EdgeInsets.zero,
              title: const Text('Related Tickets'),
              children: [
                TextButton(
                  onPressed: p.working
                      ? null
                      : () async {
                          final result = await p.mutate(
                            'tickets/${widget.ticketId}/ai/similar-tickets',
                            'POST',
                            {},
                          );
                          if (result is Map && mounted)
                            setState(() => related = result['tickets'] as List);
                        },
                  child: const Text('Find Related Tickets'),
                ),
                for (final t in related)
                  ListTile(
                    title: Text('${t['reference']} · ${t['issue']}'),
                    subtitle: t['resolution'] == null
                        ? null
                        : Text('${t['resolution']}'),
                    onTap: () =>
                        Navigator.pushNamed(context, '/tickets/${t['id']}'),
                  ),
              ],
            ),
          ],
          if (p.error != null)
            Text(
              p.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (p.loading) const LinearProgressIndicator(),
          if (rows.length > 1)
            StoredExpansionTile(
              storageId: 'ai-history:${widget.ticketId}:${widget.replyOnly}',
              maintainState: true,
              title: const Text('Previous Results'),
              children: [
                DropdownButtonFormField<String>(
                  key: ValueKey((
                    'ai-history',
                    widget.ticketId,
                    widget.replyOnly,
                    row?['id'],
                  )),
                  initialValue: row?['id'] as String?,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Previous Results',
                  ),
                  items: [
                    for (final r in rows)
                      DropdownMenuItem(
                        value: r['id'] as String,
                        child: Text(
                          '${r['comprehensive'] == true ? 'AI Insights' : Display.action(r['operation'])} · ${Display.label(r['processing_state'] ?? r['status'])}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => selected = v),
                ),
              ],
            ),
          if (row != null)
            _AiResult(
              key: ValueKey((
                'ai-result',
                widget.ticketId,
                widget.replyOnly,
                row['id'],
              )),
              row: Map<String, dynamic>.from(row as Map),
              version: widget.version,
              onDraft: widget.onDraft,
            ),
          if (!widget.replyOnly)
            TextButton.icon(
              onPressed: () => Navigator.pushNamed(context, '/ai-assistant'),
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('Ask the Knowledge Base'),
            ),
        ],
      ),
    );
  }
}

class AiProgress extends StatefulWidget {
  const AiProgress(this.row, {super.key});
  final Map row;
  @override
  State<AiProgress> createState() => _AiProgressState();
}

class _AiProgressState extends State<AiProgress> {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && ['pending', 'processing'].contains(widget.row['status']))
        setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.row;
    final created = DateTime.tryParse('${r['created_at']}');
    final expired =
        DateTime.tryParse('${r['expires_at']}')?.isBefore(DateTime.now()) ==
            true &&
        ['pending', 'processing'].contains(r['status']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WorkspaceStatus(
          expired ? 'expired' : '${r['processing_state'] ?? r['status']}',
        ),
        if (!expired && ['pending', 'processing'].contains(r['status']))
          Text(
            '${created == null ? 0 : DateTime.now().difference(created).inSeconds}s elapsed · You can keep working.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (r['processing_state'] == 'waiting_for_automation')
          const Text(
            'Waiting for the automation service to accept this request. If the wait persists, ask an administrator to check service health.',
          ),
        if (expired)
          const Text(
            'This request expired. Regenerate it; completed work is never replayed automatically.',
          ),
      ],
    );
  }
}

class _AiResult extends StatefulWidget {
  const _AiResult({super.key, required this.row, this.version, this.onDraft});
  final Map<String, dynamic> row;
  final int? version;
  final ValueChanged<String>? onDraft;
  @override
  State<_AiResult> createState() => _AiResultState();
}

class _AiResultState extends State<_AiResult> {
  final Set<String> fields = {};
  bool confirm = false;
  @override
  Widget build(BuildContext context) {
    final r = widget.row,
        rec = r['recommendation'] as Map?,
        result = rec?['result'] as Map?,
        p = context.watch<ServerResourceProvider>();
    final display = result == null ? null : Map<dynamic, dynamic>.from(result);
    if (display != null && widget.version != null) {
      final options = context.read<TicketDetailProvider>().options;
      String lookup(List<dynamic>? items, String id) =>
          items
              ?.where((v) => v.id == id)
              .map((v) => v.name as String)
              .firstOrNull ??
          'Unavailable';
      if (result!['category_id'] != null)
        display['category'] = lookup(
          options?.categories,
          result['category_id'] as String,
        );
      if (result['routing_id'] != null) {
        final ids = (result['routing_id'] as String).split(':');
        display['assignment'] =
            '${lookup(options?.teams, ids.first)} · ${ids.last == 'none' ? 'No agent' : lookup(options?.staff, ids.last)}';
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            r['comprehensive'] == true
                ? 'AI Insights'
                : Display.action(r['operation']),
            style: Theme.of(context).textTheme.titleSmall,
          ),

          AiProgress(r),
          if (r['operation'] == 'reply' &&
              rec?['review_status'] == 'accepted' &&
              result?['draft'] is String &&
              widget.onDraft != null)
            TextButton(
              onPressed: () => widget.onDraft!(result!['draft'] as String),
              child: const Text('Use Draft'),
            ),
          if (r['failure'] != null) Text(Diagnostics.ai(r['failure'])),
          if (r['stale'] == true)
            const Text('Outdated or source access changed. Regenerate.'),
          if (result != null) ...[
            AssistantResult(result: display!),
            if ((result['references'] as List? ?? []).isNotEmpty ||
                (result['suggested_articles'] as List? ?? []).isNotEmpty)
              StoredExpansionTile(
                storageId: 'ai-sources:${r['id']}',
                maintainState: true,
                title: const Text('Sources & Evidence'),
                children: [
            for (final ref in [
              ...(result['references'] as List? ?? []),
              ...(result['suggested_articles'] as List? ?? []),
            ])
              TextButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed('/knowledge/${ref['id']}'),
                child: Text('${ref['title']} · revision ${ref['version']}'),
              ),
                ],
              ),
          ],
          if (rec != null)
            Text('Review: ${Display.label(rec['review_status'])}'),
          if (rec != null &&
              rec['review_status'] == 'pending_review' &&
              r['stale'] != true) ...[
            if (r['operation'] == 'classify')
              for (final f
                  in (r['comprehensive'] == true
                      ? ['priority', 'category_id', 'assignment']
                      : ['priority', 'category_id']))
                CheckboxListTile(
                  title: Text(
                    'Apply ${f == 'category_id' ? 'Category' : Display.label(f)}',
                  ),
                  value: fields.contains(f),
                  onChanged: (v) => setState(
                    () => v == true ? fields.add(f) : fields.remove(f),
                  ),
                ),
            if (r['operation'] == 'routing' || fields.contains('assignment'))
              CheckboxListTile(
                title: const Text(
                  'I explicitly approve this assignment, including replacing any current assignment.',
                ),
                value: confirm,
                onChanged: (v) => setState(() => confirm = v == true),
              ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed:
                      p.working ||
                          ((r['operation'] == 'routing' ||
                                  fields.contains('assignment')) &&
                              !confirm)
                      ? null
                      : () async {
                          final response = await p.mutate(
                            'ai/recommendations/${rec['id']}/accept',
                            'POST',
                            {
                              'version': widget.version,
                              'fields': r['operation'] == 'routing'
                                  ? ['assignment']
                                  : fields.toList(),
                              'confirm_assignment': confirm,
                            },
                          );
                          if (response != null) {
                            if (response is Map && response['draft'] is String)
                              widget.onDraft?.call(response['draft'] as String);
                            if (context.mounted)
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Recommendation reviewed. Generated replies have not been sent.',
                                  ),
                                ),
                              );
                            if (fields.isNotEmpty && context.mounted)
                              await context.read<TicketDetailProvider>().load();
                            await p.load();
                          }
                        },
                  child: Text(
                    r['operation'] == 'reply'
                        ? 'Use Draft'
                        : fields.isNotEmpty
                        ? 'Apply Selected'
                        : 'Accept',
                  ),
                ),
                TextButton(
                  onPressed: p.working
                      ? null
                      : () async {
                          final response = await p.mutate(
                            'ai/recommendations/${rec['id']}/reject',
                            'POST',
                            {'fields': []},
                          );
                          if (response != null) await p.load();
                        },
                  child: const Text('Reject'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class ServerAiQuestionPanel extends StatefulWidget {
  const ServerAiQuestionPanel({super.key});
  @override
  State<ServerAiQuestionPanel> createState() => _QuestionPanelState();
}

class _QuestionPanelState extends State<ServerAiQuestionPanel> {
  final question = TextEditingController();
  final List<(String, String)> turns = [];
  bool busy = false;
  String? error;
  @override
  void dispose() {
    question.dispose();
    super.dispose();
  }

  Future<void> ask(String text) async {
    if (busy || text.trim().length < 3) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final row =
          await context.read<AppServices>().api!.request(
                'POST',
                'ai/knowledge-base/ask',
                body: {'question': text},
              )
              as Map;
      if (mounted)
        setState(() {
          if (!turns.any((t) => t.$2 == row['id']))
            turns.add((text, row['id'] as String));
          question.clear();
        });
    } catch (e) {
      if (mounted) setState(() => error = Diagnostics.sanitize(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          const Icon(Icons.auto_awesome_outlined),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Knowledge Base Assistant',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          TextButton(
            onPressed: busy ? null : () => setState(() => turns.clear()),
            child: const Text('New Conversation'),
          ),
        ],
      ),
      const Text(
        'Ask a support question and get an answer grounded in articles you can access. Questions are answered independently; this session history is for your reference.',
      ),
      const SizedBox(height: 16),
      if (turns.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('How can I help? Describe the problem you are seeing.'),
        ),
      for (final turn in turns)
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.primaryContainer.withValues(alpha: .4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(turn.$1),
              ),
              ChangeNotifierProvider(
                key: ValueKey(('kb-turn-provider', turn.$2)),
                create: (_) => ServerResourceProvider(
                  context.read<AppServices>().api!,
                  'ai/requests/${turn.$2}',
                  'ai',
                )..load(),
                child: Builder(
                  builder: (context) {
                    final p = context.watch<ServerResourceProvider>();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (p.loading) const LinearProgressIndicator(),
                        if (p.error != null) Text(p.error!),
                        if (p.data != null)
                          _AiResult(
                            key: ValueKey(('kb-turn-result', turn.$2)),
                            row: p.data!,
                          ),
                        if (p.error != null ||
                            ['failed', 'expired', 'cancelled'].contains(
                              p.data?['processing_state'] ?? p.data?['status'],
                            ))
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: busy ? null : () => ask(turn.$1),
                              child: const Text('Retry Question'),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      TextField(
        controller: question,
        maxLength: 1000,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Your Question',
          hintText: 'For example, how do I reconnect a receipt printer?',
        ),
      ),
      if (error != null)
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton.icon(
          onPressed: busy ? null : () => ask(question.text),
          icon: const Icon(Icons.send_outlined),
          label: Text(busy ? 'Sending…' : 'Ask Assistant'),
        ),
      ),
    ],
  );
}

class ServerAiKnowledgeScreen extends StatelessWidget {
  const ServerAiKnowledgeScreen({super.key});
  @override
  Widget build(BuildContext context) => AppShell(
    destination: null,
    pageTitle: 'Knowledge Base Assistant',
    content: context.read<AppServices>().isServer
        ? const ServerAiQuestionPanel()
        : const Text('The assistant is available in Server Mode.'),
  );
}
