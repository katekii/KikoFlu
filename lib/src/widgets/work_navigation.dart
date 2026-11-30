import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../models/work.dart';
import '../services/history_database.dart';
import '../screens/work_detail_screen.dart';
import '../sources/source_detail_screen.dart';
import '../sources/source_models.dart';

/// Opens [work]; negative ids are source works and never reach the Kikoeru API.
void openWork(BuildContext context, Work work, {SourceWork? sourceWork}) {
  if (work.id < 0) {
    if (sourceWork == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.of(context).sourceHistoryUnavailable)),
      );
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SourceDetailScreen(work: sourceWork),
    ));
    return;
  }
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => WorkDetailScreen(work: work),
  ));
}

/// Opens the source work behind a negative id from its history row (player
/// shortcuts only know the track's workId).
Future<void> openSourceWorkById(BuildContext context, int workId) async {
  final record = await HistoryDatabase.instance.getHistoryByWorkId(workId);
  if (!context.mounted) return;
  openWork(
    context,
    record?.work ?? Work(id: workId, title: ''),
    sourceWork: record?.sourceWork,
  );
}
