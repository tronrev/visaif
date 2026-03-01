import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:visaif/src/features/browser/autofill/autofill_models.dart';
import 'package:visaif/src/features/browser/autofill/mappings/tdac_mapping.dart';
import 'package:visaif/src/features/browser/autofill/mappings/tm30_mapping.dart';
import 'package:visaif/src/features/browser/autofill/page_detector.dart';
import 'package:visaif/src/features/profiles/profile.dart';

/// Standalone iOS version of AutofillEngine with platform-specific fixes.
class AutofillEngineIos {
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

        const isVisible = (el) => {
          if (!el) return false;
          // RELAXED FOR iOS: some elements report 0 width during transitions
          const r = el.getBoundingClientRect();
          // if (r.width <= 0 || r.height <= 0) return false;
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

        const findFieldNearLabelText = (labelText, exact = false) => {
          const tWanted = norm(labelText || '');
          if (!tWanted) return null;
          // iOS FIX: Expand label search to include mat-label and other framework-specific wrappers
          const labels = Array.from(document.querySelectorAll('label,span,div,mat-label,.mat-mdc-floating-label,p,b')).filter(isVisible);
          const allInputs = Array.from(document.querySelectorAll(inputSel)).filter(isUsableField);
          let best = null;
          for (const l of labels) {
            const t = norm(l.textContent || l.innerText);
            if (!t || (exact ? t !== tWanted : !t.includes(tWanted)) || t.length > 120) continue;
            const lr = l.getBoundingClientRect();
            for (const el of allInputs) {
              const r = el.getBoundingClientRect();
              const dx = (r.left + r.width / 2) - (lr.left + lr.width / 2);
              const dy = Math.abs((r.top + r.height / 2) - (lr.top + lr.height / 2));
              // Prioritize fields roughly below or to the right of the label
              const penalty = (dx < -20 || dy > 80 ? 500 : 0);
              const score = Math.abs(dx) + dy * 1.5 + penalty;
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
            .filter(el => !used.has(el));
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
            .filter(el => allowUsed || !used.has(el));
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
              const pick = all.find(el => allowUsed || !used.has(el));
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
          // Precise targeting via sit-validate-input attribute on container
          const attrMap = {
            familyName: 'familyName',
            firstName: 'firstName',
            middleName: 'middleName',
            passportNo: 'passportNo',
            nationality: 'nationalityDesc',
            residenceCountry: 'countryResDesc',
            visaNo: 'visaNo',
            occupation: 'occupation'
          };

          const attrName = attrMap[key];
          if (attrName) {
            const container = document.querySelector(`div[sit-validate-input="\${attrName}"]`);
            if (container) {
              const f = container.querySelector('input, select, [role="combobox"]');
              if (f && isUsableField(f)) {
                dbg(`tdac:found_field_by_attr:\${attrName} for:\${key}`);
                return f;
              }
            }
          }

          if (key === 'familyName') {
            const byPlaceholder = Array.from(document.querySelectorAll('input'))
              .filter(isUsableField)
              .filter(el => !used.has(el))
              .find(el => norm(el.getAttribute('placeholder') || '').includes('if none'));
            if (byPlaceholder) return byPlaceholder;

            const byLabel = findFieldNearLabelText('Family Name');
            if (byLabel && !used.has(byLabel)) return byLabel;
          }

          if (key === 'middleName') {
            const byLabel = findFieldNearLabelText('Middle Name') || findFieldNearLabelText('Other Name');
            if (byLabel && !used.has(byLabel)) return byLabel;
          }
          
          if (key === 'firstName') {
            const middle = findFieldNearLabelText('Middle Name') || findFieldNearLabelText('Other Name');
            const byLabel = findFieldNearLabelText('First Name', true) || 
                            findFieldNearLabelText('Given Name', true) ||
                            findFieldNearLabelText('First Name') ||
                            findFieldNearLabelText('Given Name');
            if (byLabel && !used.has(byLabel) && byLabel !== middle) return byLabel;
          }

          if (key === 'passportNo') {
            const middleField = findFieldNearLabelText('Middle Name');

            const byLabel = findFieldNearLabelText('Passport No');
            if (byLabel && !used.has(byLabel) && byLabel !== middleField) return byLabel;

            const byPassportAttr = findByAttrTokens(['passport', 'passport no', 'passportno'], false);
            if (byPassportAttr && byPassportAttr !== middleField) return byPassportAttr;
          }

          if (key === 'nationality') {
            const family = findFieldNearLabelText('Family Name');
            const first = findFieldNearLabelText('First Name');
            const middle = findFieldNearLabelText('Middle Name');
            const passport = findFieldNearLabelText('Passport No');
            const blocked = new Set([family, first, middle, passport].filter(Boolean));

            const byLabel = findFieldNearLabelText('Nationality/Citizenship') || findFieldNearLabelText('Nationality');
            if (byLabel && !used.has(byLabel) && !blocked.has(byLabel)) return byLabel;

            const byAttr = findByAttrTokens(['nationality', 'citizenship', 'country'], false);
            if (byAttr && !blocked.has(byAttr)) return byAttr;
          }

          if (key === 'residenceCountry') {
            const byLabel = findFieldNearLabelText('Country/Territory of Residence');
            if (byLabel && !used.has(byLabel)) return byLabel;
          }

          return findField(key);
        };

        const click = (el) => {
          if (!el) return;
          try { el.scrollIntoView({ block: 'center' }); } catch(_) {}
          ['pointerdown','mousedown','mouseup','click'].forEach(t => {
            try { el.dispatchEvent(new MouseEvent(t, { bubbles: true, cancelable: true, view: window })); } catch(_) {}
          });
          try { el.click(); } catch(_) {}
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
          await pause(60, 140);
          for (const ch of t) {
            el.dispatchEvent(new KeyboardEvent('keydown', { key: ch, bubbles: true }));
            el.dispatchEvent(new KeyboardEvent('keypress', { key: ch, bubbles: true }));
            setNativeValue(el, (el.value || '') + ch);
            el.dispatchEvent(new Event('input', { bubbles: true }));
            el.dispatchEvent(new KeyboardEvent('keyup', { key: ch, bubbles: true }));
            await pause(40, 100);
          }
          if (emitChange) {
            el.dispatchEvent(new Event('change', { bubbles: true }));
            el.dispatchEvent(new Event('blur', { bubbles: true }));
          }
          return norm(el.value).includes(norm(t));
        };

        dbg('tdac:ios:start');

        const orderedKeys = [
          'familyName', 'firstName', 'middleName', 'passportNo',
          'birthYear', 'birthMonth', 'birthDay', 'gender',
          'residenceCountry', 'phoneNo', 'nationality'
        ];

        const selectFromOptions = async (wantedTexts) => {
          const wanted = (wantedTexts || []).map(norm).filter(Boolean);
          // RELAXED FOR iOS: allow more time and check more selectors
          const opts = Array.from(document.querySelectorAll('[role="option"], li, .v-list-item, .mat-option, .mat-mdc-option'));
          if (!opts.length) return false;
          let pick = null;
          for (const w of wanted) {
            pick = opts.find(o => norm(o.textContent || o.innerText).includes(w));
            if (pick) break;
          }
          if (!pick) pick = opts[0];
          click(pick);
          await pause(250, 450);
          return true;
        };

        const fillComboLike = async (field, value, mode = 'generic') => {
          const v = norm(value);
          click(field);
          await pause(250, 450);

          let query = (value || '').toString();
          if ((mode === 'nationality' || mode === 'residenceCountry') && (v.includes('chinese') || v === 'chn')) {
            query = 'CHN';
          }

          // iOS FIX: Always use typeByKeys for better compatibility with framework event listeners
          await typeByKeys(field, query, true);

          const pickChnOption = async (prefix) => {
            const options = Array.from(document.querySelectorAll('[role="option"], li, .mat-option, .mat-mdc-option, .v-list-item'))
              .filter(isVisible)
              .filter(el => norm(el.textContent || el.innerText).length > 0);
            
            // Aggressive search for CHN
            const chnOpt = options.find(el => {
              const t = norm(el.textContent || el.innerText);
              return t === 'chn' || t.startsWith('chn ') || t.includes('chn : chinese') || t.includes('chn: chinese') || t.includes('china') || t.includes('chinese');
            });
            if (!chnOpt) return false;
            click(chnOpt);
            await pause(250, 450);
            return true;
          };

          if (mode === 'nationality' || mode === 'residenceCountry') {
            const attempts = [0, 400, 800, 1200, 1800, 2500];
            let last = norm(('value' in field ? field.value : '') || '');
            for (const ms of attempts) {
              if (ms > 0) await sleep(ms);
              let now = norm(('value' in field ? field.value : '') || '');
              
              const picked = await pickChnOption(mode);
              if (picked) return true;

              if (!now || now.length < 3) {
                  await typeByKeys(field, query, false); // Don't blur yet
              }
            }

            dbg(`tdac:\${mode}:typed=\${norm(query)}:final=\${last}:pick=false`);
            return last.includes('chn');
          }

          await pause(250, 450);
          const wants = [norm(query), v];
          if (v.includes('chinese') || v === 'chn') {
            wants.push('chn', 'china', "people's republic of china", 'chinese');
          }
          return await selectFromOptions(wants);
        };

        const doFill = async () => {
          dbg('tdac:starting_fill_sequence');
          for (const key of orderedKeys) {
            const val = input.values[key] ?? '';
            if (!val) continue;

            if (key === 'gender') {
              const g = norm(val);
              const female = g.includes('female') || g === 'f';
              const genderLabel = findFieldNearLabelText('Gender');
              const genderBlock = (genderLabel?.closest('div,td,section,form') || document.body);
              let radios = Array.from(genderBlock.querySelectorAll('input[type="radio"]'));
              if (!radios.length) radios = Array.from(document.querySelectorAll('input[type="radio"]'));

              let targetRadio = null;
              for (const r of radios) {
                const host = r.closest('mat-radio-button, .mat-radio-button, .mat-mdc-radio-button, label, div') || r.parentElement;
                const txt = norm(host?.textContent || host?.innerText || '');
                if (!txt) continue;
                if (female && txt.includes('female')) { targetRadio = r; break; }
                if (!female && txt.includes('male')) { targetRadio = r; break; }
              }
              if (!targetRadio && radios.length >= 2) { targetRadio = female ? radios[0] : radios[1]; }

              let clicked = false;
              if (targetRadio) {
                const clickable = targetRadio.closest('mat-radio-button, .mat-radio-button, .mat-mdc-radio-button, label, div') || targetRadio;
                click(clickable);
                await pause(150, 300);
                targetRadio.checked = true;
                targetRadio.dispatchEvent(new Event('click', { bubbles: true }));
                targetRadio.dispatchEvent(new Event('input', { bubbles: true }));
                targetRadio.dispatchEvent(new Event('change', { bubbles: true }));
                await pause(100, 200);
                clicked = targetRadio.checked === true;
              }
              out.push({ key: 'gender', ok: clicked, note: 'radio' });
              await pause(150, 300);
              continue;
            }

            const f = resolveFieldForKey(key);
            if (!f) {
              out.push({ key, ok: false, note: 'not_found' });
              dbg(`tdac:field_not_found: \${key}`);
              continue;
            }

            dbg(`tdac:found_field_for: \${key}`);
            const tag = (f.tagName || '').toLowerCase();
            let ok = false;
            
            if (key === 'nationality' || key === 'residenceCountry') {
              ok = await fillComboLike(f, val, key);
            } else if (tag === 'select') {
              const opts = Array.from(f.options || []);
              const wanted = norm(val);
              const m = opts.find(o => norm(o.textContent).includes(wanted) || norm(o.value) === wanted);
              if (m) f.value = m.value;
              f.dispatchEvent(new Event('change', { bubbles: true }));
              ok = true;
            } else {
              // iOS FIX: Use typeByKeys for EVERYTHING to ensure React/Angular state updates
              ok = await typeByKeys(f, val, true);
            }
            
            out.push({ key, ok, note: 'filled' });
            used.add(f);
            dbg(`tdac:filled: \${key} ok=\${ok}`);
            await pause(200, 450);
          }
          dbg('tdac:fill_sequence_complete');
        };

        // Start initial fill
        await doFill();

        return out;
      })();
    ''';

    dynamic raw;
    try {
      final asyncRes =
          await controller.callAsyncJavaScript(functionBody: 'return $js;');
      raw = asyncRes?.value;
    } catch (_) {
      raw = await controller.evaluateJavascript(source: js);
    }

    final rows = (raw is List)
        ? raw
        : (raw is String && raw.startsWith('[') ? jsonDecode(raw) : []);
    final byKey = <String, FillFieldResult>{};
    for (final e in (rows as List)) {
      if (e is! Map) continue;
      final key = (e['key'] ?? '').toString();
      if (key.isEmpty) continue;
      byKey[key] = FillFieldResult(
        key: key,
        ok: e['ok'] == true,
        note: e['note']?.toString(),
      );
    }

    return FillRunResult(siteId: 'tdac', results: byKey.values.toList());
  }

  Future<void> injectTdacButtonHijack(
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
        if (window.__visaifTdacButtonHijacked) return;
        
        const input = $payload;
        const out = [];
        let i = 0;
        const dbg = (msg) => {
          if (!input.debug) return;
          console.log(`[Visaif-Hijack] \${msg}`);
        };

        const norm = (s) => (s || '').toString().replace(/\\s+/g, ' ').trim().toLowerCase();
        const sleep = (ms) => new Promise(r => setTimeout(r, ms));
        const pause = async (a=140,b=360) => await sleep(Math.floor(a + Math.random() * (b-a+1)));
        const used = new Set();

        const isVisible = (el) => {
          if (!el) return false;
          const r = el.getBoundingClientRect();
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

        const findFieldNearLabelText = (labelText, exact = false) => {
          const tWanted = norm(labelText || '');
          if (!tWanted) return null;
          const labels = Array.from(document.querySelectorAll('label,span,div,mat-label,.mat-mdc-floating-label,p,b')).filter(isVisible);
          const allInputs = Array.from(document.querySelectorAll(inputSel)).filter(isUsableField);
          let best = null;
          for (const l of labels) {
            const t = norm(l.textContent || l.innerText);
            if (!t || (exact ? t !== tWanted : !t.includes(tWanted)) || t.length > 120) continue;
            const lr = l.getBoundingClientRect();
            for (const el of allInputs) {
              const r = el.getBoundingClientRect();
              const dx = (r.left + r.width / 2) - (lr.left + lr.width / 2);
              const dy = Math.abs((r.top + r.height / 2) - (lr.top + lr.height / 2));
              const penalty = (dx < -20 || dy > 80 ? 500 : 0);
              const score = Math.abs(dx) + dy * 1.5 + penalty;
              if (!best || score < best.score) best = { el, score };
            }
          }
          return best?.el || null;
        };

        const findByAttrTokens = (tokens, allowUsed = false) => {
          const all = Array.from(document.querySelectorAll(inputSel)).filter(isUsableField).filter(el => allowUsed || !used.has(el));
          const toks = (tokens || []).map(norm);
          return all.find(el => {
            const bag = norm([el.getAttribute('name')||'', el.getAttribute('id')||'', el.getAttribute('placeholder')||'', el.getAttribute('aria-label')||''].join(' '));
            return toks.some(t => bag.includes(t));
          }) || null;
        };

        const resolveFieldForKey = (key) => {
          const attrMap = { 
            familyName: 'familyName', 
            firstName: 'firstName', 
            middleName: 'middleName', 
            passportNo: 'passportNo', 
            nationality: 'nationalityDesc', 
            residenceCountry: 'countryResDesc', 
            visaNo: 'visaNo', 
            occupation: 'occupation' 
          };
          const attrName = attrMap[key];
          if (attrName) {
            const container = document.querySelector(`div[sit-validate-input="\${attrName}"]`);
            if (container) {
              const f = container.querySelector('input, select, [role="combobox"]');
              if (f && isUsableField(f)) return f;
            }
          }
          if (key === 'familyName') {
            const byPlaceholder = Array.from(document.querySelectorAll('input')).filter(isUsableField).filter(el => !used.has(el)).find(el => norm(el.getAttribute('placeholder') || '').includes('if none'));
            if (byPlaceholder) return byPlaceholder;
            const byLabel = findFieldNearLabelText('Family Name');
            if (byLabel && !used.has(byLabel)) return byLabel;
          }
          if (key === 'middleName') {
            const byLabel = findFieldNearLabelText('Middle Name') || findFieldNearLabelText('Other Name');
            if (byLabel && !used.has(byLabel)) return byLabel;
          }
          if (key === 'firstName') {
            const middle = findFieldNearLabelText('Middle Name') || findFieldNearLabelText('Other Name');
            const byLabel = findFieldNearLabelText('First Name', true) || findFieldNearLabelText('Given Name', true) || findFieldNearLabelText('First Name') || findFieldNearLabelText('Given Name');
            if (byLabel && !used.has(byLabel) && byLabel !== middle) return byLabel;
          }
          if (key === 'residenceCountry') {
            const byLabel = findFieldNearLabelText('Country/Territory of Residence');
            if (byLabel && !used.has(byLabel)) return byLabel;
          }
          return null;
        };

        const click = (el) => {
          if (!el) return;
          try { el.scrollIntoView({ block: 'center' }); } catch(_) {}
          ['pointerdown','mousedown','mouseup','click'].forEach(t => {
            try { el.dispatchEvent(new MouseEvent(t, { bubbles: true, cancelable: true, view: window })); } catch(_) {}
          });
          try { el.click(); } catch(_) {}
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
          await pause(60, 140);
          for (const ch of t) {
            el.dispatchEvent(new KeyboardEvent('keydown', { key: ch, bubbles: true }));
            el.dispatchEvent(new KeyboardEvent('keypress', { key: ch, bubbles: true }));
            setNativeValue(el, (el.value || '') + ch);
            el.dispatchEvent(new Event('input', { bubbles: true }));
            el.dispatchEvent(new KeyboardEvent('keyup', { key: ch, bubbles: true }));
            await pause(40, 100);
          }
          if (emitChange) {
            el.dispatchEvent(new Event('change', { bubbles: true }));
            el.dispatchEvent(new Event('blur', { bubbles: true }));
          }
          return true;
        };

        const selectFromOptions = async (wantedTexts) => {
          const wanted = (wantedTexts || []).map(norm).filter(Boolean);
          const opts = Array.from(document.querySelectorAll('[role="option"], li, .v-list-item, .mat-option, .mat-mdc-option'));
          if (!opts.length) return false;
          let pick = null;
          for (const w of wanted) {
            pick = opts.find(o => norm(o.textContent || o.innerText).includes(w));
            if (pick) break;
          }
          if (!pick) pick = opts[0];
          click(pick);
          await pause(250, 450);
          return true;
        };

        const fillComboLike = async (field, value, mode = 'generic') => {
          const v = norm(value);
          click(field);
          await pause(250, 450);
          let query = (value || '').toString();
          if ((mode === 'nationality' || mode === 'residenceCountry') && (v.includes('chinese') || v === 'chn')) {
            query = 'CHN';
          }
          await typeByKeys(field, query, true);

          const pickChnOption = async () => {
            const options = Array.from(document.querySelectorAll('[role="option"], li, .mat-option, .mat-mdc-option, .v-list-item'))
              .filter(isVisible).filter(el => norm(el.textContent || el.innerText).length > 0);
            const chnOpt = options.find(el => {
              const t = norm(el.textContent || el.innerText);
              return t === 'chn' || t.startsWith('chn ') || t.includes('chn : chinese') || t.includes('chn: chinese') || t.includes('china') || t.includes('chinese');
            });
            if (!chnOpt) return false;
            click(chnOpt);
            await pause(250, 450);
            return true;
          };

          if (mode === 'nationality' || mode === 'residenceCountry') {
            const attempts = [0, 400, 800, 1200, 1800, 2500];
            for (const ms of attempts) {
              if (ms > 0) await sleep(ms);
              if (await pickChnOption()) return true;
              await typeByKeys(field, query, false);
            }
          }

          const wants = [norm(query), v];
          if (v.includes('chinese') || v === 'chn') wants.push('chn', 'china', 'chinese');
          return await selectFromOptions(wants);
        };

        const doFill = async () => {
          dbg('tdac:starting_hijack_fill');
          const orderedKeys = ['familyName', 'firstName', 'middleName', 'passportNo', 'birthYear', 'birthMonth', 'birthDay', 'gender', 'residenceCountry', 'phoneNo', 'nationality', 'visaNo', 'occupation'];
          for (const key of orderedKeys) {
            const val = input.values[key] ?? '';
            if (!val) continue;

            if (key === 'gender') {
              const g = norm(val);
              const female = g.includes('female') || g === 'f';
              const genderLabel = findFieldNearLabelText('Gender');
              const genderBlock = (genderLabel?.closest('div,td,section,form') || document.body);
              let radios = Array.from(genderBlock.querySelectorAll('input[type="radio"]'));
              if (!radios.length) radios = Array.from(document.querySelectorAll('input[type="radio"]'));
              let targetRadio = null;
              for (const r of radios) {
                const host = r.closest('mat-radio-button, .mat-radio-button, .mat-mdc-radio-button, label, div') || r.parentElement;
                const txt = norm(host?.textContent || host?.innerText || '');
                if (female && txt.includes('female')) { targetRadio = r; break; }
                if (!female && txt.includes('male')) { targetRadio = r; break; }
              }
              if (targetRadio) {
                const clickable = targetRadio.closest('mat-radio-button, .mat-radio-button, .mat-mdc-radio-button, label, div') || targetRadio;
                click(clickable);
                await pause(150, 300);
              }
              continue;
            }

            const f = resolveFieldForKey(key);
            if (!f) {
              dbg(`tdac:field_not_found: \${key}`);
              continue;
            }
            
            dbg(`tdac:found_field_for: \${key}`);
            let ok = false;
            if (key === 'nationality' || key === 'residenceCountry') {
              ok = await fillComboLike(f, val, key);
            } else if (f.tagName.toLowerCase() === 'select') {
              const opts = Array.from(f.options || []);
              const wanted = norm(val);
              const m = opts.find(o => norm(o.textContent).includes(wanted) || norm(o.value) === wanted);
              if (m) { f.value = m.value; f.dispatchEvent(new Event('change', { bubbles: true })); ok = true; }
            } else {
              ok = await typeByKeys(f, val, true);
            }
            used.add(f);
            dbg(`tdac:filled: \${key} ok=\${ok}`);
            await pause(200, 450);
          }
          dbg('tdac:hijack_fill_complete');
        };

        try {
          const findBtn = () => Array.from(document.querySelectorAll('button')).find(b => 
            b.textContent.includes('Retrieve with Passport') || 
            b.getAttribute('disabled') === 'true' && b.textContent.includes('Retrieve')
          );

          for (let attempt=0; attempt<10; attempt++) {
            const btn = findBtn();
            if (btn) {
              dbg('tdac:hiback:found_button');
              const newBtn = btn.cloneNode(true);
              newBtn.disabled = false;
              newBtn.removeAttribute('disabled');
              newBtn.classList.remove('mat-mdc-button-disabled', 'mdc-button--disabled');
              newBtn.setAttribute('mat-ripple-loader-disabled', 'false');
              btn.parentNode.replaceChild(newBtn, btn);
              
              newBtn.addEventListener('click', (e) => {
                e.preventDefault(); e.stopPropagation();
                doFill();
              });
              window.__visaifTdacButtonHijacked = true;
              dbg('tdac:hiback:success');
              break;
            }
            await sleep(1000);
          }
        } catch(e) { dbg(`tdac:hijack_error: \${e.message}`); }
      })();
    ''';

    try {
      await controller.evaluateJavascript(source: js);
    } catch (_) {}
  }

