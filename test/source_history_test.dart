import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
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
);

void main() {
  sqfliteFfiInit();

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
    final path = '${Directory.systemTemp.path}/hist_v3_${DateTime.now().microsecondsSinceEpoch}.db';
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
      options: OpenDatabaseOptions(version: 4, onUpgrade: HistoryDatabase.migrate),
    );
    final rows = (await v4.query('history')).map(HistoryRecord.fromMap).toList();
    await v4.close();
    expect(rows, hasLength(1));
    expect(rows.single.work.id, 5);
    expect(rows.single.sourceWork, isNull);
  });
}
