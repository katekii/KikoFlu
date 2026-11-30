import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../services/translation_service.dart';

/// Shared title-translation state for detail screens.
mixin TitleTranslation<T extends StatefulWidget> on State<T> {
  String? translatedTitle;
  bool showTranslation = false;
  bool isTranslating = false;

  /// Overridden in tests.
  Future<String> translate(String text) =>
      TranslationService().translate(text, sourceLang: 'ja');

  Future<void> toggleTitleTranslation(String title) async {
    if (isTranslating) return;

    if (translatedTitle != null) {
      setState(() => showTranslation = !showTranslation);
      return;
    }

    setState(() => isTranslating = true);

    try {
      final translated = await translate(title);
      if (mounted) {
        setState(() {
          translatedTitle = translated;
          showTranslation = true;
          isTranslating = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => isTranslating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(S.of(context).translationFailed(e.toString())),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }
}
