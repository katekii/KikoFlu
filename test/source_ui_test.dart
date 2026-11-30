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
}
