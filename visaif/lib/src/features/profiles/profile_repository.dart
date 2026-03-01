import 'package:uuid/uuid.dart';
import 'package:visaif/src/features/profiles/profile.dart';

abstract class ProfileRepository {
  List<PassportProfile> list();
  PassportProfile add(PassportProfile profile);
  void delete(String id);
  PassportProfile? getById(String id);
  void addPhoneNumber(String id, String phoneNumber);
}

class InMemoryProfileRepository implements ProfileRepository {
  final _uuid = const Uuid();
  final List<PassportProfile> _profiles = [
    PassportProfile(
      id: 'seed-1',
      passportNo: 'EP3061746',
      issuingCountry: 'CHN',
      nationality: 'CHINESE',
      givenName: 'YINHUA',
      surname: 'FU',
      middleName: null,
      sex: 'Female',
      dateOfBirthIso: '1961-07-16',
      placeOfBirth: 'HUBEI',
      placeOfIssue: 'HUBEI',
      issueDateIso: '2025-04-08',
      expiryDateIso: '2035-04-07',
      phone: null,
      phoneNumbers: const [],
      email: null,
    ),
  ];

  @override
  PassportProfile add(PassportProfile profile) {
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
  void delete(String id) => _profiles.removeWhere((p) => p.id == id);

  @override
  PassportProfile? getById(String id) {
    for (final profile in _profiles) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  @override
  void addPhoneNumber(String id, String phoneNumber) {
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
