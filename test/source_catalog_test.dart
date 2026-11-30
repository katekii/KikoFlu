import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:kikoeru_flutter/src/models/audience_mode.dart';
import 'package:kikoeru_flutter/src/sources/source_models.dart';
import 'package:kikoeru_flutter/src/sources/source_connector.dart';
import 'package:kikoeru_flutter/src/sources/source_catalog.dart';

SourceWork work(
  String source,
  String id, {
  String? age = 'general',
  String? language,
}) => SourceWork(
  identity: SourceIdentity(source, 'https://example.org', id),
  title: 'Quiet rain',
  pageUrl: 'https://example.org/$id',
  age: age,
  language: language,
);

class FakeSource implements SourceConnector {
  FakeSource(
    this.id,
    this.fetch, {
    this.supportedFilters = const {},
    this.supportsOrdering = false,
  });
  @override
  final String id;
  @override
  final Set<SourceFilterKind> supportedFilters;
  @override
  final bool supportsOrdering;
  @override
  bool supportsQuery(SourceQuery query) => supportsFilterKinds(this, query);
  @override
  String get name => id;
  final Future<SourcePage> Function(String?) fetch;
  @override
  Future<SourcePage> browse(SourceQuery query, {String? cursor}) =>
      fetch(cursor);
  @override
  Future<SourceDetails> details(SourceWork work) async =>
      SourceDetails(work, const []);
}

void main() {
  test('content filter skips unsupported source', () async {
    var secondCalls = 0;
    final catalog = SourceCatalog([
      FakeSource(
        'first',
        (_) async => SourcePage([work('first', '1')]),
        supportedFilters: {SourceFilterKind.tag},
      ),
      FakeSource('second', (_) async {
        secondCalls++;
        return SourcePage([work('second', '2')]);
      }),
    ]);
    await catalog.reset(
      const SourceQuery(
        mode: AudienceMode.general,
        filters: [SourceFilter(SourceFilterKind.tag, 'x')],
      ),
      {'first', 'second'},
    );
    expect(secondCalls, 0);
    expect(catalog.state.skippedSources, ['second']);
    expect(catalog.state.sources['second']!.error, isNull);
    expect(catalog.state.hasMore, isFalse);
    expect(catalog.state.visibleWorks.map((w) => w.identity.source), ['first']);
  });
  test('retry cannot fetch a skipped source', () async {
    var calls = 0;
    final catalog = SourceCatalog([
      FakeSource('second', (_) async {
        calls++;
        return const SourcePage([]);
      }),
    ]);
    await catalog.reset(
      const SourceQuery(
        mode: AudienceMode.general,
        filters: [SourceFilter(SourceFilterKind.tag, 'x')],
      ),
      {'second'},
    );
    await catalog.loadMore(retrySource: 'second');
    expect(calls, 0);
    expect(catalog.state.skippedSources, ['second']);
  });
  test('ordering never skips', () async {
    var calls = 0;
    Future<SourcePage> fetch(String? _) async {
      calls++;
      return const SourcePage([]);
    }

    final catalog = SourceCatalog([FakeSource('a', fetch), FakeSource('b', fetch)]);
    await catalog.reset(
      const SourceQuery(mode: AudienceMode.general, order: 'release'),
      {'a', 'b'},
    );
    expect(calls, 2);
    expect(catalog.state.skippedSources, isEmpty);
  });
  test('kikoeruToken sanitizes', () {
    expect(
      kikoeruToken(const SourceFilter(SourceFilterKind.tag, ' a\$b ')),
      '\$tag:ab\$',
    );
    expect(
      kikoeruToken(const SourceFilter(SourceFilterKind.circle, '音声')),
      '\$circle:音声\$',
    );
  });
  test(
    'identities separate provider, server/account and local ID without lossy escaping',
    () {
      const a = SourceIdentity('a', 'https://host/user:a', '1/2');
      expect(SourceIdentity.fromKey(a.key), a);
      expect(a.key, isNot(SourceIdentity('b', a.scope, a.id).key));
      expect(
        a.key,
        isNot(SourceIdentity('a', 'https://other/user:a', a.id).key),
      );
    },
  );
  test(
    'working source survives another source failure and pages independently',
    () async {
      final calls = <String?>[];
      final catalog = SourceCatalog([
        FakeSource('a', (cursor) async {
          calls.add(cursor);
          return SourcePage([
            work('a', cursor ?? '1'),
          ], nextCursor: cursor == null ? '2' : null);
        }),
        FakeSource('b', (_) async => throw StateError('offline')),
      ]);
      await catalog.reset(const SourceQuery(mode: AudienceMode.general), {
        'a',
        'b',
      });
      expect(catalog.state.visibleWorks.map((e) => e.identity.id), ['1']);
      expect(catalog.state.sources['b']!.error, isNotNull);
      await catalog.loadMore();
      expect(calls, [null, '2']);
      expect(catalog.state.visibleWorks.length, 2);
    },
  );
  test(
    'late query and audience completions cannot replace current results',
    () async {
      final late = Completer<SourcePage>();
      var count = 0;
      final catalog = SourceCatalog([
        FakeSource(
          'a',
          (_) => count++ == 0
              ? late.future
              : Future.value(SourcePage([work('a', 'safe')])),
        ),
      ]);
      final old = catalog.reset(const SourceQuery(mode: AudienceMode.r18), {
        'a',
      });
      await catalog.reset(const SourceQuery(mode: AudienceMode.general), {'a'});
      late.complete(SourcePage([work('a', 'old', age: 'r18')]));
      await old;
      expect(catalog.state.visibleWorks.map((e) => e.identity.id), ['safe']);
    },
  );
  test(
    'unknown language and rating are not inferred; filtered pages retain cursor',
    () async {
      final catalog = SourceCatalog([
        FakeSource(
          'a',
          (cursor) async => cursor == null
              ? SourcePage([
                  work('a', 'unknown', age: null),
                ], nextCursor: 'next')
              : SourcePage([work('a', 'english', language: 'en')]),
        ),
      ]);
      await catalog.reset(
        const SourceQuery(mode: AudienceMode.general, language: 'en'),
        {'a'},
      );
      expect(catalog.state.visibleWorks, isEmpty);
      expect(catalog.state.hasMore, isTrue);
      await catalog.loadMore();
      expect(catalog.state.visibleWorks.single.identity.id, 'english');
    },
  );
  test(
    'duplicate choice requires recording evidence and comparable quality',
    () {
      SourceTrack track(
        String id, {
        String? digest,
        int? bitrate,
        String codec = 'mp3',
        bool local = false,
      }) => SourceTrack(
        identity: SourceIdentity(id, 'public', 'track'),
        title: 'same title',
        url: local ? 'file:///audio.mp3' : 'https://example.org/$id.mp3',
        contentHash: digest,
        codec: codec,
        bitrate: bitrate,
      );
      final unknown = track('unknown', bitrate: 999);
      final low = track('a', digest: 'verified-digest', bitrate: 128000);
      final high = track('b', digest: 'verified-digest', bitrate: 320000);
      final groups = DuplicateSelector.group([unknown, low, high]);
      expect(groups.length, 2);
      expect(DuplicateSelector.preferred([low, high]), high);
      expect(
        DuplicateSelector.preferred([low, track('flac', codec: 'flac')]),
        low,
      );
      final local = track('local', digest: 'verified-digest', local: true);
      expect(DuplicateSelector.preferred([high, local], offline: true), local);
    },
  );
}
