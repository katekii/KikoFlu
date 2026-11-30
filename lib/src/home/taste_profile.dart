import '../models/history_record.dart';
import '../sources/source_models.dart';

/// Top tag / VA / circle filters weighted by listen time. `[]` until the
/// history holds at least 3 distinct works.
List<SourceFilter> tasteFilters(
  List<HistoryRecord> history, {
  int tags = 2,
  int vas = 1,
}) {
  if (history.map((r) => r.work.id).toSet().length < 3) return const [];

  final tagScores = _Scores(), vaScores = _Scores(), circleScores = _Scores();
  for (final r in history) {
    final ms = r.totalListenedMs < 1 ? 1 : r.totalListenedMs;
    tagScores.addAll([for (final t in r.work.tags ?? const []) t.name], ms);
    vaScores.addAll([for (final v in r.work.vas ?? const []) v.name], ms);
    circleScores.addAll([r.work.name], ms);
  }

  final vaTop = vaScores.top(vas);
  return [
    for (final v in tagScores.top(tags)) SourceFilter(SourceFilterKind.tag, v),
    for (final v in vaTop) SourceFilter(SourceFilterKind.va, v),
    if (vaTop.length < vas)
      for (final v in circleScores.top(1))
        SourceFilter(SourceFilterKind.circle, v),
  ];
}

class _Scores {
  final _total = <String, int>{}; // normalized name -> score
  final _casing = <String, Map<String, int>>{}; // normalized -> shown -> score

  /// One work adds its weight once per distinct normalized name.
  void addAll(Iterable<String?> names, int ms) {
    final seen = <String>{};
    for (final n in names) {
      final shown = n?.trim() ?? '';
      if (shown.isNotEmpty && seen.add(shown.toLowerCase())) _add(shown, ms);
    }
  }

  void _add(String shown, int ms) {
    final key = shown.toLowerCase();
    _total[key] = (_total[key] ?? 0) + ms;
    final c = _casing.putIfAbsent(key, () => {});
    c[shown] = (c[shown] ?? 0) + ms;
  }

  List<String> top(int n) {
    final keys = _total.keys.toList()
      ..sort((a, b) {
        final byScore = _total[b]!.compareTo(_total[a]!);
        return byScore != 0 ? byScore : a.compareTo(b);
      });
    return [
      for (final k in keys.take(n))
        (_casing[k]!.entries.toList()..sort((a, b) {
              final s = b.value.compareTo(a.value);
              return s != 0 ? s : a.key.compareTo(b.key);
            }))
            .first
            .key,
    ];
  }
}
