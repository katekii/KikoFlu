import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user.dart';
import '../providers/audience_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/history_provider.dart';
import '../services/audience_policy.dart';
import '../services/kikoeru_api_service.dart';
import '../sources/kikoeru_connector.dart';
import '../sources/source_catalog.dart';
import '../sources/source_history.dart';
import '../sources/source_models.dart';
import '../sources/source_providers.dart';
import 'taste_profile.dart';

Set<int> _playedIds(Ref ref) => {
  for (final r in ref.read(historyProvider).records) r.work.id,
};

/// One page per row; `null` filter is the "New" feed. Cached for the session
/// (keepAlive); [refreshHome] or a mode/source change rebuilds it.
final homeRowProvider =
    FutureProvider.family<List<SourceWork>, SourceFilter?>((ref, filter) async {
  ref.keepAlive();
  final mode = ref.watch(audienceProvider.select((s) => s.mode));
  final selection = ref.watch(sourceSelectionProvider);
  final connectors = ref.watch(sourceConnectorsProvider);
  if (!selection.ready) return const [];
  final catalog = SourceCatalog(connectors);
  try {
    await catalog.reset(
      SourceQuery(mode: mode, filters: [if (filter != null) filter]),
      selection.enabled,
    );
    final played = _playedIds(ref);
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
  final auth = ref.watch(authProvider);
  final connectors = ref.watch(sourceConnectorsProvider);
  if (!auth.isLoggedIn) return const [];
  try {
    final kikoeru = connectors.whereType<KikoeruConnector>().firstOrNull;
    if (kikoeru == null) return const [];
    final data = await ref.read(kikoeruApiServiceProvider).getRecommendedWorks(
      recommenderUuid:
          auth.currentUser?.recommenderUuid ?? defaultRecommenderUuid,
      pageSize: 20,
    );
    final played = _playedIds(ref);
    return [
      for (final item in (data['works'] as List? ?? []).whereType<Map>())
        kikoeru.kikoeruSourceWork(item),
    ].where((w) =>
        AudiencePolicy.allows(w.age, mode) &&
        !played.contains(w.legacyWork?.id)).toList();
  } catch (_) {
    return const [];
  }
});

final homeTasteProvider = Provider<List<SourceFilter>>(
  (ref) => tasteFilters(ref.watch(historyProvider).records),
);

void refreshHome(WidgetRef ref) {
  ref.invalidate(homeRowProvider);
  ref.invalidate(recommendedRowProvider);
  ref.invalidate(homeTasteProvider);
}
