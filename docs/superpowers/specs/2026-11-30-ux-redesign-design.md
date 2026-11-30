# KikoFlu UX redesign

Date: 2026-11-30. Source: UX audit of the listening interface (Home, Search, Library, source detail).

## Why

The app feels like the same catalog repeated. Home and Search render the same
`SourceCatalogScreen` and share one search provider. Filters live on a separate
Kikoeru-only "Advanced search" screen. Non-Kikoeru sources (ASMR18) get a weaker
detail page: tags do nothing, no translate, and plays never reach history.
Unfinished sources and a language filter are visible but do not work.

Goal: each tab has one job, every source feels the same, Home is personal.

## Goals

1. **Home** = personal feed learned from listening history.
2. **Search** = one page with search and inline filters for every enabled source.
3. **Library** = the only place for offline library and source library.
4. **Detail** = same capabilities for every source: clickable tags, translate, history.
5. A visible refresh button on Home and Search (desktop has no pull-to-refresh).
6. Hide what is not built: JapaneseASMR, the ASMRchive chip, the language dropdown.

## Non-goals

- Merging `WorkDetailScreen` and `SourceDetailScreen` into one widget.
- New sources, or finishing JapaneseASMR / ASMRchive / language support.
- Server-side or cloud recommendation; sync of preferences between devices.
- Explicit "pick your favourite tags" onboarding (user chose learn-from-history).

## Anti-goals (failure even if it works)

- Home and Search still showing the same grid.
- Recommendations that leak restricted content into the wrong audience mode.
  Every new list goes through `AudiencePolicy` / `ContentAccessGate` like today.
- Home that makes many network calls on every open, or blocks on slow sources.
- Public-facing text, screenshots or docs that describe explicit content (keep the "Mature" label).

## Constraints

- Flutter + Riverpod, existing structure (`lib/src/sources`, `lib/src/screens`, providers).
- History today stores `Work` (Kikoeru model) only. `HistoryRecord.work` has `tags`, `vas`, `circleId`.
- `SourceDetailScreen._play` calls `playTracks` with no `work`, so ASMR18 plays are not recorded.
- Kikoeru API already has `getWorksByTag`, `getRecommendedWorks(recommenderUuid)`, `getPopularWorks`.
- ASMR18 connector only supports text search via WordPress `?s=`.
- Tests run from a space-free path (`subst K:`) — see project memory.

## Approaches considered (Home)

- **A. Taste rows from history (picked).** Score tags, VAs, circles across history
  weighted by `totalListenedMs`. Each top item becomes a row filled by an existing
  per-source search. Explainable, works for all sources, local only.
- **B. Kikoeru server recommender (picked, as one extra row).** `getRecommendedWorks`;
  Kikoeru only, needs login, opaque. Cheap, so added as a "Recommended" row when logged in.
- C. Rank a big candidate pool by tag overlap. One feed, but heavy fetching. Rejected.

User decision: A plus B.

## Design

### 1. Cleanup (ship first)

- `sourceNames` / `sourceConnectorsProvider` / default `SourceSelection.enabled`:
  drop `japaneseasmr`. Keep `WebsiteConnector.japaneseAsmr` code; just do not register it.
  Saved prefs already filter unknown ids (`where(sourceNames.containsKey)`).
- Remove the ASMRchive `ActionChip` and the language `DropdownButton` from the catalog.
  Keep `SourceQuery.language` plumbing; just stop exposing it. Hide the language
  part of the card subtitle when null instead of printing "Unknown".
- Remove duplicate library links: Home "Source library" chip and the catalog
  "Source library" button. Library tab already has a Source library tab
  (`my_screen.dart`). Home "Offline library" chip stays only if Library tab isn't one tap away — builder's call; default remove.
- Add a refresh `IconButton` (tooltip "Refresh") in the Home and Search headers,
  calling the same refresh as pull-to-refresh.

### 2. Detail parity (SourceDetailScreen)

- **Tags clickable:** chip tap switches the main shell to Search with that tag
  applied as a filter (see Search). Today `onTap: () {}`. Needs a way for a pushed
  route to tell the shell "go to Search with this query": a Riverpod provider
  (e.g. `pendingSearchProvider`) the shell listens to, then pop to root.
  Same behaviour for Kikoeru `WorkDetailScreen` chips once Search owns filters.
