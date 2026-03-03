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

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'passportNo': passportNo,
      'issuingCountry': issuingCountry,
      'nationality': nationality,
      'givenName': givenName,
      'surname': surname,
      'middleName': middleName,
      'sex': sex,
      'dateOfBirthIso': dateOfBirthIso,
      'placeOfBirth': placeOfBirth,
      'placeOfIssue': placeOfIssue,
      'issueDateIso': issueDateIso,
      'expiryDateIso': expiryDateIso,
      'phone': phone,
      'phoneNumbers': phoneNumbers,
      'email': email,
    };
  }

  factory PassportProfile.fromJson(Map<String, dynamic> json) {
    return PassportProfile(
      id: json['id'] as String,
      passportNo: json['passportNo'] as String,
      issuingCountry: json['issuingCountry'] as String,
      nationality: json['nationality'] as String,
      givenName: json['givenName'] as String,
      surname: json['surname'] as String,
      middleName: json['middleName'] as String?,
      sex: json['sex'] as String,
      dateOfBirthIso: json['dateOfBirthIso'] as String,
      placeOfBirth: json['placeOfBirth'] as String?,
      placeOfIssue: json['placeOfIssue'] as String?,
      issueDateIso: json['issueDateIso'] as String?,
      expiryDateIso: json['expiryDateIso'] as String,
      phone: json['phone'] as String?,
      phoneNumbers: (json['phoneNumbers'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      email: json['email'] as String?,
    );
  }
}
