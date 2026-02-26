class FillFieldResult {
  FillFieldResult({required this.key, required this.ok, this.note});

  final String key;
  final bool ok;
  final String? note;
}

class FillRunResult {
  FillRunResult({required this.siteId, required this.results});

  final String siteId;
  final List<FillFieldResult> results;

  Iterable<FillFieldResult> get dataResults =>
      results.where((r) => !r.key.startsWith('_debug'));
  Iterable<FillFieldResult> get debugResults =>
      results.where((r) => r.key.startsWith('_debug'));

  int get successCount => dataResults.where((r) => r.ok).length;
  int get failCount => dataResults.where((r) => !r.ok).length;
}
