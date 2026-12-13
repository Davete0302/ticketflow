import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ticketing_system/ui/widgets/stored_expansion_tile.dart';
import 'package:ticketing_system/ui/widgets/workspace_components.dart';

void main() {
  testWidgets(
    'expansion state cannot corrupt parent or descendant scroll offsets',
    (tester) async {
      final bucket = PageStorageBucket();
      const outerKey = PageStorageKey('test-page-scroll');
      Widget page() => MaterialApp(
        home: Scaffold(
          body: PageStorage(
            bucket: bucket,
            child: SingleChildScrollView(
              key: outerKey,
              child: Column(
                children: [
                  StoredExpansionTile(
                    storageId: 'details',
                    maintainState: true,
                    title: const Text('Details'),
                    children: [
                      SizedBox(
                        height: 120,
                        child: ListView(
                          // Deliberately unkeyed: framework/internal scrollables must also be safe.
                          children: const [
                            SizedBox(
                              height: 500,
                              child: Text('Nested content'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2000),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(page());
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final tileContext = tester.element(find.byType(ExpansionTile));
      expect(bucket.readState(tileContext), isTrue);
      final outer = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(outerKey),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      outer.jumpTo(150);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final restored = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(outerKey),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      expect(restored.pixels, closeTo(150, 1));
      expect(
        bucket.readState(tester.element(find.byType(ExpansionTile))),
        isTrue,
      );
    },
  );

  testWidgets(
    'repeated structured-data sections keep independent expansion state',
    (tester) async {
      final bucket = PageStorageBucket();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PageStorage(
              bucket: bucket,
              child: const SingleChildScrollView(
                key: PageStorageKey('structured-data-scroll'),
                child: DisplayData([
                  {
                    'history': ['First record'],
                  },
                  {
                    'history': ['Second record'],
                  },
                ]),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('History').first);
      await tester.pumpAndSettle();
      final tiles = find.byType(ExpansionTile);
      expect(bucket.readState(tester.element(tiles.at(0))), isTrue);
      expect(bucket.readState(tester.element(tiles.at(1))), isNot(isTrue));
      await tester.tap(find.text('History').last);
      await tester.pumpAndSettle();
      expect(bucket.readState(tester.element(tiles.at(0))), isTrue);
      expect(bucket.readState(tester.element(tiles.at(1))), isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
