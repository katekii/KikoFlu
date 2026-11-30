import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kikoeru_flutter/l10n/app_localizations.dart';
import 'package:kikoeru_flutter/src/providers/audience_provider.dart';
import 'package:kikoeru_flutter/src/providers/audio_provider.dart';
import 'package:kikoeru_flutter/src/providers/lyric_provider.dart';
import 'package:kikoeru_flutter/src/screens/work_detail_screen.dart';
import 'package:kikoeru_flutter/src/services/audience_mode_store.dart';
import 'package:kikoeru_flutter/src/sources/source_connector.dart';
import 'package:kikoeru_flutter/src/sources/source_detail_screen.dart';
import 'package:kikoeru_flutter/src/sources/source_library.dart';
import 'package:kikoeru_flutter/src/sources/source_providers.dart';
import 'package:kikoeru_flutter/src/widgets/content_access_gate.dart';
import 'package:kikoeru_flutter/src/widgets/history_work_card.dart';
import 'package:kikoeru_flutter/src/widgets/listening_work_card.dart';
import 'package:kikoeru_flutter/src/models/history_record.dart';
import 'package:kikoeru_flutter/src/services/history_database.dart';
import 'package:kikoeru_flutter/src/sources/source_history.dart';
import 'package:kikoeru_flutter/src/sources/source_models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _work = SourceWork(
  identity: SourceIdentity('asmr18', 'x', '1'),
  title: 'T',
  pageUrl: 'https://example.com/1',
  creator: 'C',
  artworkUrl: 'https://example.com/a.jpg',
  tags: ['a'],
  age: 'general',
);

void main() {
  sqfliteFfiInit();
  cardTests();

  test('syntheticWorkId is negative, stable, distinct', () {
    expect(syntheticWorkId('asmr18|x|1'), lessThan(0));
    expect(syntheticWorkId('a'), syntheticWorkId('a'));
    expect(syntheticWorkId('a'), isNot(syntheticWorkId('b')));
    expect(syntheticWorkId('a'), -1678518573);
  });

  test('sourceWorkToHistoryWork maps fields', () {
    final w = sourceWorkToHistoryWork(_work);
    expect(w.id, syntheticWorkId(_work.identity.key));
    expect(w.name, 'C');
    expect(w.tags!.single.name, 'a');
    expect(w.images, ['https://example.com/a.jpg']);
    final cover = w.getCoverImageUrl('https://asmr.one');
    expect(cover, 'https://example.com/a.jpg');
    expect(cover, isNot(contains('/api/cover/')));
  });

  test('sourceWorkToHistoryWork maps voice actors', () {
    const w = SourceWork(
      identity: SourceIdentity('asmr18', 'x', 'va'),
      title: 'T',
      pageUrl: 'u',
      credits: {
        'voice_actors': ['A', 'B'],
      },
    );
    expect(
      [for (final v in sourceWorkToHistoryWork(w).vas!) v.name],
      ['A', 'B'],
    );
  });

  test('history record round-trips sourceWork', () {
    final r = HistoryRecord(
      work: sourceWorkToHistoryWork(_work),
      lastPlayedTime: DateTime.fromMillisecondsSinceEpoch(1000),
      sourceWork: _work,
    );
    expect(
      HistoryRecord.fromMap(r.toMap()).sourceWork!.identity.key,
      _work.identity.key,
    );
  });

  test('v3 database upgrades and keeps rows', () async {
    final path =
        '${Directory.systemTemp.path}/hist_v3_${DateTime.now().microsecondsSinceEpoch}.db';
    final v3 = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) => db.execute(
          'CREATE TABLE history (work_id INTEGER PRIMARY KEY, work_json TEXT NOT NULL, '
          'last_played_time INTEGER NOT NULL, last_track_json TEXT, '
          'last_position_ms INTEGER DEFAULT 0, playlist_index INTEGER DEFAULT 0, '
          'playlist_total INTEGER DEFAULT 0, total_listened_ms INTEGER DEFAULT 0)',
        ),
      ),
    );
    await v3.insert('history', {
      'work_id': 5,
      'work_json': '{"id":5,"title":"Old"}',
      'last_played_time': 1000,
    });
    addTearDown(() => databaseFactoryFfi.deleteDatabase(path));
    await v3.close();
    final v4 = await databaseFactoryFfi.openDatabase(
      path,
      options:
          OpenDatabaseOptions(version: 4, onUpgrade: HistoryDatabase.migrate),
    );
    final rows =
        (await v4.query('history')).map(HistoryRecord.fromMap).toList();
    await v4.close();
    expect(rows, hasLength(1));
    expect(rows.single.work.id, 5);
    expect(rows.single.sourceWork, isNull);
  });
}

