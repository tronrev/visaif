import 'package:visaif/src/features/profiles/profile.dart';

class Tm30FieldMapping {
  static Map<String, String> values(PassportProfile p) {
    final dob = p.dateOfBirthIso.split('-'); // yyyy-mm-dd
    return {
      'passportNo': p.passportNo,
      'firstName': p.givenName,
      'middleName': p.middleName ?? '',
      'lastName': p.surname,
      'dobDay': dob[2],
      'dobMonth': dob[1],
      'dobYear': dob[0],
      'nationality': p.nationality,
      'gender': p.sex,
      'phone': p.phone ?? '',
    };
  }

  /// JS selectors by key.
  static const selectors = <String, List<String>>{
    'passportNo': ['input[name="passportNo"]', '#passportNo'],
    'firstName': ['input[name="firstName"]', '#firstName'],
    'middleName': ['input[name="middleName"]', '#middleName'],
    'lastName': ['input[name="lastName"]', '#lastName'],
    'dobDay': ['input[name="birthDay"]', '#birthDay'],
    'dobMonth': ['input[name="birthMonth"]', '#birthMonth'],
    'dobYear': ['input[name="birthYear"]', '#birthYear'],
    'nationality': ['select[name="nationality"]', '#nationality'],
    'gender': ['select[name="gender"]', '#gender'],
    'phone': ['input[name="phone"]', '#phone'],
  };
}
