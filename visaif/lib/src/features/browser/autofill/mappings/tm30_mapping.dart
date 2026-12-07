import 'package:Visaif/src/features/profiles/profile.dart';

class Tm30FieldMapping {
  static Map<String, String> values(PassportProfile p) {
    final dob = p.dateOfBirthIso.split('-'); // yyyy-mm-dd
    final y = dob.length == 3 ? dob[0] : '';
    final m = dob.length == 3 ? dob[1] : '';
    final d = dob.length == 3 ? dob[2] : '';
    return {
      'passportNo': p.passportNo,
      'firstName': p.givenName,
      'middleName': p.middleName ?? '',
      'lastName': p.surname,
      'dobDay': d,
      'dobMonth': m,
      'dobYear': y,
      'nationality': p.nationality,
      'gender': p.sex,
      'phone': p.phone ?? '',
    };
  }

  /// Best-effort CSS selector candidates (fast path).
  static const selectors = <String, List<String>>{
    'passportNo': [
      'input[formcontrolname="passportNo"]',
      'input[name="passportNo"]',
      '#passportNo',
      'input[placeholder*="Passport" i]',
      'input[aria-label*="Passport" i]',
    ],
    'firstName': [
      'input[formcontrolname="firstName"]',
      'input[name="firstName"]',
      '#firstName',
      'input[placeholder*="First" i]',
      'input[aria-label*="First" i]',
    ],
    'middleName': [
      'input[formcontrolname="middleName"]',
      'input[name="middleName"]',
      '#middleName',
      'input[placeholder*="Middle" i]',
      'input[aria-label*="Middle" i]',
    ],
    'lastName': [
      'input[formcontrolname="familyName"]',
      'input[name="lastName"]',
      '#lastName',
      'input[placeholder*="Last" i]',
      'input[aria-label*="Last" i]',
    ],
    'dobDay': [
      'input[formcontrolname="dayOfBirth"]',
      'input[name="birthDay"]',
      '#birthDay',
    ],
    'dobMonth': [
      'input[formcontrolname="monthOfBirth"]',
      'input[name="birthMonth"]',
      '#birthMonth',
    ],
    'dobYear': [
      'input[formcontrolname="yearOfBirth"]',
      'input[name="birthYear"]',
      '#birthYear',
    ],
    'nationality': [
      'input[role="combobox"]',
      'select[name="nationality"]',
      '#nationality',
      'input[placeholder*="Nationality" i]',
      'input[aria-label*="Nationality" i]',
      '[role="combobox"][aria-label*="Nationality" i]',
    ],
    'gender': [
      'mat-select[formcontrolname="genderCode"]',
      'select[name="gender"]',
      '#gender',
      'input[placeholder*="Gender" i]',
      '[role="combobox"][aria-label*="Gender" i]',
    ],
    'phone': [
      'input[formcontrolname="phoneNo"]',
      'input[name="phone"]',
      '#phone',
      'input[type="tel"]',
      'input[placeholder*="Phone" i]',
      'input[aria-label*="Phone" i]',
    ],
  };

  /// Label text hints for fallback resolver (Thai + English).
  static const labelHints = <String, List<String>>{
    'passportNo': ['Passport No.', 'เลขหนังสือเดินทาง'],
    'firstName': ['First Name', 'ชื่อ'],
    'middleName': ['Middle Name', 'ชื่อกลาง'],
    'lastName': ['Last Name', 'นามสกุล'],
    'dobDay': ['Birth Date', 'วัน เดือน ปีเกิด'],
    'dobMonth': ['Birth Date', 'วัน เดือน ปีเกิด'],
    'dobYear': ['Birth Date', 'วัน เดือน ปีเกิด'],
    'nationality': ['Nationality', 'สัญชาติ'],
    'gender': ['Gender', 'เพศ'],
    'phone': ['Phone No.', 'เบอร์โทรศัพท์'],
  };
}
