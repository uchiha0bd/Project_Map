enum TripStatus { queued, active, returned }

/// One washroom trip (or a request waiting in the queue for one).
class TripModel {
  final String id;
  final String hallId;
  final String? sessionId;
  final String matric;
  final String gender; // 'Male' or 'Female'
  final TripStatus status;
  final DateTime queuedAt;
  final DateTime? startedAt;
  final DateTime? returnedAt;
  final bool isEscalated;

  const TripModel({
    required this.id,
    required this.hallId,
    this.sessionId,
    required this.matric,
    this.gender = 'Male',
    required this.status,
    required this.queuedAt,
    this.startedAt,
    this.returnedAt,
    this.isEscalated = false,
  });

  bool get isMale => gender.toLowerCase() == 'male';
  bool get isFemale => gender.toLowerCase() == 'female';

  TripModel copyWith({
    TripStatus? status,
    DateTime? startedAt,
    DateTime? returnedAt,
    String? sessionId,
    String? gender,
    bool? isEscalated,
  }) {
    return TripModel(
      id: id,
      hallId: hallId,
      sessionId: sessionId ?? this.sessionId,
      matric: matric,
      gender: gender ?? this.gender,
      status: status ?? this.status,
      queuedAt: queuedAt,
      startedAt: startedAt ?? this.startedAt,
      returnedAt: returnedAt ?? this.returnedAt,
      isEscalated: isEscalated ?? this.isEscalated,
    );
  }

  /// Time spent outside the hall. Runs live while active, frozen once returned.
  Duration elapsed(DateTime now) {
    if (startedAt == null) return Duration.zero;
    return (returnedAt ?? now).difference(startedAt!);
  }
}