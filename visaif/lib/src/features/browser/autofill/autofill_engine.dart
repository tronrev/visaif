import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:visaif/src/features/browser/autofill/autofill_models.dart';
import 'package:visaif/src/features/browser/autofill/mappings/tdac_mapping.dart';
import 'package:visaif/src/features/browser/autofill/mappings/tm30_mapping.dart';
import 'package:visaif/src/features/browser/autofill/page_detector.dart';
import 'package:visaif/src/features/profiles/profile.dart';

class AutofillEngine {
  Future<FillRunResult> fill({
    required InAppWebViewController controller,
    required Uri uri,
    required PassportProfile profile,
    bool debug = false,
  }) async {
    final site = PageDetector.detect(uri);
    switch (site) {
      case SupportedSite.tm30:
        return _fillTm30(controller, profile, debug: debug);
      case SupportedSite.tdac:
        return _fillTdac(controller, profile, debug: debug);
      case SupportedSite.genericVisa:
      case SupportedSite.unknown:
        return FillRunResult(siteId: site.name, results: []);
    }
  }

  Future<FillRunResult> _fillTdac(
    InAppWebViewController controller,
    PassportProfile profile, {
    bool debug = false,
  }) async {
    final values = TdacFieldMapping.values(profile);
    const selectors = TdacFieldMapping.selectors;
    const labels = TdacFieldMapping.labels;

    final payload = jsonEncode({
      'values': values,
      'selectors': selectors,
      'labels': labels,
      'debug': debug,
    });

    final js = '''
      (async () => {
        const input = $payload;
        const out = [];
        let i = 0;
        const dbg = (msg) => {
          if (!input.debug) return;
          i += 1;
          out.push({ key: `_debug:\${i}`, ok: true, note: msg });
        };

        const norm = (s) => (s || '').toString().replace(/\\s+/g, ' ').trim().toLowerCase();
        const sleep = (ms) => new Promise(r => setTimeout(r, ms));
        const pause = async (a=140,b=360) => await sleep(Math.floor(a + Math.random() * (b-a+1)));
        const used = new Set();
        const bound = {};
        const keyOf = (el) => {
          if (!el) return '';
          const id = el.id || '';
          const name = el.name || '';
          const ph = el.placeholder || '';
          return [el.tagName, id, name, ph].join('|');
        };

        const isVisible = (el) => {
          if (!el) return false;
          const r = el.getBoundingClientRect();
          if (r.width <= 0 || r.height <= 0) return false;
          const st = window.getComputedStyle(el);
          return !!st && st.display !== 'none' && st.visibility !== 'hidden';
        };

        const isUsableField = (el) => {
          if (!isVisible(el)) return false;
          const tag = (el.tagName || '').toLowerCase();
          if (tag === 'input') {
            const t = norm(el.getAttribute('type') || 'text');
            if (['radio', 'checkbox', 'hidden', 'button', 'submit'].includes(t)) return false;
          }
          return true;
        };

        const inputSel = 'input,textarea,select,[role="combobox"],[role="textbox"]';

        const findFieldNearLabelText = (labelText) => {
          const tWanted = norm(labelText || '');
          if (!tWanted) return null;
          const labels = Array.from(document.querySelectorAll('label,span,div')).filter(isVisible);
          const allInputs = Array.from(document.querySelectorAll(inputSel)).filter(isUsableField);
          let best = null;
          for (const l of labels) {
            const t = norm(l.textContent || l.innerText);
            if (!t || !t.includes(tWanted) || t.length > 120) continue;
            const lr = l.getBoundingClientRect();
            for (const el of allInputs) {
              const r = el.getBoundingClientRect();
              const dx = (r.left + r.width / 2) - (lr.left + lr.width / 2);
              const dy = Math.abs((r.top + r.height / 2) - (lr.top + lr.height / 2));
              // prefer same-row field on the right side of label
              const penalty = (dx < -20 ? 300 : 0);
              const score = Math.abs(dx) + dy * 2 + penalty;
              if (!best || score < best.score) best = { el, score };
            }
          }
          return best?.el || null;
        };

        const findByLabel = (key) => {
          const hints = (input.labels[key] || []).map(norm);
          if (!hints.length) return null;

          const labels = Array.from(document.querySelectorAll('label,span,div')).filter(isVisible);
          const allInputs = Array.from(document.querySelectorAll(inputSel))
            .filter(isUsableField)
            .filter(el => !used.has(keyOf(el)));
          if (!allInputs.length) return null;

          const candidates = [];
          for (const l of labels) {
            const t = norm(l.textContent || l.innerText);
            if (!t || t.length > 120) continue;
            if (!hints.some(h => t.includes(h))) continue;

            const lr = l.getBoundingClientRect();
            const near = allInputs
              .map(el => {
                const r = el.getBoundingClientRect();
                const dx = Math.abs((r.left + r.width / 2) - (lr.left + lr.width / 2));
                const dy = Math.abs((r.top + r.height / 2) - (lr.top + lr.height / 2));
                return { el, score: dx + dy * 1.8, dy };
              })
              .filter(x => x.dy < 260)
              .sort((a, b) => a.score - b.score);

            if (near.length) {
              candidates.push(near[0]);
            }
          }

          if (!candidates.length) return null;
          candidates.sort((a, b) => a.score - b.score);
          return candidates[0].el;
        };

        const findByAttrTokens = (tokens, allowUsed = false) => {
          const all = Array.from(document.querySelectorAll(inputSel))
            .filter(isUsableField)
            .filter(el => allowUsed || !used.has(keyOf(el)));
          const toks = (tokens || []).map(norm);
          return all.find(el => {
            const bag = norm([
              el.getAttribute('name') || '',
              el.getAttribute('id') || '',
              el.getAttribute('placeholder') || '',
              el.getAttribute('aria-label') || '',
            ].join(' '));
            return toks.some(t => bag.includes(t));
          }) || null;
        };

        const findField = (key, allowUsed = false) => {
          const cands = input.selectors[key] || [];
          for (const s of cands) {
            try {
              const all = Array.from(document.querySelectorAll(s)).filter(isUsableField);
              const pick = all.find(el => allowUsed || !used.has(keyOf(el)));
              if (pick) return pick;
            } catch(_) {}
          }

          const tokenMap = {
            familyName: ['family', 'surname', 'last'],
            firstName: ['first', 'given'],
            middleName: ['middle'],
            passportNo: ['passport'],
            nationality: ['national'],
            residenceCountry: ['residence', 'country'],
            phoneNo: ['phone', 'mobile', 'tel'],
          };
          const byAttr = findByAttrTokens(tokenMap[key] || [], allowUsed);
          if (byAttr) return byAttr;

          return findByLabel(key);
        };

        const resolveFieldForKey = (key) => {
          // Hard preference to avoid wrong slot writes.
          if (key === 'familyName') {
            const byPlaceholder = Array.from(document.querySelectorAll('input'))
              .filter(isUsableField)
              .filter(el => !used.has(keyOf(el)))
              .find(el => norm(el.getAttribute('placeholder') || '').includes('if none'));
            if (byPlaceholder) return byPlaceholder;

            const byLabel = findFieldNearLabelText('Family Name');
            if (byLabel && !used.has(keyOf(byLabel))) return byLabel;
          }

          if (key === 'middleName') {
            const byLabel = findFieldNearLabelText('Middle Name');
            if (byLabel && !used.has(keyOf(byLabel))) return byLabel;
          }

          if (key === 'firstName') {
            const byLabel = findFieldNearLabelText('First Name');
            if (byLabel && !used.has(keyOf(byLabel))) return byLabel;
          }

          if (key === 'passportNo') {
            const middleField = findFieldNearLabelText('Middle Name');
            const middleKey = middleField ? keyOf(middleField) : '';

            const byLabel = findFieldNearLabelText('Passport No');
            if (byLabel && !used.has(keyOf(byLabel)) && keyOf(byLabel) !== middleKey) return byLabel;

            const byPassportAttr = findByAttrTokens(['passport', 'passport no', 'passportno'], false);
            if (byPassportAttr && keyOf(byPassportAttr) !== middleKey) return byPassportAttr;
          }

          if (key === 'nationality') {
            const family = findFieldNearLabelText('Family Name');
            const first = findFieldNearLabelText('First Name');
            const middle = findFieldNearLabelText('Middle Name');
            const passport = findFieldNearLabelText('Passport No');
            const blocked = new Set([
              family ? keyOf(family) : '',
              first ? keyOf(first) : '',
              middle ? keyOf(middle) : '',
              passport ? keyOf(passport) : '',
            ]);

            const byLabel = findFieldNearLabelText('Nationality/Citizenship') || findFieldNearLabelText('Nationality');
            if (byLabel && !used.has(keyOf(byLabel)) && !blocked.has(keyOf(byLabel))) return byLabel;

            const byAttr = findByAttrTokens(['nationality', 'citizenship', 'country'], false);
            if (byAttr && !blocked.has(keyOf(byAttr))) return byAttr;
          }

          if (key === 'residenceCountry') {
            const byLabel = findFieldNearLabelText('Country/Territory of Residence');
            if (byLabel && !used.has(keyOf(byLabel))) return byLabel;
          }

          return findField(key);
        };

        const typeSlow = async (el, val) => {
          const v = (val || '').toString();
          el.focus();
          el.value = '';
          el.dispatchEvent(new Event('input', { bubbles: true }));
          await pause(60, 120);
          for (const ch of v) {
            el.value = (el.value || '') + ch;
            el.dispatchEvent(new Event('input', { bubbles: true }));
            await pause(20, 70);
          }
          el.dispatchEvent(new Event('change', { bubbles: true }));
          return norm(el.value) === norm(v);
        };

        const click = (el) => {
          if (!el) return;
          try { el.scrollIntoView({ block: 'center' }); } catch(_) {}
          ['pointerdown','mousedown','mouseup','click'].forEach(t => {
            try { el.dispatchEvent(new MouseEvent(t, { bubbles: true, cancelable: true, view: window })); } catch(_) {}
          });
          try { el.click(); } catch(_) {}
        };

        dbg('tdac:start');
        const orderedKeys = [
          'familyName', 'firstName', 'middleName', 'passportNo',
          'birthYear', 'birthMonth', 'birthDay', 'gender',
          'residenceCountry', 'phoneNo', 'nationality'
        ];

        const selectFromOptions = async (wantedTexts) => {
          const wanted = (wantedTexts || []).map(norm).filter(Boolean);
          const opts = Array.from(document.querySelectorAll('[role="option"], li, .v-list-item, .mat-option'))
            .filter(isVisible)
            .filter(el => norm(el.textContent || el.innerText).length > 0);
          if (!opts.length) return false;
          let pick = null;
          for (const w of wanted) {
            pick = opts.find(o => norm(o.textContent || o.innerText).includes(w));
            if (pick) break;
          }
          if (!pick) pick = opts[0];
          click(pick);
          await pause(140, 280);
          return true;
        };

        const setNativeValue = (el, v) => {
          const setter = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value')?.set;
          if (setter) setter.call(el, v);
          else el.value = v;
        };

        const typeByKeys = async (el, text, emitChange = true) => {
          const t = (text || '').toString();
          el.focus();
          setNativeValue(el, '');
          el.dispatchEvent(new Event('input', { bubbles: true }));
          await pause(40, 110);
          for (const ch of t) {
            el.dispatchEvent(new KeyboardEvent('keydown', { key: ch, bubbles: true }));
            el.dispatchEvent(new KeyboardEvent('keypress', { key: ch, bubbles: true }));
            setNativeValue(el, (el.value || '') + ch);
            el.dispatchEvent(new Event('input', { bubbles: true }));
            el.dispatchEvent(new KeyboardEvent('keyup', { key: ch, bubbles: true }));
            await pause(20, 60);
          }
          if (emitChange) {
            el.dispatchEvent(new Event('change', { bubbles: true }));
          }
        };

        const fillComboLike = async (field, value, mode = 'generic') => {
          const v = norm(value);
          click(field);
          await pause(120, 260);

          let query = (value || '').toString();
          if ((mode === 'nationality' || mode === 'residenceCountry') && (v.includes('chinese') || v === 'chn')) {
            query = 'CHN';
          }

          if ('value' in field) {
            // nationality on TDAC often clears on change; keep it as input-only typing.
            await typeByKeys(field, query, mode !== 'nationality');
          }

          const pickChnOption = async (prefix) => {
            const options = Array.from(document.querySelectorAll('[role="option"], li, .mat-option, .v-list-item'))
              .filter(isVisible)
              .filter(el => norm(el.textContent || el.innerText).length > 0);
            const chnOpt = options.find(el => {
              const t = norm(el.textContent || el.innerText);
              return t.startsWith('chn') || t.includes('chn : chinese') || t.includes('chn: chinese');
            });
            if (!chnOpt) return false;
            click(chnOpt);
            await pause(120, 260);
            const afterPick = norm(('value' in field ? field.value : '') || '');
            dbg(`tdac:\${prefix}:picked=chn:after=\${afterPick}`);
            return true;
          };

          // Nationality: type CHN, wait animation, then auto-click CHN option.
          if (mode === 'nationality' || mode === 'residenceCountry') {
            const attempts = [0, 260, 520, 900, 1200];
            let last = norm(('value' in field ? field.value : '') || '');
            for (const ms of attempts) {
              if (ms > 0) await sleep(ms);
              let now = norm(('value' in field ? field.value : '') || '');
              if (!now || now.length < 3) {
                await typeByKeys(field, query, false);
                now = norm(('value' in field ? field.value : '') || '');
                dbg(`tdac:\${mode}:retype@\${ms}:\${now}`);
              }
              last = now;
            }

            await sleep(950 + Math.floor(Math.random() * 250));
            const picked = await pickChnOption(mode === 'nationality' ? 'nationality' : 'residenceCountry');
            if (picked) return true;

            dbg(`tdac:\${mode}:typed=\${norm(query)}:final=\${last}:pick=false`);
            return last.includes('chn');
          }

          await pause(120, 260);
          const wants = [norm(query), v];
          if (v.includes('chinese') || v === 'chn') {
            wants.push('chn', 'china', "people's republic of china", 'chinese');
          }
          return await selectFromOptions(wants);
        };

        for (const key of orderedKeys) {
          const val = input.values[key] ?? '';
          if (!val) continue;

          if (key === 'gender') {
            const g = norm(val);
            const female = g.includes('female') || g === 'f';

            const genderLabel = findFieldNearLabelText('Gender');
            const genderBlock = (genderLabel?.closest('div,td,section,form') || document.body);

            // Material radios may be visually hidden inputs; do not require visibility here.
            let radios = Array.from(genderBlock.querySelectorAll('input[type="radio"]'));
            if (!radios.length) radios = Array.from(document.querySelectorAll('input[type="radio"]'));

            dbg(`tdac:gender:radios=\${radios.length}`);

            let targetRadio = null;
            for (const r of radios) {
              const host = r.closest('mat-radio-button, .mat-radio-button, .mat-mdc-radio-button, label, div') || r.parentElement;
              const txt = norm(host?.textContent || host?.innerText || '');
              if (!txt) continue;
              if (female && txt.includes('female')) { targetRadio = r; break; }
              if (!female && txt.includes('male')) { targetRadio = r; break; }
            }

            // fallback by index order in group: usually Female then Male
            if (!targetRadio && radios.length >= 2) {
              targetRadio = female ? radios[0] : radios[1];
              dbg('tdac:gender:fallback_index');
            }

            let clicked = false;
            if (targetRadio) {
              const clickable = targetRadio.closest('mat-radio-button, .mat-radio-button, .mat-mdc-radio-button, label, div') || targetRadio;
              click(clickable);
              await pause(100, 220);

              // force value at input level for Angular forms
              targetRadio.checked = true;
              targetRadio.dispatchEvent(new Event('click', { bubbles: true }));
              targetRadio.dispatchEvent(new Event('input', { bubbles: true }));
              targetRadio.dispatchEvent(new Event('change', { bubbles: true }));
              await pause(80, 180);

              clicked = radios.some(r => r.checked === true) && targetRadio.checked === true;
              dbg(`tdac:gender:target=\${keyOf(targetRadio)}:checked=\${targetRadio.checked}`);
            }

            out.push({ key: 'gender', ok: clicked, note: clicked ? 'radio_checked' : 'radio_not_found' });
            dbg(`tdac:gender:filled:\${clicked}:radio`);
            await pause(120, 260);
            continue;
          }

          let f = resolveFieldForKey(key);
          if (!f) {
            out.push({ key, ok: false, note: 'not_found' });
            dbg(`tdac:\${key}:not_found`);
            continue;
          }

          let k = keyOf(f);
          if (key === 'residenceCountry' && bound['nationality'] && k === bound['nationality']) {
            dbg('tdac:residenceCountry:collision_with_nationality');
            // try to find another visible candidate, excluding the nationality field
            const alternatives = Array.from(document.querySelectorAll(inputSel))
              .filter(isUsableField)
              .filter(el => !used.has(keyOf(el)))
              .filter(el => keyOf(el) !== bound['nationality']);
            const alt = alternatives.find(el => {
              const bag = norm([
                el.getAttribute('name') || '',
                el.getAttribute('id') || '',
                el.getAttribute('placeholder') || '',
                el.getAttribute('aria-label') || '',
              ].join(' '));
              return bag.includes('residence') || bag.includes('country');
            });
            if (alt) {
              f = alt;
              k = keyOf(f);
            }
          }
          const tag = (f.tagName || '').toLowerCase();
          const beforeVal = norm(('value' in f ? f.value : '') || '');
          dbg(`tdac:\${key}:target=\${k}:before=\${beforeVal}`);
          let ok = false;
          if (key === 'nationality' || key === 'residenceCountry') {
            ok = await fillComboLike(
              f,
              val,
              key === 'nationality' ? 'nationality' : 'residenceCountry',
            );
          } else if (tag === 'select') {
            const opts = Array.from(f.options || []);
            const wanted = norm(val);
            const m = opts.find(o => norm(o.textContent).includes(wanted) || norm(o.value) === wanted);
            if (m) f.value = m.value;
            f.dispatchEvent(new Event('change', { bubbles: true }));
            ok = true;
          } else {
            ok = await typeSlow(f, val);
          }
          out.push({ key, ok, note: 'filled' });
          const afterVal = norm(('value' in f ? f.value : '') || '');
          dbg(`tdac:\${key}:filled:\${ok}:\${tag}:after=\${afterVal}`);
          used.add(k);
          bound[key] = k;
          await pause(150, 340);
        }

        // Keep nationality as last write with no further UI actions afterward.

        return out;
      })();
    ''';

    dynamic raw;
    try {
      final asyncRes = await controller.callAsyncJavaScript(functionBody: 'return $js;');
      raw = asyncRes?.value;
    } catch (_) {
      raw = await controller.evaluateJavascript(source: js);
    }

    List<dynamic> rows;
    if (raw is List) {
      rows = raw;
    } else if (raw is String && raw.trim().startsWith('[')) {
      rows = (jsonDecode(raw) as List<dynamic>);
    } else {
      rows = [];
    }

    final byKey = <String, FillFieldResult>{};
    for (final e in rows) {
      if (e is! Map) continue;
      final key = (e['key'] ?? '').toString();
      if (key.isEmpty) continue;
      byKey[key] = FillFieldResult(
        key: key,
        ok: e['ok'] == true,
        note: e['note']?.toString(),
      );
    }

    if (debug && byKey.values.where((r) => r.key.startsWith('_debug')).isEmpty) {
      byKey['_debug:fallback'] = FillFieldResult(
        key: '_debug:fallback',
        ok: true,
        note: 'No JS debug rows. rawType=${raw.runtimeType}, rows=${rows.length}',
      );
    }

    return FillRunResult(siteId: 'tdac', results: byKey.values.toList());
  }

