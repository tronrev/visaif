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

  int get successCount => results.where((r) => r.ok).length;
  int get failCount => results.where((r) => !r.ok).length;
}
