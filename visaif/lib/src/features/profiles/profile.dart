class PassportProfile {
  PassportProfile({
    required this.id,
    required this.passportNo,
    required this.issuingCountry,
    required this.nationality,
    required this.givenName,
    required this.surname,
    this.middleName,
    required this.sex,
    required this.dateOfBirthIso,
    this.placeOfBirth,
    this.placeOfIssue,
    this.issueDateIso,
    required this.expiryDateIso,
    this.phone,
    this.phoneNumbers = const [],
    this.email,
  });

  final String id;
  final String passportNo;
  final String issuingCountry;
  final String nationality;
  final String givenName;
  final String surname;
  final String? middleName;
  final String sex;
  final String dateOfBirthIso;
  final String? placeOfBirth;
  final String? placeOfIssue;
  final String? issueDateIso;
  final String expiryDateIso;
  final String? phone;
  final List<String> phoneNumbers;
  final String? email;

  String get displayName => '$passportNo • $givenName $surname';
}
