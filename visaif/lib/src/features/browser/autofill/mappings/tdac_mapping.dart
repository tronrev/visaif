import 'package:Visaif/src/features/profiles/profile.dart';

class TdacFieldMapping {
  static Map<String, String> values(PassportProfile p) {
    final dob = p.dateOfBirthIso.split('-');
    final y = dob.length == 3 ? dob[0] : '';
    final m = dob.length == 3 ? dob[1] : '';
    final d = dob.length == 3 ? dob[2] : '';
    final phone =
        (p.phoneNumbers.isNotEmpty ? p.phoneNumbers.last : (p.phone ?? ''))
            .trim();

    return {
      'familyName': p.surname,
      'firstName': p.givenName,
      'middleName': p.middleName ?? '',
      'passportNo': p.passportNo,
      'nationality': p.issuingCountry,
      'birthYear': y,
      'birthMonth': m,
      'birthDay': d,
      'gender': p.sex,
      'residenceCountry': p.issuingCountry,
      'province': p.placeOfIssue ?? p.placeOfBirth ?? '',
      'phoneNo': phone,
    };
  }

  static const selectors = <String, List<String>>{
    'familyName': [
      'input[name*="family" i]',
      'input[id*="family" i]',
      "input[placeholder*='Enter - if none.' i]",
      'input[placeholder*="Family Name" i]',
      'input[autocomplete="family-name"]',
    ],
    'firstName': [
      'input[name*="first" i]',
      'input[name*="given" i]',
      'input[id*="first" i]',
      'input[id*="given" i]',
      'input[placeholder*="First Name" i]',
      'input[placeholder*="Given Name" i]',
      'input[autocomplete="given-name"]',
    ],
    'middleName': [
      'input[name*="middle" i]',
      'input[name*="other" i]',
      'input[id*="middle" i]',
      'input[id*="other" i]',
      'input[placeholder*="Middle Name" i]',
      'input[placeholder*="Other Name" i]',
      'input[autocomplete="additional-name"]',
    ],
    'passportNo': [
      'input[name*="passport" i]',
      'input[placeholder*="Passport" i]',
      'input[id*="passport" i]'
    ],
    'nationality': [
      'input[name*="national" i]',
      '[role="combobox"][aria-label*="national" i]'
    ],
    'birthYear': ['input[placeholder="yyyy"]', 'input[name*="year" i]'],
    'birthMonth': ['input[placeholder="mm"]', 'input[name*="month" i]'],
    'birthDay': ['input[placeholder="dd"]', 'input[name*="day" i]'],
    'phoneNo': ['input[name*="phone" i]', 'input[placeholder*="Phone" i]'],
    'residenceCountry': [
      'input[name*="country" i]',
      'input[placeholder*="Country" i]'
    ],
    'province': [
      'input[id*="mat-input-27" i]',
      'input[placeholder*="Select or enter" i]',
      '[sit-validate-input="cityRes"] input',
    ],
  };

  static const labels = <String, List<String>>{
    'familyName': ['Family Name'],
    'firstName': ['First Name', 'Given Name'],
    'middleName': ['Middle Name', 'Other Name'],
    'passportNo': ['Passport No.', 'Passport Number'],
    'nationality': ['Nationality/Citizenship', 'Nationality'],
    'birthYear': ['Date of Birth', 'Year of Birth'],
    'birthMonth': ['Date of Birth', 'Month of Birth'],
    'birthDay': ['Date of Birth', 'Day of Birth'],
    'gender': ['Gender'],
    'residenceCountry': ['Country/Territory of Residence'],
    'province': ['Province', 'State'],
    'phoneNo': ['Phone No.'],
  };
}
