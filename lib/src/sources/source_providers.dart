import 'dart:async';
import 'dart:io';
import 'dart:ui' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/auth_provider.dart';
import '../services/kikoeru_api_service.dart';
import '../providers/audience_provider.dart';
import 'source_models.dart';
import 'source_connector.dart';
import 'source_catalog.dart';
import 'source_library.dart';
import 'source_download.dart';
import 'kikoeru_connector.dart';
import 'website_connector.dart';

const sourceNames = {
  'kikoeru': 'ASMR.one / Kikoeru',
  'asmr18': 'ASMR18',
};

final sourceConnectorsProvider = Provider<List<SourceConnector>>((ref) {
  // Only these fields; token validation/loading flags must not rebuild.
  final auth = ref.watch(
    authProvider.select(
      (a) => (
        host: a.host,
        account: '${a.currentUser?.id ?? a.currentUser?.name ?? "guest"}',
        connected: a.isLoggedIn,
        token: a.token,
      ),
    ),
  );
  return [
    KikoeruConnector(
      ref.watch(kikoeruApiServiceProvider),
      host: auth.host ?? 'https://asmr.one',
      account: auth.account,
      connected: auth.connected,
      token: auth.token,
    ),
    WebsiteConnector.asmr18(),
  ];
});

class SourceSelection {
  const SourceSelection({
    this.enabled = const {'kikoeru', 'asmr18'},
    this.language,
    this.ready = false,
  });
  final Set<String> enabled;
  final String? language;
  final bool ready;
}

class SourceSelectionNotifier extends StateNotifier<SourceSelection> {
  SourceSelectionNotifier() : super(const SourceSelection()) {
    unawaited(_load());
  }
  int _revision = 0;
  Future<void> _writes = Future.value();
  Future<void> _load() async {
    final revision = _revision;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || revision != _revision) return;
    final selected = prefs.getStringList('catalog_sources_v1');
    state = SourceSelection(
      enabled: selected == null
          ? state.enabled
          : selected.where(sourceNames.containsKey).toSet(),
      // Language filter has no UI now; a saved value would filter silently.
      ready: true,
    );
  }

  Future<void> select({
    Set<String>? sources,
    String? language,
    bool clearLanguage = false,
  }) {
    _revision++;
    state = SourceSelection(
      enabled: sources ?? state.enabled,
      language: clearLanguage ? null : language ?? state.language,
      ready: true,
    );
    final snapshot = state;
    final write = _writes.catchError((Object _) {}).then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setStringList(
        'catalog_sources_v1',
        snapshot.enabled.toList(),
      )) {
        throw StateError('Source preferences could not be saved');
      }
      if (snapshot.language == null) {
        await prefs.remove('catalog_language_v1');
      } else if (!await prefs.setString(
        'catalog_language_v1',
        snapshot.language!,
      )) {
        throw StateError('Language preference could not be saved');
      }
    });
    _writes = write;
    return write;
  }
}

final sourceSelectionProvider =
    StateNotifierProvider<SourceSelectionNotifier, SourceSelection>(
  (ref) => SourceSelectionNotifier(),
);
final sourceFiltersProvider = StateProvider<List<SourceFilter>>(
  (_) => const [],
);

/// A chip elsewhere asks the shell to open Search with this filter.
final searchRequestProvider = StateProvider<SourceFilter?>((_) => null);
final sourceOrderingProvider =
    StateProvider<({String? order, String? sort, bool subtitlesOnly})>(
  (_) => (order: null, sort: null, subtitlesOnly: false),
);

/// Names the add-filter field suggests, most used first. A failed load
/// (logged out, offline) leaves the field free-typed.
final sourceSuggestionsProvider =
    FutureProvider.family<List<String>, SourceFilterKind>((ref, kind) async {
  // Watching login/host/source selection rebuilds this after a failed or
  // skipped load instead of caching it until restart.
  final ready = ref.watch(
    authProvider.select((a) => a.isLoggedIn && a.host != null),
  );
  final enabled = ref.watch(
    sourceSelectionProvider.select((s) => s.enabled.contains('kikoeru')),
  );
  if (!ready || !enabled) return const [];
  final api = ref.watch(kikoeruApiServiceProvider);
  final data = switch (kind) {
    SourceFilterKind.tag => await api.getAllTags(),
    SourceFilterKind.va => await api.getAllVas(),
    SourceFilterKind.circle => await api.getAllCircles(),
  };
  num count(Map m) => (m['count'] is num ? m['count'] : 0) as num;
  final items = data.whereType<Map>().toList()
    ..sort((a, b) => count(b).compareTo(count(a)));
  return [
    for (final item in items)
      if ('${item['name'] ?? item['title'] ?? ''}'.isNotEmpty)
        '${item['name'] ?? item['title']}',
  ];
});

