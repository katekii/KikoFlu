import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kikoeru_flutter/src/providers/auth_provider.dart';
import 'package:kikoeru_flutter/src/providers/history_provider.dart';
import 'package:kikoeru_flutter/src/providers/works_provider.dart';
import 'package:kikoeru_flutter/src/screens/main_screen.dart';
import 'package:kikoeru_flutter/src/sources/source_connector.dart';
import 'package:kikoeru_flutter/src/sources/source_models.dart';
import 'package:kikoeru_flutter/src/sources/source_providers.dart';
import 'source_catalog_test.dart' show FakeSource;
import 'package:kikoeru_flutter/l10n/app_localizations.dart';
import 'package:kikoeru_flutter/src/models/audience_mode.dart';
import 'package:kikoeru_flutter/src/theme/listening_theme.dart';
import 'package:kikoeru_flutter/src/widgets/listening_shell.dart';

void main() {
  for (final size in [
    const Size(390, 844),
    const Size(900, 700),
    const Size(1440, 900),
  ]) {
    testWidgets('navigation and player stay reachable at $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      ListeningDestination? selected;
      var settingsOpened = false;
      var refreshed = false;
      String? query, submitted;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          theme: buildListeningTheme(AudienceMode.r18, const Locale('en')),
          home: ListeningShell(
            destination: ListeningDestination.home,
            onDestinationChanged: (value) => selected = value,
            onOpenSettings: () => settingsOpened = true,
            onSearchChanged: (value) => query = value,
            onSearchSubmitted: (value) => submitted = value,
            onRefresh: () => refreshed = true,
            body: const Text('Catalog'),
            audienceControl: const Text('R18'),
            player: const SizedBox(height: 64, child: Text('Current track')),
            rightPanel: const Text('Timed subtitles'),
          ),
        ),
      );
      if (size.width >= 840) {
        expect(find.byType(TextField), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'quiet rain');
        expect(query, 'quiet rain');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        expect(submitted, 'quiet rain');
      }
      await tester.tap(find.text('Your Library').first);
      expect(selected, ListeningDestination.library);
      await tester.tap(find.byTooltip('Settings').first);
      expect(settingsOpened, isTrue);
      await tester.tap(find.byTooltip('Refresh').first);
      expect(refreshed, isTrue);
      expect(find.text('Current track'), findsOneWidget);
      expect(
        find.text('Timed subtitles'),
        size.width >= 1200 ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('phone layout handles 200 percent text without overflow', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        theme: buildListeningTheme(AudienceMode.general, const Locale('ja')),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: ListeningShell(
          destination: ListeningDestination.home,
          onDestinationChanged: (_) {},
          onOpenSettings: () {},
          audienceControl: const Text('General'),
          body: const SingleChildScrollView(child: Text('雨の音と静かな夜をゆっくり楽しむ')),
        ),
      ),
    );
    expect(find.text('Your Library'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search request switches to search tab with filter', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith((_) => _Auth()),
        worksProvider.overrideWith((_) => _Works()),
        historyProvider.overrideWith((_) => _History()),
        sourceConnectorsProvider.overrideWithValue(<SourceConnector>[
          FakeSource('kikoeru', (_) async => const SourcePage([])),
        ]),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: const MainScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    container.read(sourceSearchProvider.notifier).state = 'old';
    const filter = SourceFilter(SourceFilterKind.tag, 'x');
    container.read(searchRequestProvider.notifier).state = filter;
    await tester.pumpAndSettle();
    expect(container.read(sourceFiltersProvider), [filter]);
    expect(container.read(sourceSearchProvider), '');
    expect(container.read(searchRequestProvider), isNull);
    final shell = tester.widget<ListeningShell>(find.byType(ListeningShell));
    expect(shell.destination, ListeningDestination.search);
    expect(shell.searchController!.text, '');
    // Typed but not yet debounced into the (already empty) provider.
    shell.searchController!.text = 'typed';
    container.read(searchRequestProvider.notifier).state = filter;
    await tester.pumpAndSettle();
    expect(shell.searchController!.text, '');
  });
}

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth() : super(const AuthState(isLoggedIn: true));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Works extends StateNotifier<WorksState> implements WorksNotifier {
  _Works() : super(WorksState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _History extends StateNotifier<HistoryState> implements HistoryNotifier {
  _History() : super(const HistoryState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
