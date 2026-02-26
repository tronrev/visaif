import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:visaif/src/features/browser/autofill/autofill_engine.dart';
import 'package:visaif/src/features/browser/cookie_store.dart';
import 'package:visaif/src/features/profiles/passport_ocr_service.dart';
import 'package:visaif/src/features/profiles/profile.dart';
import 'package:visaif/src/features/profiles/profile_providers.dart';

class BrowserScreen extends ConsumerStatefulWidget {
  const BrowserScreen({super.key});

  @override
  ConsumerState<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends ConsumerState<BrowserScreen> {
  final _urlCtrl = TextEditingController(
    text: 'https://tm30.immigration.go.th/tm30/',
  );
  InAppWebViewController? _controller;
  final _cookieStore = ProfileCookieStore();
  final _ocr = PassportOcrService();
  Uri _current = Uri.parse('https://tm30.immigration.go.th/tm30/');
  String _status = 'Ready';
  bool _autofillDebug = false;
  bool _canGoBack = false;
  bool _canGoForward = false;

  @override
  Widget build(BuildContext context) {
    final profiles = ref.watch(profilesProvider);
    final activeId = ref.watch(activeProfileIdProvider);
    final active = profiles.where((p) => p.id == activeId).firstOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Visaif Browser')),
      body: Column(
        children: [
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
                const SizedBox(width: 6),
                SizedBox(
                  width: 210,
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
                      if (id == null) return;
                      ref.read(activeProfileIdProvider.notifier).state = id;
                      await _cookieStore.restoreFor(
                          profileId: id, uri: _current);
                      await _controller?.reload();
                      setState(() => _status = 'Switched profile');
                    },
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Create profile',
                  onPressed: _createProfile,
                  icon: const Icon(Icons.person_add_alt_1),
                ),
              ],
            ),
          ),
          ListTile(
            dense: true,
            title: Text(active?.displayName ?? 'No active profile'),
            subtitle: Text(_status),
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
          Expanded(
            child: InAppWebView(
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                cacheEnabled: true,
                incognito: false,
                thirdPartyCookiesEnabled: true,
              ),
              initialUrlRequest: URLRequest(url: WebUri(_urlCtrl.text)),
              onWebViewCreated: (c) async {
                _controller = c;
                // Restore cookies immediately so they are present when the
                // WebView finishes loading (important after hot reload where
                // the native WKWebView is torn down and recreated).
                final id = ref.read(activeProfileIdProvider);
                if (id != null && _current.host.isNotEmpty) {
                  await _cookieStore.restoreFor(profileId: id, uri: _current);
                }
              },
              onLoadStop: (c, uri) async {
                if (uri != null) {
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
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _go() async {
    final uri = Uri.tryParse(_urlCtrl.text.trim());
    if (uri == null) return;

    final activeId = ref.read(activeProfileIdProvider);
    if (activeId != null) {
      await _cookieStore.restoreFor(profileId: activeId, uri: uri);
    }

    await _controller?.loadUrl(
        urlRequest: URLRequest(url: WebUri(uri.toString())));
    setState(() => _current = uri);
  }

  Future<void> _autoFill(PassportProfile profile) async {
    final c = _controller;
    if (c == null) return;

    setState(() => _status = 'Autofilling ${_current.host}...');
    final result = await AutofillEngine().fill(
      controller: c,
      uri: _current,
      profile: profile,
      debug: _autofillDebug,
    );
    setState(() => _status =
        'Autofill ${result.siteId}: ${result.successCount} ok, ${result.failCount} failed');

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Filled ${result.successCount} field(s), ${result.failCount} missing.',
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

  Future<void> _createProfile() async {
    const typeGroup = XTypeGroup(
      label: 'images',
      extensions: ['jpg', 'jpeg', 'png', 'heic'],
    );
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    if (file == null) return;

    setState(() => _status = 'Reading passport image...');

    try {
      final parsed = await _ocr.parseImage(file.path);
      ref.read(profilesProvider.notifier).add(parsed);

      final updated = ref.read(profilesProvider);
      final match = updated.lastOrNull;
      if (match != null) {
        ref.read(activeProfileIdProvider.notifier).state = match.id;
      }
      setState(() => _status = 'Created profile from passport image');
    } catch (e) {
      setState(() => _status = 'Profile creation failed');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not parse passport image: $e')),
      );
    }
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
  T? get lastOrNull => isEmpty ? null : last;
}
