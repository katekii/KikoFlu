# KikoFlu UX Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give Home, Search, Library and detail pages one job each: a Home feed learned from history, a Search page with filters on it, and the same detail features for every source.

**Architecture:** Four phases, each ships on its own: Cleanup → Detail parity → Search → Home. Search filters are added to `SourceQuery`, and every `SourceConnector` declares which filters it supports. Home stops embedding `SourceCatalogScreen` and builds rows from a pure `TasteProfile` over history, plus the Kikoeru recommender.

**Tech Stack:** Flutter, Riverpod (StateNotifier/Provider), sqflite (history), SharedPreferences, flutter_test.

**Spec:** `docs/superpowers/specs/2026-11-30-ux-redesign-design.md`

## Global Constraints

- Every list of works shown goes through `AudiencePolicy.allows` / `ContentAccessGate.permits`, like today.
- User-facing label for restricted content stays "Mature". No explicit text in strings, docs or fixtures.
- New strings go in all ARB files in `lib/l10n/` (en, id, ja, ru, zh), then `flutter gen-l10n`.
- Source works in history use negative int ids; Kikoeru ids stay positive.
- For source works, the source library resume position is the truth.
- Ordering filters (sort, has-subtitles) never exclude a source. Content filters (tag/VA/circle) skip sources that cannot apply them, and the UI says so.
- Commit identity is repo-local (thechillingchili). Never open PRs upstream.
- **Running tests:** paths with spaces break the native hook. Once per shell:
  `subst K: "C:\Users\Ethan Leones\Documents\Projects\KikoFlu17"`, then from `K:\KikoFlu-ui` run `K:\flutter\bin\flutter.bat test <file>`.

## Review Focus

1. Saved prefs that only enabled `japaneseasmr`: after Task 1 the enabled set is empty. Expect the "no source selected" text, not a crash or a blank grid. (Test in Task 1.)
2. An existing v3 history DB with rows: after upgrading to v4, every old row still loads, with `sourceWork == null`. (Test in Task 3.)
3. A tag value containing `$` or spaces, or CJK text, in a Kikoeru filter: the keyword must stay well-formed (`$` stripped from the value). (Test in Task 6.)
4. Logged-out user: the Kikoeru connector throws "Sign in…". Home rows must still show ASMR18 works and hide the Recommended row. (Test in Task 11.)
5. Switching audience mode while Home is open: rows must drop works the new mode does not allow. (Test in Task 11.)

---

## Phase 1 — Cleanup

### Task 1: Hide unfinished sources and the language filter

**Files:**
- Modify: `lib/src/sources/source_providers.dart:18-44` (drop `japaneseasmr` from `sourceNames`, `sourceConnectorsProvider`, default `SourceSelection.enabled`)
- Modify: `lib/src/sources/source_catalog_screen.dart` (remove the ASMRchive `ActionChip`, the language `DropdownButton` and the `save(language:)` paths; card subtitle prints `language` only when non-null)
- Modify: `lib/src/sources/source_detail_screen.dart:457` (same subtitle rule)
- Test: `test/source_ui_test.dart` (rename the fake source `japaneseasmr` → `kikoeru` wherever the test relies on a chip existing)

Keep `WebsiteConnector.japaneseAsmr`, `SourceQuery.language` and the `catalog_language_v1` pref reading as they are; only stop registering and showing them.

- [ ] **Step 1: Write the failing tests** in `test/source_ui_test.dart`:
  - `catalog hides unfinished sources and language filter`: pump `SourceCatalogScreen`; `expect(find.text('JapaneseASMR'), findsNothing); expect(find.text('ASMRchive'), findsNothing); expect(find.byType(DropdownButton<String>), findsNothing);`
  - `stale pref with only japaneseasmr shows no-selection text`: `SharedPreferences.setMockInitialValues({'catalog_sources_v1': ['japaneseasmr']})`; expect `find.text(S.sourceNoSelection-en-text)`.
- [ ] **Step 2: Run** `K:\flutter\bin\flutter.bat test test\source_ui_test.dart`. Expect: the new tests FAIL.
- [ ] **Step 3: Implement** the removals listed under Files.
- [ ] **Step 4: Run** `test\source_ui_test.dart test\source_catalog_test.dart test\audience_catalog_test.dart`. Expect: all PASS.
- [ ] **Step 5: Commit** `feat(sources): hide unfinished sources and language filter`

