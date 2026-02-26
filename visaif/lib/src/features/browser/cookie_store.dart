import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ProfileCookieStore {
  static String _key(String profileId, String host) =>
      'cookies::$profileId::$host';

  Future<void> saveFor({
    required String profileId,
    required Uri uri,
  }) async {
    if (profileId.isEmpty || uri.host.isEmpty) return;
    final mgr = CookieManager.instance();
    final cookies = await mgr.getCookies(url: WebUri(uri.toString()));
    final payload = cookies
        .map((c) => {
              'name': c.name,
              'value': c.value,
              'domain': c.domain,
              'path': c.path,
              'expiresDate': c.expiresDate,
              'isSecure': c.isSecure,
              'isHttpOnly': c.isHttpOnly,
            })
        .toList();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(profileId, uri.host), jsonEncode(payload));
  }

  Future<void> restoreFor({
    required String profileId,
    required Uri uri,
  }) async {
    if (profileId.isEmpty || uri.host.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(profileId, uri.host));
    if (raw == null || raw.isEmpty) return;

    final List<dynamic> rows = jsonDecode(raw) as List<dynamic>;
    final mgr = CookieManager.instance();

    // Cookies without an expiry are session-scoped and vanish when the native
    // WKWebView is recreated (e.g. on hot reload).  Give them a synthetic
    // 24-hour expiry so they survive WebView teardown.
    final fallbackExpiry =
        DateTime.now().add(const Duration(hours: 24)).millisecondsSinceEpoch;

    for (final row in rows) {
      final map = row as Map<String, dynamic>;
      final name = map['name']?.toString();
      if (name == null || name.isEmpty) continue;
      final storedExpiry =
          map['expiresDate'] is int ? map['expiresDate'] as int : null;
      await mgr.setCookie(
        url: WebUri(uri.toString()),
        name: name,
        value: map['value']?.toString() ?? '',
        domain: map['domain']?.toString(),
        path: map['path']?.toString() ?? '/',
        expiresDate: storedExpiry ?? fallbackExpiry,
        isSecure: map['isSecure'] == true,
        isHttpOnly: map['isHttpOnly'] == true,
      );
    }
  }
}
