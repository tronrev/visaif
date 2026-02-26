import 'package:uuid/uuid.dart';
import 'package:visaif/src/features/profiles/profile.dart';

abstract class ProfileRepository {
  List<PassportProfile> list();
  PassportProfile add(PassportProfile profile);
  void delete(String id);
  PassportProfile? getById(String id);
}

class InMemoryProfileRepository implements ProfileRepository {
  final _uuid = const Uuid();
  final List<PassportProfile> _profiles = [
    PassportProfile(
      id: 'seed-1',
      nickname: 'Default Profile',
      passportNo: 'EP3061746',
      issuingCountry: 'CHN',
      nationality: 'CHINESE',
      givenName: 'YINHUA',
      surname: 'FU',
      middleName: null,
      sex: 'Female',
      dateOfBirthIso: '1961-07-16',
      placeOfBirth: 'HUBEI',
      issueDateIso: '2025-04-08',
      expiryDateIso: '2035-04-07',
      phone: null,
      email: null,
    ),
  ];

  @override
  PassportProfile add(PassportProfile profile) {
    final created = PassportProfile(
      id: _uuid.v4(),
      nickname: profile.nickname,
      passportNo: profile.passportNo,
      issuingCountry: profile.issuingCountry,
      nationality: profile.nationality,
      givenName: profile.givenName,
      surname: profile.surname,
      middleName: profile.middleName,
      sex: profile.sex,
      dateOfBirthIso: profile.dateOfBirthIso,
      placeOfBirth: profile.placeOfBirth,
      issueDateIso: profile.issueDateIso,
      expiryDateIso: profile.expiryDateIso,
      phone: profile.phone,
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
  List<PassportProfile> list() => List.unmodifiable(_profiles);
}
