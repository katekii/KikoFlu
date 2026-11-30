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
  _History(List<HistoryRecord> r) : super(HistoryState(records: r));
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth() : super(const AuthState());
  @override
  dynamic noSuchMethod(Invocation i) => null;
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
      historyProvider.overrideWith((_) => _History(history)),
      authProvider.overrideWith((_) => _Auth()),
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

  test('recommended empty when logged out', () async {
    final c = await _container(const []);
    expect(await c.read(recommendedRowProvider.future), isEmpty);
  });
}