### Task 2: Refresh button and one library entry point

**Files:**
- Modify: `lib/src/sources/source_catalog_screen.dart` (add a refresh `IconButton` at the top of the header calling `ref.read(sourceCatalogProvider.notifier).refresh()`; remove the "Source library" `TextButton`)
- Modify: `lib/src/screens/listening_home_screen.dart` (remove the "Source library" and "Offline library" chips; keep "Login" when logged out)
- Modify: `lib/src/screens/main_screen.dart` (drop the `onOpenLibrary` argument)
- Modify: `lib/l10n/*.arb` (add `refresh` if no such key exists; reuse it if one does)
- Test: `test/source_ui_test.dart`

- [ ] **Step 1: Write the failing test** `refresh button reloads sources`: a `FakeSource` that counts `browse` calls; pump, then tap `find.byTooltip('Refresh')`, `pumpAndSettle`; `expect(calls, 2)`. Also `expect(find.text('Source library'), findsNothing)`.
- [ ] **Step 2: Run the test.** Expect: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `test\source_ui_test.dart test\listening_shell_test.dart`. Expect: PASS.
- [ ] **Step 5: Commit** `feat(ui): refresh button, single library entry point`

---

## Phase 2 — Detail parity

### Task 3: History stores source works

**Files:**
- Create: `lib/src/sources/source_history.dart`
- Modify: `lib/src/services/history_database.dart` (version 3 → 4; `_onUpgrade` `oldVersion < 4`: `ALTER TABLE history ADD COLUMN source_work_json TEXT`; add it to `_createDB` too)
- Modify: `lib/src/models/history_record.dart` (field `final SourceWork? sourceWork;` read from and written to `source_work_json`; include it in `props` and `copyWith`)
- Modify: `lib/src/providers/history_provider.dart:128` (`addOrUpdate(Work work, {AudioTrack? track, int? positionMs, SourceWork? sourceWork})`, stored on the record)
- Modify: `lib/src/sources/source_detail_screen.dart` `_play` (after `playTracks`, call `historyProvider.notifier.addOrUpdate(sourceWorkToHistoryWork(work), sourceWork: work)`)
- Test: `test/source_history_test.dart`, `test/playback_history_service_test.dart` (or wherever HistoryDatabase is already tested)

**Interfaces:**
- Produces: `int syntheticWorkId(String identityKey)` returns a negative number that is stable across runs. Use FNV-1a 32-bit masked to 31 bits, then `-(h + 1)`. Never use `String.hashCode`; it is not stable across runs.
- Produces: `Work sourceWorkToHistoryWork(SourceWork w)` sets `id = syntheticWorkId(w.identity.key)`, title, `name = w.creator`, `tags = w.tags` as `Tag(id: 0, name: t)`, `age`, `release`, and the cover URL from `w.artworkUrl`. Check `Work` for the cover field (`mainCoverUrl` or `thumbnailCoverUrl`).
- Produces: `HistoryRecord.sourceWork`.

- [ ] **Step 1: Write the failing tests:**
  - `syntheticWorkId is negative, stable, distinct`: `expect(syntheticWorkId('asmr18|x|1'), lessThan(0)); expect(syntheticWorkId('a'), syntheticWorkId('a')); expect(syntheticWorkId('a'), isNot(syntheticWorkId('b')));` and hardcode one known value to pin stability.
  - `history record round-trips sourceWork`: `HistoryRecord.fromMap(record.toMap()).sourceWork!.identity.key == original key`.
  - `v3 database upgrades and keeps rows` (sqflite_common_ffi in-memory): create the v3 schema plus one row, open as v4, `getAll()` returns one record with `sourceWork == null`.
- [ ] **Step 2: Run them.** Expect: FAIL.
- [ ] **Step 3: Implement** per Files and Interfaces.
- [ ] **Step 4: Run** the new tests plus `test\source_detail_test.dart test\playback_history_service_test.dart`. Expect: PASS.
- [ ] **Step 5: Commit** `feat(history): record source-work plays`

### Task 4: Open source history entries in the source detail page

