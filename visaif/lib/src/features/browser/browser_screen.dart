import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:visaif/src/features/browser/autofill/autofill_engine.dart';
import 'package:visaif/src/features/browser/cookie_store.dart';
import 'package:visaif/src/features/profiles/profile_providers.dart';

class BrowserScreen extends ConsumerStatefulWidget {
  const BrowserScreen({super.key});

  @override
  ConsumerState<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends ConsumerState<BrowserScreen> {
  final _urlCtrl = TextEditingController(text: 'https://tm30.immigration.go.th/tm30/#/external/ifa/add');
  InAppWebViewController? _controller;
  final _cookieStore = ProfileCookieStore();
  Uri _current = Uri.parse('https://tm30.immigration.go.th/tm30/#/external/ifa/add');
  String _status = 'Ready';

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
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _urlCtrl,
                    decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'URL'),
                    onSubmitted: (_) => _go(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(onPressed: _go, child: const Text('Go')),
              ],
            ),
          ),
          ListTile(
            dense: true,
            title: Text(active?.displayName ?? 'No active profile'),
            subtitle: Text(_status),
            trailing: ElevatedButton.icon(
              onPressed: active == null ? null : () => _autoFill(active),
              icon: const Icon(Icons.auto_fix_high),
              label: const Text('Autofill'),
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
              onWebViewCreated: (c) => _controller = c,
              onLoadStop: (c, uri) async {
                if (uri != null) {
                  setState(() => _current = uri);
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

    await _controller?.loadUrl(urlRequest: URLRequest(url: WebUri(uri.toString())));
    setState(() => _current = uri);
  }

  Future<void> _autoFill(dynamic profile) async {
    final c = _controller;
    if (c == null) return;

    setState(() => _status = 'Autofilling ${_current.host}...');
    final result = await AutofillEngine().fill(controller: c, uri: _current, profile: profile);
    setState(() => _status = 'Autofill ${result.siteId}: ${result.successCount} ok, ${result.failCount} failed');

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Filled ${result.successCount} field(s), ${result.failCount} missing.')),
    );
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
