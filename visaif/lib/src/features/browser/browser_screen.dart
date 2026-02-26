import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:visaif/src/features/browser/autofill/autofill_engine.dart';
import 'package:visaif/src/features/browser/cookie_store.dart';
import 'package:visaif/src/features/profiles/profile.dart';
import 'package:visaif/src/features/profiles/profile_providers.dart';

class BrowserScreen extends ConsumerStatefulWidget {
  const BrowserScreen({super.key});

  @override
  ConsumerState<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends ConsumerState<BrowserScreen> {
  final _urlCtrl = TextEditingController(
    text: 'https://tm30.immigration.go.th/tm30/#/external/ifa/add',
  );
  InAppWebViewController? _controller;
  final _cookieStore = ProfileCookieStore();
  Uri _current =
      Uri.parse('https://tm30.immigration.go.th/tm30/#/external/ifa/add');
  String _status = 'Ready';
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
                    value: activeId,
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
                            p.nickname,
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
  }

  Future<void> _createProfile() async {
    final nicknameCtrl = TextEditingController();
    final passportCtrl = TextEditingController();
    final givenCtrl = TextEditingController();
    final surnameCtrl = TextEditingController();

    final created = await showDialog<PassportProfile>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create profile'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: nicknameCtrl,
                  decoration: const InputDecoration(labelText: 'Nickname')),
              TextField(
                  controller: passportCtrl,
                  decoration: const InputDecoration(labelText: 'Passport No.')),
              TextField(
                  controller: givenCtrl,
                  decoration: const InputDecoration(labelText: 'First Name')),
              TextField(
                  controller: surnameCtrl,
                  decoration: const InputDecoration(labelText: 'Last Name')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final p = PassportProfile(
                id: '',
                nickname: nicknameCtrl.text.trim().isEmpty
                    ? 'New Profile'
                    : nicknameCtrl.text.trim(),
                passportNo: passportCtrl.text.trim(),
                issuingCountry: 'CHN',
                nationality: 'CHINESE',
                givenName: givenCtrl.text.trim(),
                surname: surnameCtrl.text.trim(),
                middleName: null,
                sex: 'Female',
                dateOfBirthIso: '1961-07-16',
                placeOfBirth: null,
                issueDateIso: null,
                expiryDateIso: '2035-04-07',
                phone: null,
                email: null,
              );
              Navigator.pop(context, p);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );

    if (created == null) return;
    ref.read(profilesProvider.notifier).add(created);

    final updated = ref.read(profilesProvider);
    final match = updated.lastOrNull;
    if (match != null) {
      ref.read(activeProfileIdProvider.notifier).state = match.id;
      setState(() => _status = 'Created profile: ${match.nickname}');
    }
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
  T? get lastOrNull => isEmpty ? null : last;
}
