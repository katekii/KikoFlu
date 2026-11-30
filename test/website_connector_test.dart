import 'package:flutter_test/flutter_test.dart';
import 'package:kikoeru_flutter/src/models/audience_mode.dart';
import 'package:kikoeru_flutter/src/sources/source_models.dart';
import 'package:kikoeru_flutter/src/sources/website_connector.dart';

void main() {
  test(
    'published playlist keeps every file name and accompanying documents',
    () async {
      final source = WebsiteConnector.japaneseAsmr(
        fetch: (_, __) async => '''
      <div class="entry-content">
        <script type="application/json" class="wp-playlist-script">{"tracks":[
          {"src":"https://media.example.org/01-rain.mp3","title":"01 Rain"},
          {"src":"https://media.example.org/02-wind.mp3","title":"02 Wind"}
        ]}</script>
        <a href="https://media.example.org/booklet.pdf">Booklet</a>
        <a href="https://media.example.org/lyrics.srt" download>Subtitles</a>
      </div><aside><a href="https://ads.example.org/ad.pdf">Ad</a></aside>''',
      );
      final details = await source.details(
        const SourceWork(
          identity: SourceIdentity(
            'japaneseasmr',
            'https://japaneseasmr.com',
            '/1/',
          ),
          title: 'Nature',
          pageUrl: 'https://japaneseasmr.com/1/',
          age: 'general',
        ),
      );
      expect(details.tracks.map((t) => t.title), ['01 Rain', '02 Wind']);
      expect(details.files.map((f) => f.title), ['Booklet', 'Subtitles']);
    },
  );

  test(
    'ASMR18 hostname is not an adult classification on all-ages details',
    () async {
      expect(
        WebsiteParser.rating(
          '<a href="https://asmr18.fans/allages/one/">All ages</a>',
        ),
        'general',
      );
      final source = WebsiteConnector.asmr18(
        fetch: (_, __) async => '''
      <div class="post-meta"><a href="https://asmr18.fans/allages/">All ages</a></div>
      <audio src="https://media.example.org/rain.mp3"></audio>''',
      );
      final details = await source.details(
        const SourceWork(
          identity: SourceIdentity(
            'asmr18',
            'https://asmr18.fans',
            '/allages/one/',
          ),
          title: 'Rain',
          pageUrl: 'https://asmr18.fans/allages/one/',
          age: 'general',
        ),
      );
      expect(details.work.age, 'general');
      expect(details.tracks.single.age, 'general');
      expect(WebsiteParser.rating('tag-r18'), 'r18');
      expect(WebsiteParser.rating('ASMR18'), isNull);
    },
  );

  final base = Uri.parse('https://japaneseasmr.com/');
  test(
    'catalog uses card identity, scoped rating and explicit audio language',
    () {
      final page = WebsiteParser.catalog(
        '''<article class="post tag-sfw">
      <a href="/123/"><img src="/art.jpg" alt="Rain sounds"></a>
      <h2><a href="/123/">Rain sounds</a></h2><a href="/tag/english/">English audio</a>
      </article><a rel="next" href="/page/2/">Next</a>''',
        base,
        'japaneseasmr',
      );
      expect(page.works.single.identity.id, '/123/');
      expect(page.works.single.age, 'general');
      expect(page.works.single.language, 'en');
      expect(page.nextCursor, 'https://japaneseasmr.com/page/2/');
    },
  );
  test(
    'NSFW never matches SFW and title language never sets audio language',
    () {
      final page = WebsiteParser.catalog(
        '''<article class="post tag-nsfw">
      <a href="/123/"><img src="/art.jpg" alt="English title"></a></article>''',
        base,
        'japaneseasmr',
      );
      expect(page.works.single.age, 'r18');
      expect(page.works.single.language, isNull);
    },
  );
  test('general category link is discovered from navigation', () {
    expect(
      WebsiteParser.generalCategory('<a href="/tag/sfw/">SFW / 全年齢</a>', base),
      Uri.parse('https://japaneseasmr.com/tag/sfw/'),
    );
    expect(
      WebsiteParser.generalCategory(
        '<a href="/tag/nsfw/">NSFW / R18</a>',
        base,
      ),
      isNull,
    );
  });
  test('adjacent cards and titles cannot supply a missing rating', () {
    final page = WebsiteParser.catalog(
      '''<div class="grid"><div>
      <a href="/1/"><img alt="First" src="/1.jpg"></a><a href="/tag/sfw/">SFW</a></div>
      <div><a href="/2/"><img alt="SFW is just a title" src="/2.jpg"></a></div></div>''',
      base,
      'japaneseasmr',
    );
    expect(page.works.first.age, 'general');
    expect(page.works.last.age, isNull);
    expect(
      WebsiteParser.generalCategory('<a href="/123/">SFW story</a>', base),
      isNull,
    );
  });
  test(
    'public packed player configuration is decoded as data without execution',
    () {
      final unpacked = WebsiteParser.unpackPlayer(
        "eval(function(p,a,c,k,e,d){}('0({1:[{2:\"3://4.5/6.7\"}]})',62,8,'player|sources|file|https|cdn|example|rain|m3u8'.split('|'),0,{}))",
      );
      expect(
        unpacked,
        'player({sources:[{file:"https://cdn.example/rain.m3u8"}]})',
      );
    },
  );
  test(
    'details resolve advertised media only, ignore ads and retain referer',
    () {
      const work = SourceWork(
        identity: SourceIdentity(
          'japaneseasmr',
          'https://japaneseasmr.com',
          '/123/',
        ),
        title: 'Rain',
        pageUrl: 'https://japaneseasmr.com/123/',
        age: 'general',
      );
      final tracks = WebsiteParser.tracks('''<h1>Rain</h1><audio controls>
      <source src="https://media.example.org/rain.mp3?token=abc" type="audio/mpeg"></audio>
      <a href="https://ads.example.org/advert.mp3">advert</a>''', work);
      expect(tracks.length, 1);
      expect(tracks.single.headers['Referer'], work.pageUrl);
      expect(tracks.single.url, contains('token=abc'));
      expect(tracks.single.identity.source, 'japaneseasmr');
      expect(WebsiteParser.tracks('<h1>RJ12345</h1>', work), isEmpty);
    },
  );
  test('ASMR18 parses explicit player config and all-ages paths', () {
    final page = WebsiteParser.catalog(
      '''<article><a href="/allages/rj123/">
      <img data-src="/cover.jpg" alt="Evening rain"></a></article>''',
      Uri.parse('https://asmr18.fans/'),
      'asmr18',
    );
    expect(page.works.single.age, 'general');
    final track = WebsiteParser.tracks(
      '''<video id="player1"></video>
      <script>player({sources:[{file:"https://media.example.org/rain.m3u8"}]});</script>''',
      page.works.single,
    ).single;
    expect(track.isHls, isTrue);
  });
  group('ASMR18 genre and voice-actor archives', () {
    const genreIndex = '''
      <a href="https://asmr18.fans/genre/">All genres</a>
      <a href="https://asmr18.fans/genre/ear-cleaning/">Ear  Cleaning<span>(12)</span></a>
      <a href="https://asmr18.fans/genre/%e5%8d%b3/">即<span>(3)</span></a>''';
    const cvIndex = '''
      <a href="https://asmr18.fans/cv/hana/">Hana<span>(5)</span></a>''';
    const archive = '''
      <article><a href="/allages/rj1/"><img data-src="/c.jpg" alt="Rain"></a></article>
      <a class="nextpostslink" rel="next" href="https://asmr18.fans/genre/ear-cleaning/page/2/">Next</a>''';

    WebsiteConnector connector(List<Uri> requests) => WebsiteConnector.asmr18(
          fetch: (uri, _) async {
            requests.add(uri);
            if (uri.path == '/genre/') return genreIndex;
            if (uri.path == '/cv/') return cvIndex;
            return archive;
          },
        );
    SourceQuery query(SourceFilterKind kind, String value,
            {String text = ''}) =>
        SourceQuery(
          mode: AudienceMode.general,
          text: text,
          filters: [SourceFilter(kind, value)],
        );

    test('supports one genre or VA filter without search text', () {
      final source = connector([]);
      expect(source.supportsQuery(query(SourceFilterKind.tag, 'x')), isTrue);
      expect(source.supportsQuery(query(SourceFilterKind.va, 'x')), isTrue);
      expect(
        source.supportsQuery(query(SourceFilterKind.tag, 'x', text: 'rain')),
        isFalse,
      );
      expect(
          source.supportsQuery(query(SourceFilterKind.circle, 'x')), isFalse);
      expect(
        source.supportsQuery(
          const SourceQuery(
            mode: AudienceMode.general,
            filters: [
              SourceFilter(SourceFilterKind.tag, 'a'),
              SourceFilter(SourceFilterKind.va, 'b'),
            ],
          ),
        ),
        isFalse,
      );
      expect(
        WebsiteConnector.japaneseAsmr().supportsQuery(
          query(SourceFilterKind.tag, 'x'),
        ),
        isFalse,
      );
    });

    test('tag maps to the genre archive by name, case and spacing ignored',
        () async {
      final requests = <Uri>[];
      final source = connector(requests);
      final page = await source.browse(
        query(SourceFilterKind.tag, ' ear cleaning '),
      );
      expect(requests.last.path, '/genre/ear-cleaning/');
      expect(page.works.single.title, 'Rain');
      expect(page.nextCursor, 'https://asmr18.fans/genre/ear-cleaning/page/2/');
      // The index is fetched once and reused.
      await source.browse(query(SourceFilterKind.tag, '即'));
      expect(requests.where((u) => u.path == '/genre/'), hasLength(1));
      expect(Uri.decodeComponent(requests.last.path), '/genre/即/');
    });

    test('VA maps to the cv archive; unknown names give an empty page',
        () async {
      final requests = <Uri>[];
      final source = connector(requests);
      await source.browse(query(SourceFilterKind.va, 'Hana'));
      expect(requests.last.path, '/cv/hana/');
      final empty = await source.browse(query(SourceFilterKind.va, 'Nobody'));
      expect(empty.works, isEmpty);
      expect(empty.nextCursor, isNull);
    });
  });
  test(
    'failed source does not invent media or accept another source cursor',
    () async {
      final source = WebsiteConnector.japaneseAsmr(
        fetch: (uri, headers) async => '<html>challenge</html>',
      );
      expect(
        () => source.browse(
          const SourceQuery(mode: AudienceMode.general),
          cursor: 'https://other.example.org/',
        ),
        throwsA(isA<Exception>()),
      );
      await expectLater(
        source.browse(const SourceQuery(mode: AudienceMode.general)),
        throwsA(isA<Exception>()),
      );
    },
  );
}