**Files:**
- Create: `lib/src/widgets/work_navigation.dart`
- Modify: `lib/src/widgets/listening_work_card.dart` (new optional `SourceWork? sourceWork`; tap goes to `openWork`)
- Modify: `lib/src/screens/listening_home_screen.dart` (pass `history[i].sourceWork`)
- Modify: `lib/src/widgets/history_work_card.dart:73` and `_resumePlayback` (when `work.id < 0`, open the source detail page instead of calling the Kikoeru API)
- Test: `test/source_history_test.dart`

**Interfaces:**
- Produces: `void openWork(BuildContext context, Work work, {SourceWork? sourceWork})` pushes `SourceDetailScreen(work: sourceWork)` when `work.id < 0 && sourceWork != null`, else `WorkDetailScreen(work: work)`. When `work.id < 0` and `sourceWork == null`, it shows a SnackBar (new l10n key `sourceHistoryUnavailable`) and never calls the API.

- [ ] **Step 1: Write the failing widget test** `negative-id history card opens SourceDetailScreen`: pump `ListeningWorkCard(work: sourceWorkToHistoryWork(w), sourceWork: w)` with a fake connector override, tap it, `expect(find.byType(SourceDetailScreen), findsOneWidget); expect(find.byType(WorkDetailScreen), findsNothing)`.
- [ ] **Step 2: Run it.** Expect: FAIL.
- [ ] **Step 3: Implement.** Also grep for other `WorkDetailScreen(work:` callers that receive history works and route them through `openWork`.
- [ ] **Step 4: Run** `test\source_history_test.dart test\listening_shell_test.dart`. Expect: PASS.
- [ ] **Step 5: Commit** `feat(history): route source works to source detail`

### Task 5: Translate titles on the source detail page

**Files:**
- Create: `lib/src/widgets/title_translation.dart`
- Modify: `lib/src/screens/work_detail_screen.dart:62-140` (replace the inline `_translateTitle` state with the mixin)
- Modify: `lib/src/sources/source_detail_screen.dart:448` (`showTranslateButton: true`, wired to the mixin)
- Test: `test/translation_test.dart`

**Interfaces:**
- Produces: `mixin TitleTranslation<T extends StatefulWidget> on State<T>` with `String? translatedTitle`, `bool showTranslation`, `bool isTranslating`, `Future<String> translate(String text)` (defaults to `TranslationService().translate(text, sourceLang: 'ja')`; tests override it), and `Future<void> toggleTitleTranslation(String title)`. The toggle keeps today's behaviour: the first call translates, later calls flip `showTranslation`, and on error it shows the `translationFailed` SnackBar.

- [ ] **Step 1: Write the failing test** `TitleTranslation translates once then toggles`: a test `State` overriding `translate` with a counter; call `toggleTitleTranslation('x')` 3 times; expect `calls == 1`, `showTranslation` goes true → false → true.
- [ ] **Step 2: Run it.** Expect: FAIL.
- [ ] **Step 3: Implement** and switch both screens to it.
- [ ] **Step 4: Run** `test\translation_test.dart test\source_detail_test.dart`. Expect: PASS.
- [ ] **Step 5: Commit** `feat(detail): translate titles for every source`

---

## Phase 3 — Search

### Task 6: Filters in `SourceQuery` and support per connector

**Files:**
- Modify: `lib/src/sources/source_models.dart` (types below)
- Modify: `lib/src/sources/source_connector.dart` (add `Set<SourceFilterKind> get supportedFilters`, plus `bool get supportsOrdering` defaulting to false)
- Modify: `lib/src/sources/kikoeru_connector.dart` (all three kinds plus ordering; build the keyword as `[text, ...filters.map(kikoeruToken)].join(' ')` and call `searchWorks(keyword:, order:, sort:, subtitle:)` whenever the keyword is non-empty or ordering is set)
- Modify: `lib/src/sources/website_connector.dart` (`supportedFilters => {}` for now)
- Modify: `lib/src/sources/source_catalog.dart` (`SourceResult.skipped`; `reset` marks a source as skipped, with no fetch, when any filter kind is not in its `supportedFilters`; `hasMore` ignores skipped sources)
- Test: `test/source_catalog_test.dart`, `test/audience_catalog_test.dart` (update `FakeSource` to implement the new getters)

