import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kikoeru_flutter/l10n/app_localizations.dart';
import 'package:kikoeru_flutter/src/models/audience_mode.dart';
import 'package:kikoeru_flutter/src/models/history_record.dart';
import 'package:kikoeru_flutter/src/models/work.dart';
import 'package:kikoeru_flutter/src/providers/audience_provider.dart';
import 'package:kikoeru_flutter/src/providers/auth_provider.dart';
import 'package:kikoeru_flutter/src/providers/history_provider.dart';
import 'package:kikoeru_flutter/src/screens/listening_home_screen.dart';
import 'package:kikoeru_flutter/src/services/audience_mode_store.dart';
import 'package:kikoeru_flutter/src/sources/source_connector.dart';
import 'package:kikoeru_flutter/src/sources/source_models.dart';
import 'package:kikoeru_flutter/src/sources/source_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Store extends AudienceModeStore {
  @override
  Future<void> write(AudienceMode mode) async {}
}

class _History extends StateNotifier<HistoryState> implements HistoryNotifier {
  _History(List<HistoryRecord> r) : super(HistoryState(records: r));
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth() : super(const AuthState(isLoggedIn: false));
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Source implements SourceConnector {
  @override
  String get id => 'asmr18';
  @override
  Set<SourceFilterKind> get supportedFilters => SourceFilterKind.values.toSet();
  @override
  bool get supportsOrdering => false;
  @override
  bool supportsQuery(SourceQuery query) => supportsFilterKinds(this, query);
  @override
  String get name => id;
  @override
  Future<SourcePage> browse(SourceQuery query, {String? cursor}) async =>
      const SourcePage([
        SourceWork(
          identity: SourceIdentity('asmr18', 'x', 'n1'),
          title: 'Fresh work',
          pageUrl: 'u',
          age: 'general',
        ),
        SourceWork(
          identity: SourceIdentity('asmr18', 'x', 'm1'),
          title: 'Mature work',
          pageUrl: 'u',
          age: 'adult',
        ),
      ]);
  @override
  Future<SourceDetails> details(SourceWork work) async =>
      SourceDetails(work, const []);
}

HistoryRecord _rec(
  int id, {
  List<String> tags = const [],
  String age = 'general',
  int ms = 0,
}) =>
    HistoryRecord(
      work: Work(
        id: id,
        title: 'h$id',
        age: age,
        tags: [for (final t in tags) Tag(id: 1, name: t)],
      ),
      lastPlayedTime: DateTime(2026),
      totalListenedMs: ms,
    );

Future<ProviderContainer> _pump(
  WidgetTester tester,
  List<HistoryRecord> history,
) async {
  SharedPreferences.setMockInitialValues({});
  final audience = AudienceNotifier(
    store: _Store(),
    applyRuntimeMode: (_) async {},
  );
  final c = ProviderContainer(
    overrides: [
      sourceConnectorsProvider.overrideWithValue([_Source()]),
      audienceProvider.overrideWith((_) => audience),
      historyProvider.overrideWith((_) => _History(history)),
      authProvider.overrideWith((_) => _Auth()),
    ],
  );
  addTearDown(c.dispose);
  await c.read(sourceSelectionProvider.notifier).select(sources: {'asmr18'});
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: S.supportedLocales,
        localizationsDelegates: S.localizationsDelegates,
        home: const Scaffold(body: ListeningHomeScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('cold start shows only continue and new', (tester) async {
    await _pump(tester, [_rec(1)]);
    expect(find.text('New'), findsOneWidget);
    expect(find.textContaining('More '), findsNothing);
    expect(find.text('Recommended for you'), findsNothing);
  });

  testWidgets('history with tags shows taste row', (tester) async {
    await _pump(tester, [
      _rec(1, tags: ['x']),
      _rec(2, tags: ['x']),
      _rec(3, tags: ['x']),
    ]);
    expect(find.text('More x'), findsOneWidget);
    final handle = tester.ensureSemantics();
    await tester.pump();
    expect(
      find.ancestor(
        of: find.text('More x'),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.header == true,
        ),
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('See all, More x'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('see all opens search', (tester) async {
    final c = await _pump(tester, [
      _rec(1, tags: ['x']),
      _rec(2, tags: ['x']),
      _rec(3, tags: ['x']),
    ]);
    await tester.tap(find.text('See all'));
    await tester.pump();
    expect(
      c.read(searchRequestProvider),
      const SourceFilter(SourceFilterKind.tag, 'x'),
    );
  });

  testWidgets('all-ages mode hides mature-only taste and row works', (
    tester,
  ) async {
    await _pump(tester, [
      _rec(1, tags: ['x']),
      _rec(2, tags: ['x']),
      _rec(3, tags: ['x']),
      _rec(4, tags: ['y'], age: 'adult', ms: 99999),
      _rec(5, tags: ['y'], age: 'adult', ms: 99999),
      _rec(6, tags: ['y'], age: 'adult', ms: 99999),
    ]);
    expect(find.text('More x'), findsOneWidget);
    expect(find.text('More y'), findsNothing);
    expect(find.text('Fresh work'), findsWidgets);
    expect(find.text('Mature work'), findsNothing);
  });
}
