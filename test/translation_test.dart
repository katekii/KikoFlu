import 'dart:io';
import 'package:flutter/material.dart';
import 'package:kikoeru_flutter/src/widgets/title_translation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:translator/translator.dart';

void main() {
  titleTranslationTests();
  group('Translation Sources Availability Test', () {
    test('Google Translator should translate "Hello" to Chinese', () async {
      HttpOverrides.global = null; // widget binding would stub HTTP to 400
      final translator = GoogleTranslator();
      const sourceText = 'Hello';

      debugPrint('Testing Google Translator...');
      final startTime = DateTime.now();

      try {
        final result = await translator.translate(sourceText, to: 'zh-cn');

        final duration = DateTime.now().difference(startTime);
        debugPrint('Google Translation Result: "$sourceText" -> "${result.text}"');
        debugPrint('Time taken: ${duration.inMilliseconds}ms');

        expect(result.text, isNotEmpty);
        expect(result.text, isNot(equals(sourceText)));
        expect(result.text, anyOf(contains('你好'), contains('您好')));
      } catch (e) {
        debugPrint('Google Translator failed: $e');
        debugPrint('Note: Google Translate might be blocked in your region.');
        rethrow;
      }
    });
  });
}
class _Host extends StatefulWidget {
  const _Host();
  @override
  State<_Host> createState() => HostState();
}

class HostState extends State<_Host> with TitleTranslation<_Host> {
  int calls = 0;
  @override
  Future<String> translate(String text) async {
    calls++;
    return 'T';
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void titleTranslationTests() {
  testWidgets('TitleTranslation translates once then toggles', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: _Host()));
    final s = tester.state<HostState>(find.byType(_Host));
    await s.toggleTitleTranslation('x');
    expect(s.showTranslation, true);
    await s.toggleTitleTranslation('x');
    expect(s.showTranslation, false);
    await s.toggleTitleTranslation('x');
    expect(s.showTranslation, true);
    expect(s.calls, 1);
  });
}
