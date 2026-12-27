class StudentModel {
  final String matricNumber;
  final String fullName;
  final String gender;

  const StudentModel({
    required this.matricNumber,
    required this.fullName,
    required this.gender,
  });

  bool get isMale => gender.trim().toLowerCase() == 'male';
  bool get isFemale => gender.trim().toLowerCase() == 'female';

  bool get hasValidGender => isMale || isFemale;

  Map<String, dynamic> toMap() {
    return {
      'matricNumber': matricNumber,
      'fullName': fullName,
      'gender': gender,
    };
  }

  factory StudentModel.fromMap(Map<String, dynamic> map, String id) {
    return StudentModel(
      matricNumber: id,
      fullName: map['fullName']?.toString() ?? 'Unknown Student',
      gender: map['gender']?.toString() ?? '',
    );
  }
}