**Interfaces:**
- Produces: `enum SourceFilterKind { tag, va, circle }`
- Produces: `class SourceFilter { const SourceFilter(this.kind, this.value); final SourceFilterKind kind; final String value; }` with value equality.
- Produces: `SourceQuery({required mode, text = '', language, filters = const <SourceFilter>[], String? order, String? sort, bool subtitlesOnly = false})`
- Produces: `String kikoeruToken(SourceFilter f)` returns `'\$tag:v\$'`, `'\$va:v\$'` or `'\$circle:v\$'`, where `v` is `f.value` with `$` removed and trimmed. This matches `search_type.dart:83-89`.
- Produces: `SourceResult.skipped` (bool); `CatalogState.skippedSources` (`List<String>` of ids).
- Order and sort values: the same strings `SearchScreen` passes to `searchWorks` today. Reuse its option list; don't invent new ones.

- [ ] **Step 1: Write the failing tests:**
  - `content filter skips unsupported source`: two FakeSources, one supporting `{tag}` and one `{}`. Reset with `filters: [SourceFilter(tag,'x')]`. Expect the second to be `browse`d 0 times, `state.skippedSources == ['second']`, and works only from the first.
  - `ordering never skips`: `order: 'release'` with no filters; both sources are browsed.
  - `kikoeruToken sanitizes`: `kikoeruToken(SourceFilter(SourceFilterKind.tag, ' a\$b ')) == '\$tag:ab\$'`; CJK passes through unchanged.
- [ ] **Step 2: Run them.** Expect: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `test\source_catalog_test.dart test\audience_catalog_test.dart test\audience_pagination_test.dart`. Expect: PASS.
- [ ] **Step 5: Commit** `feat(sources): filter model with per-source support`

### Task 7: Filter bar on the Search page

**Files:**
- Create: `lib/src/sources/source_filter_bar.dart`
- Modify: `lib/src/sources/source_providers.dart` (`sourceFiltersProvider` and `sourceOrderingProvider`; the catalog provider rebuilds its `SourceQuery` from search text + filters + ordering)
- Modify: `lib/src/sources/source_catalog_screen.dart` (show `SourceFilterBar` under the source chips; remove the "Advanced search" button and the `SearchScreen` import; show a skipped note for each `skippedSources` id using the new l10n `sourceSkippedFilter(name)`, e.g. "ASMR18 skipped: filter not supported")
- Modify: `lib/l10n/*.arb`
- Test: `test/source_ui_test.dart`

**Interfaces:**
- Consumes: `SourceFilter`, `SourceFilterKind`, `CatalogState.skippedSources` (Task 6).
- Produces: `final sourceFiltersProvider = StateProvider<List<SourceFilter>>((_) => const []);`
- Produces: `final sourceOrderingProvider = StateProvider<({String? order, String? sort, bool subtitlesOnly})>`
- `SourceFilterBar` contains:
  - active filters as `InputChip`s with delete;
  - an add field that suggests tags, VAs and circles from the same lists `SearchScreen` loads (`search_screen.dart:130-155`; move that loading into a provider if it is widget-local);
  - a sort dropdown and a subtitles toggle, shown only when any enabled source `supportsOrdering`.
  - Below 600px width it collapses behind a "Filters (n)" button.

- [ ] **Step 1: Write the failing widget test** `adding tag filter shows skipped note`: one Kikoeru-like fake supporting `{tag}` and one ASMR18 fake supporting `{}`. Set `sourceFiltersProvider` to `[SourceFilter(tag,'x')]` and pump. Expect `find.textContaining('ASMR18')` and `find.textContaining('skipped')`, and no `TextButton` with the advanced-search label.
- [ ] **Step 2: Run it.** Expect: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `test\source_ui_test.dart test\listening_shell_test.dart test\listening_accessibility_test.dart`. Expect: PASS.
- [ ] **Step 5: Commit** `feat(search): inline filter bar`

### Task 8: ASMR18 tag filter (only if the site supports it)

**Files:**
- Modify: `lib/src/sources/website_connector.dart` `browse`
- Test: `test/website_connector_test.dart`, with a fixture in `test/fixtures/` (stripped of explicit text, as with the existing fixtures)