class _NoSource implements SourceConnector {
  @override
  String get id => 'asmr18';
  @override
  String get name => id;
  @override
  Set<SourceFilterKind> get supportedFilters => const {};
  @override
  bool get supportsOrdering => false;
  @override
  bool supportsQuery(SourceQuery query) => supportsFilterKinds(this, query);
  @override
  Future<SourceDetails> details(SourceWork work) =>
      Completer<SourceDetails>().future;
  @override
  Future<SourcePage> browse(SourceQuery query, {String? cursor}) async =>
      const SourcePage([]);
}

class _Audience extends AudienceNotifier {
  _Audience()
      : super(store: AudienceModeStore(), applyRuntimeMode: (_) async {}) {
    state = const AudienceState(ready: true);
  }
}

Future<void> _pumpCard(
  WidgetTester tester, {
  SourceWork? sourceWork,
  Widget? card,
}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        audienceProvider.overrideWith((_) => _Audience()),
        sourceConnectorsProvider.overrideWithValue([_NoSource()]),
        sourceLibraryProvider.overrideWith(
          (_) async => SourceLibrary(Directory.systemTemp),
        ),
        currentTrackProvider.overrideWith((_) => Stream.value(null)),
        lyricAutoLoaderProvider.overrideWith((_) {}),
      ],
      child: MaterialApp(
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        builder: (_, child) => AudienceScope(
          state: const AudienceState(ready: true),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 175,
              child: card ??
                  ListeningWorkCard(
                    work: sourceWorkToHistoryWork(_work),
                    sourceWork: sourceWork,
                  ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapCard(WidgetTester tester, {SourceWork? sourceWork}) async {
  await _pumpCard(tester, sourceWork: sourceWork);
  await tester.tap(find.byType(ListeningWorkCard));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Widget _historyCard() => HistoryWorkCard(
      record: HistoryRecord(
        work: sourceWorkToHistoryWork(_work),
        lastPlayedTime: DateTime.fromMillisecondsSinceEpoch(1000),
        sourceWork: _work,
      ),
    );

void cardTests() {
  testWidgets('negative-id history card opens SourceDetailScreen',
      (tester) async {
    await _tapCard(tester, sourceWork: _work);
    expect(find.byType(SourceDetailScreen), findsOneWidget);
    expect(find.byType(WorkDetailScreen), findsNothing);
  });

  testWidgets('negative-id card without source work shows a notice',
      (tester) async {
    await _tapCard(tester);
    expect(find.byType(SourceDetailScreen), findsNothing);
    expect(find.byType(WorkDetailScreen), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('source HistoryWorkCard tap opens SourceDetailScreen',
      (tester) async {
    await _pumpCard(tester, card: _historyCard());
    await tester.tap(find.byType(HistoryWorkCard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SourceDetailScreen), findsOneWidget);
    expect(find.byType(WorkDetailScreen), findsNothing);
  });

  testWidgets('source HistoryWorkCard menu offers only Delete record',
      (tester) async {
    await _pumpCard(tester, card: _historyCard());
    await tester.longPress(find.byType(HistoryWorkCard));
    await tester.pumpAndSettle();
    final s = S.of(tester.element(find.byType(Scaffold).first));
    expect(find.text(s.deleteRecord), findsOneWidget);
    expect(find.text(s.playNext), findsNothing);
    expect(find.text(s.addToPlaylist), findsNothing);
  });
}
