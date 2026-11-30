import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../l10n/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../providers/history_provider.dart';
import '../home/home_row.dart';
import '../home/home_rows.dart';
import '../sources/source_models.dart';
import '../sources/source_providers.dart';
import '../widgets/content_access_gate.dart';
import '../widgets/listening_work_card.dart';
import '../widgets/scroll_row.dart';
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
        if (!auth.isLoggedIn)
          Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              avatar: const Icon(Icons.login, size: 18),
              label: Text(s.login),
              onPressed: () => open(const LoginScreen()),
            ),
          ),
        if (history.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              s.listeningContinue,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          ScrollRow(
            height: 220 + MediaQuery.textScalerOf(context).scale(64),
            itemCount: history.length,
            itemBuilder: (_, index) => ListeningWorkCard(
              work: history[index].work,
              sourceWork: history[index].sourceWork,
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
                ? s.homeMoreTag(
                    localizedTagName(
                      ref.watch(tagNamesProvider).valueOrNull,
                      f.value,
                      Localizations.localeOf(context),
                    ),
                  )
                : s.homeMoreFrom(f.value),
            works: ref.watch(homeRowProvider(f)),
            seeAll: f,
          ),
        HomeRow(title: s.homeNew, works: ref.watch(homeRowProvider(null))),
      ],
    );
  }
}
