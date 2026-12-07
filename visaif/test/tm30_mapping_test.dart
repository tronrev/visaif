import 'package:flutter_test/flutter_test.dart';
import 'package:Visaif/src/features/browser/autofill/mappings/tm30_mapping.dart';

void main() {
  test('TM30 selectors target the current Immigration Bureau form controls',
      () {
    const formControls = {
      'passportNo': 'input[formcontrolname="passportNo"]',
      'firstName': 'input[formcontrolname="firstName"]',
      'middleName': 'input[formcontrolname="middleName"]',
      'lastName': 'input[formcontrolname="familyName"]',
      'dobDay': 'input[formcontrolname="dayOfBirth"]',
      'dobMonth': 'input[formcontrolname="monthOfBirth"]',
      'dobYear': 'input[formcontrolname="yearOfBirth"]',
      'phone': 'input[formcontrolname="phoneNo"]',
    };

    for (final entry in formControls.entries) {
      expect(
        Tm30FieldMapping.selectors[entry.key],
        contains(entry.value),
        reason: '${entry.key} should match the current form control',
      );
    }

    expect(
      Tm30FieldMapping.selectors['nationality'],
      contains('input[role="combobox"]'),
    );
    expect(
      Tm30FieldMapping.selectors['gender'],
      contains('mat-select[formcontrolname="genderCode"]'),
    );
  });
}
