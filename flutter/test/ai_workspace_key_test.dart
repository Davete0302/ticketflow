import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ticketing_system/core/network/api_client.dart';
import 'package:ticketing_system/core/providers/server_resource_provider.dart';
import 'package:ticketing_system/core/providers/ticket_detail_provider.dart';
import 'package:ticketing_system/core/models/ticket.dart';
import 'package:ticketing_system/ui/screens/ai/server_ai_panel.dart';

class _Detail extends ChangeNotifier implements TicketDetailProvider {
  @override
  TicketOptions? get options => const TicketOptions();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api extends ApiClient {
  _Api() : super('http://127.0.0.1:8000');
  final rows = <Map<String, dynamic>>[
    for (final (id, op) in [
      ('11111111-1111-4111-8111-111111111111', 'summary'),
      ('22222222-2222-4222-8222-222222222222', 'summary'),
      ('33333333-3333-4333-8333-333333333333', 'reply'),
      ('44444444-4444-4444-8444-444444444444', 'reply'),
    ])
      {
        'id': id,
        'operation': op,
        'status': 'completed',
        'processing_state': 'completed',
        'created_at': DateTime.now().toIso8601String(),
        'expires_at': DateTime.now()
            .add(const Duration(days: 1))
            .toIso8601String(),
        'stale': false,
        'recommendation': {
          'id': 'review-$id',
          'review_status': 'accepted',
          'result': op == 'reply'
              ? {'draft': 'Generated draft for review'}
              : {'issue': 'Test summary'},
        },
      },
  ];
  @override
  Future<dynamic> request(
    String method,
    String path, {
    Map<String, Object?>? body,
    Map<String, String>? query,
  }) async => {
    'requests': [for (final row in rows) Map<String, dynamic>.from(row)],
  };
}

void main() {
  testWidgets(
    'AI history and results retain distinct keys and drafts through refresh',
    (tester) async {
      final api = _Api(),
          p = ServerResourceProvider(
            _Api(),
            'tickets/test/ai/recommendations',
            'ai',
          ),
          draft = TextEditingController(text: 'Unsent composer text');
      // Use one feed for both panels, matching Ticket Workspace.
      p.data = {'requests': api.rows};
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ServerResourceProvider>.value(value: p),
            ChangeNotifierProvider<TicketDetailProvider>(create: (_) => _Detail()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    ServerAiPanel(
                      ticketId: 'ticket-one',
                      version: 1,
                      staff: true,
                      onDraft: (v) => draft.text = v,
                    ),
                    ServerAiPanel(
                      ticketId: 'ticket-one',
                      version: 1,
                      staff: true,
                      replyOnly: true,
                      onDraft: (v) => draft.text = v,
                    ),
                    TextField(controller: draft),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Previous Results'), findsNWidgets(2));
      await p.load();
      await tester.pumpAndSettle();
      p.api.liveResource = 'ai';
      p.api.liveRevision.value++;
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(draft.text, 'Unsent composer text');
      final useDraft = find.text('Use Draft').first;
      await tester.ensureVisible(useDraft);
      await tester.tap(useDraft);
      await tester.pump();
      expect(draft.text, 'Generated draft for review');
      await tester.pumpWidget(const SizedBox());
      p.dispose();
      p.api.close();
      api.close();
      draft.dispose();
    },
  );
}