  // Reuse _fillTm30 logic but with similar iOS-specific robustness if needed.
  // For now, focusing on the reported TDAC issues.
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
        const norm = (s) => (s || '').toString().replace(/\\s+/g, ' ').trim().toLowerCase();
        const sleep = (ms) => new Promise(r => setTimeout(r, ms));
        const pause = async (a=140,b=360) => await sleep(Math.floor(a + Math.random() * (b-a+1)));

        const isField = (el) => {
          if (!el) return false;
          const tag = (el.tagName || '').toLowerCase();
          return ['input', 'textarea', 'select'].includes(tag) || 
                 ['combobox', 'textbox'].includes((el.getAttribute('role') || '').toLowerCase());
        };

        const isVisibleEditable = (el) => {
          if (!isField(el) || el.disabled || el.readOnly) return false;
          const style = window.getComputedStyle(el);
          return style && style.display !== 'none' && style.visibility !== 'hidden';
        };

        const dispatchAll = (el) => {
          el.dispatchEvent(new Event('input', { bubbles: true }));
          el.dispatchEvent(new Event('change', { bubbles: true }));
          el.dispatchEvent(new Event('blur', { bubbles: true }));
        };

        const setNativeValue = (el, v) => {
          const setter = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value')?.set;
          if (setter) setter.call(el, v);
          else el.value = v;
        };

