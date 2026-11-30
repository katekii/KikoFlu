import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../l10n/app_localizations.dart';
import '../screens/work_detail_screen.dart';
import '../sources/source_catalog_screen.dart';
import '../sources/source_detail_screen.dart';
import '../sources/source_models.dart';
import '../sources/source_providers.dart';
import '../widgets/content_access_gate.dart';

/// A titled horizontal row of source works. [seeAll] null hides "See all".
class HomeRow extends ConsumerWidget {
  const HomeRow(
      {super.key, required this.title, required this.works, this.seeAll});
  final String title;
  final AsyncValue<List<SourceWork>> works;
  final SourceFilter? seeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final height = 220 + MediaQuery.textScalerOf(context).scale(55);
    final Widget body;
    if (works.isLoading) {
      body = SizedBox(
        height: height,
        child: const Center(child: CircularProgressIndicator()),
      );
    } else {
      final list = (works.valueOrNull ?? const <SourceWork>[])
          .where((w) => ContentAccessGate.permits(context, w.age))
          .toList();
      if (list.isEmpty) return const SizedBox.shrink();
      body = SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(width: 16),
          itemBuilder: (_, i) => SizedBox(
            width: 175,
            child: SourceWorkCard(
              work: list[i],
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => list[i].legacyWork != null
                      ? WorkDetailScreen(work: list[i].legacyWork!)
                      : SourceDetailScreen(work: list[i]),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  container: true,
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
              ),
              if (seeAll != null)
                Semantics(
                  container: true,
                  label: '${S.of(context).homeSeeAll}, $title',
                  button: true,
                  excludeSemantics: true,
                  onTap: () =>
                      ref.read(searchRequestProvider.notifier).state = seeAll,
                  child: TextButton(
                    onPressed: () =>
                        ref.read(searchRequestProvider.notifier).state = seeAll,
                    child: Text(S.of(context).homeSeeAll),
                  ),
                ),
            ],
          ),
        ),
        body,
      ],
    );
  }
}
