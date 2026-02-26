import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:visaif/src/features/browser/autofill/autofill_models.dart';
import 'package:visaif/src/features/browser/autofill/mappings/tm30_mapping.dart';
import 'package:visaif/src/features/browser/autofill/page_detector.dart';
import 'package:visaif/src/features/profiles/profile.dart';

class AutofillEngine {
  Future<FillRunResult> fill({
    required InAppWebViewController controller,
    required Uri uri,
    required PassportProfile profile,
  }) async {
    final site = PageDetector.detect(uri);
    switch (site) {
      case SupportedSite.tm30:
        return _fillTm30(controller, profile);
      case SupportedSite.tdac:
      case SupportedSite.genericVisa:
      case SupportedSite.unknown:
        return FillRunResult(siteId: site.name, results: []);
    }
  }

  Future<FillRunResult> _fillTm30(
    InAppWebViewController controller,
    PassportProfile profile,
  ) async {
    final values = Tm30FieldMapping.values(profile);
    const selectors = Tm30FieldMapping.selectors;

    final payload = jsonEncode({'values': values, 'selectors': selectors});

    final js = '''
      (() => {
        const input = $payload;
        const out = [];
        const setValue = (el, value) => {
          el.focus();
          el.value = value;
          el.dispatchEvent(new Event('input', { bubbles: true }));
          el.dispatchEvent(new Event('change', { bubbles: true }));
        };

        for (const [key, val] of Object.entries(input.values)) {
          const candidateSelectors = input.selectors[key] || [];
          let target = null;
          for (const sel of candidateSelectors) {
            const found = document.querySelector(sel);
            if (found) { target = found; break; }
          }
          if (target) {
            setValue(target, val ?? '');
            out.push({ key, ok: true });
          } else {
            out.push({ key, ok: false, note: 'selector_not_found' });
          }
        }
        return out;
      })();
    ''';

    final raw = await controller.evaluateJavascript(source: js);
    final List<dynamic> rows = raw is List ? raw : [];

    final results = rows
        .map((e) => FillFieldResult(
              key: e['key'] as String,
              ok: e['ok'] as bool,
              note: e['note'] as String?,
            ))
        .toList();

    return FillRunResult(siteId: 'tm30', results: results);
  }
}
