import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kikoeru_flutter/l10n/app_localizations.dart';
import 'package:kikoeru_flutter/src/sources/source_providers.dart';
import 'package:kikoeru_flutter/src/widgets/scroll_row.dart';

void main() {
  final table = tagNameTable([
    {
      'id': 1,
      'name': '巨乳/爆乳',
      'i18n': {
        'en-us': {'name': 'Big Breasts'},
        'ja-jp': {'name': '巨乳/爆乳'},
        'zh-cn': {'name': '巨乳'},
      },
    },
    {
      'id': 2,
      'name': 'AI',
      'i18n': {
        'en-us': {'name': null},
      },
    },
  ]);

  test('tag names follow the app language; unknown names stay', () {
    expect(localizedTagName(table, '巨乳/爆乳', const Locale('en')), 'Big Breasts');
    expect(localizedTagName(table, ' 巨乳 ', const Locale('zh')), '巨乳');
    expect(localizedTagName(table, 'Big Breasts', const Locale('ja')), '巨乳/爆乳');
    // Languages without tag names fall back to English.
    expect(localizedTagName(table, '巨乳/爆乳', const Locale('ru')), 'Big Breasts');
    expect(localizedTagName(table, 'AI', const Locale('en')), 'AI');
    expect(localizedTagName(table, '制服', const Locale('en')), '制服');
    expect(localizedTagName(null, '制服', const Locale('en')), '制服');
  });

  testWidgets('scroll row arrows page sideways and hide at the ends', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 400);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: ScrollRow(
            height: 100,
            itemCount: 20,
            itemBuilder: (_, i) => Text('item $i'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Previous'), findsNothing);
    expect(find.byTooltip('Next'), findsOneWidget);
    expect(find.text('item 0'), findsOneWidget);
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    expect(find.text('item 0'), findsNothing);
    expect(find.byTooltip('Previous'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
