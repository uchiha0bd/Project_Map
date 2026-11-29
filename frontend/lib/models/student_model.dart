class StudentModel {
  final String matricNumber;
  final String fullName;
  final String gender; // 'Male' or 'Female'

  const StudentModel({
    required this.matricNumber,
    required this.fullName,
    required this.gender,
  });

  bool get isMale => gender.toLowerCase() == 'male';
  bool get isFemale => gender.toLowerCase() == 'female';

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
      fullName: map['fullName'] as String? ?? 'Unknown Student',
      gender: map['gender'] as String? ?? 'Male',
    );
  }
}