        const setValue = async (el, value) => {
          const v = (value ?? '').toString();
          el.focus();
          setNativeValue(el, '');
          el.dispatchEvent(new Event('input', { bubbles: true }));
          await pause(60, 140);
          for (const ch of v) {
            setNativeValue(el, (el.value || '') + ch);
            el.dispatchEvent(new Event('input', { bubbles: true }));
            await pause(30, 90);
          }
          dispatchAll(el);
          return true;
        };

        // Simplified logic for TM30 on iOS, leveraging typeByKeys style logic
        for (const key in input.values) {
          const val = input.values[key];
          if (!val) continue;
          
          let target = null;
          const sels = input.selectors[key] || [];
          for (const s of sels) {
            const el = document.querySelector(s);
            if (isVisibleEditable(el)) { target = el; break; }
          }
          
          if (target) {
            const ok = await setValue(target, val);
            out.push({ key, ok, note: 'filled' });
            await pause(150, 350);
          }
        }
        return out;
      })();
    ''';

    dynamic raw;
    try {
      final asyncRes =
          await controller.callAsyncJavaScript(functionBody: 'return $js;');
      raw = asyncRes?.value;
    } catch (_) {
      raw = await controller.evaluateJavascript(source: js);
    }

    final rows = (raw is List)
        ? raw
        : (raw is String && raw.startsWith('[') ? jsonDecode(raw) : []);
    final results = (rows as List)
        .map((e) => FillFieldResult(
              key: e['key'].toString(),
              ok: e['ok'] == true,
              note: e['note']?.toString(),
            ))
        .toList();

    return FillRunResult(siteId: 'tm30', results: results);
  }
}
