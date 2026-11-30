import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../l10n/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../providers/history_provider.dart';
import '../home/home_row.dart';
import '../home/home_rows.dart';
import '../sources/source_models.dart';
import '../widgets/content_access_gate.dart';
import '../widgets/listening_work_card.dart';
import 'login_screen.dart';

class ListeningHomeScreen extends ConsumerWidget {
  const ListeningHomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final auth = ref.watch(authProvider);
    final history = ref
        .watch(historyProvider)
        .records
        .where((record) => ContentAccessGate.permits(context, record.work.age))
        .take(8)
        .toList();
    void open(Widget screen) => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
    final taste = ref.watch(homeTasteProvider);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            IconButton(
              tooltip: s.refresh,
              icon: const Icon(Icons.refresh),
              onPressed: () => refreshHome(ref),
            ),
            if (!auth.isLoggedIn)
              ActionChip(
                avatar: const Icon(Icons.login, size: 18),
                label: Text(s.login),
                onPressed: () => open(const LoginScreen()),
              ),
          ],
        ),
        if (history.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              s.listeningContinue,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          SizedBox(
            height: 220 + MediaQuery.textScalerOf(context).scale(64),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: history.length,
              separatorBuilder: (_, __) => const SizedBox(width: 16),
              itemBuilder: (_, index) => SizedBox(
                width: 175,
                child: ListeningWorkCard(
                  work: history[index].work,
                  sourceWork: history[index].sourceWork,
                ),
              ),
            ),
          ),
        ],
        HomeRow(
          title: s.homeRecommended,
          works: ref.watch(recommendedRowProvider),
        ),
        for (final f in taste)
          HomeRow(
            title: f.kind == SourceFilterKind.tag
                ? s.homeMoreTag(f.value)
                : s.homeMoreFrom(f.value),
            works: ref.watch(homeRowProvider(f)),
            seeAll: f,
          ),
        HomeRow(title: s.homeNew, works: ref.watch(homeRowProvider(null))),
      ],
    );
  }
}