- [ ] **Step 1: Verify** by hand that `https://asmr18.fans/tag/<slug>/` returns a normal catalog page, and work out how to make the slug (lowercase, spaces → `-`, encode non-ASCII). If it does not work, write "not supported" in the commit message, leave `supportedFilters` empty, and stop here.
- [ ] **Step 2: Write the failing test** `asmr18 tag filter browses tag archive`: a fake `SourceFetch` records the URI; `browse(SourceQuery(mode:…, filters:[SourceFilter(tag,'Ear Cleaning')]))`; expect the path `/tag/ear-cleaning/`. Text plus tag together: `?s=` is added on the tag path.
- [ ] **Step 3: Run it.** Expect: FAIL.
- [ ] **Step 4: Implement.** `supportedFilters => id == 'asmr18' ? {SourceFilterKind.tag} : {}`. With a tag filter, the General-mode category scope does not apply, so set `categoryScoped = false`, the same way text search does.
- [ ] **Step 5: Run** `test\website_connector_test.dart test\website_metadata_test.dart`. Expect: PASS.
- [ ] **Step 6: Commit** `feat(asmr18): tag archive filter`

### Task 9: Tag chips open Search with that filter

**Files:**
- Modify: `lib/src/sources/source_providers.dart` (add `searchRequestProvider`)
- Modify: `lib/src/screens/main_screen.dart` (listen to `searchRequestProvider`; on a non-null request: `Navigator.popUntil(isFirst)`, switch to `ListeningDestination.search`, set `sourceFiltersProvider = [request]`, clear the search text, reset the request to null)
- Modify: `lib/src/sources/source_detail_screen.dart:395-403` (chip `onTap` sets the request: tags → `tag`, VA credits → `va`, circle credits → `circle`)
- Modify: `lib/src/screens/work_detail_screen.dart` (pass the same kind of `onTap` to its `MetadataSearchChip`s for tag/VA/circle; leave other chips as they are)
- Test: `test/listening_shell_test.dart`

**Interfaces:**
- Consumes: `sourceFiltersProvider` (Task 7).
- Produces: `final searchRequestProvider = StateProvider<SourceFilter?>((_) => null);`

- [ ] **Step 1: Write the failing widget test** `search request switches to search tab with filter`: pump `MainScreen` with fakes; set `searchRequestProvider` to `SourceFilter(tag,'x')`; `pumpAndSettle`; expect Search to be the selected destination, `sourceFiltersProvider == [that filter]`, and the request reset to null.
- [ ] **Step 2: Run it.** Expect: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `test\listening_shell_test.dart test\source_detail_test.dart`. Expect: PASS.
- [ ] **Step 5: Commit** `feat(detail): clickable tags open filtered search`

---

## Phase 4 — Home

### Task 10: TasteProfile

**Files:**
- Create: `lib/src/home/taste_profile.dart`
- Test: `test/taste_profile_test.dart`

**Interfaces:**
- Consumes: `HistoryRecord` (Task 3), `SourceFilter` (Task 6).
- Produces: `List<SourceFilter> tasteFilters(List<HistoryRecord> history, {int tags = 2, int vas = 1})`.
  - **Scoring:** add `max(r.totalListenedMs, 1)` to every tag name (`work.tags[].name`), every VA name (`work.vas[].name`), and the circle (`work.name`).
  - **Matching:** names are matched by `trim().toLowerCase()`; the returned value uses the casing that scored highest.
  - **Selection:** take the top `tags` tag filters, then the top `vas` VA filters. If fewer than that many VAs exist, use the top circle instead.
  - **Cold start:** return `[]` when the history has fewer than 3 distinct `work.id`s.
  - Ties are broken alphabetically, so results are deterministic.

- [ ] **Step 1: Write the failing tests:**
  - `cold start under 3 works`: two records → `[]`.
  - `weights by listen time`: three works. Tag A appears on one work with 10 000 ms, tag B on two works with 100 ms each. The first result is tag A.
  - `merges case across sources`: tags `'Whisper'` (Kikoeru) and `' whisper '` (source work) merge into one filter.
  - `falls back to circle when no VA`: no VAs on any work → the third filter is `SourceFilterKind.circle`.
- [ ] **Step 2: Run them.** Expect: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `test\taste_profile_test.dart`. Expect: PASS.
- [ ] **Step 5: Commit** `feat(home): taste profile from history`

### Task 11: Home row providers

**Files:**
- Create: `lib/src/home/home_rows.dart`
- Modify: `lib/src/sources/kikoeru_connector.dart` (pull the JSON → `SourceWork` mapping out into `SourceWork kikoeruSourceWork(Map item)` on the connector, and reuse it)
- Test: `test/home_rows_test.dart`

