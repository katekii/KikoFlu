import 'dart:convert';
import '../models/work.dart';
import 'source_models.dart';

/// Stable negative id for a source work. FNV-1a 32-bit over UTF-8, masked to
/// 31 bits, then -(h + 1). Negative ids never collide with Kikoeru work ids.
int syntheticWorkId(String identityKey) {
  var h = 0x811c9dc5;
  for (final b in utf8.encode(identityKey)) {
    h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF;
  }
  return -((h & 0x7FFFFFFF) + 1);
}

Work sourceWorkToHistoryWork(SourceWork w) => Work(
      id: syntheticWorkId(w.identity.key),
      title: w.title,
      name: w.creator,
      tags: [for (final t in w.tags) Tag(id: 0, name: t)],
      vas: [
        for (final n in w.credits['voice_actors'] ?? const <String>[])
          Va(id: '', name: n),
      ],
      age: w.age,
      release: w.release,
      images: w.artworkUrl == null ? null : [w.artworkUrl!],
    );
