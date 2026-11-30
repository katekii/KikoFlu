import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kikoeru_flutter/src/home/home_rows.dart';
import 'package:kikoeru_flutter/src/models/audience_mode.dart';
import 'package:kikoeru_flutter/src/models/history_record.dart';
import 'package:kikoeru_flutter/src/models/work.dart';
import 'package:kikoeru_flutter/src/providers/audience_provider.dart';
import 'package:kikoeru_flutter/src/providers/auth_provider.dart';
import 'package:kikoeru_flutter/src/providers/history_provider.dart';
import 'package:kikoeru_flutter/src/services/audience_mode_store.dart';
import 'package:kikoeru_flutter/src/services/kikoeru_api_service.dart';
import 'package:kikoeru_flutter/src/sources/kikoeru_connector.dart';
import 'package:kikoeru_flutter/src/sources/source_connector.dart';
import 'package:kikoeru_flutter/src/sources/source_history.dart';
import 'package:kikoeru_flutter/src/sources/source_models.dart';
import 'package:kikoeru_flutter/src/sources/source_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Store extends AudienceModeStore {
  @override
  Future<void> write(AudienceMode mode) async {}
}

class _History extends StateNotifier<HistoryState> implements HistoryNotifier {
  _History(List<HistoryRecord> r, {bool loading = false})
    : super(HistoryState(records: r, isLoading: loading));
  void reload() {
    final r = state.records;
    state = HistoryState(records: r, isLoading: true);
    state = HistoryState(records: r, isLoading: false);
  }

  void loaded(List<HistoryRecord> r) =>
      state = HistoryState(records: r, isLoading: false);
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth({bool loggedIn = false}) : super(AuthState(isLoggedIn: loggedIn));
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Api extends KikoeruApiService {
  _Api(this.fetch);
  final Future<Map<String, dynamic>> Function() fetch;
  @override
  Future<Map<String, dynamic>> getRecommendedWorks({
    required String recommenderUuid,
    int page = 1,
    int pageSize = 20,
    String? keyword,
    int? subtitle,
    List<String>? withPlaylistStatus,
  }) => fetch();
}

class _Source implements SourceConnector {
  _Source(this.id, this.fetch);
  @override
  final String id;
  final Future<SourcePage> Function() fetch;
  @override
  Set<SourceFilterKind> get supportedFilters => SourceFilterKind.values.toSet();
  @override
  bool get supportsOrdering => false;
  @override
  bool supportsQuery(SourceQuery query) => supportsFilterKinds(this, query);
  @override
  String get name => id;
  @override
  Future<SourcePage> browse(SourceQuery query, {String? cursor}) => fetch();
  @override
  Future<SourceDetails> details(SourceWork work) async =>
      SourceDetails(work, const []);
}

SourceWork _work(String id, String age) => SourceWork(
  identity: SourceIdentity('asmr18', 'x', id),
  title: 't$id',
  pageUrl: 'u$id',
  age: age,
);

Future<ProviderContainer> _container(
  List<SourceConnector> sources, {
  List<HistoryRecord> history = const [],
  _History? historyNotifier,
  KikoeruApiService? api,
  bool loggedIn = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  final audience = AudienceNotifier(
    store: _Store(),
    applyRuntimeMode: (_) async {},
  );
  final c = ProviderContainer(
    overrides: [
      sourceConnectorsProvider.overrideWithValue(sources),
      audienceProvider.overrideWith((_) => audience),
      historyProvider.overrideWith((_) => historyNotifier ?? _History(history)),
      authProvider.overrideWith((_) => _Auth(loggedIn: loggedIn)),
      if (api != null) kikoeruApiServiceProvider.overrideWithValue(api),
    ],
  );
  addTearDown(c.dispose);
  await c.read(sourceSelectionProvider.notifier).select(
    sources: {for (final s in sources) s.id},
  );
  return c;
}

void main() {
  test('row hides played works and keeps other sources when one fails', () async {
    final played = _work('1', 'general');
    final c = await _container(
      [
        _Source('kikoeru', () async => throw const SourceException('Sign in')),
        _Source(
          'asmr18',
          () async => SourcePage([played, _work('2', 'general')]),
        ),
      ],
      history: [
        HistoryRecord(
          work: Work(id: syntheticWorkId(played.identity.key), title: 't1'),
          lastPlayedTime: DateTime(2026),
        ),
      ],
    );
    final row = await c.read(homeRowProvider(null).future);
    expect(row.map((w) => w.identity.id), ['2']);
  });

  test('row respects audience mode', () async {
    final c = await _container([
      _Source(
        'asmr18',
        () async => SourcePage([_work('1', 'general'), _work('2', 'r18')]),
      ),
    ]);
    expect((await c.read(homeRowProvider(null).future)).length, 1);
    await c.read(audienceProvider.notifier).setMode(AudienceMode.r18);
    expect((await c.read(homeRowProvider(null).future)).length, 2);
  });

  test('row rebuilds once history finishes loading', () async {
    final played = _work('1', 'general');
    final history = _History(const [], loading: true);
    final c = await _container([
      _Source('asmr18', () async => SourcePage([played, _work('2', 'general')])),
    ], historyNotifier: history);
    expect((await c.read(homeRowProvider(null).future)).length, 2);
    history.loaded([
      HistoryRecord(
        work: Work(id: syntheticWorkId(played.identity.key), title: 't1'),
        lastPlayedTime: DateTime(2026),
      ),
    ]);
    expect((await c.read(homeRowProvider(null).future)).map((w) => w.identity.id), ['2']);
  });

  test('a history reload that keeps records does not refetch rows', () async {
    var calls = 0;
    final history = _History([
      HistoryRecord(work: const Work(id: 99, title: 'x'), lastPlayedTime: DateTime(2026)),
    ]);
    final c = await _container([
      _Source('asmr18', () async {
        calls++;
        return SourcePage([_work('1', 'general')]);
      }),
    ], historyNotifier: history);
    await c.read(homeRowProvider(null).future);
    history.reload();
    await c.read(homeRowProvider(null).future);
    expect(calls, 1);
  });

  Map<String, dynamic> item(int id, String age) => {
    'id': id,
    'title': 't$id',
    'name': 'c',
    'age': age,
  };

  Future<ProviderContainer> recommended(_Api api) => _container(
    [KikoeruConnector(api, host: 'https://x', account: 'a', connected: true)],
    loggedIn: true,
    api: api,
  );

  test('recommended keeps only allowed works', () async {
    final c = await recommended(
      _Api(() async => {'works': [item(1, 'general'), item(2, 'r18')]}),
    );
    final row = await c.read(recommendedRowProvider.future);
    expect(row.map((w) => w.identity.id), ['1']);
  });

  test('recommended is empty when the API throws', () async {
    final c = await recommended(_Api(() async => throw Exception('down')));
    expect(await c.read(recommendedRowProvider.future), isEmpty);
  });

  test('recommended empty when logged out', () async {
    final c = await _container(const []);
    expect(await c.read(recommendedRowProvider.future), isEmpty);
  });
}
