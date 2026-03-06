import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:Visaif/src/features/profiles/profile.dart';

abstract class ProfileRepository {
  List<PassportProfile> list();
  Future<PassportProfile> add(PassportProfile profile);
  Future<void> delete(String id);
  PassportProfile? getById(String id);
  Future<void> addPhoneNumber(String id, String phoneNumber);
}

class InMemoryProfileRepository implements ProfileRepository {
  final _uuid = const Uuid();
  final List<PassportProfile> _profiles = [];

  @override
  Future<PassportProfile> add(PassportProfile profile) async {
    final created = PassportProfile(
      id: _uuid.v4(),
      passportNo: profile.passportNo,
      issuingCountry: profile.issuingCountry,
      nationality: profile.nationality,
      givenName: profile.givenName,
      surname: profile.surname,
      middleName: profile.middleName,
      sex: profile.sex,
      dateOfBirthIso: profile.dateOfBirthIso,
      placeOfBirth: profile.placeOfBirth,
      placeOfIssue: profile.placeOfIssue,
      issueDateIso: profile.issueDateIso,
      expiryDateIso: profile.expiryDateIso,
      phone: profile.phone,
      phoneNumbers: profile.phoneNumbers,
      email: profile.email,
    );

    _profiles.add(created);
    return created;
  }

  @override
  Future<void> delete(String id) async =>
      _profiles.removeWhere((p) => p.id == id);

  @override
  PassportProfile? getById(String id) {
    for (final profile in _profiles) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  @override
  Future<void> addPhoneNumber(String id, String phoneNumber) async {
    final normalized = phoneNumber.trim();
    if (normalized.isEmpty) return;

    final idx = _profiles.indexWhere((p) => p.id == id);
    if (idx < 0) return;

    final p = _profiles[idx];
    final existing =
        p.phoneNumbers.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (existing.contains(normalized)) return;

    final updated = PassportProfile(
      id: p.id,
      passportNo: p.passportNo,
      issuingCountry: p.issuingCountry,
      nationality: p.nationality,
      givenName: p.givenName,
      surname: p.surname,
      middleName: p.middleName,
      sex: p.sex,
      dateOfBirthIso: p.dateOfBirthIso,
      placeOfBirth: p.placeOfBirth,
      placeOfIssue: p.placeOfIssue,
      issueDateIso: p.issueDateIso,
      expiryDateIso: p.expiryDateIso,
      phone: p.phone,
      phoneNumbers: [...existing, normalized],
      email: p.email,
    );

    _profiles[idx] = updated;
  }

  @override
  List<PassportProfile> list() => List.unmodifiable(_profiles);
}

class SharedPrefsProfileRepository implements ProfileRepository {
  SharedPrefsProfileRepository(this._prefs);

  final SharedPreferences _prefs;
  final _uuid = const Uuid();
  static const _key = 'passport_profiles';

  List<PassportProfile> _load() {
    final strings = _prefs.getStringList(_key) ?? [];
    return strings
        .map((s) =>
            PassportProfile.fromJson(jsonDecode(s) as Map<String, dynamic>))
        .toList();
  }

  Future<void> _save(List<PassportProfile> profiles) async {
    final strings = profiles.map((p) => jsonEncode(p.toJson())).toList();
    await _prefs.setStringList(_key, strings);
  }

  @override
  Future<PassportProfile> add(PassportProfile profile) async {
    final created = PassportProfile(
      id: _uuid.v4(),
      passportNo: profile.passportNo,
      issuingCountry: profile.issuingCountry,
      nationality: profile.nationality,
      givenName: profile.givenName,
      surname: profile.surname,
      middleName: profile.middleName,
      sex: profile.sex,
      dateOfBirthIso: profile.dateOfBirthIso,
      placeOfBirth: profile.placeOfBirth,
      placeOfIssue: profile.placeOfIssue,
      issueDateIso: profile.issueDateIso,
      expiryDateIso: profile.expiryDateIso,
      phone: profile.phone,
      phoneNumbers: profile.phoneNumbers,
      email: profile.email,
    );

    final profiles = _load();
    profiles.add(created);
    await _save(profiles);
    return created;
  }

  @override
  Future<void> delete(String id) async {
    final profiles = _load();
    profiles.removeWhere((p) => p.id == id);
    await _save(profiles);
  }

  @override
  PassportProfile? getById(String id) {
    final profiles = _load();
    for (final profile in profiles) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  @override
  Future<void> addPhoneNumber(String id, String phoneNumber) async {
    final normalized = phoneNumber.trim();
    if (normalized.isEmpty) return;

    final profiles = _load();
    final idx = profiles.indexWhere((p) => p.id == id);
    if (idx < 0) return;

    final p = profiles[idx];
    final existing =
        p.phoneNumbers.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (existing.contains(normalized)) return;

    final updated = PassportProfile(
      id: p.id,
      passportNo: p.passportNo,
      issuingCountry: p.issuingCountry,
      nationality: p.nationality,
      givenName: p.givenName,
      surname: p.surname,
      middleName: p.middleName,
      sex: p.sex,
      dateOfBirthIso: p.dateOfBirthIso,
      placeOfBirth: p.placeOfBirth,
      placeOfIssue: p.placeOfIssue,
      issueDateIso: p.issueDateIso,
      expiryDateIso: p.expiryDateIso,
      phone: p.phone,
      phoneNumbers: [...existing, normalized],
      email: p.email,
    );

    profiles[idx] = updated;
    await _save(profiles);
  }

  @override
  List<PassportProfile> list() => _load();
}
