import 'source_models.dart';

abstract class SourceConnector {
  String get id;
  String get name;
  Set<SourceFilterKind> get supportedFilters;
  bool get supportsOrdering => false;

  /// Whether [browse] can apply every content filter in [query]; the catalog
  /// skips the source (with a note) otherwise.
  bool supportsQuery(SourceQuery query);
  Future<SourcePage> browse(SourceQuery query, {String? cursor});
  Future<SourceDetails> details(SourceWork work);
}

bool supportsFilterKinds(SourceConnector source, SourceQuery query) =>
    source.supportedFilters.containsAll(query.filters.map((f) => f.kind));

class SourceException implements Exception {
  const SourceException(this.message);
  final String message;
  @override
  String toString() => message;
}