**Interfaces:**
- Consumes: `sourceConnectorsProvider`, `sourceSelectionProvider`, `audienceProvider`, `historyProvider`, `SourceCatalog`, `SourceQuery.filters`, `tasteFilters`.
- Produces: `final homeRowProvider = FutureProvider.family<List<SourceWork>, SourceFilter?>`. It builds one page with a fresh `SourceCatalog` over the enabled connectors (`null` filter = the "New" feed). Errors and skipped sources from individual connectors are dropped. It removes works whose `legacyWork?.id`, or whose `syntheticWorkId(identity.key)`, is in history, and applies `AudiencePolicy.allows(age, mode)`. Uses `ref.keepAlive()` as the session cache.
- Produces: `final recommendedRowProvider = FutureProvider<List<SourceWork>>`. Returns `[]` when not logged in or when `recommenderUuid` is null (use `User.recommenderUuid`, with the same fallback as `works_provider.dart:243`). Otherwise it calls `api.getRecommendedWorks(recommenderUuid:, pageSize: 20)`, maps with `kikoeruSourceWork`, and applies the audience filter. Errors → `[]`.
- Produces: `final homeTasteProvider = Provider<List<SourceFilter>>` that returns `tasteFilters(history.records)`.
- Produces: `void refreshHome(WidgetRef ref)` invalidates all three providers.

- [ ] **Step 1: Write the failing tests:**
  - `row hides played works and keeps other sources when one fails` (Review Focus 4): Kikoeru fake throws a sign-in error, ASMR18 fake returns 2 works, one of them already in history → the row has 1 work.
  - `row respects audience mode` (Review Focus 5): a fake returns one general work and one `r18` work. In General mode the row has 1 work; switch to the mature mode and invalidate → the row has 2.
  - `recommended empty when logged out`.
- [ ] **Step 2: Run them.** Expect: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `test\home_rows_test.dart test\source_catalog_test.dart`. Expect: PASS.
- [ ] **Step 5: Commit** `feat(home): row providers`

### Task 12: New Home screen

**Files:**
- Modify: `lib/src/screens/listening_home_screen.dart` (rewrite; no `SourceCatalogScreen`)
- Create: `lib/src/home/home_row.dart` (the horizontal row widget)
- Modify: `lib/l10n/*.arb`: `homeRecommended` "Recommended for you", `homeMoreTag` "More {name}", `homeMoreFrom` "More from {name}", `homeNew` "New", `homeSeeAll` "See all"
- Test: `test/listening_home_test.dart`

**Interfaces:**
- Consumes: everything from Task 11, `searchRequestProvider` (Task 9), `ListeningWorkCard` / `SourceWorkCard`, `openWork` (Task 4).
- Layout: a refresh `IconButton` (calls `refreshHome`), then Continue listening (as today), then Recommended, then one `HomeRow` per taste filter (tag → `homeMoreTag`, VA or circle → `homeMoreFrom`), then New.
- `HomeRow(title, AsyncValue<List<SourceWork>>, {SourceFilter? seeAll})`:
  - shows a loader while loading;
  - renders nothing when the list is empty or errored;
  - its "See all" sets `searchRequestProvider` and is hidden for New and Recommended.
- Tapping a card: a work with `legacyWork` opens `WorkDetailScreen`, otherwise `SourceDetailScreen`, the same as the catalog does today.

- [ ] **Step 1: Write the failing widget tests:**
  - `cold start shows only continue and new`: history has 1 record → `find.text('New')` found, and `find.textContaining('More ')` and `find.text('Recommended for you')` not found.
  - `history with tags shows taste row`: 3 records sharing tag `'x'` → `find.text('More x')` is found.
  - `see all opens search`: tap "See all" on the taste row → `searchRequestProvider` equals `SourceFilter(tag,'x')`.
- [ ] **Step 2: Run them.** Expect: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the full suite** `K:\flutter\bin\flutter.bat test`. Expect: all PASS.
- [ ] **Step 5: Commit** `feat(home): personal home feed`

### Task 13: Manual check on device

- [ ] Run the Windows debug build. Check by eye at a narrow window (~375px wide) and at 1280px:
  - Home rows, the Search filter bar collapsing, the skipped note;
  - an ASMR18 tag tap → Search;
  - translate on ASMR18;
  - an ASMR18 Continue entry reopens its detail page and resumes.
- [ ] Report anything broken. Fixes go in follow-up commits.
