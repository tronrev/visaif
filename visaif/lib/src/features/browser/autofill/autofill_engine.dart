import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:Visaif/src/features/browser/autofill/autofill_models.dart';
import 'package:Visaif/src/features/browser/autofill/mappings/evus_mapping.dart';
import 'package:Visaif/src/features/browser/autofill/mappings/tdac_mapping.dart';
import 'package:Visaif/src/features/browser/autofill/mappings/tm30_mapping.dart';
import 'package:Visaif/src/features/browser/autofill/page_detector.dart';
import 'package:Visaif/src/features/profiles/profile.dart';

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
      case SupportedSite.evus:
        return _fillEvus(controller, profile, debug: debug);
      case SupportedSite.genericVisa:
      case SupportedSite.unknown:
        return FillRunResult(siteId: site.name, results: []);
    }
  }

  Future<FillRunResult> _fillEvus(
    InAppWebViewController controller,
    PassportProfile profile, {
    bool debug = false,
  }) async {
    final values = EvusFieldMapping.values(profile);
    const selectors = EvusFieldMapping.selectors;

    final payload = jsonEncode({
      'values': values,
      'selectors': selectors,
      'debug': debug,
    });

    final js = '''
      (async () => {
        const input = $payload;
        const out = [];
        const norm = (s) => (s || '').toString().replace(/\\s+/g, ' ').trim().toLowerCase();
        const sleep = (ms) => new Promise(r => setTimeout(r, ms));
        const pause = async (a=140,b=360) => await sleep(Math.floor(a + Math.random() * (b-a+1)));

        const isVisible = (el) => {
          if (!el) return false;
          const st = window.getComputedStyle(el);
          return !!st && st.display !== 'none' && st.visibility !== 'hidden';
        };

        const setNativeValue = (el, v) => {
          const setter = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value')?.set;
          if (setter) setter.call(el, v);
          else el.value = v;
        };

        const typeByKeys = async (el, text) => {
          el.focus();
          setNativeValue(el, '');
          el.dispatchEvent(new Event('input', { bubbles: true }));
          for (const ch of text.toString()) {
            setNativeValue(el, (el.value || '') + ch);
            el.dispatchEvent(new Event('input', { bubbles: true }));
            await pause(40, 100);
          }
          el.dispatchEvent(new Event('change', { bubbles: true }));
          el.dispatchEvent(new Event('blur', { bubbles: true }));
          return true;
        };

        for (const key in input.values) {
          const val = input.values[key];
          const sels = input.selectors[key] || [];
          let f = null;
          for (const s of sels) {
            f = document.querySelector(s);
            if (f && isVisible(f)) break;
          }

          if (!f) {
            out.push({ key, ok: false, note: 'not_found' });
            continue;
          }

          const tag = f.tagName.toLowerCase();
          let ok = false;
          if (tag === 'select') {
            const opts = Array.from(f.options);
            const m = opts.find(o => norm(o.textContent).includes(norm(val)) || norm(o.value) === norm(val));
            if (m) {
              f.value = m.value;
              f.dispatchEvent(new Event('change', { bubbles: true }));
              ok = true;
            }
          } else {
            ok = await typeByKeys(f, val);
          }
          out.push({ key, ok, note: 'filled' });
          await pause(200, 450);
        }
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

    final rows = (raw is List) ? raw : [];
    final results = (rows as List).map((e) => FillFieldResult(
      key: e['key'].toString(),
      ok: e['ok'] == true,
      note: e['note']?.toString(),
    )).toList();

    return FillRunResult(siteId: 'evus', results: results);
  }

  Future<void> injectTdacButtonHijack(
    InAppWebViewController controller, {
    bool debug = false,
  }) async {
    final payload = jsonEncode({
      'debug': debug,
    });

    final js = '''
      (async () => {
        if (window.__visaifTdacButtonHijacked) return;
        
        const input = $payload;
        const dbg = (msg) => {
          if (!input.debug) return;
          console.log(`[Visaif-Hijack] \${msg}`);
        };

        const sleep = (ms) => new Promise(r => setTimeout(r, ms));
        
        try {
          const findBtn = () => Array.from(document.querySelectorAll('button')).find(b => 
            b.textContent.includes('Retrieve with Passport') || 
            (b.getAttribute('disabled') === 'true' && b.textContent.includes('Retrieve'))
          );

          for (let attempt=0; attempt<20; attempt++) {
            const btn = findBtn();
            if (btn) {
              dbg('tdac:hijack:found_button');
              const newBtn = btn.cloneNode(true);
              newBtn.disabled = false;
              newBtn.removeAttribute('disabled');
              newBtn.classList.remove('mat-mdc-button-disabled', 'mdc-button--disabled');
              newBtn.setAttribute('mat-ripple-loader-disabled', 'false');
              btn.parentNode.replaceChild(newBtn, btn);
              
              newBtn.addEventListener('click', (e) => {
                e.preventDefault(); e.stopPropagation();
                dbg('tdac:hijack:clicked_calling_native');
                try {
                  if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
                    window.flutter_inappwebview.callHandler('visaifTdacTriggerAutofill');
                  } else {
                    dbg('tdac:hijack:handler_missing');
                  }
                } catch(err) { dbg(`tdac:hijack:callback_error: \${err}`); }
              });
              window.__visaifTdacButtonHijacked = true;
              dbg('tdac:hijack:success');
              break;
            }
            if (attempt % 5 === 0) dbg(`tdac:hijack:waiting_attempt:\${attempt}`);
            await sleep(1000);
          }
        } catch(e) { dbg(`tdac:hijack_error: \${e.message}`); }
      })();
    ''';

    try {
      await controller.evaluateJavascript(source: js);
    } catch (_) {}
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
          }

          if (key === 'residenceCountry') {
            const byLabel = findFieldNearLabelText('Country/Territory of Residence');
            if (byLabel && !used.has(byLabel)) return byLabel;
          }

          return findField(key);
        };

        const click = (el) => {
          if (!el) return;
          try { el.scrollIntoView({ block: 'nearest' }); } catch(_) {}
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

        dbg('tdac:start');

        const orderedKeys = [
          'residenceCountry',
          'familyName', 'firstName', 'middleName', 'passportNo',
          'birthYear', 'birthMonth', 'birthDay', 'gender',
          'phoneNo', 'nationality', 'visaNo', 'occupation',
          'province'
        ];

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
          dbg('tdac:fillComboLike:' + mode);
          const v = norm(value);
          
          click(field);
          await pause(250, 450);

          let query = (value || '').toString();
          await typeByKeys(field, query, true);

          const pickChnOption = async (prefix) => {
            const options = Array.from(document.querySelectorAll('[role="option"], li, .mat-option, .mat-mdc-option, .v-list-item'))
              .filter(isVisible)
              .filter(el => norm(el.textContent || el.innerText).length > 0);
            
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
            wants.push('chn', 'china', 'chinese');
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
              const isFemale = g.includes('female') || g === 'f';
              dbg(`tdac:gender:looking_for:\${isFemale ? 'female' : 'male'}`);

              // 1. Try to find the specific container first
              const container = document.querySelector('[sit-validate-input="gender"]');
              const searchRoot = container || document;
              
              const allRadios = Array.from(searchRoot.querySelectorAll('input[type="radio"], mat-radio-button, .mat-mdc-radio-button')).filter(isVisible);
              let targetRadio = null;

              for (const r of allRadios) {
                const host = r.closest('mat-radio-button, .mat-radio-button, .mat-mdc-radio-button, label, div') || r.parentElement;
                const txt = norm(host?.textContent || host?.innerText || '');
                
                // Explicitly check for MALE vs FEMALE to avoid partial matches
                if (isFemale && txt.includes('female')) { targetRadio = r; break; }
                if (!isFemale && txt.includes('male') && !txt.includes('female')) { targetRadio = r; break; }
                
                // Fallback to attributes if text doesn't work
                const id = norm(r.getAttribute('id') || '');
                const valAttr = norm(r.getAttribute('value') || '');
                if (isFemale && (valAttr.includes('female') || id.includes('female'))) { targetRadio = r; break; }
                if (!isFemale && (valAttr.includes('male') || id.includes('male')) && !valAttr.includes('female') && !id.includes('female')) { targetRadio = r; break; }
              }

              if (targetRadio) {
                // 2. Find the native input inside the mat-radio-button or the targetRadio itself
                const nativeInput = (targetRadio.tagName.toLowerCase() === 'input' && targetRadio.type === 'radio') 
                  ? targetRadio 
                  : targetRadio.querySelector('input[type="radio"]');
                
                // 3. Find the best element to click: the mat-radio-button or similar
                const clickable = targetRadio.closest('mat-radio-button, .mat-radio-button, .mat-mdc-radio-button, label, div') || targetRadio;
                
                dbg(`tdac:gender:found_clicking:\${targetRadio.tagName} id=\${targetRadio.id}`);
                
                // 4. Click the wrapper and the native input
                click(clickable);
                if (nativeInput) {
                  nativeInput.checked = true;
                  nativeInput.dispatchEvent(new Event('input', { bubbles: true }));
                  nativeInput.dispatchEvent(new Event('change', { bubbles: true }));
                  if (nativeInput !== clickable) click(nativeInput);
                }
                
                await pause(150, 300);
                out.push({ key, ok: true, note: 'filled' });
                dbg(`tdac:filled:gender ok=true`);
              } else {
                out.push({ key, ok: false, note: 'radio_not_found' });
                dbg(`tdac:gender:radio_not_found`);
              }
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
            
            if (key === 'nationality' || key === 'residenceCountry' || key === 'province') {
              ok = await fillComboLike(f, val, key);
            } else if (tag === 'select') {
              const opts = Array.from(f.options || []);
              const wanted = norm(val);
              const m = opts.find(o => norm(o.textContent).includes(wanted) || norm(o.value) === wanted);
              if (m) f.value = m.value;
              f.dispatchEvent(new Event('change', { bubbles: true }));
              ok = true;
            } else {
              ok = await typeByKeys(f, val, true);
            }
            
            out.push({ key, ok, note: 'filled' });
            used.add(f);
            dbg(`tdac:filled: \${key} ok=\${ok}`);
            await pause(200, 450);
          }
          dbg('tdac:fill_sequence_complete');
        };

        await doFill();
        window.scrollTo(0, 0);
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
        const used = new Set();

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

        const findByLabel = (key) => {
          const hints = (input.labels[key] || []).map(norm);
          const candidates = Array.from(document.querySelectorAll(
            'input,textarea,select,[role="combobox"],[role="textbox"]'
          )).filter(el => isVisibleEditable(el) && !used.has(el));
          let best = null;
          for (const label of document.querySelectorAll('label,span,div,mat-label,.mat-mdc-floating-label')) {
            const text = norm(label.textContent || label.innerText);
            if (!text || text.length > 120 || !hints.some(hint => text.includes(hint))) continue;
            const labelRect = label.getBoundingClientRect();
            for (const el of candidates) {
              const rect = el.getBoundingClientRect();
              const dx = Math.abs((rect.left + rect.width / 2) - (labelRect.left + labelRect.width / 2));
              const dy = Math.abs((rect.top + rect.height / 2) - (labelRect.top + labelRect.height / 2));
              if (dy > 160) continue;
              const score = dx + dy * 1.8;
              if (!best || score < best.score) best = { el, score };
            }
          }
          return best?.el || null;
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

        const typeText = async (el, value, dispatchFinalEvents = true) => {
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
          if (dispatchFinalEvents) dispatchAll(el);
          return true;
        };

        const visibleOptions = () => Array.from(new Set(document.querySelectorAll(
          '[role="option"],mat-option,.mat-mdc-option'
        ))).filter(el => {
          const style = window.getComputedStyle(el);
          return style && style.display !== 'none' && style.visibility !== 'hidden' &&
            el.getBoundingClientRect().width > 0;
        });

        const selectOption = async (options, wanted) => {
          const match = options.find(option => wanted(norm(option.textContent || option.innerText)));
          if (!match) return false;
          match.click();
          await pause(200, 400);
          return true;
        };

        const fillNationality = async (el, value) => {
          await typeText(el, value, false);
          await pause(300, 600);
          const wanted = norm(value);
          const options = visibleOptions();
          const match = options.find(option => norm(option.textContent || option.innerText).includes(wanted)) ||
            (options.length === 1 ? options[0] : null);
          if (!match) return false;
          match.click();
          await pause(200, 400);
          return true;
        };

        const fillGender = async (el, value) => {
          const gender = norm(value);
          const female = gender === 'f' || gender.includes('female') || gender.includes('หญิง');
          const male = gender === 'm' || gender.includes('male') || gender.includes('ชาย');
          if (!female && !male) return false;

          if ((el.tagName || '').toLowerCase() === 'select') {
            const options = Array.from(el.options || []);
            const option = options.find(item => {
              const text = norm(item.textContent || item.value);
              return female ? text.includes('female') || text.includes('หญิง') :
                (text.includes('male') || text.includes('ชาย')) && !text.includes('female');
            });
            if (!option) return false;
            el.value = option.value;
            dispatchAll(el);
            return true;
          }

          el.click();
          await pause(200, 400);
          return await selectOption(visibleOptions(), text => female
            ? text.includes('female') || text.includes('หญิง')
            : (text.includes('male') || text.includes('ชาย')) && !text.includes('female'));
        };

        for (const key in input.values) {
          const val = input.values[key];
          if (!val) continue;
          
          let target = null;
          const sels = input.selectors[key] || [];
          for (const s of sels) {
            const el = Array.from(document.querySelectorAll(s)).find(isVisibleEditable);
            if (el) { target = el; break; }
          }
          target = target || findByLabel(key);
          if (!target) {
            out.push({ key, ok: false, note: 'not_found' });
            continue;
          }

          let ok;
          if (key === 'nationality') {
            ok = await fillNationality(target, val);
          } else if (key === 'gender') {
            ok = await fillGender(target, val);
          } else {
            ok = await typeText(target, val);
          }
          used.add(target);
          out.push({ key, ok, note: ok ? 'filled' : 'option_not_found' });
          await pause(150, 350);
        }
        window.scrollTo(0, 0);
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