/// Kikoeru's tag list names each tag in ja/zh/en. ASMR18 genres are the same
/// DLsite tags under their Japanese name, so this table shows any tag in the
/// app language. Unavailable (logged out, offline) → names stay as they are.
final tagNamesProvider =
    FutureProvider<Map<String, Map<String, String>>>((ref) async {
  final ready = ref.watch(
    authProvider.select((a) => a.isLoggedIn && a.host != null),
  );
  if (!ready) return const {};
  return tagNameTable(await ref.watch(kikoeruApiServiceProvider).getAllTags());
});

/// Every known spelling (base, ja, zh, en; case-folded) → that tag's i18n names.
Map<String, Map<String, String>> tagNameTable(List<dynamic> tags) {
  final table = <String, Map<String, String>>{};
  for (final tag in tags.whereType<Map>()) {
    final names = <String, String>{
      for (final e in ((tag['i18n'] as Map?) ?? const {}).entries)
        if (e.value is Map && (e.value as Map)['name'] is String)
          '${e.key}': (e.value as Map)['name'] as String,
    };
    final spellings = [tag['name'], ...names.values].whereType<String>();
    for (final name in spellings) {
      table.putIfAbsent(name.trim().toLowerCase(), () => names);
    }
  }
  return table;
}

/// [name] in [locale]'s language when the table knows it; English for
/// languages the tag list doesn't cover.
String localizedTagName(
  Map<String, Map<String, String>>? table,
  String name,
  Locale locale,
) {
  final names = table?[name.trim().toLowerCase()];
  final key = switch (locale.languageCode) {
    'ja' => 'ja-jp',
    'zh' => 'zh-cn',
    _ => 'en-us',
  };
  final localized = names?[key];
  return localized == null || localized.isEmpty ? name : localized;
}

final sourceSearchProvider = StateProvider<String>((ref) {
  ref.watch(audienceProvider.select((state) => state.mode));
  return '';
});

class CatalogNotifier extends StateNotifier<CatalogState> {
  CatalogNotifier(
    List<SourceConnector> connectors,
    SourceQuery query,
    Set<String> selected,
  ) : super(CatalogState(query, const {})) {
    catalog = SourceCatalog(
      connectors,
      onChanged: (next) {
        if (mounted) state = next;
      },
    );
    unawaited(catalog.reset(query, selected));
  }
  late final SourceCatalog catalog;
  Future<void> more() => catalog.loadMore();
  Future<void> retry(String source) => catalog.loadMore(retrySource: source);
  Future<void> refresh() =>
      catalog.reset(state.query, state.sources.keys.toSet());
  @override
  void dispose() {
    catalog.dispose();
    super.dispose();
  }
}

final sourceCatalogProvider =
    StateNotifierProvider.autoDispose<CatalogNotifier, CatalogState>((ref) {
  final selection = ref.watch(sourceSelectionProvider);
  final mode = ref.watch(audienceProvider.select((s) => s.mode));
  final ordering = ref.watch(sourceOrderingProvider);
  return CatalogNotifier(
    ref.watch(sourceConnectorsProvider),
    SourceQuery(
      mode: mode,
      text: ref.watch(sourceSearchProvider),
      language: selection.language,
      filters: ref.watch(sourceFiltersProvider),
      order: ordering.order,
      sort: ordering.sort,
      subtitlesOnly: ordering.subtitlesOnly,
    ),
    selection.ready ? selection.enabled : {},
  );
});

final sourceLibraryProvider = FutureProvider<SourceLibrary>((ref) async {
  final root = await getApplicationSupportDirectory();
  final library = SourceLibrary(Directory(p.join(root.path, 'source-library')));
  await library.load();
  return library;
});
final sourceDownloaderProvider = FutureProvider<SourceDownloader>((ref) async {
  final library = await ref.watch(sourceLibraryProvider.future);
  final downloader = SourceDownloader(library);
  void sync() {
    final audience = ref.read(audienceProvider);
    downloader.applyAudience(
      audience.mode,
      audience.ready && !audience.switching,
    );
  }

  ref.listen(audienceProvider, (_, __) => sync());
  sync();
  ref.onDispose(() => unawaited(downloader.dispose()));
  return downloader;
});
final sourceDownloadUpdatesProvider = StreamProvider<void>((ref) async* {
  final downloader = await ref.watch(sourceDownloaderProvider.future);
  yield null;
  yield* downloader.updates;
});

/// Watches one recording's download state without rebuilding every consumer
/// of the global update stream.
final sourceDownloadStateProvider =
    StreamProvider.family<SourceDownloadState?, String>((ref, key) async* {
  final downloader = await ref.watch(sourceDownloaderProvider.future);
  yield downloader.states[key];
  await for (final _ in downloader.updates) {
    yield downloader.states[key];
  }
});

final sourceLibraryRevisionProvider = StateProvider<int>((ref) => 0);
