import 'package:Visaif/src/features/profiles/profile.dart';

class EvusFieldMapping {
  static Map<String, String> values(PassportProfile p) {
    final dob = p.dateOfBirthIso.split('-');
    final y = dob.length == 3 ? dob[0] : '';
    final m = dob.length == 3 ? _monthName(dob[1]) : '';
    final d = dob.length == 3 ? int.tryParse(dob[2])?.toString() ?? '' : '';

    return {
      'surname': p.surname,
      'givenName': p.givenName,
      'birthDay': d,
      'birthMonth': m,
      'birthYear': y,
      'hasVisa': 'Yes', // Assuming the user has a 10-year visa if they are using this
    };
  }

  static String _monthName(String m) {
    final idx = int.tryParse(m);
    if (idx == null) return '';
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    if (idx >= 1 && idx <= 12) return months[idx - 1];
    return '';
  }

  static const selectors = <String, List<String>>{
    'surname': ['input[aria-label*="Surname" i]', 'input[name*="surname" i]'],
    'givenName': ['input[aria-label*="First" i]', 'input[name*="givenName" i]'],
    'birthDay': ['select[aria-label="Day" i]', 'select[name*="day" i]'],
    'birthMonth': ['select[aria-label="Month" i]', 'select[name*="month" i]'],
    'birthYear': ['select[aria-label="Year" i]', 'select[name*="year" i]'],
    'hasVisa': ['select[aria-label*="10 year" i]'],
  };
}
