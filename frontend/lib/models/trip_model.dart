enum TripStatus { queued, active, returned, timedOut }

/// One washroom trip or a request waiting in the queue.
class TripModel {
  final String id;
  final String hallId;
  final String? sessionId;
  final String matric;
  final String gender;
  final TripStatus status;
  final DateTime queuedAt;
  final DateTime? startedAt;
  final DateTime? returnedAt;
  final DateTime? timedOutAt;
  final int allowedTripMinutes;

  const TripModel({
    required this.id,
    required this.hallId,
    this.sessionId,
    required this.matric,
    this.gender = '',
    required this.status,
    required this.queuedAt,
    this.startedAt,
    this.returnedAt,
    this.timedOutAt,
    this.allowedTripMinutes = 10,
  });

  bool get wasTimedOut => timedOutAt != null;

  TripModel copyWith({
    TripStatus? status,
    DateTime? startedAt,
    DateTime? returnedAt,
    DateTime? timedOutAt,
    String? sessionId,
  }) {
    return TripModel(
      id: id,
      hallId: hallId,
      sessionId: sessionId ?? this.sessionId,
      matric: matric,
      gender: gender,
      status: status ?? this.status,
      queuedAt: queuedAt,
      startedAt: startedAt ?? this.startedAt,
      returnedAt: returnedAt ?? this.returnedAt,
      timedOutAt: timedOutAt ?? this.timedOutAt,
      allowedTripMinutes: allowedTripMinutes,
    );
  }

  /// Freezes elapsed time when returned or automatically timed out.
  Duration elapsed(DateTime now) {
    if (startedAt == null) return Duration.zero;

    final end = timedOutAt ?? returnedAt ?? now;
    return end.difference(startedAt!);
  }
}
