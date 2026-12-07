import 'dart:collection';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:Visaif/src/features/browser/autofill/autofill_engine.dart';
import 'package:Visaif/src/features/browser/autofill/autofill_engine_ios.dart';
import 'package:Visaif/src/features/browser/browser_download_service.dart';
import 'package:Visaif/src/features/browser/cookie_store.dart';
import 'package:Visaif/src/features/browser/country_bookmarks.dart';
import 'package:Visaif/src/features/browser/credential_store.dart';
import 'package:Visaif/src/features/profiles/mrz_scan_screen.dart';
import 'package:Visaif/src/features/profiles/passport_ocr_service.dart';
import 'package:Visaif/src/features/profiles/profile.dart';
import 'package:Visaif/src/features/profiles/profile_providers.dart';

class BrowserScreen extends ConsumerStatefulWidget {
  const BrowserScreen({super.key});

  @override
  ConsumerState<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends ConsumerState<BrowserScreen> {
  final _urlCtrl = TextEditingController(
    text: 'https://tdac.immigration.go.th/',
  );
  final Map<String, List<BookmarkSite>> _countrySites = CountryBookmarks.data;
  static const _prefCountry = 'launcher.default.country';
  static const _prefSite = 'launcher.default.site';

  String _selectedCountry = 'Thailand';
  String? _selectedSiteUrl;
  String? _savedCountry;
  String? _savedSiteUrl;
  InAppWebViewController? _controller;
  final _downloadService = BrowserDownloadService();
  final _cookieStore = ProfileCookieStore();
  final _credentialStore = ProfileCredentialStore();
  final _ocr = PassportOcrService();
  Uri _current = Uri.parse('https://tdac.immigration.go.th/');
  bool _autofillDebug = false;
  bool _canGoBack = false;
  bool _canGoForward = false;
  bool _launcherReady = false;
  bool _cloudflareStuck = false;

  @override
  void initState() {
    super.initState();
    _selectedSiteUrl = _countrySites[_selectedCountry]?.firstOrNull?.url;
    _loadLauncherDefaults();
  }

  Future<void> _loadLauncherDefaults() async {
    final prefs = await SharedPreferences.getInstance();
    final savedCountry = prefs.getString(_prefCountry);
    final savedSite = prefs.getString(_prefSite);

    var country = _selectedCountry;
    var site = _selectedSiteUrl;

    if (savedCountry != null && _countrySites.containsKey(savedCountry)) {
      country = savedCountry;
      final sites = _countrySites[savedCountry] ?? const <BookmarkSite>[];
      final validSite = sites.any((s) => s.url == savedSite);
      site = validSite ? savedSite : sites.firstOrNull?.url;
    }

    if (!mounted) return;
    setState(() {
      _selectedCountry = country;
      _selectedSiteUrl = site;
      _savedCountry = savedCountry;
      _savedSiteUrl = savedSite;
      if (_selectedSiteUrl != null) {
        _urlCtrl.text = _selectedSiteUrl!;
        _current = Uri.tryParse(_selectedSiteUrl!) ?? _current;
      }
      _launcherReady = true;
    });

    // If webview already exists (hot reload / resumed state), navigate now.
    if (_controller != null && _selectedSiteUrl != null) {
      await _go();
    }
    _toast('Ready');
  }

  Future<void> _saveLauncherDefaults() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefCountry, _selectedCountry);
    if (_selectedSiteUrl != null) {
      await prefs.setString(_prefSite, _selectedSiteUrl!);
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _savedCountry = _selectedCountry;
      _savedSiteUrl = _selectedSiteUrl;
    });

    final siteName = _countrySites[_selectedCountry]
            ?.where((s) => s.url == _selectedSiteUrl)
            .firstOrNull
            ?.name ??
        _selectedSiteUrl ??
        'site';
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Set $siteName as homepage')));
  }

  @override
  Widget build(BuildContext context) {
    final profiles = ref.watch(profilesProvider);
    final activeId = ref.watch(activeProfileIdProvider);
    final active = profiles.where((p) => p.id == activeId).firstOrNull;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildFavoritesBar(),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: _canGoBack ? () => _controller?.goBack() : null,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  IconButton(
                    tooltip: 'Forward',
                    onPressed:
                        _canGoForward ? () => _controller?.goForward() : null,
                    icon: const Icon(Icons.arrow_forward),
                  ),
                  IconButton(
                    tooltip: 'Reload',
                    onPressed: () => _controller?.reload(),
                    icon: const Icon(Icons.refresh),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _urlCtrl,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                        hintText: 'Search or enter address',
                      ),
                      onSubmitted: (_) => _go(),
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              dense: true,
              title: Row(
                children: [
                  Expanded(
                    child: profiles.isNotEmpty
                        ? DropdownButtonHideUnderline(
                            child: DropdownButtonFormField<String>(
                              initialValue: activeId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                isDense: true,
                                labelText: 'Profile',
                              ),
                              items: [
                                for (final p in profiles)
                                  DropdownMenuItem<String>(
                                    value: p.id,
                                    child: Text(
                                      p.displayName,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (id) async {
                                if (id == null || id == activeId) return;
                                ref
                                    .read(activeProfileIdProvider.notifier)
                                    .state = id;
                                await _cookieStore.restoreFor(
                                  profileId: id,
                                  uri: _current,
                                );
                                await _controller?.reload();
                                _toast('Switched profile');
                              },
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  IconButton(
                    tooltip: 'Create profile',
                    onPressed: _onAddProfilePressed,
                    icon: Icon(
                      (Theme.of(context).platform == TargetPlatform.windows)
                          ? Icons.person_add_alt_1
                          : Icons.camera_alt,
                    ),
                  ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: 'Autofill debug',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Debug'),
                        Switch(
                          value: _autofillDebug,
                          onChanged: (v) => setState(() => _autofillDebug = v),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: active == null ? null : () => _autoFill(active),
                    icon: const Icon(Icons.auto_fix_high),
                    label: const Text('Autofill'),
                  ),
                ],
              ),
            ),
            if (_cloudflareStuck)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                color: Colors.orange.shade50,
                child: Row(
                  children: [
                    const Icon(Icons.shield, size: 18, color: Colors.orange),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Cloudflare challenge detected. If it keeps looping, open in system browser.',
                        style: TextStyle(fontSize: 12, color: Colors.orange),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _openInExternalBrowser,
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('Open in Browser'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: !_launcherReady
                  ? const Center(child: CircularProgressIndicator())
                  : Stack(
                      children: [
                        InAppWebView(
                          initialSettings: InAppWebViewSettings(
                            javaScriptEnabled: true,
                            domStorageEnabled: true,
                            cacheEnabled: true,
                            incognito: false,
                            thirdPartyCookiesEnabled: true,
                            useOnDownloadStart: true,
                            useShouldOverrideUrlLoading: true,
                            allowsBackForwardNavigationGestures: true,
                            // Do NOT set a custom userAgent. Cloudflare's bot
                            // detection compares the declared UA against the
                            // actual browser fingerprint (TLS, JS engine, etc.).
                            // A UA claiming "Chrome 122" while the real engine is
                            // WKWebView triggers a fingerprint mismatch, causing
                            // the Turnstile challenge to loop indefinitely.
                            // Using the default WKWebView UA lets Cloudflare
                            // properly identify and clear the WebView.
                          ),
                          initialUserScripts: UnmodifiableListView<UserScript>([
                            UserScript(
                              source: _downloadService.blobDownloadHooksScript,
                              injectionTime:
                                  UserScriptInjectionTime.AT_DOCUMENT_START,
                              contentWorld: ContentWorld.PAGE,
                            ),
                          ]),
                          initialUrlRequest:
                              URLRequest(url: WebUri(_urlCtrl.text)),
                          onWebViewCreated: (c) async {
                            _controller = c;
                            c.addJavaScriptHandler(
                              handlerName: 'visaifCredentialsSubmit',
                              callback: (args) async {
                                if (args.isEmpty || args.first is! Map) return;
                                final m = args.first as Map;
                                await _onCredentialSubmitted(
                                  username: (m['username'] ?? '').toString(),
                                  password: (m['password'] ?? '').toString(),
                                  url: (m['url'] ?? '').toString(),
                                );
                              },
                            );
                            c.addJavaScriptHandler(
                              handlerName: 'visaifTdacPhoneSubmit',
                              callback: (args) async {
                                if (args.isEmpty || args.first is! Map) return;
                                final m = args.first as Map;
                                await _onTdacPhoneSubmitted(
                                  phone: (m['phone'] ?? '').toString(),
                                  url: (m['url'] ?? '').toString(),
                                );
                              },
                            );

                            c.addJavaScriptHandler(
                              handlerName: 'visaifTdacTriggerAutofill',
                              callback: (args) async {
                                debugPrint(
                                  'Visaif: Received visaifTdacTriggerAutofill from JS',
                                );
                                final profiles = ref.read(profilesProvider);
                                final activeId =
                                    ref.read(activeProfileIdProvider);
                                final active = profiles
                                    .where((p) => p.id == activeId)
                                    .firstOrNull;
                                if (active != null) {
                                  await _autoFill(active);
                                } else {
                                  debugPrint(
                                    'Visaif: visaifTdacTriggerAutofill failed: active profile is null',
                                  );
                                }
                              },
                            );
                            c.addJavaScriptHandler(
                              handlerName:
                                  BrowserDownloadService.blobChunkHandlerName,
                              callback: (args) async {
                                if (args.isEmpty || args.first is! Map) {
                                  return false;
                                }
                                final chunk = args.first as Map;
                                try {
                                  return await _downloadService.acceptBlobChunk(
                                    context: context,
                                    chunk: chunk,
                                  );
                                } on Exception catch (error, stackTrace) {
                                  _downloadService.discardBlobTransfer(chunk);
                                  debugPrint(
                                    'Visaif download error: $error\n$stackTrace',
                                  );
                                  if (context.mounted) {
                                    _downloadService.showFailure(context);
                                  }
                                  return false;
                                }
                              },
                            );
                            c.addJavaScriptHandler(
                              handlerName:
                                  BrowserDownloadService.blobFailureHandlerName,
                              callback: (args) {
                                debugPrint(
                                    'Visaif blob download failed: $args');
                                _downloadService.showFailure(context);
                                return true;
                              },
                            );
                            c.addJavaScriptHandler(
                              handlerName: BrowserDownloadService
                                  .blobCompleteHandlerName,
                              callback: (args) {
                                if (args.isEmpty || args.first is! Map) {
                                  return false;
                                }
                                final result = args.first as Map;
                                return _downloadService
                                    .prepareBlobPreviewNavigation(
                                  url: (result['url'] ?? '').toString(),
                                  sourceUrl:
                                      (result['sourceUrl'] ?? '').toString(),
                                  fileName:
                                      (result['fileName'] ?? '').toString(),
                                  mimeType:
                                      (result['mimeType'] ?? '').toString(),
                                );
                              },
                            );

                            final id = ref.read(activeProfileIdProvider);
                            if (id != null && _current.host.isNotEmpty) {
                              await _cookieStore.restoreFor(
                                profileId: id,
                                uri: _current,
                              );
                            }
                          },
                          onLoadStop: (c, uri) async {
                            await _downloadService.installBlobDownloadHooks(c);
                            await _updateToolbarForUri(c, uri);
                            await _detectCloudflare(c, uri);
                          },
                          shouldOverrideUrlLoading: (c, action) async {
                            final url = action.request.url?.toString();
                            if (url?.startsWith('blob:') == true) {
                              if (_downloadService
                                  .allowBlobPreviewNavigation(url!)) {
                                return NavigationActionPolicy.ALLOW;
                              }
                              await _downloadService.downloadBlobFromPage(
                                c,
                                url: url,
                                fileName: '',
                              );
                              return NavigationActionPolicy.CANCEL;
                            }
                            return NavigationActionPolicy.ALLOW;
                          },
                          onDownloadStartRequest: (c, request) async {
                            try {
                              await _downloadService.downloadRequest(
                                context: context,
                                controller: c,
                                request: request,
                              );
                            } on Exception catch (error, stackTrace) {
                              debugPrint(
                                'Visaif download error: $error\n$stackTrace',
                              );
                              if (context.mounted) {
                                _downloadService.showFailure(context);
                              }
                            }
                          },
                          onUpdateVisitedHistory:
                              (c, uri, isAndroidReload) async {
                            await _updateToolbarForUri(c, uri);
                          },
                          onReceivedError: (c, req, err) {
                            debugPrint(
                                'Visaif WebView Error: ${err.description}');
                            if (_autofillDebug) {
                              _toast('Load error: ${err.description}');
                            }
                          },
                          onReceivedHttpError: (c, req, resp) {
                            debugPrint('Visaif HTTP Error: ${resp.statusCode}');
                            if (_autofillDebug) {
                              _toast('HTTP error: ${resp.statusCode}');
                            }
                          },
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _updateToolbarForUri(
    InAppWebViewController c,
    WebUri? uri,
  ) async {
    if (uri != null) {
      final profiles = ref.read(profilesProvider);
      final activeId = ref.read(activeProfileIdProvider);
      final active = profiles.where((p) => p.id == activeId).firstOrNull;

      _urlCtrl.text = uri.toString();
      final canBack = await c.canGoBack();
      final canForward = await c.canGoForward();
      setState(() {
        _current = uri;
        _canGoBack = canBack;
        _canGoForward = canForward;
      });
      if (activeId != null) {
        await _cookieStore.saveFor(profileId: activeId, uri: uri);
      }
      await _injectCredentialSubmitHook(c);
      await _injectTdacPhoneSubmitHook(c, uri);
      if (_looksLikeTdacArrival(uri) && active != null) {
        final platform = Theme.of(context).platform;
        final useIosEngine =
            platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
        if (useIosEngine) {
          await AutofillEngineIos().injectTdacButtonHijack(
            c,
            debug: _autofillDebug,
          );
        } else {
          await AutofillEngine().injectTdacButtonHijack(
            c,
            debug: _autofillDebug,
          );
        }
      }
      await _autofillLoginIfSaved(c, uri);
    }
  }

  String _countryLabel(String country) {
    const flags = {'Thailand': '🇹🇭', 'Singapore': '🇸🇬', 'Malaysia': '🇲🇾'};
    final f = flags[country] ?? '🌍';
    return '$f $country';
  }

  Widget _buildFavoritesBar() {
    final sites = _countrySites[_selectedCountry] ?? const <BookmarkSite>[];

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      color: Colors.blueGrey.withValues(alpha: 0.06),
      child: Row(
        children: [
          IconButton(
            onPressed: () => context.push('/settings'),
            tooltip: 'Settings / Profiles',
            icon: Image.asset('assets/logo.png', width: 24, height: 24),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 170,
            child: DropdownButtonFormField<String>(
              key: ValueKey('country_$_selectedCountry'),
              initialValue: _selectedCountry,
              isExpanded: true,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
                labelText: 'Country',
              ),
              items: [
                for (final c in _countrySites.keys)
                  DropdownMenuItem(value: c, child: Text(_countryLabel(c))),
              ],
              onChanged: (v) {
                if (v == null) return;
                final first = _countrySites[v]?.firstOrNull;
                setState(() {
                  _selectedCountry = v;
                  _selectedSiteUrl = first?.url;
                });
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<String>(
              key: ValueKey('site_$_selectedCountry-$_selectedSiteUrl'),
              initialValue: _selectedSiteUrl,
              isExpanded: true,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
                labelText: 'Popular visa / arrival links',
              ),
              items: [
                for (final s in sites)
                  DropdownMenuItem(
                    value: s.url,
                    child: Text(s.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) async {
                setState(() => _selectedSiteUrl = v);
                await _openSelectedSite();
              },
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            onPressed: _selectedSiteUrl == null ? null : _saveLauncherDefaults,
            icon: Icon(
              (_selectedCountry == _savedCountry &&
                      _selectedSiteUrl == _savedSiteUrl)
                  ? Icons.star
                  : Icons.star_border,
              color: (_selectedCountry == _savedCountry &&
                      _selectedSiteUrl == _savedSiteUrl)
                  ? Colors.amber
                  : null,
            ),
            tooltip: 'Set as homepage',
          ),
        ],
      ),
    );
  }

  Future<void> _openSelectedSite() async {
    final url = _selectedSiteUrl;
    if (url == null || url.isEmpty) return;
    _urlCtrl.text = url;
    await _go();
  }

  Future<void> _go() async {
    final uri = Uri.tryParse(_urlCtrl.text.trim());
    if (uri == null) return;

    final activeId = ref.read(activeProfileIdProvider);
    if (activeId != null) {
      await _cookieStore.restoreFor(profileId: activeId, uri: uri);
    }

    await _controller?.loadUrl(
      urlRequest: URLRequest(url: WebUri(uri.toString())),
    );
    setState(() {
      _current = uri;
      _cloudflareStuck = false;
    });
  }

  Future<void> _autoFill(PassportProfile profile) async {
    final c = _controller;
    if (c == null) return;

    _toast('Autofilling ${_current.host}...');

    final platform = Theme.of(context).platform;
    final useIosEngine =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
    final result = useIosEngine
        ? await AutofillEngineIos().fill(
            controller: c,
            uri: _current,
            profile: profile,
            debug: _autofillDebug,
          )
        : await AutofillEngine().fill(
            controller: c,
            uri: _current,
            profile: profile,
            debug: _autofillDebug,
          );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Autofill ${result.siteId}: ${result.successCount} ok, ${result.failCount} failed',
        ),
      ),
    );

    if (_autofillDebug) {
      final debugText = result.debugResults
          .map((e) => e.note ?? '')
          .where((e) => e.isNotEmpty)
          .join('\n');
      final text = debugText.isEmpty ? 'No debug log generated.' : debugText;

      debugPrint('=== Visaif Autofill Debug Start ===');
      for (final line in text.split('\n')) {
        debugPrint(line);
      }
      debugPrint('=== Visaif Autofill Debug End ===');

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.65,
            child: Column(
              children: [
                const ListTile(title: Text('Autofill Debug Log')),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(text),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
  }

  bool _looksLikeTdacArrival(Uri uri) {
    final u = uri.toString().toLowerCase();
    return u.contains('tdac.immigration.go.th') && u.contains('arrival-card');
  }

  /// Detects whether the current page is stuck on a Cloudflare challenge.
  /// Cloudflare interstitials typically have a title like "Just a moment..."
  /// and the body contains challenge-platform script markers.
  Future<void> _detectCloudflare(
    InAppWebViewController c,
    WebUri? uri,
  ) async {
    try {
      final title = (await c.getTitle()) ?? '';
      final html = await c.evaluateJavascript(source: '''
        (document.title + ' ' + document.body?.innerText?.substring(0, 500))
      ''') as String? ?? '';

      final combined = '$title $html'.toLowerCase();
      final isChallenge = combined.contains('just a moment') ||
          combined.contains('cloudflare') ||
          combined.contains('challenge-platform') ||
          combined.contains('cf-browser-verification') ||
          combined.contains('turnstile');

      if (isChallenge && mounted) {
        setState(() => _cloudflareStuck = true);
      } else if (_cloudflareStuck && mounted) {
        setState(() => _cloudflareStuck = false);
      }
    } catch (_) {
      // If JS evaluation fails, don't assume Cloudflare.
    }
  }

  /// Opens the current URL in the system's default browser as a fallback
  /// when Cloudflare cannot be resolved inside the WebView.
  Future<void> _openInExternalBrowser() async {
    final uri = _current;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      _toast('Could not open browser: $e');
    }
  }

  Future<void> _injectTdacPhoneSubmitHook(
    InAppWebViewController c,
    Uri uri,
  ) async {
    if (!_looksLikeTdacArrival(uri)) return;

    const js = '''
      (() => {
        if (window.__visaifTdacPhoneHookInstalled) return;
        window.__visaifTdacPhoneHookInstalled = true;

        const norm = (s) => (s || '').toString().trim();

        const pickPhoneInput = () => {
          const direct = document.querySelector(
            'input[name*="phone" i], input[placeholder*="Phone" i], input[aria-label*="Phone" i], input[type="tel"]'
          );
          if (direct) return direct;

          const nodes = Array.from(document.querySelectorAll('input'));
          return nodes.find(i => {
            const t = (i.placeholder || i.name || i.id || '').toLowerCase();
            return t.includes('phone');
          }) || null;
        };

        const emit = () => {
          const p = pickPhoneInput();
          const phone = norm(p?.value || '');
          if (!phone) return;
          try {
            window.flutter_inappwebview.callHandler('visaifTdacPhoneSubmit', {
              url: location.href,
              phone,
            });
          } catch (_) {}
        };

        const forms = Array.from(document.querySelectorAll('form'));
        for (const f of forms) {
          f.addEventListener('submit', emit, { capture: true });
        }

        const btns = Array.from(document.querySelectorAll('button, [role="button"], a'));
        for (const b of btns) {
          const t = (b.textContent || b.innerText || '').toLowerCase();
          if (t.includes('continue') || t.includes('next') || t.includes('submit')) {
            b.addEventListener('click', () => setTimeout(emit, 10), { capture: true });
          }
        }
      })();
    ''';

    try {
      await c.evaluateJavascript(source: js);
    } catch (_) {}
  }

  Future<void> _injectCredentialSubmitHook(InAppWebViewController c) async {
    const js = '''
      (() => {
        if (window.__visaifCredHookInstalled) return;
        window.__visaifCredHookInstalled = true;

        const forms = Array.from(document.querySelectorAll('form'));
        const hasPassword = (f) => !!f.querySelector('input[type="password"]');
        const targetForms = forms.filter(hasPassword);

        const pickUsername = (form) => {
          return form.querySelector(
            'input[type="email"], input[name*="user" i], input[id*="user" i], input[name*="email" i], input[type="text"]'
          );
        };

        const onSubmit = (form) => {
          const u = pickUsername(form);
          const p = form.querySelector('input[type="password"]');
          const username = u?.value || '';
          const password = p?.value || '';
          if (!username || !password) return;
          try {
            window.flutter_inappwebview.callHandler('visaifCredentialsSubmit', {
              url: location.href,
              username,
              password,
            });
          } catch (_) {}
        };

        for (const f of targetForms) {
          f.addEventListener('submit', () => onSubmit(f), { capture: true });
        }
      })();
    ''';

    try {
      await c.evaluateJavascript(source: js);
    } catch (_) {}
  }

  bool _looksLikeLoginPage(Uri uri) {
    final u = uri.toString().toLowerCase();
    return u.contains('login') || u.contains('signin') || u.contains('logon');
  }

  Future<void> _autofillLoginIfSaved(InAppWebViewController c, Uri uri) async {
    final profileId = ref.read(activeProfileIdProvider);
    if (profileId == null || !_looksLikeLoginPage(uri)) return;

    final cred = await _credentialStore.read(
      profileId: profileId,
      host: uri.host,
    );
    if (cred == null) return;

    final payloadUser = jsonEncode(cred.username);
    final payloadPass = jsonEncode(cred.password);

    final js = '''
      (() => {
        const username = $payloadUser;
        const password = $payloadPass;

        const form = Array.from(document.querySelectorAll('form')).find(
          f => f.querySelector('input[type="password"]')
        );
        if (!form) return false;

        const u = form.querySelector(
          'input[type="email"], input[name*="user" i], input[id*="user" i], input[name*="email" i], input[type="text"]'
        );
        const p = form.querySelector('input[type="password"]');
        if (!u || !p) return false;

        u.focus();
        u.value = username;
        u.dispatchEvent(new Event('input', { bubbles: true }));
        u.dispatchEvent(new Event('change', { bubbles: true }));

        p.focus();
        p.value = password;
        p.dispatchEvent(new Event('input', { bubbles: true }));
        p.dispatchEvent(new Event('change', { bubbles: true }));

        return true;
      })();
    ''';

    try {
      final ok = await c.evaluateJavascript(source: js);
      if (ok == true) {
        _toast('Autofilled saved credentials for ${uri.host}');
      }
    } catch (_) {}
  }

  Future<void> _onCredentialSubmitted({
    required String username,
    required String password,
    required String url,
  }) async {
    if (username.isEmpty || password.isEmpty) return;

    final profileId = ref.read(activeProfileIdProvider);
    if (profileId == null) return;

    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return;

    final existing = await _credentialStore.read(
      profileId: profileId,
      host: uri.host,
    );

    // If nothing changed, do not prompt again.
    if (existing != null &&
        existing.username == username &&
        existing.password == password) {
      return;
    }

    if (!mounted) return;
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save password?'),
        content: Text(
          'Save login for ${uri.host} to this profile?\n\nUsername: $username',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (save != true) return;

    await _credentialStore.save(
      profileId: profileId,
      host: uri.host,
      username: username,
      password: password,
    );

    _toast('Saved credentials for ${uri.host} in current profile');
  }

  Future<void> _onTdacPhoneSubmitted({
    required String phone,
    required String url,
  }) async {
    final profileId = ref.read(activeProfileIdProvider);
    if (profileId == null) return;

    final normalized = phone.trim();
    if (normalized.isEmpty) return;

    final uri = Uri.tryParse(url);
    if (uri == null || !_looksLikeTdacArrival(uri)) return;

    ref.read(profilesProvider.notifier).addPhoneNumber(profileId, normalized);

    _toast('Saved TDAC phone to current profile');
  }

  Future<void> _onAddProfilePressed() async {
    final platform = Theme.of(context).platform;
    final isMobileOrMac = platform == TargetPlatform.iOS ||
        platform == TargetPlatform.macOS ||
        platform == TargetPlatform.android;

    if (isMobileOrMac) {
      final result = await Navigator.push<PassportProfile>(
        context,
        MaterialPageRoute(builder: (c) => MrzScanScreen(debug: _autofillDebug)),
      );
      if (result == null) return;
      await _onProfileCreated(result);
    } else {
      // Windows - use file picker
      const typeGroup = XTypeGroup(
        label: 'images',
        extensions: ['jpg', 'jpeg', 'png', 'heic'],
      );
      final file = await openFile(acceptedTypeGroups: [typeGroup]);
      if (file == null) return;

      _toast('Reading passport image...');

      try {
        final parsed = await _ocr.parseImage(file.path);
        if (!mounted) return;
        await _onProfileCreated(parsed);
      } catch (e) {
        _toast('Profile creation failed');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not parse passport image: $e')),
        );
      }
    }
  }

  Future<void> _onProfileCreated(PassportProfile profile) async {
    await ref.read(profilesProvider.notifier).add(profile);
    final updated = ref.read(profilesProvider);
    final match = updated.lastOrNull;
    if (match != null) {
      ref.read(activeProfileIdProvider.notifier).state = match.id;
      await _cookieStore.restoreFor(
        profileId: match.id,
        uri: _current,
      );
      // Wait for the state to propagate before reloading
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _controller?.reload();
      });
    }
    _toast('Created profile: ${profile.passportNo}');
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
  T? get lastOrNull => isEmpty ? null : last;
}
