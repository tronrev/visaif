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
    const labelHints = Tm30FieldMapping.labelHints;

    final payload = jsonEncode({
      'values': values,
      'selectors': selectors,
      'labels': labelHints,
    });

    final js = '''
      (() => {
        const input = $payload;
        const out = [];

        const norm = (s) => (s || '').toString().replace(/\\s+/g, ' ').trim().toLowerCase();

        const isField = (el) => {
          if (!el) return false;
          const tag = (el.tagName || '').toLowerCase();
          if (tag === 'input' || tag === 'textarea' || tag === 'select') return true;
          const role = (el.getAttribute('role') || '').toLowerCase();
          return role === 'combobox' || role === 'textbox';
        };

        const dispatchAll = (el) => {
          el.dispatchEvent(new Event('input', { bubbles: true }));
          el.dispatchEvent(new Event('change', { bubbles: true }));
          el.dispatchEvent(new Event('blur', { bubbles: true }));
        };

        const setValue = (el, value) => {
          const tag = (el.tagName || '').toLowerCase();
          const v = value ?? '';
          el.focus();

          if (tag === 'select') {
            const wanted = norm(v);
            const opts = Array.from(el.options || []);
            let matched = opts.find(o => norm(o.textContent).includes(wanted) || norm(o.value) === wanted);
            if (!matched && opts.length > 0) matched = opts[0];
            if (matched) el.value = matched.value;
            dispatchAll(el);
            return true;
          }

          if ('value' in el) {
            el.value = v;
            dispatchAll(el);
            return true;
          }

          // role=combobox or other custom fields
          el.click();
          if ('value' in el) el.value = v;
          dispatchAll(el);
          return true;
        };

        const queryBySelectors = (key) => {
          const candidates = input.selectors[key] || [];
          for (const sel of candidates) {
            try {
              const el = document.querySelector(sel);
              if (isField(el)) return { el, via: `selector:\${sel}` };
            } catch (_) {}
          }
          return null;
        };

        const labelElements = Array.from(document.querySelectorAll('label, .v-label, .mat-form-field-label, div, span'));

        const nearestFieldFromLabel = (labelEl) => {
          if (!labelEl) return null;

          const forId = labelEl.getAttribute && labelEl.getAttribute('for');
          if (forId) {
            const linked = document.getElementById(forId);
            if (isField(linked)) return linked;
          }

          const local = labelEl.closest('div, td, section, form') || labelEl.parentElement;
          if (local) {
            const inBlock = local.querySelector('input, textarea, select, [role="combobox"], [role="textbox"]');
            if (isField(inBlock)) return inBlock;
          }

          let sib = labelEl.nextElementSibling;
          while (sib) {
            if (isField(sib)) return sib;
            const nested = sib.querySelector && sib.querySelector('input, textarea, select, [role="combobox"], [role="textbox"]');
            if (isField(nested)) return nested;
            sib = sib.nextElementSibling;
          }

          return null;
        };

        const queryByLabel = (key) => {
          const hints = (input.labels[key] || []).map(norm);
          if (!hints.length) return null;

          for (const labelEl of labelElements) {
            const txt = norm(labelEl.textContent || labelEl.innerText);
            if (!txt) continue;
            if (hints.some(h => txt.includes(h))) {
              const field = nearestFieldFromLabel(labelEl);
              if (isField(field)) return { el: field, via: `label:\${txt.slice(0, 60)}` };
            }
          }

          return null;
        };

        // TM30 Birth Date has 3 fields side-by-side with one label.
        const assignBirthDateGroup = () => {
          const all = Array.from(document.querySelectorAll('input[type="text"], input:not([type]), input[type="number"]'));
          const small = all.filter(el => {
            const max = parseInt(el.getAttribute('maxlength') || '0', 10);
            return max === 2 || max === 4 || (el.placeholder && /dd|mm|yyyy/i.test(el.placeholder));
          });
          if (small.length < 3) return false;

          // choose first 3 nearest to birth-date label if possible
          const birthLabel = labelElements.find(el => {
            const t = norm(el.textContent || el.innerText);
            return t.includes('birth date') || t.includes('วัน เดือน ปีเกิด');
          });
          let targets = small.slice(0, 3);
          if (birthLabel) {
            const container = birthLabel.closest('div, section, form') || document.body;
            const scoped = Array.from(container.querySelectorAll('input[type="text"], input:not([type]), input[type="number"]'));
            const scopedSmall = scoped.filter(el => {
              const max = parseInt(el.getAttribute('maxlength') || '0', 10);
              return max === 2 || max === 4 || (el.placeholder && /dd|mm|yyyy/i.test(el.placeholder));
            });
            if (scopedSmall.length >= 3) targets = scopedSmall.slice(0, 3);
          }

          const day = input.values['dobDay'] || '';
          const month = input.values['dobMonth'] || '';
          const year = input.values['dobYear'] || '';
          setValue(targets[0], day);
          setValue(targets[1], month);
          setValue(targets[2], year);
          out.push({ key: 'dobDay', ok: true, note: 'birth_group' });
          out.push({ key: 'dobMonth', ok: true, note: 'birth_group' });
          out.push({ key: 'dobYear', ok: true, note: 'birth_group' });
          return true;
        };

        const keys = Object.keys(input.values);

        // fill non-dob first
        for (const key of keys) {
          if (key === 'dobDay' || key === 'dobMonth' || key === 'dobYear') continue;
          const value = input.values[key] ?? '';

          let picked = queryBySelectors(key);
          if (!picked) picked = queryByLabel(key);

          if (!picked) {
            out.push({ key, ok: false, note: 'not_found' });
            continue;
          }

          const done = setValue(picked.el, value);
          out.push({ key, ok: !!done, note: picked.via });
        }

        // fill DOB in grouped manner, fallback individually
        if (!assignBirthDateGroup()) {
          for (const key of ['dobDay', 'dobMonth', 'dobYear']) {
            const value = input.values[key] ?? '';
            let picked = queryBySelectors(key);
            if (!picked) picked = queryByLabel(key);
            if (!picked) {
              out.push({ key, ok: false, note: 'not_found' });
              continue;
            }
            const done = setValue(picked.el, value);
            out.push({ key, ok: !!done, note: picked.via });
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
