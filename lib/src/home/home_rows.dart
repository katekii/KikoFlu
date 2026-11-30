import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user.dart';
import '../providers/audience_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/history_provider.dart';
import '../services/audience_policy.dart';
import '../services/kikoeru_api_service.dart';
import '../services/log_service.dart';
import '../sources/kikoeru_connector.dart';
import '../sources/source_catalog.dart';
import '../sources/source_history.dart';
import '../sources/source_models.dart';
import '../sources/source_providers.dart';
import 'taste_profile.dart';

/// Watches only the cold-start load (loading with no records yet), so rows
/// rebuild once history has loaded, not on every play's forced reload.
Set<int> _playedIds(Ref ref) {
  ref.watch(historyProvider.select((s) => s.isLoading && s.records.isEmpty));
  return {for (final r in ref.read(historyProvider).records) r.work.id};
}

/// One page per row; `null` filter is the "New" feed. Cached for the session
/// (keepAlive); [refreshHome] or a mode/source change rebuilds it.
final homeRowProvider =
    FutureProvider.family<List<SourceWork>, SourceFilter?>((ref, filter) async {
  ref.keepAlive();
  final mode = ref.watch(audienceProvider.select((s) => s.mode));
  final selection = ref.watch(sourceSelectionProvider);
  final connectors = ref.watch(sourceConnectorsProvider);
  if (!selection.ready) return const [];
  final played = _playedIds(ref);
  final catalog = SourceCatalog(connectors);
  try {
    await catalog.reset(
      SourceQuery(mode: mode, filters: [if (filter != null) filter]),
      selection.enabled,
    );
    return [
      for (final w in catalog.state.visibleWorks)
        if (!played.contains(w.legacyWork?.id) &&
            !played.contains(syntheticWorkId(w.identity.key)))
          w,
    ];
  } finally {
    catalog.dispose();
  }
});

final recommendedRowProvider = FutureProvider<List<SourceWork>>((ref) async {
  ref.keepAlive();
  final mode = ref.watch(audienceProvider.select((s) => s.mode));
  final auth = ref.watch(
    authProvider.select(
      (a) => (
        isLoggedIn: a.isLoggedIn,
        host: a.host,
        user: a.currentUser?.id,
        recommender: a.currentUser?.recommenderUuid,
      ),
    ),
  );
  final connectors = ref.watch(sourceConnectorsProvider);
  final enabled = ref.watch(sourceSelectionProvider.select((s) => s.enabled));
  final api = ref.read(kikoeruApiServiceProvider);
  final played = _playedIds(ref);
  if (!auth.isLoggedIn || !enabled.contains('kikoeru')) return const [];
  try {
    final kikoeru = connectors.whereType<KikoeruConnector>().firstOrNull;
    if (kikoeru == null) return const [];
    final data = await api.getRecommendedWorks(
      recommenderUuid: auth.recommender ?? defaultRecommenderUuid,
      pageSize: 20,
    );
    return [
      for (final item in (data['works'] as List? ?? []).whereType<Map>())
        kikoeru.kikoeruSourceWork(item),
    ]
        .where((w) =>
            AudiencePolicy.allows(w.age, mode) &&
            !played.contains(w.legacyWork?.id))
        .toList();
  } catch (e) {
    LogService.instance.warning('Recommended row failed: $e', tag: 'home');
    return const [];
  }
});

final homeTasteProvider = Provider<List<SourceFilter>>((ref) {
  final mode = ref.watch(audienceProvider.select((s) => s.mode));
  return tasteFilters([
    for (final r in ref.watch(historyProvider).records)
      if (AudiencePolicy.allows(r.work.age, mode)) r,
  ]);
});

void refreshHome(WidgetRef ref) {
  ref.invalidate(homeRowProvider);
  ref.invalidate(recommendedRowProvider);
  ref.invalidate(homeTasteProvider);
}
