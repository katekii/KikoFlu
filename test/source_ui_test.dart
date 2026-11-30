import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kikoeru_flutter/l10n/app_localizations.dart';
import 'package:kikoeru_flutter/src/sources/source_models.dart';
import 'package:kikoeru_flutter/src/sources/source_connector.dart';
import 'package:kikoeru_flutter/src/sources/source_providers.dart';
import 'package:kikoeru_flutter/src/sources/source_catalog_screen.dart';
import 'source_catalog_test.dart' show FakeSource, work;

void main() {
  testWidgets(
    'combined source view shows safe works, independent errors and source filters',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final sources = <SourceConnector>[
        FakeSource(
          'kikoeru',
          (_) async => SourcePage([
            work('kikoeru', 'safe'),
            work('kikoeru', 'adult', age: 'r18'),
          ]),
        ),
        FakeSource(
          'asmr18',
          (_) async => throw StateError('Temporarily offline'),
        ),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sourceConnectorsProvider.overrideWithValue(sources)],
          child: const MaterialApp(
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
            home: Scaffold(body: SourceCatalogScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Quiet rain'), findsOneWidget);
      expect(find.textContaining('Temporarily offline'), findsOneWidget);
      expect(find.byType(FilterChip), findsNWidgets(2));
      await tester.tap(find.widgetWithText(FilterChip, 'ASMR.one / Kikoeru'));
      await tester.pumpAndSettle();
      expect(find.text('Quiet rain'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  Future<void> pumpCatalog(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sourceConnectorsProvider.overrideWithValue(<SourceConnector>[
            FakeSource('kikoeru', (_) async => const SourcePage([])),
          ]),
        ],
        child: const MaterialApp(
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: Scaffold(body: SourceCatalogScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('catalog hides unfinished sources and language filter', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpCatalog(tester);
    expect(find.text('JapaneseASMR'), findsNothing);
    expect(find.text('ASMRchive'), findsNothing);
    expect(find.byType(DropdownButton<String>), findsNothing);
  });

  testWidgets('stale pref with only japaneseasmr shows no-selection text', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'catalog_sources_v1': ['japaneseasmr'],
    });
    await pumpCatalog(tester);
    expect(find.text('Select a source to browse'), findsOneWidget);
  });

  testWidgets('refresh button reloads sources', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var calls = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sourceConnectorsProvider.overrideWithValue(<SourceConnector>[
            FakeSource('kikoeru', (_) async {
              calls++;
              return const SourcePage([]);
            }),
          ]),
        ],
        child: const MaterialApp(
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: Scaffold(body: SourceCatalogScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Source library'), findsNothing);
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  test('saved catalog language is ignored on load', () async {
    SharedPreferences.setMockInitialValues({'catalog_language_v1': 'ja'});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(sourceSelectionProvider);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final selection = container.read(sourceSelectionProvider);
    expect(selection.ready, isTrue);
    expect(selection.language, isNull);
  });
}