  Future<FillRunResult> _fillTm30(
    InAppWebViewController controller,
    PassportProfile profile, {
    bool debug = false,
  }) async {
    final values = Tm30FieldMapping.values(profile);
    const selectors = Tm30FieldMapping.selectors;
    const labelHints = Tm30FieldMapping.labelHints;

    final payload = jsonEncode({
      'values': values,
      'selectors': selectors,
      'labels': labelHints,
      'debug': debug,
    });

    final js = '''
      (async () => {
        const input = $payload;
        const out = [];
        let debugSeq = 0;
        const dbg = (msg) => {
          if (!input.debug) return;
          debugSeq += 1;
          out.push({ key: `_debug:\${debugSeq}`, ok: true, note: msg });
        };

        const norm = (s) => (s || '').toString().replace(/\\s+/g, ' ').trim().toLowerCase();

        const isField = (el) => {
          if (!el) return false;
          const tag = (el.tagName || '').toLowerCase();
          if (tag === 'input' || tag === 'textarea' || tag === 'select') return true;
          const role = (el.getAttribute('role') || '').toLowerCase();
          return role === 'combobox' || role === 'textbox';
        };

        const isVisibleEditable = (el) => {
          if (!isField(el)) return false;
          if (el.disabled || el.readOnly) return false;
          const style = window.getComputedStyle(el);
          if (!style) return false;
          if (style.display === 'none' || style.visibility === 'hidden') return false;
          const rect = el.getBoundingClientRect();
          return rect.width > 0 && rect.height > 0;
        };

        const isVisible = (el) => {
          if (!el) return false;
          const rect = el.getBoundingClientRect();
          if (rect.width <= 0 || rect.height <= 0) return false;
          const style = window.getComputedStyle(el);
          return !!style && style.display !== 'none' && style.visibility !== 'hidden';
        };

        const clickElement = (el) => {
          if (!el) return false;
          try {
            el.scrollIntoView({ block: 'center', inline: 'center' });
          } catch (_) {}
          try { el.focus && el.focus(); } catch (_) {}
          const events = ['pointerdown', 'mousedown', 'mouseup', 'click'];
          for (const type of events) {
            try {
              el.dispatchEvent(new MouseEvent(type, { bubbles: true, cancelable: true, view: window }));
            } catch (_) {}
          }
          try { el.click && el.click(); } catch (_) {}
          return true;
        };

        const dispatchAll = (el) => {
          el.dispatchEvent(new Event('input', { bubbles: true }));
          el.dispatchEvent(new Event('change', { bubbles: true }));
          el.dispatchEvent(new Event('blur', { bubbles: true }));
        };

        const setValue = async (el, value) => {
          const tag = (el.tagName || '').toLowerCase();
          const v = (value ?? '').toString();
          el.focus();
          await humanPause(90, 220);

          if (tag === 'select') {
            const wanted = norm(v);
            const opts = Array.from(el.options || []);
            let matched = opts.find(o => norm(o.textContent).includes(wanted) || norm(o.value) === wanted);
            if (!matched && opts.length > 0) matched = opts[0];
            if (matched) el.value = matched.value;
            await humanPause(80, 180);
            dispatchAll(el);
            const selectedText = norm((el.options && el.selectedIndex >= 0) ? el.options[el.selectedIndex].textContent : el.value);
            return selectedText.includes(wanted) || norm(el.value) === wanted;
          }

          if ('value' in el) {
            // simulate human typing (not instant set)
            el.value = '';
            dispatchAll(el);
            await humanPause(60, 140);
            for (const ch of v) {
              el.value = (el.value || '') + ch;
              el.dispatchEvent(new Event('input', { bubbles: true }));
              await humanPause(25, 85);
            }
            dispatchAll(el);
            await humanPause(60, 140);
            return norm(el.value) === norm(v);
          }

          // role=combobox or other custom fields
          clickElement(el);
          await humanPause(80, 180);
          if ('value' in el) {
            el.value = v;
            dispatchAll(el);
            await humanPause(60, 140);
            return norm(el.value) === norm(v);
          }
          return true;
        };

        const queryBySelectors = (key) => {
          const candidates = input.selectors[key] || [];
          for (const sel of candidates) {
            try {
              const el = document.querySelector(sel);
              if (isVisibleEditable(el)) return { el, via: `selector:\${sel}` };
            } catch (_) {}
          }
          return null;
        };

        const labelElements = Array.from(document.querySelectorAll('label, .v-label, .mat-form-field-label, div, span'));

        const nearestFieldFromLabel = (labelEl, preferCombo = false) => {
          if (!labelEl) return null;

          const forId = labelEl.getAttribute && labelEl.getAttribute('for');
          if (forId) {
            const linked = document.getElementById(forId);
            if (isVisibleEditable(linked)) return linked;
          }

          const selectors = preferCombo
            ? '[role="combobox"], select, .mat-select, .v-select input, input[aria-haspopup="listbox"], input'
            : 'input, textarea, select, [role="combobox"], [role="textbox"]';

          const local = labelEl.closest('div, td, section, form') || labelEl.parentElement;
          if (local) {
            const all = Array.from(local.querySelectorAll(selectors));
            const pick = all.find(isVisibleEditable);
            if (pick) return pick;
          }

          let sib = labelEl.nextElementSibling;
          while (sib) {
            if (isVisibleEditable(sib)) return sib;
            const nestedAll = sib.querySelectorAll
              ? Array.from(sib.querySelectorAll(selectors))
              : [];
            const nested = nestedAll.find(isVisibleEditable);
            if (nested) return nested;
            sib = sib.nextElementSibling;
          }

          return null;
        };

        const queryByLabel = (key) => {
          const hints = (input.labels[key] || []).map(norm);
          if (!hints.length) return null;

          const candidates = [];
          for (const labelEl of labelElements) {
            const txt = norm(labelEl.textContent || labelEl.innerText);
            if (!txt) continue;
            if (!hints.some(h => txt.includes(h))) continue;
            if (txt.length > 120) continue; // avoid giant container text blocks
            const field = nearestFieldFromLabel(
              labelEl,
              key === 'gender' || key === 'nationality',
            );
            if (isVisibleEditable(field)) {
              const score = txt.length; // shorter label text usually more specific
              candidates.push({ el: field, txt, score });
            }
          }

          if (!candidates.length) return null;
          candidates.sort((a, b) => a.score - b.score);
          const picked = candidates[0];
          return { el: picked.el, via: `label:\${picked.txt.slice(0, 60)}` };
        };

        const sleep = (ms) => new Promise(r => setTimeout(r, ms));
        const jitter = (min, max) => Math.floor(min + Math.random() * (max - min + 1));
        const humanPause = async (min = 120, max = 360) => {
          await sleep(jitter(min, max));
        };

        const findLabelNode = (hints) => {
          const hs = (hints || []).map(norm);
          if (!hs.length) return null;
          const matches = [];
          for (const el of labelElements) {
            const txt = norm(el.textContent || el.innerText);
            if (!txt || txt.length > 120) continue;
            if (hs.some(h => txt.includes(h))) matches.push({ el, score: txt.length });
          }
          if (!matches.length) return null;
          matches.sort((a, b) => a.score - b.score);
          return matches[0].el;
        };

        const clickBestOption = async (wantedTexts) => {
          const wanted = (wantedTexts || []).map(norm).filter(Boolean);
          const optionSel = [
            '[role="option"]',
            'mat-option',
            '.mat-option',
            '.v-list-item',
            'li[role="option"]',
            'li',
          ].join(',');

          const raw = Array.from(document.querySelectorAll(optionSel)).filter(isVisible);
          const candidates = raw.filter(el => {
            const txt = norm(el.textContent || el.innerText);
            return txt && txt.length <= 80;
          });

          let pick = null;
          for (const w of wanted) {
            pick = candidates.find(el => norm(el.textContent || el.innerText).includes(w));
            if (pick) break;
          }
          if (!pick && candidates.length) pick = candidates[0];
          if (!pick) return false;

          const clickable = pick.closest('mat-option, [role="option"], li, button, .v-list-item') || pick;
          await humanPause(120, 260);
          clickElement(clickable);
          await humanPause(180, 360);
          return true;
        };

        const openDropdownNearLabel = async (labelNode) => {
          if (!labelNode) {
            dbg('openDropdownNearLabel: no label');
            return false;
          }

          const triggerSel = [
            '[role="combobox"]',
            '[aria-haspopup="listbox"]',
            '.mat-mdc-select-trigger',
            '.mat-select-trigger',
            '.v-select',
            '.v-field',
            '.v-input',
            '.v-input__slot',
            '.v-field__input',
            'select',
            'input',
            '.mdi-menu-down',
            '.fa-caret-down',
          ].join(',');

          const levels = [
            labelNode.parentElement,
            labelNode.closest('div'),
            labelNode.closest('td, section, form'),
            labelNode.closest('tr, .row, .col, .container, body'),
          ].filter(Boolean);

          let triggers = [];
          for (const lv of levels) {
            const found = Array.from(lv.querySelectorAll(triggerSel)).filter(isVisible);
            if (found.length) {
              triggers = found;
              break;
            }
          }

          // geometric fallback: find nearest likely trigger in whole page
          if (!triggers.length) {
            const all = Array.from(document.querySelectorAll(triggerSel)).filter(isVisible);
            const lr = labelNode.getBoundingClientRect();
            const scored = all.map(el => {
              const r = el.getBoundingClientRect();
              const dx = Math.abs((r.left + r.width / 2) - (lr.left + lr.width / 2));
              const dy = Math.abs((r.top + r.height / 2) - (lr.top + lr.height / 2));
              return { el, score: dx + dy * 1.5 };
            }).sort((a, b) => a.score - b.score);
            triggers = scored.slice(0, 5).map(s => s.el);
          }

          dbg(`openDropdownNearLabel: triggers=\${triggers.length}`);
          if (!triggers.length) return false;

          // prefer non-input wrappers first for custom select components
          triggers.sort((a, b) => {
            const at = (a.tagName || '').toLowerCase();
            const bt = (b.tagName || '').toLowerCase();
            const as = at === 'input' ? 1 : 0;
            const bs = bt === 'input' ? 1 : 0;
            return as - bs;
          });

          const target = triggers[0];
          clickElement(target);
          await humanPause(260, 520);
          return true;
        };

        const fillGenderByClick = async () => {
          const labelNode = findLabelNode(input.labels['gender'] || ['Gender', 'เพศ']);
          dbg(`gender: labelFound=\${!!labelNode}`);
          if (!labelNode) return false;

          const opened = await openDropdownNearLabel(labelNode);
          dbg(`gender: dropdownOpened=\${opened}`);
          if (!opened) return false;

          const target = norm(input.values['gender'] || '');
          const wantsFemale = target.includes('female') || target === 'f';
          const ok = await clickBestOption(wantsFemale ? ['female', 'หญิง'] : ['male', 'ชาย']);
          dbg(`gender: optionPicked=\${ok}`);
          return !!ok;
        };

        const pickNationalityViaSearch = async () => {
          const labelNode = findLabelNode(input.labels['nationality'] || ['Nationality', 'สัญชาติ']);
          dbg(`nationality: labelFound=\${!!labelNode}`);
          if (!labelNode) return false;

          const blocks = [
            labelNode.parentElement,
            labelNode.closest('div'),
            labelNode.closest('td, section, form'),
            labelNode.closest('tr, .row, .col, .container, body'),
          ].filter(Boolean);

          // Step 1: click search icon/button near nationality field
          let searchBtn = null;
          for (const block of blocks) {
            searchBtn = block.querySelector('button[aria-label*="search" i], [role="button"][aria-label*="search" i], .mat-icon-button, .v-input__prepend-inner, .v-field__prepend-inner');
            if (searchBtn && isVisible(searchBtn)) break;

            const iconNodes = Array.from(block.querySelectorAll('button, [role="button"], .mat-icon, .material-icons, i, span, img')).filter(isVisible);
            searchBtn = iconNodes.find(el => {
              const t = norm(el.textContent || el.innerText || el.getAttribute?.('alt') || '');
              return t === 'search' || t.includes('ค้นหา');
            }) || null;
            if (searchBtn) break;
          }

          if (searchBtn) {
            dbg('nationality: searchButtonFound=true');
            clickElement(searchBtn.closest('button, [role="button"], .mat-icon-button, .v-input__prepend-inner, .v-field__prepend-inner') || searchBtn);
            await humanPause(260, 520);
          } else {
            dbg('nationality: searchButtonFound=false');
            const opened = await openDropdownNearLabel(labelNode);
            dbg(`nationality: dropdownOpened=\${opened}`);
            if (!opened) return false;
          }

          // Step 2: if popup has search input, type keyword then choose best option
          const n = norm(input.values['nationality'] || '');
          const query = n.includes('chinese') ? 'china' : (n || '');

          const popupInput = Array.from(document.querySelectorAll(
            'input[placeholder*="search" i], input[aria-label*="search" i], .mat-dialog-container input, .v-overlay-container input, [role="dialog"] input'
          )).find(isVisible);
          dbg(`nationality: popupSearchInput=\${!!popupInput}`);

          if (popupInput && query) {
            popupInput.focus();
            popupInput.value = query;
            popupInput.dispatchEvent(new Event('input', { bubbles: true }));
            popupInput.dispatchEvent(new Event('change', { bubbles: true }));
            await humanPause(220, 480);
          }

          const wants = [];
          if (n) wants.push(n);
          if (n.includes('chinese')) wants.push('china', "people's republic of china", 'chn', 'จีน');

          const ok = await clickBestOption(wants);
          dbg(`nationality: optionPicked=\${ok}`);
          return ok;
        };

        // TM30 Birth Date has 3 fields side-by-side with one label.
        const assignBirthDateGroup = async () => {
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
          await setValue(targets[0], day);
          await humanPause(120, 260);
          await setValue(targets[1], month);
          await humanPause(120, 260);
          await setValue(targets[2], year);
          out.push({ key: 'dobDay', ok: true, note: 'birth_group' });
          out.push({ key: 'dobMonth', ok: true, note: 'birth_group' });
          out.push({ key: 'dobYear', ok: true, note: 'birth_group' });
          return true;
        };

        const keys = Object.keys(input.values);

        // fill non-dob first
        for (const key of keys) {
          if (key === 'dobDay' || key === 'dobMonth' || key === 'dobYear') continue;
          if (key === 'gender' || key === 'nationality') continue; // handled by click-select strategy
          const value = input.values[key] ?? '';

          let picked = queryBySelectors(key);
          if (!picked) picked = queryByLabel(key);

          if (!picked) {
            out.push({ key, ok: false, note: 'not_found' });
            continue;
          }

          const done = await setValue(picked.el, value);
          out.push({ key, ok: !!done, note: picked.via });
          await humanPause(140, 320);
        }

        // fill DOB in grouped manner, fallback individually
        if (!(await assignBirthDateGroup())) {
          for (const key of ['dobDay', 'dobMonth', 'dobYear']) {
            const value = input.values[key] ?? '';
            let picked = queryBySelectors(key);
            if (!picked) picked = queryByLabel(key);
            if (!picked) {
              out.push({ key, ok: false, note: 'not_found' });
              continue;
            }
            const done = await setValue(picked.el, value);
            out.push({ key, ok: !!done, note: picked.via });
            await humanPause(140, 320);
          }
        }

        // TM30 custom widgets: force-click selection after generic fill.
        await humanPause(260, 520);

        let gOk = false;
        try {
          gOk = await fillGenderByClick();
        } catch (e) {
          gOk = false;
        }
        out.push({ key: 'gender', ok: !!gOk, note: gOk ? 'gender_click_select' : 'gender_click_failed' });

        let nOk = false;
        try {
          nOk = await pickNationalityViaSearch();
        } catch (e) {
          nOk = false;
        }
        out.push({ key: 'nationality', ok: !!nOk, note: nOk ? 'nationality_search_select' : 'nationality_search_failed' });

        return out;
      })();
    ''';

    dynamic raw;
    try {
      // callAsyncJavaScript expects a function body, so explicitly return the async IIFE result.
      final asyncRes = await controller.callAsyncJavaScript(
        functionBody: 'return $js;',
      );
      raw = asyncRes?.value;
    } catch (_) {
      raw = await controller.evaluateJavascript(source: js);
    }

    List<dynamic> rows;
    if (raw is List) {
      rows = raw;
    } else if (raw is String && raw.trim().startsWith('[')) {
      rows = (jsonDecode(raw) as List<dynamic>);
    } else {
      rows = [];
    }

    final byKey = <String, FillFieldResult>{};
    for (final e in rows) {
      if (e is! Map) continue;
      final key = (e['key'] ?? '').toString();
      if (key.isEmpty) continue;
      byKey[key] = FillFieldResult(
        key: key,
        ok: e['ok'] == true,
        note: e['note']?.toString(),
      );
    }

    if (debug && byKey.values.where((r) => r.key.startsWith('_debug')).isEmpty) {
      byKey['_debug:fallback'] = FillFieldResult(
        key: '_debug:fallback',
        ok: true,
        note: 'No JS debug rows. rawType=${raw.runtimeType}, rows=${rows.length}',
      );
    }

    return FillRunResult(siteId: 'tm30', results: byKey.values.toList());
  }
}