- **Translate:** set `showTranslateButton: true` and reuse the
  `WorkDetailScreen._translateTitle` logic (`TranslationService`), extracted into a
  small shared helper or mixin rather than copied.
- **History:** record source plays. Convert `SourceWork` to a `Work` (title,
  cover, tags, creator as circle) with a synthetic **negative** int id (stable
  hash of `identity.key`) so `history.db`'s `work_id INTEGER PRIMARY KEY` and
  Kikoeru ids never collide; pass it as `playTracks(work: ...)`.
  *(Call: also store the `SourceWork` JSON in a new nullable history column.)*
- **Tapping a source history entry** (Continue row, history screen, player info
  panel) opens `SourceDetailScreen` rebuilt from that stored JSON, never
  `WorkDetailScreen` (a fake id would hit the Kikoeru API). Any history consumer
  that calls the Kikoeru API must branch on `id < 0`. *(Call.)*
- **Resume position:** for source works the source library position is the
  truth; history only mirrors it for display. *(Call.)*

### 3. Search page

- Search tab = shell search bar + inline filter bar + results grid. No separate
  "Advanced search" route; remove the button.
- Filter bar (chips row, collapsible on narrow widths):
  - **Sources** chips (existing).
  - **Tags / VA / Circle** chips: added via typing in the bar with suggestions,
    reusing the suggestion logic from `SearchScreen` (`_buildFilterableChipsArea`).
  - **Sort** (Kikoeru only), **Has subtitles** (Kikoeru only).
- Each filter declares which sources support it. **Ordering filters** (Sort,
  Has subtitles) apply where supported and never exclude a source. *(Call.)*
  When a **content filter** (tag / VA / circle) is active and a
  source cannot apply it, that source is skipped for this query and a one-line
  note says so ("ASMR18 skipped: tag filter not supported"). No silent wrong results.
- ASMR18: text search works today. Tag filtering for ASMR18 is **builder to verify**:
  if the site exposes WordPress tag archives (`/tag/<slug>/`), add
  `SourceQuery.tag` support in `WebsiteConnector.browse`; else ASMR18 is skipped
  for tag filters per the rule above.
- `SourceQuery` grows the filter fields; `KikoeruConnector.browse` maps them to
  existing Kikoeru search params (same ones `SearchScreen` builds).
- After this lands, `SearchScreen` / `SearchResultScreen` are unused from the
  shell; leave deletion to a follow-up after checking other callers.

### 4. Home page

Home no longer embeds `SourceCatalogScreen`. Layout, top to bottom:

```
[Refresh]
Continue listening        (existing history row)
Recommended for you       (B: Kikoeru recommender, only if logged in)
More <top tag 1>          (A)
More from <top VA>        (A)
More <top tag 2>          (A)
New                       (catalog default feed, first page, all enabled sources)
```

- **Taste profile (A):** pure function `TasteProfile.from(List<HistoryRecord>)`.
  Score each tag / VA / circle by sum of `totalListenedMs` (min 1 per play).
  Merge across sources by normalised name (trimmed, case-folded); the row's
  filter string is that name, so one "More <tag>" row can mix sources. *(Call.)*
  Take top 3 rows total (2 tags + 1 VA by default; builder may tune).
  Unit-tested.
- **Row fill:** each row = one page from the Search pipeline with that single
  filter, all enabled sources that support it, minus works already in history,
  passed through `AudiencePolicy`. Horizontal list of `ListeningWorkCard` /
  `SourceWorkCard`, "See all" opens Search with that filter.
- **Cold start:** fewer than 3 distinct works in history → only Continue and New.
- **Cost:** rows load lazily and in parallel; cache per session, refresh button
  clears. A failing row hides itself; never blocks the page.
- **Recommender (B):** `recommenderUuid` comes from `User.recommenderUuid`, with
  the fallback in `works_provider.dart:243`. Hide the row on error or when logged out.

## Order

1 Cleanup → 2 Detail parity → 3 Search → 4 Home. Home depends on 2 (history from
all sources) and 3 (filtered search pipeline). Each step ships on its own.

## Left to the builder

- Exact widget/file split, provider names, l10n keys (all 5 ARB files).
- Row count/tuning, card sizes, narrow-width collapse of the filter bar.
- Whether Home "Offline library" chip survives.
- ASMR18 tag archive support (verify against the live site).
- Tests: taste-profile scoring, filter/source support matrix, synthetic id mapping.
