import 'package:flutter_test/flutter_test.dart';
import 'package:kikoeru_flutter/src/home/taste_profile.dart';
import 'package:kikoeru_flutter/src/models/history_record.dart';
import 'package:kikoeru_flutter/src/models/work.dart';
import 'package:kikoeru_flutter/src/sources/source_history.dart';
import 'package:kikoeru_flutter/src/sources/source_models.dart';

HistoryRecord rec(
  int id, {
  List<String> tags = const [],
  List<String> vas = const [],
  String? circle,
  int ms = 100,
}) => HistoryRecord(
  work: Work(
    id: id,
    title: 'w$id',
    name: circle,
    tags: [for (final t in tags) Tag(id: 1, name: t)],
    vas: [for (final v in vas) Va(id: v, name: v)],
  ),
  lastPlayedTime: DateTime(2026),
  totalListenedMs: ms,
);

void main() {
  test('cold start under 3 works', () {
    expect(tasteFilters([rec(1, tags: ['a']), rec(2, tags: ['a'])]), isEmpty);
  });

  test('weights by listen time', () {
    final f = tasteFilters([
      rec(1, tags: ['A'], ms: 10000),
      rec(2, tags: ['B']),
      rec(3, tags: ['B']),
    ]);
    expect(f.first, const SourceFilter(SourceFilterKind.tag, 'A'));
  });

  test('merges case across sources', () {
    const src = SourceWork(
      identity: SourceIdentity('s', 'x', '1'),
      title: 't',
      pageUrl: 'u',
      tags: [' whisper '],
    );
    final f = tasteFilters([
      rec(1, tags: ['Whisper'], ms: 500),
      HistoryRecord(
        work: sourceWorkToHistoryWork(src),
        lastPlayedTime: DateTime(2026),
        totalListenedMs: 100,
        sourceWork: src,
      ),
      rec(3),
    ], tags: 5);
    expect(f.where((x) => x.kind == SourceFilterKind.tag), [
      const SourceFilter(SourceFilterKind.tag, 'Whisper'),
    ]);
  });

  test('falls back to circle when no VA', () {
    final f = tasteFilters([
      rec(1, tags: ['a', 'b'], circle: 'C'),
      rec(2, circle: 'C'),
      rec(3),
    ]);
    expect(f.length, 3);
    expect(f[2], const SourceFilter(SourceFilterKind.circle, 'C'));
  });

  test('duplicate tag on one work counts once', () {
    final f = tasteFilters([
      rec(1, tags: ['Dup', ' dup '], ms: 100),
      rec(2, tags: ['Other'], ms: 150),
      rec(3),
    ], tags: 1);
    expect(f.first, const SourceFilter(SourceFilterKind.tag, 'Other'));
  });

  test('prefers VA over circle when VAs exist', () {
    final f = tasteFilters([
      rec(1, tags: ['a', 'b'], vas: ['V'], circle: 'C'),
      rec(2, circle: 'C'),
      rec(3),
    ]);
    expect(f[2], const SourceFilter(SourceFilterKind.va, 'V'));
    expect(f.any((x) => x.kind == SourceFilterKind.circle), isFalse);
  });

  test('winning casing comes from a later, heavier record', () {
    final f = tasteFilters([
      rec(1, tags: ['whisper'], ms: 100),
      rec(2, tags: ['WHISPER'], ms: 900),
      rec(3),
    ]);
    expect(f.first, const SourceFilter(SourceFilterKind.tag, 'WHISPER'));
  });
}
