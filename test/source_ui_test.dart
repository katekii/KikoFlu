import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kikoeru_flutter/l10n/app_localizations.dart';
import 'package:kikoeru_flutter/src/models/sort_options.dart';
import 'package:kikoeru_flutter/src/providers/auth_provider.dart';
import 'package:kikoeru_flutter/src/services/kikoeru_api_service.dart';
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

  testWidgets('catalog refresh reloads sources', (tester) async {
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
    await ProviderScope.containerOf(
      tester.element(find.byType(SourceCatalogScreen)),
    ).read(sourceCatalogProvider.notifier).refresh();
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

  Future<ProviderContainer> pumpFilters(
    WidgetTester tester, {
    List<SourceFilter> filters = const [],
  }) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        sourceConnectorsProvider.overrideWithValue(<SourceConnector>[
          FakeSource(
            'kikoeru',
            (_) async => const SourcePage([]),
            supportedFilters: {SourceFilterKind.tag},
            supportsOrdering: true,
          ),
          FakeSource('asmr18', (_) async => const SourcePage([])),
        ]),
      ],
    );
    addTearDown(container.dispose);
    container.read(sourceFiltersProvider.notifier).state = filters;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: Scaffold(body: SourceCatalogScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('adding tag filter shows skipped note', (tester) async {
    await pumpFilters(
      tester,
      filters: const [SourceFilter(SourceFilterKind.tag, 'x')],
    );
    expect(find.textContaining('ASMR18'), findsWidgets);
    expect(find.textContaining('skipped'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'Tag: x'), findsOneWidget);
    expect(find.text('Kikoeru filters and advanced search'), findsNothing);
    expect(
      find.widgetWithText(TextButton, 'Kikoeru filters and advanced search'),
      findsNothing,
    );
  });

  testWidgets('filter field adds free text, rejects empty, chip deletes', (
    tester,
  ) async {
    final container = await pumpFilters(tester);
    final field = find.widgetWithText(TextField, 'Add a filter');
    await tester.enterText(field, r' $ ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(container.read(sourceFiltersProvider), isEmpty);
    await tester.enterText(field, 'rain');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(container.read(sourceFiltersProvider), [
      const SourceFilter(SourceFilterKind.tag, 'rain'),
    ]);
    await tester.tap(find.descendant(
        of: find.byType(InputChip), matching: find.byType(Icon)));
    await tester.pumpAndSettle();
    expect(container.read(sourceFiltersProvider), isEmpty);
  });

  testWidgets('ordering controls follow enabled sources', (tester) async {
    final container = await pumpFilters(tester);
    expect(find.byType(DropdownButton<SortOrder?>), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Has Subtitle'));
    await tester.pumpAndSettle();
    expect(container.read(sourceOrderingProvider).subtitlesOnly, isTrue);
    await tester.tap(find.widgetWithText(FilterChip, 'ASMR.one / Kikoeru'));
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButton<SortOrder?>), findsNothing);
  });

  testWidgets('narrow width collapses behind Filters (n) button', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpFilters(
      tester,
      filters: const [SourceFilter(SourceFilterKind.tag, 'x')],
    );
    // Active filters stay visible; only the add field collapses.
    expect(find.byType(InputChip), findsOneWidget);
    expect(find.byType(RawAutocomplete<String>), findsNothing);
    await tester.tap(find.text('Filters (1)'));
    await tester.pumpAndSettle();
    expect(find.byType(InputChip), findsOneWidget);
    expect(find.byType(RawAutocomplete<String>), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('connectors ignore auth changes outside host/login/token/user', () {
    final auth = _FakeAuth();
    final container = ProviderContainer(
      overrides: [authProvider.overrideWith((_) => auth)],
    );
    addTearDown(container.dispose);
    const base = AuthState(isLoggedIn: true, host: 'https://h', token: 't');
    auth.set(base);
    final first = container.read(sourceConnectorsProvider);
    auth.set(
      const AuthState(
        isLoggedIn: true,
        host: 'https://h',
        token: 't',
        isLoading: true,
      ),
    );
    expect(identical(container.read(sourceConnectorsProvider), first), isTrue);
    auth.set(const AuthState(isLoggedIn: true, host: 'https://h', token: 'u'));
    expect(identical(container.read(sourceConnectorsProvider), first), isFalse);
  });

  test('suggestions stay empty and skip the API until logged in', () async {
    SharedPreferences.setMockInitialValues({});
    final api = _CountingApi();
    final auth = _FakeAuth();
    final container = ProviderContainer(
      overrides: [
        kikoeruApiServiceProvider.overrideWithValue(api),
        authProvider.overrideWith((_) => auth),
      ],
    );
    addTearDown(container.dispose);
    const kind = SourceFilterKind.tag;
    expect(
        await container.read(sourceSuggestionsProvider(kind).future), isEmpty);
    expect(api.calls, 0);
    auth.set(
      const AuthState(isLoggedIn: true, host: 'https://asmr.one', token: 't'),
    );
    expect(await container.read(sourceSuggestionsProvider(kind).future),
        ['b', 'a']);
    expect(api.calls, 1);
  });
}

class _CountingApi implements KikoeruApiService {
  int calls = 0;
  @override
  Future<List<dynamic>> getAllTags() async {
    calls++;
    return [
      {'name': 'a', 'count': 1},
      {'name': 'b', 'count': 5},
    ];
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeAuth extends StateNotifier<AuthState> implements AuthNotifier {
  _FakeAuth() : super(const AuthState());
  void set(AuthState s) => state = s;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
