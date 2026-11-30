import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../l10n/app_localizations.dart';
import '../models/sort_options.dart';
import '../utils/l10n_extensions.dart';
import 'source_models.dart';
import 'source_providers.dart';

class SourceFilterBar extends ConsumerStatefulWidget {
  const SourceFilterBar({super.key});
  @override
  ConsumerState<SourceFilterBar> createState() => _SourceFilterBarState();
}

class _SourceFilterBarState extends ConsumerState<SourceFilterBar> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  var _kind = SourceFilterKind.tag;
  var _open = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add(String raw) {
    // Same cleaning as kikoeruToken, so an empty value never reaches `$tag:$`.
    final value = raw.replaceAll('\$', '').trim();
    _text.clear();
    if (value.isEmpty) return;
    final filter = SourceFilter(_kind, value);
    final notifier = ref.read(sourceFiltersProvider.notifier);
    if (!notifier.state.contains(filter)) {
      notifier.state = [...notifier.state, filter];
    }
  }

  String _kindLabel(S s, SourceFilterKind kind) => switch (kind) {
        SourceFilterKind.tag => s.searchTypeTag,
        SourceFilterKind.va => s.searchTypeVa,
        SourceFilterKind.circle => s.searchTypeCircle,
      };

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final filters = ref.watch(sourceFiltersProvider);
    final ordering = ref.watch(sourceOrderingProvider);
    final enabled = ref.watch(sourceSelectionProvider).enabled;
    final canOrder = ref
        .watch(sourceConnectorsProvider)
        .any((c) => enabled.contains(c.id) && c.supportsOrdering);
    final suggestions =
        ref.watch(sourceSuggestionsProvider(_kind)).valueOrNull ?? const [];
    final tagNames = ref.watch(tagNamesProvider).valueOrNull;
    final locale = Localizations.localeOf(context);
    // Tags show in the app language; the filter keeps the original name.
    String display(SourceFilterKind kind, String value) =>
        kind == SourceFilterKind.tag
            ? localizedTagName(tagNames, value, locale)
            : value;
    void setOrdering({
      String? order,
      String? sort,
      bool? subtitles,
      bool clearOrder = false,
    }) =>
        ref.read(sourceOrderingProvider.notifier).state = (
          order: clearOrder ? null : order ?? ordering.order,
          sort: clearOrder ? null : sort ?? ordering.sort,
          subtitlesOnly: subtitles ?? ordering.subtitlesOnly,
        );

    final chips = [
      for (final f in filters)
        InputChip(
          label: Text('${_kindLabel(s, f.kind)}: ${display(f.kind, f.value)}'),
          onDeleted: () => ref.read(sourceFiltersProvider.notifier).state = [
            for (final x in filters)
              if (x != f) x,
          ],
        ),
    ];
    Widget wrap(List<Widget> children) => Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        );
    final controls = <Widget>[
      DropdownButton<SourceFilterKind>(
        value: _kind,
        items: [
          for (final k in SourceFilterKind.values)
            DropdownMenuItem(value: k, child: Text(_kindLabel(s, k))),
        ],
        onChanged: (k) => setState(() => _kind = k ?? _kind),
      ),
      SizedBox(
        width: 220,
        child: RawAutocomplete<String>(
          textEditingController: _text,
          focusNode: _focus,
          optionsBuilder: (v) {
            final q = v.text.trim().toLowerCase();
            return q.isEmpty
                ? const Iterable<String>.empty()
                : suggestions
                    .where(
                      (o) =>
                          o.toLowerCase().contains(q) ||
                          display(_kind, o).toLowerCase().contains(q),
                    )
                    .take(8);
          },
          onSelected: _add,
          fieldViewBuilder: (context, controller, focus, _) => TextField(
            controller: controller,
            focusNode: focus,
            decoration: InputDecoration(
              hintText: s.sourceFilterAdd,
              isDense: true,
            ),
            onSubmitted: _add,
          ),
          optionsViewBuilder: (context, onSelected, options) => Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 4,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: 240,
                  maxWidth: 220,
                ),
                child: ListView(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  children: [
                    for (final o in options)
                      ListTile(
                        dense: true,
                        title: Text(display(_kind, o)),
                        onTap: () => onSelected(o),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      if (canOrder) ...[
        DropdownButton<SortOrder?>(
          value: ordering.order == null
              ? null
              : SortOrder.values.firstWhere((o) => o.value == ordering.order),
          items: [
            DropdownMenuItem(value: null, child: Text(s.sort)),
            for (final o in SortOrder.values)
              if (o != SortOrder.nsfw && o != SortOrder.updatedAt)
                DropdownMenuItem(
                  value: o,
                  child: Text(o.localizedLabel(context)),
                ),
          ],
          onChanged: (o) => o == null
              ? setOrdering(clearOrder: true)
              : setOrdering(order: o.value, sort: ordering.sort ?? 'desc'),
        ),
        if (ordering.order != null)
          IconButton(
            tooltip: SortDirection.fromValue(
              ordering.sort ?? 'desc',
            ).localizedLabel(context),
            icon: Icon(
              ordering.sort == 'asc'
                  ? Icons.arrow_upward
                  : Icons.arrow_downward,
            ),
            onPressed: () =>
                setOrdering(sort: ordering.sort == 'asc' ? 'desc' : 'asc'),
          ),
        FilterChip(
          label: Text(s.hasSubtitle),
          selected: ordering.subtitlesOnly,
          onSelected: (v) => setOrdering(subtitles: v),
        ),
      ],
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 600) return wrap([...chips, ...controls]);
        // Narrow: active filters stay visible; only the add/order controls fold.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.filter_list),
              label: Text(s.sourceFiltersCount(filters.length)),
              onPressed: () => setState(() => _open = !_open),
            ),
            if (chips.isNotEmpty) wrap(chips),
            if (_open) ...[const SizedBox(height: 8), wrap(controls)],
          ],
        );
      },
    );
  }
}
