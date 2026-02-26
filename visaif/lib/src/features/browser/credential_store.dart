import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SavedCredential {
  SavedCredential({
    required this.username,
    required this.password,
    required this.host,
  });

  final String username;
  final String password;
  final String host;

  Map<String, dynamic> toJson() => {
        'username': username,
        'password': password,
        'host': host,
      };

  static SavedCredential? fromJson(Map<String, dynamic> json) {
    final username = json['username']?.toString() ?? '';
    final password = json['password']?.toString() ?? '';
    final host = json['host']?.toString() ?? '';
    if (username.isEmpty || password.isEmpty || host.isEmpty) return null;
    return SavedCredential(username: username, password: password, host: host);
  }
}

class ProfileCredentialStore {
  static String _key(String profileId, String host) => 'creds::$profileId::$host';

  Future<void> save({
    required String profileId,
    required String host,
    required String username,
    required String password,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final cred = SavedCredential(username: username, password: password, host: host);
    await prefs.setString(_key(profileId, host), jsonEncode(cred.toJson()));
  }

  Future<SavedCredential?> read({
    required String profileId,
    required String host,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(profileId, host));
    if (raw == null || raw.isEmpty) return null;
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return SavedCredential.fromJson(json);
  }
}
