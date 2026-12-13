import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ticketing_system/ui/widgets/framework_error_view.dart';

class _BrokenSection extends StatelessWidget {
  const _BrokenSection();
  @override
  Widget build(BuildContext context) =>
      throw StateError('Original display failure');
}

void main() {
  testWidgets(
    'framework fallback is finite inside a scrolling ticket workspace',
    (tester) async {
      final previous = ErrorWidget.builder;
      ErrorWidget.builder = buildFrameworkError;
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Expanded(child: _BrokenSection()),
                        SizedBox(width: 100, child: Text('Properties')),
                      ],
                    ),
                    const Text('Other content remains available'),
                  ],
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isA<StateError>());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(Navigator), findsOneWidget);
        expect(find.byType(Scaffold), findsOneWidget);
        expect(find.text('Other content remains available'), findsOneWidget);
        final size = tester.getSize(find.byType(FrameworkErrorView));
        expect(size.width.isFinite && size.height.isFinite, isTrue);
        expect(size.height, lessThanOrEqualTo(420));
      } finally {
        ErrorWidget.builder = previous;
      }
    },
  );

  testWidgets(
    'fallback needs no application ancestors and retains safe diagnostics',
    (tester) async {
      await tester.pumpWidget(
        FrameworkErrorView(
          details: FlutterErrorDetails(
            exception: StateError('token=synthetic-secret Original failure'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(Navigator), findsNothing);
      expect(find.byType(Scaffold), findsNothing);
      await tester.tap(find.text('Diagnostic Details'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('synthetic-secret'), findsNothing);
      expect(find.textContaining('Original failure'), findsOneWidget);
      expect(find.text('Copy Diagnostics'), findsOneWidget);
    },
  );
}
